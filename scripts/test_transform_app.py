# Copyright (C) 2026 CopyFrost.
# SPDX-License-Identifier: GPL-3.0-or-later

"""Exercise the bundle checks with synthetic files and simulated signing results."""

from pathlib import Path
import json
import plistlib
import runpy
import shutil
import subprocess
import tempfile
import unittest
from unittest.mock import patch


checker = runpy.run_path(str(Path(__file__).with_name("check-transform-app.py")))
guest = runpy.run_path(str(Path(__file__).with_name("verify-guest.py")))
check = checker["check_app"]
team = "A1B2C3D4E5"
application = "ai.copyfrost.CopyFrost"
sandbox = "com.apple.security.app-sandbox"
project = Path(__file__).resolve().parents[1]
notices = ("copyfrost-gpl.txt", "grdb-license.txt", "keyboardshortcuts-license.txt")


def as_xcode_writes(values):
    """A compiled .strings file: UTF-16, although its first line says UTF-8."""
    return plistlib.dumps(values).decode("utf-8").encode("utf-16")


def install_languages(resources):
    """The translations of the catalogs, as a build would put them into the app."""
    forms = runpy.run_path(str(Path(__file__).with_name("check_translations.py")))["FORMS"]
    for name in ("Localizable", "InfoPlist"):
        catalog = project / "Sources/CopyFrostApp/Resources" / (name + ".xcstrings")
        strings = json.loads(catalog.read_text(encoding="utf-8"))["strings"]
        for language in forms:
            folder = resources / (language + ".lproj")
            folder.mkdir(parents=True, exist_ok=True)
            values = {key: entry["localizations"][language].get("stringUnit", {}).get("value", "plural")
                      for key, entry in strings.items() if language in entry.get("localizations", {})}
            (folder / (name + ".strings")).write_bytes(as_xcode_writes(values))


def install_notices(contents):
    core = contents / "Resources/CopyFrost_CopyFrostCore.bundle/Contents/Resources"
    core.mkdir(parents=True)
    for name in notices:
        shutil.copyfile(project / "Sources/CopyFrostCore/Resources" / name, core / name)
    return core


