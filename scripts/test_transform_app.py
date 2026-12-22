# Copyright (C) 2026 CopyNest.
# SPDX-License-Identifier: GPL-3.0-or-later

"""Exercise the bundle checks with synthetic files and simulated signing results."""

from pathlib import Path
import plistlib
import runpy
import subprocess
import tempfile
import unittest
from unittest.mock import patch


checker = runpy.run_path(str(Path(__file__).with_name("check-transform-app.py")))
check = checker["check_app"]
team = "A1B2C3D4E5"
application = "ai.copynest.CopyNest"
sandbox = "com.apple.security.app-sandbox"


class BundledLicenseTests(unittest.TestCase):
    def setUp(self):
        fixture = tempfile.TemporaryDirectory()
        self.addCleanup(fixture.cleanup)
        self.contents = Path(fixture.name) / "CopyNest.app/Contents"
        self.core = self.contents / "Resources/CopyNest_CopyNestCore.bundle/Contents/Resources"
        self.core.mkdir(parents=True)
        project = Path(__file__).resolve().parents[1]
        self.names = ("copynest-gpl.txt", "grdb-license.txt", "keyboardshortcuts-license.txt")
        for name in self.names:
            (self.core / name).write_bytes((project / "Sources/CopyNestCore/Resources" / name).read_bytes())
        self.check = runpy.run_path(str(Path(__file__).with_name("verify-guest.py")))["check_licenses"]

    def test_exact_application_and_both_dependency_notices_accepted(self):
        self.check(self.contents)

    def test_missing_or_changed_notice_rejected(self):
        for name in self.names:
            with self.subTest(notice=name):
                bundled = self.core / name
                original = bundled.read_bytes()
                bundled.unlink()
                with self.assertRaisesRegex(SystemExit, "Unexpected license"):
                    self.check(self.contents)
                bundled.write_bytes(original + b"changed")
                with self.assertRaisesRegex(SystemExit, "Unexpected license"):
                    self.check(self.contents)
                bundled.write_bytes(original)

    def test_old_application_license_and_duplicate_rejected(self):
        for name in ("copynest-old-license.txt", "copynest-gpl.txt"):
            with self.subTest(notice=name):
                stale = self.contents / "Resources" / name
                stale.write_bytes(b"earlier resource")
                with self.assertRaisesRegex(SystemExit, "Stale application license"):
                    self.check(self.contents)
                stale.unlink()


class TransformBundleTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.app = Path(folder.name) / "CopyNest.app"
        self.worker = self.app / "Contents" / "XPCServices" / "CopyNestTransformService.xpc"
        self.app_rights = {sandbox: True, "keychain-access-groups": [team + "." + application]}
        self.worker_rights = {sandbox: True}
        for bundle, name, suffix, kind in [(self.app, "CopyNest", "", "APPL"),
                                           (self.worker, "CopyNestTransformService", ".TransformService", "XPC!")]:
            macos = bundle / "Contents" / "MacOS"
            macos.mkdir(parents=True)
            (macos / name).touch(mode=0o755)
            (macos.parent / "Info.plist").write_bytes(plistlib.dumps({
                "CFBundleIdentifier": application + suffix, "CFBundleExecutable": name, "CFBundlePackageType": kind
            }))
        self.untrusted = None
        self.verified = []
        self.displayed = []
        self.archs = {self.app: b"arm64 x86_64", self.worker: b"arm64 x86_64"}
        stub = patch("subprocess.run", side_effect=self.probe)
        stub.start()
        self.addCleanup(stub.stop)

    def probe(self, argv, capture_output):
        self.assertTrue(capture_output)
        bundle = Path(argv[-1])
        if argv[0] == "/usr/bin/lipo":
            self.assertEqual(argv[1], "-archs")
            return subprocess.CompletedProcess(argv, 0, stdout=self.archs[bundle.parents[2]])
        self.assertIn(bundle, (self.app, self.worker))
        self.assertEqual(argv[0], "/usr/bin/codesign")
        if argv[1] == "--verify":
            self.assertEqual(argv[2:4], ["--strict", "--all-architectures"])
            expected = application if bundle == self.app else application + ".TransformService"
            self.assertEqual(argv[4], f'-R=anchor apple generic and identifier "{expected}" and certificate leaf[subject.OU] = "{team}"')
            self.verified.append(bundle)
            return subprocess.CompletedProcess(argv, int(bundle == self.untrusted))
        self.assertEqual(argv[1:3], ["--display", "--architecture"])
        self.assertEqual(argv[4:-1], ["--entitlements", "-", "--xml"])
        self.displayed.append((bundle, argv[3]))
        rights = self.app_rights if bundle == self.app else self.worker_rights
        return subprocess.CompletedProcess(argv, 0, stdout=plistlib.dumps(rights))

    def test_both_bundles_are_checked(self):
        check(self.app, team)
        self.assertEqual(self.verified, [self.app, self.worker])
        self.assertEqual(self.displayed, [(root, arch) for root in (self.app, self.worker)
                                          for arch in ("arm64", "x86_64")])

    def test_missing_executable_permission(self):
        for root, name in [(self.app, "CopyNest"), (self.worker, "CopyNestTransformService")]:
            binary = root / "Contents" / "MacOS" / name
            binary.chmod(0o644)
            with self.assertRaisesRegex(ValueError, "executable"):
                check(self.app, team)
            binary.chmod(0o755)

    def test_worker_must_support_all_host_slices(self):
        self.archs[self.worker] = b"arm64"
        with self.assertRaisesRegex(ValueError, "architecture"):
            check(self.app, team)

    def test_only_the_signed_app_identifier_can_name_the_single_group(self):
        legacy = "B2C3D4E5F6." + application
        standard = team + "." + application
        for bad in ([legacy], [standard, legacy], [legacy, standard], [standard, standard]):
            self.app_rights["keychain-access-groups"] = bad
            with self.assertRaisesRegex(ValueError, "Keychain"):
                check(self.app, team)
        self.app_rights["com.apple.application-identifier"] = legacy
        self.app_rights["keychain-access-groups"] = [legacy]
        check(self.app, team)
        self.app_rights["application-identifier"] = standard
        with self.assertRaisesRegex(ValueError, "Keychain"):
            check(self.app, team)

    def test_invalid_team_and_incomplete_product(self):
        for value in ("", "UNKNOWN", "1234567890 extra", "abcdefghij"):
            with self.assertRaises(ValueError):
                check(self.app, value)
        with self.assertRaises(ValueError):
            check(self.app / "Contents" / "MacOS" / "CopyNest", team)
        self.worker.rename(self.worker.with_name("Moved.xpc"))
        with self.assertRaisesRegex(ValueError, "missing"):
            check(self.app, team)
        self.assertEqual(self.verified, [])

    def test_both_must_have_a_valid_signature_and_sandbox(self):
        for target, rights in ((self.app, self.app_rights), (self.worker, self.worker_rights)):
            self.untrusted = target
            with self.assertRaisesRegex(ValueError, "signature"):
                check(self.app, team)
            self.untrusted = None
            rights[sandbox] = False
            with self.assertRaisesRegex(ValueError, "App Sandbox"):
                check(self.app, team)
            rights[sandbox] = True

    def test_unexpected_service_rights_rejected(self):
        self.worker_rights["com.apple.security.network.client"] = True
        with self.assertRaisesRegex(ValueError, "Unexpected"):
            check(self.app, team)

    def test_app_needs_the_expected_keychain_group(self):
        self.app_rights["keychain-access-groups"] = [team + ".ai.copynest.Other"]
        with self.assertRaisesRegex(ValueError, "Keychain group"):
            check(self.app, team)


if __name__ == "__main__":
    unittest.main()
