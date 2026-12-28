# Copyright (C) 2026 CopyFrost.
# SPDX-License-Identifier: GPL-3.0-or-later

"""On-demand checks for a reviewed CopyFrost source snapshot in the offline test VM."""

import argparse
import codecs
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import runpy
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
    guest = os.environ.get("TEST_RUNNER_COPYFROST_UI_GUEST")
    require(guest in ("copyfrost-mac-test", "copyfrost-mac-ui"),
            "Set the explicit opt-in to the verified CopyFrost guest name.")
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
    core = contents / "Resources/CopyFrost_CopyFrostCore.bundle/Contents/Resources"
    project = Path(__file__).resolve().parents[1]
    require((project / "Sources/CopyFrostCore/Resources/copyfrost-gpl.txt").read_bytes() ==
            (project / "LICENSE").read_bytes(), "The GPL resource differs from LICENSE.")
    for name in ("copyfrost-gpl.txt", "grdb-license.txt", "keyboardshortcuts-license.txt"):
        source = Path("LICENSE") if name.startswith("copyfrost-") else Path("Sources/CopyFrostCore/Resources") / name
        bundled = core / name
        require(bundled.is_file() and not bundled.is_symlink() and bundled.read_bytes() == (project / source).read_bytes(),
                "Unexpected license text in " + name)
    # The source and About window use GPL. Reject any other application license and
    # duplicate app grants in any location, including nested service bundles.
    require(list(contents.rglob("copyfrost-*.txt")) == [core / "copyfrost-gpl.txt"],
            "Stale application license.")


def check_artwork(info, resources, renditions):
    """Xcode stores all ten sizes in the asset catalog and writes a small compatibility ICNS."""
    require(info.get("CFBundleIconName") == "AppIcon" and
            info.get("CFBundleIconFile") in ("AppIcon", "AppIcon.icns"), "Unexpected Finder icon name.")
    for name in ("AppIcon.icns", "Assets.car"):
        path = resources / name
        require(path.is_file() and not path.is_symlink() and path.stat().st_size > 0,
                "Missing or empty artwork resource " + name)
    require(isinstance(renditions, list) and all(isinstance(item, dict) for item in renditions),
            "Could not read the app icon catalog.")
    icons = [(v.get("PixelWidth"), v.get("PixelHeight"), v.get("Scale")) for v in renditions
             if v.get("Name") == "AppIcon" and v.get("AssetType") == "Icon Image"]
    expected = {(size * scale, size * scale, scale) for size in (16, 32, 128, 256, 512) for scale in (1, 2)}
    require(len(icons) == len(expected) and set(icons) == expected, "Unexpected Finder icon sizes.")
    artwork = {"IceFoldDark": (1254, 1254), "IceFoldLight": (1254, 1254),
               "PaperFoxDark": (1585, 992), "PaperFoxLight": (1586, 992)}
    for name, dimensions in artwork.items():
        matches = [(v.get("PixelWidth"), v.get("PixelHeight")) for v in renditions if v.get("Name") == name]
        require(matches == [dimensions], "Missing or unexpected " + name + " artwork.")
    require(not any(str(v.get("Name", "")).startswith(("PaperNest", "Snowdrift")) for v in renditions),
            "Found retired application artwork.")


def check_languages(resources):
    """The app holds every translation of the catalogs, in the languages of the project and in no other."""
    project = Path(__file__).resolve().parents[1]
    languages = runpy.run_path(str(Path(__file__).with_name("check_translations.py")))["FORMS"]
    found = {path.stem for path in resources.glob("*.lproj")} - {"en", "Base"}
    require(found == set(languages), "Unexpected languages in the app: " + ", ".join(sorted(found)))
    for catalog in ("Localizable", "InfoPlist"):
        strings = json.loads((project / "Sources/CopyFrostApp/Resources" / (catalog + ".xcstrings")).read_text(encoding="utf-8"))["strings"]
        for language in languages:
            bundled = {}
            for path in (resources / (language + ".lproj")).glob(catalog + ".strings*"):
                data = path.read_bytes()
                if data.startswith((codecs.BOM_UTF16_LE, codecs.BOM_UTF16_BE)):
                    # Xcode writes UTF-16 but says UTF-8 in the first line, and plistlib refuses that.
                    data = data.decode("utf-16").encode("utf-8")
                bundled.update(plistlib.loads(data))
            reviewed = {key: entry["localizations"][language] for key, entry in strings.items()
                        if language in entry.get("localizations", {})}
            changed = [key for key, entry in reviewed.items() if key not in bundled or
                       "%" not in key and "stringUnit" in entry and bundled[key] != entry["stringUnit"]["value"]]
            require(reviewed and not changed, "%s texts missing or changed in the app for %s: %s" % (catalog, language, changed[:5]))
    print("Languages verified:", ", ".join(sorted(languages)), flush=True)


def check_texts(intermediates):
    """Every text of the Release app is in the catalog, and no other one."""
    script = runpy.run_path(str(Path(__file__).with_name("check_translations.py")))
    found = script["collect"](intermediates)
    require(len(found) > 1000, "The compiler listed only %d texts." % len(found))
    require(script["sync"](found, save=False) == 0,
            "The String Catalog differs from the app. Run guest_check.py texts and check_translations.py sync.")
    print("Texts of the app verified:", len(found), flush=True)


