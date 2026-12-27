#!/usr/bin/env python3
# Copyright (C) 2026 CopyFrost.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Check the texts of the app and their translations. Needs no build.

check_translations.py code [PATH ...]    list texts in Swift files that no translation can reach
check_translations.py catalog [--keys F]  check every translation, and that no text of F is missing
check_translations.py try LANGUAGE FILE   check the translations of one language before they go in
check_translations.py add LANGUAGE FILE   put them into the catalog

The list of `code` also holds internal text, such as a value that is saved. Read each line: a person
sees it, or it stays as it is. Code for Debug builds and optional features is left out.

FILE of `try` and `add` is JSON, {English key: translation}. A text with a number has its plural forms instead,
{"one": "...", "other": "..."}. macOS shows blank, unreviewed and outdated entries as they are, so the
catalog may not hold any.
"""

import argparse
from collections import Counter
import json
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
CATALOG = ROOT / "Sources/CopyFrostApp/Resources/Localizable.xcstrings"
# The plural forms that whole numbers need. French, Spanish, Italian and Portuguese have one more, for millions.
FORMS = {"de": ("one", "other"), "ja": ("other",), "fr": ("one", "other"), "es": ("one", "other"), "zh-Hans": ("other",),
         "ko": ("other",), "ru": ("one", "few", "many", "other"), "it": ("one", "other"), "zh-Hant": ("other",),
         "pt-BR": ("one", "other"), "nl": ("one", "other")}
# Here "one" means exactly 1. In French, Portuguese and Russian it also covers 0 or 21, so the number has to stay.
EXACTLY_ONE = ("de", "es", "it", "nl")
VALUE = re.compile(r"%(?:(\d+)\$)?(?:#@\w+@|[-+0#']*\d*(?:\.\d+)?(?:hh|h|ll|l|q|z|t|j|L)?[@dDiuUxXoOfFeEgGaAcCsSp%])")
HAN = re.compile(r"[\u4e00-\u9fff]")
LITERAL = re.compile(r'"((?:[^"\\]|\\.)*)"')
# SwiftUI looks these up by itself. String(localized:) and LocalizedStringResource say so.
REACHED = re.compile(r"(?:\b(?:Text|Button|Label|Toggle|Picker|Menu|Section|TextField|SecureField|Link|LabeledContent|Stepper"
                     r"|DisclosureGroup|LocalizedStringResource|LocalizedStringKey)\((?:_ key: )?|localized: ?|defaultValue: ?|comment: ?"
                     r"|\.(?:help|accessibilityLabel|accessibilityHint|accessibilityValue|navigationTitle|alert|confirmationDialog)\()\s*$")
INTERNAL = re.compile(r"(?:verbatim: ?|systemName: ?|systemImage: ?|[iI]dentifier\(|identifier: ?|forKey: ?|suiteName: ?|named: ?"
                      r"|appLog\.\w+\(|logger\.\w+\(|fatalError\(|precondition\([^\"]*|assertionFailure\(|sql: ?|hasPrefix\(|hasSuffix\()\s*$")
OPTIONAL = re.compile(r"\bDEBUG\b|COPYFROST_(?!AUTO_PASTE)")
GAP = "\u25a1"
WORDS = re.compile(r"[A-Za-z’']{2,} [A-Za-z(%s]|%s [A-Za-z’']{2,}|^[A-Z][a-z]+…?$" % (GAP, GAP))


def interpolation_out(text):
    """Replace \\(...) with a box, nested parentheses included."""
    out, i = [], 0
    while i < len(text):
        if text.startswith("\\(", i):
            depth, i = 1, i + 2
            while i < len(text) and depth:
                depth += {"(": 1, ")": -1}.get(text[i], 0)
                i += 1
            out.append(GAP)
        else:
            out.append(text[i])
            i += 1
    return "".join(out)


def unreached(source):
    """The line number and text of each literal that looks like words and that nothing translates."""
    hidden, found, before, block = [], [], "", None
    for number, line in enumerate(source.splitlines(), 1):
        code = line.strip()
        if block:
            if '"""' not in code:
                block[1].append(code)
                continue
            start, text, skip = block[0], " ".join(block[1]), block[2]
            if WORDS.search(interpolation_out(text)) and not skip:
                found.append((start, text))
            block = None
        elif code.startswith("#if"):
            hidden.append(bool(OPTIONAL.search(code)) and "!" not in code)
        elif code.startswith("#else") and hidden:
            hidden[-1] = False
        elif code.startswith("#endif") and hidden:
            hidden.pop()
        elif not code.startswith(("//", "#")) and not any(hidden):
            if code.count('"""') == 1:
                lead = line[:line.index('"""')]
                block = (number, [], bool(REACHED.search(lead) or INTERNAL.search(lead)))
                before = code
                continue
            for match in LITERAL.finditer(line):
                lead = line[:match.start()]
                lead = before + lead if not lead.strip() else lead
                if WORDS.search(interpolation_out(match[1])) and not REACHED.search(lead) and not INTERNAL.search(lead):
                    found.append((number, match[1]))
            before = code
    return found


