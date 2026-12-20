# Copyright (C) 2026 CopyNest.
# SPDX-License-Identifier: GPL-3.0-or-later

"""Check a built CopyNest app and its embedded XPC peer without starting either."""

from pathlib import Path
import os
import plistlib
import re
import subprocess
import sys


APP_ID = "ai.copynest.CopyNest"
SANDBOX = "com.apple.security.app-sandbox"
SERVICE_KEYS = {SANDBOX, "application-identifier", "com.apple.application-identifier",
                "com.apple.developer.team-identifier"}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def verify_bundle(bundle, identifier, team, helper=False):
    name = "Transform helper" if helper else "CopyNest"
    info = bundle / "Contents" / "Info.plist"
    require(info.is_file(), name + " is missing from the app bundle.")
    meta = plistlib.loads(info.read_bytes())
    executable = "CopyNestTransformService" if helper else "CopyNest"
    binary = bundle / "Contents" / "MacOS" / executable
    require(meta.get("CFBundleIdentifier") == identifier and
            meta.get("CFBundlePackageType") == ("XPC!" if helper else "APPL") and
            meta.get("CFBundleExecutable") == executable and
            binary.is_file() and os.access(binary, os.X_OK),
            name + " has an unexpected bundle identity or executable.")
    requirement = f'anchor apple generic and identifier "{identifier}" and certificate leaf[subject.OU] = "{team}"'
    verified = subprocess.run(["/usr/bin/codesign", "--verify", "--strict", "--all-architectures",
                               "-R=" + requirement, str(bundle)], capture_output=True)
    require(verified.returncode == 0, name + " needs a valid signature from the selected Apple team.")
    slices = subprocess.run(["/usr/bin/lipo", "-archs", str(binary)], capture_output=True)
    architectures = set(slices.stdout.decode("ascii").split())
    require(slices.returncode == 0 and architectures and architectures <= {"arm64", "x86_64"},
            name + " has missing or unexpected architectures.")
    for arch in sorted(architectures):
        result = subprocess.run(["/usr/bin/codesign", "--display", "--architecture", arch, "--entitlements", "-",
                                 "--xml", str(bundle)], capture_output=True)
        require(result.returncode == 0 and result.stdout, name + " has no signed entitlements.")
        values = plistlib.loads(result.stdout)
        require(isinstance(values, dict) and values.get(SANDBOX) is True, name + " needs App Sandbox.")
        if helper:
            require(set(values) <= SERVICE_KEYS, "Unexpected transform helper entitlements. Review the service target.")
        else:
            # Older Apple accounts can have a separate App ID prefix. Use the
            # signed identifier where present and reject extra default groups.
            ids = [values[k] for k in ("com.apple.application-identifier", "application-identifier") if k in values]
            expected = ids[0] if ids else team + "." + APP_ID
            require(isinstance(expected, str) and all(value == expected for value in ids)
                    and re.fullmatch(r"[A-Z0-9]{10}\." + re.escape(APP_ID), expected)
                    and values.get("keychain-access-groups") == [expected],
                    "Check the CopyNest Keychain group and the app provisioning profile.")
    return architectures


def check_app(app, team):
    require(re.fullmatch(r"[A-Z0-9]{10}", team), "Use a ten-character Apple Developer Team ID.")
    require(app.suffix == ".app" and app.is_dir(), "Select the complete CopyNest.app bundle.")
    helper = app / "Contents" / "XPCServices" / "CopyNestTransformService.xpc"
    require(helper.is_dir(), "CopyNest.app is missing CopyNestTransformService.xpc. Regenerate the Xcode project.")
    host_slices = verify_bundle(app, APP_ID, team)
    helper_slices = verify_bundle(helper, APP_ID + ".TransformService", team, helper=True)
    require(host_slices <= helper_slices, "The helper is missing an app architecture.")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit("Usage: check-transform-app.py CopyNest.app TEAMID")
    try:
        check_app(Path(sys.argv[1]).resolve(), sys.argv[2])
    except ValueError as problem:
        raise SystemExit(str(problem))
    except (OSError, plistlib.InvalidFileException):
        raise SystemExit("Could not inspect the built app. Check the bundle and its signed entitlements.")
    print("Both bundles passed static signing and sandbox checks. Test a sample recipe in the app.")