class BundledLicenseTests(unittest.TestCase):
    def setUp(self):
        fixture = tempfile.TemporaryDirectory()
        self.addCleanup(fixture.cleanup)
        self.contents = Path(fixture.name) / "CopyFrost.app/Contents"
        self.core = install_notices(self.contents)
        self.check = guest["check_licenses"]

    def test_exact_application_and_both_dependency_notices_accepted(self):
        self.check(self.contents)

    def test_missing_or_changed_notice_rejected(self):
        for name in notices:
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
        for name in ("copyfrost-old-license.txt", "copyfrost-gpl.txt"):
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
        self.root = Path(folder.name)
        self.app = self.root / "dd/Build/Products/Debug/CopyFrost.app"
        self.worker = self.app / "Contents" / "XPCServices" / "CopyFrostTransformService.xpc"
        self.app_rights = {sandbox: True, "keychain-access-groups": [team + "." + application]}
        self.worker_rights = {sandbox: True}
        for bundle, name, suffix, kind in [(self.app, "CopyFrost", "", "APPL"),
                                           (self.worker, "CopyFrostTransformService", ".TransformService", "XPC!")]:
            macos = bundle / "Contents" / "MacOS"
            macos.mkdir(parents=True)
            (macos / name).touch(mode=0o755)
            info = {"CFBundleIdentifier": application + suffix, "CFBundleExecutable": name,
                    "CFBundlePackageType": kind, "CFBundleName": name}
            if bundle == self.app:
                info.update(CFBundleDisplayName="CopyFrost", LSUIElement=True, LSMinimumSystemVersion="15.0",
                            CFBundleIconName="AppIcon", CFBundleIconFile="AppIcon")
                info["NSPasteboardUsageDescription"] = (
                    "CopyFrost reads the clipboard to keep an encrypted history you can search and paste with ⌥⌘V."
                )
            (macos.parent / "Info.plist").write_bytes(plistlib.dumps(info))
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

    def install_artwork(self):
        resources = self.app / "Contents/Resources"
        resources.mkdir(exist_ok=True, parents=True)
        for name in ("AppIcon.icns", "Assets.car"):
            (resources / name).write_bytes(b"fixture")
        catalog = [dict(Name="AppIcon", AssetType="Icon Image", PixelWidth=size * scale,
                        PixelHeight=size * scale, Scale=scale)
                   for size in (16, 32, 128, 256, 512) for scale in (1, 2)]
        return catalog + [dict(Name=name, PixelWidth=w, PixelHeight=h) for name, w, h in (
            ("IceFoldDark", 1254, 1254), ("IceFoldLight", 1254, 1254),
            ("PaperFoxDark", 1585, 992), ("PaperFoxLight", 1586, 992))]

    def test_guest_requires_every_app_icon_scale_and_both_appearance_pairs(self):
        resources = self.app / "Contents/Resources"
        catalog = self.install_artwork()
        info = plistlib.loads((resources.parent / "Info.plist").read_bytes())
        inspect = guest["check_artwork"]
        inspect(info, resources, catalog)
        for i in range(len(catalog)):
            with self.subTest(missing=i), self.assertRaises(SystemExit):
                inspect(info, resources, catalog[:i] + catalog[i + 1:])
        for variant in (catalog + [catalog[0]], catalog + [{"Name": "PaperNestLight"}],
                        [dict(catalog[0], PixelWidth=15)] + catalog[1:]):
            with self.assertRaises(SystemExit):
                inspect(info, resources, variant)
        with self.assertRaises(SystemExit):
            inspect(dict(info, CFBundleIconFile="Retired"), resources, catalog)
        (resources / "AppIcon.icns").write_bytes(b"")
        with self.assertRaises(SystemExit):
            inspect(info, resources, catalog)

    def test_guest_inspects_both_product_executables_and_notices(self):
        contents = self.app / "Contents"
        install_notices(contents)
        resources = contents / "Resources"
        catalog = self.install_artwork()
        install_languages(resources)
        privacy = project / "Sources/CopyFrostApp/Resources/PrivacyInfo.xcprivacy"
        shutil.copyfile(privacy, resources / privacy.name)
        def simulate(args, **kwargs):
            return json.dumps(catalog) if args[:2] == ("xcrun", "assetutil") else "arm64 x86_64"

        with patch("subprocess.check_output", side_effect=simulate) as tool:
            guest["check_product"](self.root, "Debug")
            for path in (contents / "MacOS/CopyFrost", self.worker / "Contents/MacOS/CopyFrostTransformService"):
                tool.assert_any_call(("lipo", str(path), "-verify_arch", "arm64", "x86_64"), text=True)
            (resources / "copyfrost-gpl.txt").write_bytes(b"duplicate")
            with self.assertRaisesRegex(SystemExit, "Stale application license"):
                guest["check_product"](self.root, "Debug")

    def assert_layout_rejected(self, reason):
        with self.assertRaisesRegex(ValueError, reason):
            check(self.app, team)
        with self.assertRaisesRegex(SystemExit, reason):
            guest["check_product"](self.root, "Debug")
        self.assertEqual(self.verified, [])

    def test_guest_rejects_stale_clipboard_permission_text(self):
        path = self.app / "Contents/Info.plist"
        info = plistlib.loads(path.read_bytes())
        info["NSPasteboardUsageDescription"] = "OtherApp reads the clipboard."
        path.write_bytes(plistlib.dumps(info))
        with self.assertRaisesRegex(SystemExit, "clipboard permission"):
            guest["check_product"](self.root, "Debug")

    def test_incorrect_app_and_service_metadata_rejected(self):
        for bundle, key, wrong in (
            (self.app, "CFBundleName", "OtherApp"),
            (self.app, "CFBundleDisplayName", "OtherApp"),
            (self.app, "CFBundleExecutable", "OtherApp"),
            (self.app, "CFBundleIdentifier", "ai.example.OtherApp"),
            (self.app, "CFBundlePackageType", "XPC!"),
            (self.worker, "CFBundleName", "OtherService"),
            (self.worker, "CFBundleExecutable", "OtherService"),
            (self.worker, "CFBundleIdentifier", "ai.example.OtherApp.TransformService"),
            (self.worker, "CFBundlePackageType", "APPL"),
        ):
            with self.subTest(bundle=bundle.name, key=key):
                path = bundle / "Contents/Info.plist"
                original = path.read_bytes()
                info = plistlib.loads(original)
                info[key] = wrong
                path.write_bytes(plistlib.dumps(info))
                try:
                    self.assert_layout_rejected("bundle identity")
                finally:
                    path.write_bytes(original)

    def test_other_app_name_rejected_even_with_right_metadata(self):
        self.app = self.app.rename(self.app.with_name("OtherApp.app"))
        self.assert_layout_rejected("complete CopyFrost.app")

    def test_extra_service_rejected_anywhere_in_app(self):
        for folder in ("XPCServices", "Resources"):
            with self.subTest(folder=folder):
                duplicate = self.app / "Contents" / folder / "Extra.xpc"
                shutil.copytree(self.worker, duplicate)
                try:
                    self.assert_layout_rejected("exactly one")
                finally:
                    shutil.rmtree(duplicate)

    def test_service_must_be_embedded(self):
        external = self.worker.rename(self.root / self.worker.name)
        self.worker.symlink_to(external, target_is_directory=True)
        self.assert_layout_rejected("missing")

    def test_missing_executable_permission(self):
        for root, name in [(self.app, "CopyFrost"), (self.worker, "CopyFrostTransformService")]:
            binary = root / "Contents" / "MacOS" / name
            binary.chmod(0o644)
            self.assert_layout_rejected("executable")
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
            check(self.app / "Contents" / "MacOS" / "CopyFrost", team)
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

    def test_signed_identifiers_must_match_each_bundle(self):
        for rights in (self.app_rights, self.worker_rights):
            rights["com.apple.developer.team-identifier"] = "B2C3D4E5F6"
            with self.assertRaisesRegex(ValueError, "team identifier"):
                check(self.app, team)
            rights["com.apple.developer.team-identifier"] = team
        self.worker_rights["application-identifier"] = team + "." + application
        with self.assertRaisesRegex(ValueError, "helper entitlements"):
            check(self.app, team)
        self.worker_rights["application-identifier"] += ".TransformService"
        check(self.app, team)

    def test_app_needs_the_expected_keychain_group(self):
        self.app_rights["keychain-access-groups"] = [team + ".ai.copyfrost.Other"]
        with self.assertRaisesRegex(ValueError, "Keychain group"):
            check(self.app, team)


