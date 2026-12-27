# Copyright (C) 2026 CopyFrost.
# SPDX-License-Identifier: GPL-3.0-or-later

"""Prove which optional CopyFrost features a build contains.

manifest   ask Package.swift for the conditions of every case (seconds, builds nothing)
product    compare one built product, and its SwiftPM build plan, with the expected features
matrix     build every case from an empty folder and check each product (test VM only)

A control that is only hidden still leaves its strings and symbols in the product, so
the product check fails for it.
"""

import argparse
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
FORMS = ("COPYFROST_FEEDBACK", "COPYFROST_BUG_REPORT", "COPYFROST_FEATURE_REQUEST")
OPTIONAL = ("COPYFROST_NEW_FILTER", "COPYFROST_NEW_TRANSFORM") + FORMS + ("COPYFROST_LOGS",)
# In Release too unless the environment says debug or 0.
DEFAULT = ("COPYFROST_AUTO_PASTE",)
DEBUG_ONLY = ("COPYFROST_TELEMETRY", "COPYFROST_CODE_TOOLS")
FEATURES = OPTIONAL + DEFAULT + DEBUG_ONLY
MODULES = ("CopyFrostCore", "CopyFrostUI", "CopyFrostApp")

# Text and symbol names that exist only inside each feature's own code. Swift keeps
# literals of up to 15 bytes out of the string table, so every marker is longer.
MARKERS = {
    "COPYFROST_NEW_FILTER": ((b"conditions rules wildcard custom filters",), ("NewFilterButton",)),
    "COPYFROST_NEW_TRANSFORM": ((b"Enter sample text and run a test before saving.",), ("NewTransformButton",)),
    "COPYFROST_FEEDBACK": ((b"Describe your experience with CopyFrost.", b"Share what works well or what could be better."), ()),
    "COPYFROST_BUG_REPORT": ((b"List the actions that led to the problem.", b"Logs exclude clipboard contents, file paths"), ()),
    "COPYFROST_FEATURE_REQUEST": ((b"Tell us what you want to do and how the change would help.",
                                   b"Describe the change you would like to see."), ()),
    "COPYFROST_LOGS": ((b"Notices, actions and app events. Clipboard contents stay out of the log.",
                        b"activity events notices source level timeline"), ("LogsTab", "LogsViewModel")),
    # Without the feature the app can't ask for the permission or send a key press.
    "COPYFROST_AUTO_PASTE": ((b"Only Paste into active app needs it.", b"Allow Accessibility to paste"),
                             ("AutoPaster", "CGPreflightPostEventAccess", "CGRequestPostEventAccess", "CGEventPost")),
    "COPYFROST_TELEMETRY": ((b"Collect usage statistics", b"ai.copyfrost.debug.usage."),
                            ("DebugUsage", "UsageReportSheet")),
    "COPYFROST_CODE_TOOLS": ((b"Write one `def transform(text):` function", b"Code is available in Debug builds only"),
                             ("TransformMethodPicker", "ActivityFilterPredicate")),
}
# The window every contact form uses. It goes with the last form.
FORM_WINDOW = ((), ("SupportFormModel", "SupportFormView"))
# Present in every build. Without them the scan looked at the wrong file.
ALWAYS = ((b"Allow multiple matches",), ("TransformEditorSession", "ActivityFilterEditor"))


def cases():
    """Name, configuration, environment and the features that must be inside."""
    usual = set(DEFAULT)
    yield "release", "release", {}, usual
    for name in OPTIONAL:
        yield "release+" + short(name), "release", {name: "1"}, usual | {name}
    for name in DEFAULT:
        yield "release-" + short(name), "release", {name: "0"}, usual - {name}
    yield "release+all", "release", {name: "1" for name in OPTIONAL + DEFAULT}, set(OPTIONAL + DEFAULT)
    yield "release+debug-only", "release", {name: "1" for name in DEBUG_ONLY}, usual
    yield "release+debug-value", "release", {name: "debug" for name in FEATURES}, set()
    yield "debug", "debug", {}, set(FEATURES)
    yield "debug+debug-value", "debug", {name: "debug" for name in FEATURES}, set(FEATURES)
    for name in FEATURES:
        yield "debug-" + short(name), "debug", {name: "0"}, set(FEATURES) - {name}


def short(name):
    return name.removeprefix("COPYFROST_").lower().replace("_", "-")


def forced(flags):
    """Debug-only features that a case asks for in every build."""
    return {name for name in DEBUG_ONLY if flags.get(name) == "1"}


def require(condition, message):
    if not condition:
        raise SystemExit("Build flags: " + message)


def environment(flags):
    clean = {key: value for key, value in os.environ.items() if not key.startswith("COPYFROST_")}
    return clean | flags


