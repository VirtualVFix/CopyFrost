# Copyright (C) 2026 CopyNest.
# SPDX-License-Identifier: GPL-3.0-or-later

"""On-demand checks for a reviewed CopyNest source snapshot in the offline test VM."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import shutil
import subprocess
import tempfile
import time


def require(condition, message):
    if not condition:
        raise SystemExit(message)


def output(*args):
    return subprocess.check_output(args, text=True).strip()


def require_guest(root):
    guest = os.environ.get("TEST_RUNNER_COPYNEST_UI_GUEST")
    require(guest in ("copynest-mac-test", "copynest-mac-ui"),
            "Set the explicit opt-in to the verified CopyNest guest name.")
    require(output("/usr/sbin/sysctl", "-n", "hw.model").startswith("VirtualMac"),
            "A virtual Mac is required.")
    require(root.is_absolute() and root.is_dir() and root.resolve() in Path.cwd().parents,
            "Run from a staged snapshot within the private absolute guest job directory.")
    for family in ("-inet", "-inet6"):
        result = subprocess.run(["/sbin/route", "-n", "get", family, "default"],
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        # On Sequoia, route can exit successfully even when the kernel reports no route.
        require(result.stdout.strip().endswith("not in table"),
                "Could not verify the absence of a default route for " + family)
    require(not re.search(r"\((virtiofs|smbfs|nfs|webdav)[,)]", output("/sbin/mount")),
            "A shared filesystem is mounted.")
    require(output("/usr/bin/stat", "-f", "%Su", "/dev/console") == output("/usr/bin/id", "-un"),
            "Use the logged-in guest account.")
    require(Path("inputs.sha256").is_file(), "Missing the reviewed input manifest.")
    require((root / "offline.gitconfig").is_file(), "Missing job-local offline Git configuration.")
    os.environ["GIT_CONFIG_GLOBAL"] = str(root / "offline.gitconfig")
    os.environ["GIT_TERMINAL_PROMPT"] = "0"
    os.environ["PATH"] = str(root / "bin") + os.pathsep + os.environ["PATH"]


def check_pins(checkouts):
    expected = {p["identity"]: p["state"]["revision"]
                for p in json.loads(Path("Package.resolved").read_text())["pins"]}
    actual = {p.name.lower(): output("git", "-C", str(p), "rev-parse", "HEAD")
              for p in checkouts.iterdir() if p.is_dir()}
    require(actual == expected, "Resolved checkouts do not match the reviewed lockfile.")
    print("Verified", len(expected), "package revisions in", checkouts.name, flush=True)


def check_tests(log):
    text = log.read_text(errors="replace")
    matches = re.findall(r"Test Suite 'All tests' passed[^\n]*\n\s*Executed (\d+) tests?, "
                         r"with 0 failures? \(0 unexpected\)", text)
    require(len(matches) == 1 and int(matches[0]) > 0 and not re.search(
        r"Test Case .* (?:skipped|failed) \(", text), "Missing, skipped or failed XCTest cases in " + log.name)
    print("XCTest passed", matches[0], "cases with no skips", flush=True)


def check_licenses(contents):
    core = contents / "Resources/CopyNest_CopyNestCore.bundle/Contents/Resources"
    project = Path(__file__).resolve().parents[1]
    require((project / "Sources/CopyNestCore/Resources/copynest-gpl.txt").read_bytes() ==
            (project / "LICENSE").read_bytes(), "The GPL resource differs from LICENSE.")
    for name in ("copynest-gpl.txt", "grdb-license.txt", "keyboardshortcuts-license.txt"):
        source = Path("LICENSE") if name.startswith("copynest-") else Path("Sources/CopyNestCore/Resources") / name
        bundled = core / name
        require(bundled.is_file() and not bundled.is_symlink() and bundled.read_bytes() == (project / source).read_bytes(),
                "Unexpected license text in " + name)
    # The source and About window use GPL. Reject any other application license and
    # duplicate app grants in any location, including nested service bundles.
    require(list(contents.rglob("copynest-*.txt")) == [core / "copynest-gpl.txt"],
            "Stale application license.")


def check_product(root, configuration):
    contents = root / "dd/Build/Products" / configuration / "CopyNest.app/Contents"
    executable = contents / "MacOS/CopyNest"
    info = plistlib.loads((contents / "Info.plist").read_bytes())
    require(info["CFBundleIdentifier"] == "ai.copynest.CopyNest" and info["LSUIElement"] is True
            and info["LSMinimumSystemVersion"] == "15.0", "Unexpected app identity or deployment target.")
    output("lipo", str(executable), "-verify_arch", "arm64", "x86_64")
    worker = contents / "XPCServices/CopyNestTransformService.xpc/Contents"
    service = worker / "MacOS/CopyNestTransformService"
    service_info = plistlib.loads((worker / "Info.plist").read_bytes())
    require(service_info["CFBundleIdentifier"] == "ai.copynest.CopyNest.TransformService" and
            service_info["CFBundlePackageType"] == "XPC!", "Missing or unexpected transform service.")
    output("lipo", str(service), "-verify_arch", "arm64", "x86_64")
    require(b"RecipeWorker" not in executable.read_bytes(), "Transform evaluator must stay out of the host.")
    require(plistlib.loads(Path("Sources/CopyNestTransformService/CopyNestTransformService.entitlements").read_bytes())
            == {"com.apple.security.app-sandbox": True}, "Unexpected requested service entitlements.")
    resources = contents / "Resources"
    require((resources / "AppIcon.icns").stat().st_size > 0, "Empty app icon.")
    privacy = Path("Sources/CopyNestApp/Resources/PrivacyInfo.xcprivacy")
    require(plistlib.loads((resources / privacy.name).read_bytes()) == plistlib.loads(privacy.read_bytes()),
            "The bundled privacy manifest differs from the reviewed copy.")
    check_licenses(contents)
    require(not list(contents.rglob("*UITest*")), "Test fixture found in the app.")
    require(not list(contents.rglob("EveningSail.*")), "Synthetic media found in the app.")
    if configuration == "Release":
        for arch in ("arm64", "x86_64"):
            symbols = output("nm", "-arch", arch, "-u", str(executable)) + output("nm", "-arch", arch, "-u", str(service))
            require("JSContextGroupSetExecutionTimeLimit" not in symbols, "Private watchdog found in " + arch)
        data = executable.read_bytes() + service.read_bytes()
        for marker in (b"DebugUsage", b"UsageReportSheet", b"ai.copynest.debug.usage.",
                       b"Collect usage statistics", b"copies_by_type", b"feature_uses",
                       b"Telemetry", b"Share a usage report?", b"Share once"):
            require(marker not in data, "Debug usage implementation found in Release.")
        require(not [path for path in contents.rglob("*")
                     if any(token in path.name.lower() for token in ("telemetry", "debugusage", "usagereport"))],
                "Debug usage resource found in Release.")
        for marker in (b"CopyNestDebugAllowScreenCapture", b"COPYNEST_DEBUG_ALLOW_SCREEN_CAPTURE",
                       b"--debug-allow-screen-capture", b"COPYNEST_UI_GUEST", b"COPYNEST_UI_SCENE"):
            require(marker not in data, "Debug activation flag found in Release.")
    print(configuration, "verified", output("lipo", "-archs", str(executable)),
          hashlib.sha256(executable.read_bytes()).hexdigest(), flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("job", type=Path)
    parser.add_argument("--full", action="store_true", help="Include Release, Xcode builds and the native test.")
    args = parser.parse_args()
    root = args.job
    require_guest(root)
    os.umask(0o077)
    receipt = Path(tempfile.mkdtemp(prefix="checks.", dir=root))
    manifest = Path("inputs.sha256").read_bytes()
    print("Private receipt", receipt.name, "manifest", hashlib.sha256(manifest).hexdigest(), flush=True)

    def run(name, *command):
        start = time.monotonic()
        log = receipt / (name + ".log")
        with log.open("xb") as stream:
            result = subprocess.run(command, stdout=stream, stderr=subprocess.STDOUT)
        print(name, "exit", result.returncode, "in", round(time.monotonic() - start, 1), "s", flush=True)
        require(result.returncode == 0, "Inspect guest log " + str(log))
        return log

    run("inputs", "shasum", "-a", "256", "-c", "inputs.sha256", "--quiet")
    run("resolve", "swift", "package", "resolve", "--force-resolved-versions")
    check_pins(Path(".build/checkouts"))
    opts = ("--disable-automatic-resolution", "--jobs", "2")
    run("build", "swift", "build", *opts)
    check_tests(run("debug-tests", "swift", "test", *opts))
    if args.full:
        check_tests(run("release-tests", "swift", "test", "-c", "release", *opts))
        run("result-checker", "/usr/bin/python3", "-B", "scripts/test_native_ui_result.py")
        run("transform-app-checker", "/usr/bin/python3", "-I", "-B", "scripts/test_transform_app.py")
        run("generate", "xcodegen", "generate")
        project = Path("CopyNest.xcodeproj")
        pins = project / "project.xcworkspace/xcshareddata/swiftpm"
        pins.mkdir(exist_ok=True, parents=True)
        shutil.copyfile("Package.resolved", pins / "Package.resolved")
        for configuration in ("Debug", "Release"):
            run(configuration, "xcodebuild", "-project", project, "-scheme", "CopyNest",
                "-derivedDataPath", root / "dd", "-scmProvider", "system",
                "-disableAutomaticPackageResolution", "-onlyUsePackageVersionsFromResolvedFile",
                "-skipPackageUpdates", "-jobs", "2", "-destination", "generic/platform=macOS",
                "CODE_SIGNING_ALLOWED=NO", "-configuration", configuration, "build")
            check_product(root, configuration)
        check_pins(root / "dd/SourcePackages/checkouts")
        run("native", "./scripts/test-native-ui.sh", root)
        print("Verified the named XCUITest passed once with no skips", flush=True)
    require(manifest == Path("inputs.sha256").read_bytes(), "The input manifest changed.")
    run("unchanged", "shasum", "-a", "256", "-c", "inputs.sha256", "--quiet")


if __name__ == "__main__":
    main()
