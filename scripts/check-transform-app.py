# Copyright (C) 2026 CopyFrost.
# SPDX-License-Identifier: GPL-3.0-or-later

"""Check a built CopyFrost app and its embedded XPC peer without starting either."""

from pathlib import Path
import os
import plistlib
import re
import subprocess
import sys


APP_ID = "ai.copyfrost.CopyFrost"
SANDBOX = "com.apple.security.app-sandbox"
SERVICE_KEYS = {SANDBOX, "application-identifier", "com.apple.application-identifier",
                "com.apple.developer.team-identifier"}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def check_bundle(bundle, identifier, executable, kind):
    contents = bundle / "Contents"
    info = contents / "Info.plist"
    require(not bundle.is_symlink() and not contents.is_symlink() and
            info.is_file() and not info.is_symlink(), executable + " is missing from the app bundle.")
    meta = plistlib.loads(info.read_bytes())
    binary = contents / "MacOS" / executable
    require(isinstance(meta, dict) and meta.get("CFBundleIdentifier") == identifier and
            meta.get("CFBundlePackageType") == kind and meta.get("CFBundleName") == executable and
            (kind != "APPL" or meta.get("CFBundleDisplayName") == executable) and
            meta.get("CFBundleExecutable") == executable and
            not binary.parent.is_symlink() and not binary.is_symlink() and
            binary.is_file() and os.access(binary, os.X_OK),
            executable + " has an unexpected bundle identity or executable.")
    return binary


def check_product_layout(app):
    require(app.name == "CopyFrost.app" and app.is_dir(), "Select the complete CopyFrost.app bundle.")
    host = check_bundle(app, APP_ID, "CopyFrost", "APPL")
    contents = app / "Contents"
    helper = contents / "XPCServices" / "CopyFrostTransformService.xpc"
    require(helper.is_dir() and not helper.parent.is_symlink(),
            "CopyFrost.app is missing CopyFrostTransformService.xpc. Regenerate the Xcode project.")
    require([p for p in app.rglob("*") if p.suffix.lower() == ".xpc"] == [helper],
            "Expected exactly one embedded transform service.")
    worker = check_bundle(helper, APP_ID + ".TransformService", "CopyFrostTransformService", "XPC!")
    return host, worker


def verify_signature(binary, identifier, team, helper=False):
    bundle = binary.parents[2]
    name = "Transform helper" if helper else "CopyFrost"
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
        require(values.get("com.apple.developer.team-identifier", team) == team,
                name + " has an unexpected team identifier.")
        # Older Apple accounts can have a separate App ID prefix.
        ids = [values[k] for k in ("com.apple.application-identifier", "application-identifier") if k in values]
        expected = ids[0] if ids else team + "." + identifier
        valid_id = (isinstance(expected, str) and all(value == expected for value in ids)
                    and re.fullmatch(r"[A-Z0-9]{10}\." + re.escape(identifier), expected))
        if helper:
            require(valid_id and set(values) <= SERVICE_KEYS,
                    "Unexpected transform helper entitlements. Review the service target.")
        else:
            require(valid_id and values.get("keychain-access-groups") == [expected],
                    "Check the Keychain group and the app provisioning profile.")
    return architectures


def check_app(app, team):
    require(re.fullmatch(r"[A-Z0-9]{10}", team), "Use a ten-character Apple Developer Team ID.")
    host, worker = check_product_layout(app)
    host_slices = verify_signature(host, APP_ID, team)
    helper_slices = verify_signature(worker, APP_ID + ".TransformService", team, helper=True)
    require(host_slices <= helper_slices, "The helper is missing an app architecture.")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit("Usage: check-transform-app.py CopyFrost.app TEAMID")
    try:
        check_app(Path(sys.argv[1]).absolute(), sys.argv[2])
    except ValueError as problem:
        raise SystemExit(str(problem))
    except (OSError, plistlib.InvalidFileException):
        raise SystemExit("Could not inspect the built app. Check the bundle and its signed entitlements.")
    print("Both bundles passed static signing and sandbox checks. Test a sample recipe in the app.")