def swift_files(paths):
    for path in paths or [ROOT / "Sources"]:
        path = Path(path).resolve()
        yield from sorted(path.rglob("*.swift")) if path.is_dir() else [path]


def values(text):
    """The values in a text as {position: type}. %% isn't one."""
    found, position = {}, 0
    for match in VALUE.finditer(text):
        kind = match[0][-1]
        if kind == "%":
            continue
        position += 1
        found[int(match[1] or position)] = "@" if kind == "@" else kind.lower()
    return found


def texts(entry):
    """Each text of one translation with its plural form, or None for a text without forms."""
    if "stringUnit" in entry:
        yield None, entry["stringUnit"]
    for form, unit in entry.get("variations", {}).get("plural", {}).items():
        yield form, unit["stringUnit"]


def counted(english):
    """A text with one whole number needs plural forms. Two of them stand without a noun, as in 3 of 20."""
    return sum(kind in "diu" for kind in values(english).values()) == 1


def faults(key, language, entry, english=None):
    """What is wrong with one translation, as a list of sentences."""
    english = english or key
    found, forms = [], []
    for form, unit in texts(entry):
        text = unit.get("value", "")
        forms.append(form)
        name = " (%s)" % form if form else ""
        if not text.strip():
            found.append("is blank" + name)
            continue
        if unit.get("state") != "translated":
            found.append("is marked %s%s" % (unit.get("state"), name))
        expected, got = values(english), values(text)
        if got != expected and not (form == "one" and language in EXACTLY_ONE and set(got.items()) < set(expected.items())):
            found.append("has other values than the English text%s: %s" % (name, text))
        if text != text.strip() and english == english.strip():
            found.append("starts or ends with a space" + name)
        if english.endswith("…") != text.rstrip().endswith(("…", "⋯")):
            found.append("differs in the … at the end%s: %s" % (name, text))
        if "\u2014" in text and "\u2014" not in english:
            found.append("has a long dash%s: %s" % (name, text))
        if "  " in text or "\ufffd" in text:
            found.append("has a double space or a broken character" + name)
        if language not in ("ja", "zh-Hans", "zh-Hant") and HAN.search(text) and not HAN.search(english):
            found.append("has Chinese characters" + name)
    if not forms or set(entry) - {"stringUnit", "variations"} or set(entry.get("variations", {})) - {"plural"}:
        found.append("has no text or a kind of entry that the checks don't know")
    if counted(english):
        missing = [form for form in FORMS[language] if form not in forms]
        if missing:
            found.append("needs the plural forms " + ", ".join(missing))
    return found