def names(features):
    return ", ".join(sorted(features)) or "none"


def dump_package(flags, scratch):
    """Uses its own scratch folder: inside `swift test` the usual one is locked until the tests end."""
    return subprocess.run(["/usr/bin/swift", "package", "dump-package", "--package-path", str(ROOT), "--scratch-path", scratch],
                          env=environment(flags), stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=120)


def manifest():
    with tempfile.TemporaryDirectory() as scratch:
        for case, configuration, flags, expected in cases():
            run = dump_package(flags, scratch)
            require(run.returncode == 0, "Package.swift was rejected for " + case + ": " + run.stderr[-600:])
            targets = {target["name"]: target for target in json.loads(run.stdout)["targets"]}
            for module in MODULES + ("CopyFrostCoreTests", "CopyFrostUITests"):
                found = set()
                for setting in targets[module]["settings"]:
                    condition = (setting.get("condition") or {}).get("config")
                    if "define" in setting["kind"] and condition in (None, configuration):
                        found.add(setting["kind"]["define"]["_0"])
                require(found & set(FEATURES) == expected,
                        f"{case}, {module}: expected {names(expected)}, found {names(found & set(FEATURES))}")
            print("manifest", case, names(expected), flush=True)
        for name in (OPTIONAL[0], DEBUG_ONLY[0]):
            bad = dump_package({name: "yes"}, scratch)
            require(bad.returncode != 0 and name in bad.stderr, "a value other than debug, 1 or 0 must stop the build")


def conditions(arguments):
    """The -D conditions of one compiler command, in both spellings."""
    return set(re.findall(r"(?:^|\s)-D\s?([A-Z][A-Z0-9_]*)(?=\s|$)", " ".join(arguments)))


def check_plan(text, configuration, expected):
    """Every module's compiler command, from SwiftPM's build plan or an xcodebuild log."""
    seen = {}
    for line in text.splitlines():
        if "swiftc" not in line or "-module-name" not in line:
            continue
        line = line.strip()
        words = json.loads(line.removeprefix("args:")) if line.startswith("args:") else line.split()
        module = words[words.index("-module-name") + 1]
        if "-c" in words or "-emit-module" in words:
            seen.setdefault({"CopyFrost": "CopyFrostApp"}.get(module, module), []).append(conditions(words))
    for module in MODULES:
        require(module in seen, "no compiler command for " + module)
        for found in seen[module]:
            require(found & set(FEATURES) == expected,
                    f"{module} was compiled with {names(found & set(FEATURES))}, expected {names(expected)}")
            require(("DEBUG" in found) == (configuration == "debug"), module + " has the wrong DEBUG condition")
    print("compiled conditions", names(expected), flush=True)


def check_product(path, configuration, expected):
    """Strings, symbols and resource names of the executable or the whole app bundle."""
    require(path.exists(), "no product at " + str(path))
    if path.is_dir():
        binaries = [item for folder in ("MacOS", "XPCServices", "Frameworks")
                    for item in (path / "Contents" / folder).rglob("*")
                    if item.is_file() and not item.is_symlink()
                    and item.open("rb").read(4) in (b"\xcf\xfa\xed\xfe", b"\xca\xfe\xba\xbe")]
        resources = [item.name.lower() for item in path.rglob("*")]
    else:
        binaries, resources = [path], []
    data = b"".join(item.read_bytes() for item in binaries)
    symbols = "".join(subprocess.run(["/usr/bin/nm", "-a", str(item)], capture_output=True, text=True, check=True).stdout
                      for item in binaries)

    def has_type(name):
        # The linker lists object files by name, also when a file holds more than the feature.
        pattern = re.escape(name) + r"(?!\.(?:swift|o)\b)"
        return bool(re.search(pattern, symbols) or re.search(pattern.encode(), data))

    def found(markers):
        strings, types = markers
        return [text.decode() for text in strings if text in data] + [name for name in types if has_type(name)]

    require(len(found(ALWAYS)) == len(ALWAYS[0]) + len(ALWAYS[1]), "this does not look like a CopyFrost product")
    for feature, markers in MARKERS.items():
        present = found(markers)
        if feature in expected:
            wanted = [text.decode() for text in markers[0]] + list(markers[1])
            require(present == wanted, feature + " is missing " + names(set(wanted) - set(present)))
        else:
            require(not present, feature + " is still in the product: " + names(present))
    window = found(FORM_WINDOW)
    require(len(window) == (len(FORM_WINDOW[1]) if expected & set(FORMS) else 0),
            "the contact form window does not match the included forms: " + names(window))
    if configuration == "release":
        for token in ("telemetry", "debugusage", "usagereport"):
            require(not [name for name in resources if token in name], "Debug resource in Release: " + token)
    print("product", path.name, configuration, "contains", names(expected & set(MARKERS)), flush=True)