class LanguageCheck(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.resources = Path(folder.name)
        install_languages(self.resources)

    def run_check(self):
        with patch("builtins.print"):
            guest["check_languages"](self.resources)

    def test_an_app_with_every_translation_passes(self):
        self.run_check()

    def test_a_missing_or_an_extra_language_stops_the_check(self):
        (self.resources / "sv.lproj").mkdir()
        with self.assertRaisesRegex(SystemExit, "Unexpected languages"):
            self.run_check()
        (self.resources / "sv.lproj").rmdir()
        shutil.rmtree(self.resources / "nl.lproj")
        with self.assertRaisesRegex(SystemExit, "Unexpected languages"):
            self.run_check()

    def test_a_changed_or_a_missing_translation_stops_the_check(self):
        path = self.resources / "de.lproj/Localizable.strings"
        complete = plistlib.loads(path.read_bytes().decode("utf-16").encode("utf-8"))
        for name, values in (("changed", dict(complete, Settings="Alt")),
                             ("missing", {key: value for key, value in complete.items() if key != "Settings"})):
            with self.subTest(name):
                path.write_bytes(as_xcode_writes(values))
                with self.assertRaisesRegex(SystemExit, "Localizable texts missing or changed in the app for de"):
                    self.run_check()


class TextCheck(unittest.TestCase):
    def run_check(self, count, differs):
        saved = []
        script = {"collect": lambda folder: dict.fromkeys(range(count)),
                  "sync": lambda found, save=True: saved.append(save) or int(differs)}
        with patch("runpy.run_path", return_value=script), patch("builtins.print"):
            guest["check_texts"](Path("unused"))
        return saved

    def test_texts_that_match_the_catalog_pass_without_writing_it(self):
        self.assertEqual(self.run_check(1001, False), [False])

    def test_a_catalog_that_differs_from_the_app_stops_the_check(self):
        with self.assertRaisesRegex(SystemExit, "differs from the app"):
            self.run_check(1001, True)

    def test_a_build_that_lists_too_few_texts_stops_the_check(self):
        with self.assertRaisesRegex(SystemExit, "only 1000 texts"):
            self.run_check(1000, False)


if __name__ == "__main__":
    unittest.main()