def catalog(keys=None, path=CATALOG):
    """Print every fault and the coverage of each language. Return 1 when something is wrong or missing."""
    data = json.loads(path.read_text(encoding="utf-8"))
    strings, bad, done = data["strings"], 0, Counter()
    shown = {key: entry for key, entry in strings.items() if entry.get("shouldTranslate", True)}
    for key, entry in sorted(strings.items()):
        if entry.get("extractionState") == "stale":
            print("%r is no longer in the app" % key)
            bad += 1
        languages = entry.get("localizations", {})
        english = languages.get("en", {}).get("stringUnit", {}).get("value")
        for language, translation in languages.items():
            if language == "en":
                blank = [form for form, unit in texts(translation) if not unit.get("value", "").strip()]
                if blank:
                    print("en %r is blank" % key)
                    bad += 1
                continue
            wrong = faults(key, language, translation, english) if language in FORMS else ["is not a language of the project"]
            for fault in wrong:
                print("%s %r %s" % (language, key, fault))
            bad += len(wrong)
            done[language] += not wrong
    if keys is not None:
        for key in sorted(set(keys) - set(strings)):
            print("%r is in the app but not in the catalog" % key)
            bad += 1
    for language in FORMS:
        missing = [key for key, entry in shown.items() if language not in entry.get("localizations", {})]
        print("%-8s %d of %d texts%s" % (language, done[language], len(shown), ", missing: %r" % missing[:3] if missing else ""))
        bad += len(missing)
    print("%d faults" % bad)
    return 1 if bad else 0


def add(language, file, path=CATALOG, save=True):
    """Put reviewed translations into the catalog. Nothing is written when one of them is wrong."""
    if language not in FORMS:
        sys.exit("Not a language of the project: " + language)
    data = json.loads(path.read_text(encoding="utf-8"))
    wrong = []
    for key, value in json.loads(Path(file).read_text(encoding="utf-8")).items():
        if key not in data["strings"]:
            wrong.append("%r is not in the catalog" % key)
            continue

        def unit(text):
            return {"stringUnit": {"state": "translated", "value": text}}
        entry = unit(value) if isinstance(value, str) else {"variations": {"plural": {form: unit(text) for form, text in value.items()}}}
        languages = data["strings"][key].setdefault("localizations", {})
        english = languages.get("en", {}).get("stringUnit", {}).get("value")
        wrong += ["%r %s" % (key, fault) for fault in faults(key, language, entry, english)]
        languages[language] = entry
    missing = [key for key, entry in data["strings"].items()
               if entry.get("shouldTranslate", True) and language not in entry.get("localizations", {})]
    if wrong:
        sys.exit("\n".join(["Nothing was added, %d faults:" % len(wrong), *wrong]))
    if save:
        write(data, path)
    print("%s: no faults, %d texts still missing%s" % (language, len(missing), ": %r" % missing[:20] if missing else ""))
    return 0


def write(data, path=CATALOG):
    """The same layout as Xcode, so that a later edit there changes only its own lines."""
    data["strings"] = {key: {**entry, **({"localizations": dict(sorted(entry["localizations"].items()))} if "localizations" in entry else {})}
                       for key, entry in sorted(data["strings"].items())}
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2, separators=(",", " : ")) + "\n", encoding="utf-8")


def code(paths):
    total = 0
    for path in swift_files(paths):
        for number, text in unreached(path.read_text(encoding="utf-8")):
            print("%s:%d: %s" % (path.relative_to(ROOT), number, text))
            total += 1
    print("%d texts that no translation can reach" % total)
    return 0


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("code").add_argument("paths", nargs="*")
    commands.add_parser("catalog").add_argument("--keys", type=Path, help="JSON list of the texts that the compiler found")
    for name in ("try", "add"):
        new = commands.add_parser(name)
        new.add_argument("language")
        new.add_argument("file")
    options = parser.parse_args()
    if options.command == "code":
        return code(options.paths)
    if options.command in ("try", "add"):
        return add(options.language, options.file, save=options.command == "add")
    return catalog(json.loads(options.keys.read_text(encoding="utf-8")) if options.keys else None)


if __name__ == "__main__":
    sys.exit(main())