def check_product(root, configuration):
    project = Path(__file__).resolve().parents[1]
    app = root / "dd/Build/Products" / configuration / "CopyFrost.app"
    checker = runpy.run_path(str(Path(__file__).with_name("check-transform-app.py")))
    try:
        executable, service = checker["check_product_layout"](app)
    except ValueError as problem:
        raise SystemExit(str(problem)) from problem
    contents = app / "Contents"
    info = plistlib.loads((contents / "Info.plist").read_bytes())
    require(info.get("LSUIElement") is True and info.get("LSMinimumSystemVersion") == "15.0",
            "Unexpected app activation policy or deployment target.")
    source_info = plistlib.loads((project / "Sources/CopyFrostApp/Resources/Info.plist").read_bytes())
    require(info.get("NSPasteboardUsageDescription") == source_info["NSPasteboardUsageDescription"],
            "The bundled clipboard permission text differs from the reviewed copy.")
    output("lipo", str(executable), "-verify_arch", "arm64", "x86_64")
    output("lipo", str(service), "-verify_arch", "arm64", "x86_64")
    require(b"RecipeWorker" not in executable.read_bytes(), "Transform evaluator must stay out of the host.")
    rights = project / "Sources/CopyFrostTransformService/CopyFrostTransformService.entitlements"
    require(plistlib.loads(rights.read_bytes()) == {"com.apple.security.app-sandbox": True},
            "Unexpected requested service entitlements.")
    resources = contents / "Resources"
    catalog = json.loads(output("xcrun", "assetutil", "--info", str(resources / "Assets.car")))
    check_artwork(info, resources, catalog)
    privacy = project / "Sources/CopyFrostApp/Resources/PrivacyInfo.xcprivacy"
    require(plistlib.loads((resources / privacy.name).read_bytes()) == plistlib.loads(privacy.read_bytes()),
            "The bundled privacy manifest differs from the reviewed copy.")
    check_licenses(contents)
    check_languages(resources)
    require(not list(contents.rglob("*UITest*")), "Test fixture found in the app.")
    require(not list(contents.rglob("EveningSail.*")), "Synthetic media found in the app.")
    if configuration == "Release":
        for arch in ("arm64", "x86_64"):
            symbols = output("nm", "-arch", arch, "-u", str(executable)) + output("nm", "-arch", arch, "-u", str(service))
            require("JSContextGroupSetExecutionTimeLimit" not in symbols, "Private watchdog found in " + arch)
        data = executable.read_bytes() + service.read_bytes()
        for marker in (b"DebugUsage", b"UsageReportSheet", b"ai.copyfrost.debug.usage.",
                       b"Collect usage statistics", b"copies_by_type", b"feature_uses",
                       b"Telemetry", b"Share a usage report?", b"Share once"):
            require(marker not in data, "Debug usage implementation found in Release.")
        require(not [path for path in contents.rglob("*")
                     if any(token in path.name.lower() for token in ("telemetry", "debugusage", "usagereport"))],
                "Debug usage resource found in Release.")
        for marker in (b"CopyFrostDebugAllowScreenCapture", b"DEBUG_ALLOW_SCREEN_CAPTURE",
                       b"--debug-allow-screen-capture", b"COPYFROST_UI_GUEST", b"COPYFROST_UI_SCENE",
                       b"transformAnswer"):
            require(marker not in data, "Debug activation flag found in Release.")
    print(configuration, "verified", output("lipo", "-archs", str(executable)),
          hashlib.sha256(executable.read_bytes()).hexdigest(), flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("job", type=Path)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--full", action="store_true", help="Include Release, Xcode builds and the native test.")
    mode.add_argument("--products", action="store_true", help="Only build and check the Debug and Release apps.")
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
    if args.full:
        run("result-checker", "/usr/bin/python3", "-B", "scripts/test_native_ui_result.py")
        run("transform-app-checker", "/usr/bin/python3", "-I", "-B", "scripts/test_transform_app.py")
    run("resolve", "swift", "package", "resolve", "--force-resolved-versions")
    check_pins(Path(".build/checkouts"))
    opts = ("--disable-automatic-resolution", "--jobs", "2")
    if not args.products:
        run("build", "swift", "build", *opts)
        check_tests(run("debug-tests", "swift", "test", *opts))
    if args.full:
        check_tests(run("release-tests", "swift", "test", "-c", "release", *opts))
    if args.full or args.products:
        run("generate", "xcodegen", "generate")
        project = Path("CopyFrost.xcodeproj")
        pins = project / "project.xcworkspace/xcshareddata/swiftpm"
        pins.mkdir(exist_ok=True, parents=True)
        shutil.copyfile("Package.resolved", pins / "Package.resolved")
        for configuration in ("Debug", "Release"):
            run(configuration, "xcodebuild", "-project", project, "-scheme", "CopyFrost",
                "-derivedDataPath", root / "dd", "-scmProvider", "system",
                "-disableAutomaticPackageResolution", "-onlyUsePackageVersionsFromResolvedFile",
                "-skipPackageUpdates", "-jobs", "2", "-destination", "generic/platform=macOS",
                "CODE_SIGNING_ALLOWED=NO", "SWIFT_EMIT_LOC_STRINGS=YES", "-configuration", configuration, "build")
            check_product(root, configuration)
            run("flags-" + configuration, "/usr/bin/python3", "-I", "-B", "scripts/check-build-flags.py", "product",
                root / "dd/Build/Products" / configuration / "CopyFrost.app", "--configuration", configuration.lower())
        check_texts(root / "dd/Build/Intermediates.noindex")
        check_pins(root / "dd/SourcePackages/checkouts")
    if args.full:
        run("native", "./scripts/test-native-ui.sh", root)
        print("Verified the named XCUITest passed once with no skips", flush=True)
    require(manifest == Path("inputs.sha256").read_bytes(), "The input manifest changed.")
    run("unchanged", "shasum", "-a", "256", "-c", "inputs.sha256", "--quiet")


if __name__ == "__main__":
    main()