def build(system, folder, configuration, flags):
    """One build in the given folder. Returns the product and the text with its compiler commands."""
    env = environment(flags)
    log = folder / "build.log"
    if system == "swiftpm":
        command = ["/usr/bin/swift", "build", "--package-path", str(ROOT), "--scratch-path", str(folder / "swiftpm"),
                   "--disable-automatic-resolution", "--jobs", "2", "-c", configuration, "--product", "CopyFrostApp"]
        # The source guards must hold even if someone passes the condition to the compiler directly.
        if configuration == "release":
            for name in forced(flags):
                command += ["-Xswiftc", "-D" + name]
    else:
        project = ROOT / "CopyFrost.xcodeproj"
        command = ["/usr/bin/xcodebuild", "build", "-project", str(project), "-scheme", "CopyFrost",
                   "-configuration", configuration.capitalize(), "-derivedDataPath", str(folder / "xcode"),
                   "-scmProvider", "system", "-disableAutomaticPackageResolution",
                   "-onlyUsePackageVersionsFromResolvedFile", "-skipPackageUpdates", "-jobs", "2",
                   "-destination", "platform=macOS,arch=arm64", "CODE_SIGNING_ALLOWED=NO"]
        command += [name + "=" + value for name, value in flags.items()]
    with log.open("wb") as stream:
        code = subprocess.run(command, env=env, stdout=stream, stderr=subprocess.STDOUT, cwd=ROOT).returncode
    text = log.read_text(errors="replace")
    require(code == 0, "the build failed:\n" + "\n".join(line for line in text.splitlines() if "error:" in line)[-1500:])
    if system == "swiftpm":
        products = folder / "swiftpm" / configuration
        return products / "CopyFrostApp", (folder / "swiftpm" / (configuration + ".yaml")).read_text()
    return folder / "xcode/Build/Products" / configuration.capitalize() / "CopyFrost.app", text


def matrix(folder, systems, only):
    require(subprocess.run(["/usr/sbin/sysctl", "-n", "hw.model"], capture_output=True, text=True)
            .stdout.startswith("VirtualMac"), "run the matrix in the test VM")
    for system in systems:
        if system == "xcode":
            subprocess.run(["xcodegen", "generate", "--quiet"], cwd=ROOT, check=True)
            pins = ROOT / "CopyFrost.xcodeproj/project.xcworkspace/xcshareddata/swiftpm"
            pins.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(ROOT / "Package.resolved", pins / "Package.resolved")
        for case, configuration, flags, expected in cases():
            if only and case not in only:
                continue
            # An old folder could hold a cached manifest or objects from other conditions.
            target = folder / f"flags-{system}-{case}"
            require(not target.exists(), "choose a folder without earlier results: " + str(target))
            target.mkdir(parents=True)
            print("==", system, case, flush=True)
            product, plan = build(system, target, configuration, flags)
            passed = expected | (forced(flags) if system == "swiftpm" and configuration == "release" else set())
            check_plan(plan, configuration, passed)
            check_product(product, configuration, expected)
            shutil.rmtree(target)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("manifest")
    product = commands.add_parser("product")
    product.add_argument("path", type=Path, help="executable or .app bundle")
    product.add_argument("--configuration", choices=("debug", "release"), required=True)
    product.add_argument("--plan", type=Path, help="SwiftPM's debug.yaml or release.yaml, or an xcodebuild log")
    product.add_argument("--with", dest="added", action="append", default=[], choices=OPTIONAL)
    product.add_argument("--without", dest="removed", action="append", default=[], choices=FEATURES)
    full = commands.add_parser("matrix")
    full.add_argument("folder", type=Path)
    full.add_argument("--system", action="append", choices=("swiftpm", "xcode"))
    full.add_argument("--case", action="append", choices=[case[0] for case in cases()])
    args = parser.parse_args()
    if args.command == "manifest":
        manifest()
    elif args.command == "matrix":
        matrix(args.folder.resolve(), args.system or ["swiftpm", "xcode"], args.case)
    else:
        # The release branch has no flags left, so its Debug build holds the same features as Release.
        flags = "COPYFROST_" in (ROOT / "Package.swift").read_text()
        usual = FEATURES if flags and args.configuration == "debug" else DEFAULT
        expected = set(usual) - set(args.removed) | set(args.added)
        if args.plan:
            check_plan(args.plan.read_text(errors="replace"), args.configuration, expected if flags else set())
        check_product(args.path, args.configuration, expected)


if __name__ == "__main__":
    main()
