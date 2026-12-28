#!/usr/bin/env python3
# Copyright (C) 2026 CopyFrost.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Translation check regressions. Uses made-up catalogs in temporary folders, builds nothing."""
import contextlib
import importlib.util
import io
import json
from pathlib import Path
import tempfile
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
RESOURCES = ROOT / "Sources/CopyFrostApp/Resources"


def load(name):
    spec = importlib.util.spec_from_file_location(name, ROOT / "scripts" / (name + ".py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


check = load("check_translations")


def unit(text, state="translated"):
    return {"stringUnit": {"state": state, "value": text}}


def plural(**forms):
    return {"variations": {"plural": {form: unit(text) for form, text in forms.items()}}}


def entry(**languages):
    return {"localizations": {name.replace("_", "-"): value for name, value in languages.items()}}


def complete(text="Öffnen"):
    return {"localizations": {language: unit(text if language not in ("ja", "zh-Hans", "zh-Hant") else "開く")
                              for language in check.FORMS}}


def quiet(call, *args, **kwargs):
    with contextlib.redirect_stdout(io.StringIO()) as out:
        result = call(*args, **kwargs)
    return result, out.getvalue()


def found(source):
    return [text for _, text in check.unreached(source)]


class Folder(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.path = Path(folder.name) / "Localizable.xcstrings"
        self.file = Path(folder.name) / "new.json"

    def save(self, strings):
        self.path.write_text(json.dumps({"sourceLanguage": "en", "strings": strings, "version": "1.0"}), encoding="utf-8")

    def run_catalog(self, strings):
        self.save(strings)
        return quiet(check.catalog, path=self.path)


class FaultChecks(unittest.TestCase):
    def assertFault(self, part, key, language, translation, english=None):
        wrong = check.faults(key, language, translation, english)
        self.assertTrue(any(part in fault for fault in wrong), "%r has no %r in %r" % (translation, part, wrong))

    def assertClean(self, key, language, translation, english=None):
        self.assertEqual(check.faults(key, language, translation, english), [], translation)

    def test_a_good_translation_has_no_faults(self):
        self.assertClean("Open history", "de", unit("Verlauf öffnen"))

    def test_a_blank_text_is_a_fault(self):
        for text in ("", "   ", "\n"):
            self.assertFault("is blank", "Open", "de", unit(text))
        self.assertFault("is blank (other)", "%lld items", "de", plural(one="%lld Objekt", other=" "))

    def test_a_state_other_than_translated_is_a_fault(self):
        for state in ("new", "needs_review", "stale"):
            self.assertFault("is marked " + state, "Open", "de", unit("Öffnen", state))
        self.assertFault("is marked None", "Open", "de", {"stringUnit": {"value": "Öffnen"}})

    def test_a_lost_or_added_value_is_a_fault(self):
        self.assertFault("other values", "Removed from %@", "de", unit("Entfernt"))
        self.assertFault("other values", "Removed from %@", "de", unit("Aus %@ und %@ entfernt"))
        self.assertFault("other values", "Removed", "de", unit("Aus %@ entfernt"))

    def test_a_value_of_another_type_is_a_fault(self):
        self.assertFault("other values", "Removed from %@", "de", unit("Aus %lld entfernt"))

    def test_values_swapped_without_numbers_are_a_fault(self):
        self.assertFault("other values", "%@ used %lf MB", "de", unit("%lf MB von %@"))

    def test_values_reordered_with_numbers_are_allowed(self):
        self.assertClean("%@ to %@", "de", unit("Nach %2$@ von %1$@"))
        self.assertClean("%@ used %lf MB", "de", unit("%2$lf MB von %1$@"))

    def test_one_may_leave_out_its_number_in_german_and_not_in_russian(self):
        self.assertClean("%lld items", "de", plural(one="Ein Objekt", other="%lld Objekte"))
        self.assertFault("other values", "%lld items", "ru",
                         plural(one="Один объект", few="%lld объекта", many="%lld объектов", other="%lld объекта"))

    def test_only_the_one_form_may_leave_out_its_number(self):
        self.assertFault("other values", "%lld items", "de", plural(one="%lld Objekt", other="Objekte"))

    def test_one_keeps_its_number_where_it_covers_more_than_one(self):
        forms = {"one": "One thing", "few": "%lld a", "many": "%lld b", "other": "%lld things"}
        for language in ("de", "es", "it", "nl", "fr", "pt-BR", "ru"):
            translation = plural(**{form: forms[form] for form in check.FORMS[language]})
            with self.subTest(language):
                if language in ("de", "es", "it", "nl"):
                    self.assertClean("%lld items", language, translation)
                else:
                    self.assertFault("other values than the English text (one)", "%lld items", language, translation)

    def test_a_percent_before_a_word_is_not_a_value(self):
        for english, german, russian in (("100% safe", "100 % sicher", "100% надежно"),
                                         ("50% of history", "50 % des Verlaufs", "50% истории")):
            with self.subTest(english):
                self.assertEqual((check.values(english), check.values(german)), ({}, {}))
                self.assertClean(english, "de", unit(german))
                self.assertClean(english, "ru", unit(russian))

    def test_an_entry_without_a_text_is_a_fault(self):
        for translation in ({}, {"variations": {"plural": {}}},
                            {"variations": {"device": {"mac": unit("")}}}, {"variations": {"device": {"mac": unit("Öffnen")}}}):
            with self.subTest(translation=translation):
                self.assertFault("has no text", "Open", "de", translation)

    def test_one_may_not_add_or_change_a_value(self):
        self.assertFault("other values", "%lld items", "de", plural(one="%@ Objekt", other="%lld Objekte"))

    def test_missing_plural_forms_are_named(self):
        self.assertFault("plural forms few, many", "%lld items", "ru", plural(one="%lld a", other="%lld b"))
        self.assertFault("plural forms one", "%lld items", "de", plural(other="%lld Objekte"))
        self.assertFault("plural forms one, other", "%lld items", "de", unit("%lld Objekte"))
        self.assertFault("plural forms other", "%lld items", "ja", unit("%lld 件"))

    def test_all_forms_of_a_language_are_enough(self):
        self.assertClean("%lld items", "ja", plural(other="%lld 件"))
        self.assertClean("%lld items", "ru", plural(one="%lld a", few="%lld b", many="%lld c", other="%lld d"))

    def test_the_english_text_decides_for_a_key_with_a_dot(self):
        self.assertFault("plural forms", "history.count", "de", unit("%lld Objekte"), "%lld items")
        self.assertClean("media.pause", "de", unit("Anhalten"), "Pause")

    def test_the_ellipsis_at_the_end_must_match(self):
        self.assertFault("…", "Export…", "de", unit("Exportieren"))
        self.assertFault("…", "Export", "de", unit("Exportieren…"))
        self.assertClean("Export…", "de", unit("Exportieren…"))
        self.assertClean("Export…", "zh-Hans", unit("导出⋯"))

    def test_spaces_at_the_ends_are_a_fault(self):
        for text in (" Öffnen", "Öffnen ", "Öffnen\n"):
            self.assertFault("starts or ends with a space", "Open", "de", unit(text))
        self.assertClean("Name: ", "de", unit("Name: "))

    def test_a_long_dash_is_a_fault(self):
        self.assertFault("long dash", "Paused - locked", "de", unit("Angehalten \u2014 gesperrt"))

    def test_a_double_space_or_a_broken_character_is_a_fault(self):
        self.assertFault("double space", "Open history", "de", unit("Verlauf  öffnen"))
        self.assertFault("broken character", "Open", "de", unit("\ufffdffnen"))

    def test_chinese_characters_in_a_german_text_are_a_fault(self):
        self.assertFault("Chinese characters", "Open", "de", unit("打开"))
        for language in ("ja", "zh-Hans", "zh-Hant"):
            self.assertClean("Open", language, unit("開く"))
        self.assertClean("中文", "de", unit("中文"))

    def test_an_escaped_percent_is_not_a_value(self):
        self.assertEqual(check.values("%lld%% of %@"), {1: "d", 2: "@"})
        self.assertClean("%@ at 100%%", "de", unit("%@ bei 100 %%"))
        self.assertFault("other values", "%@ at 100%%", "de", unit("bei 100 %%"))


class CatalogChecks(Folder):
    def test_a_complete_catalog_returns_zero(self):
        result, output = self.run_catalog({"Open": complete()})
        self.assertEqual(result, 0, output)
        self.assertIn("0 faults", output)
        self.assertIn("1 of 1 texts", output)

    def test_a_language_with_a_missing_text_returns_one(self):
        item = complete()
        del item["localizations"]["ko"]
        result, output = self.run_catalog({"Open": item})
        self.assertEqual(result, 1)
        self.assertRegex(output, r"ko +0 of 1 texts, missing: \['Open'\]")
        self.assertIn("1 faults", output)

    def test_a_stale_entry_is_a_fault(self):
        result, output = self.run_catalog({"Open": {**complete(), "extractionState": "stale"}})
        self.assertEqual(result, 1)
        self.assertIn("'Open' is no longer in the app", output)

    def test_an_unknown_language_is_a_fault(self):
        item = complete()
        item["localizations"]["sv"] = unit("Öppna")
        result, output = self.run_catalog({"Open": item})
        self.assertEqual(result, 1)
        self.assertIn("sv 'Open' is not a language of the project", output)

    def test_texts_that_are_not_translated_are_not_counted(self):
        result, output = self.run_catalog({"Open": complete(), "CopyFrost": {"shouldTranslate": False}})
        self.assertEqual(result, 0, output)
        self.assertIn("1 of 1 texts", output)

    def test_an_entry_marked_as_not_translated_may_not_hold_translations(self):
        english = {**entry(en=unit("%@ / %@", "new")), "shouldTranslate": False}
        result, output = self.run_catalog({"Open": complete(), "count.of": english})
        self.assertEqual(result, 0, output)
        marked = {**entry(en=unit("%@, %@", "new"), ja=unit("%1$@\u3001%2$@")), "shouldTranslate": False}
        result, output = self.run_catalog({"Open": complete(), "count.of": english, "text.list": marked})
        self.assertEqual(result, 1, output)
        self.assertIn("'text.list' has translations but is marked as not translated", output)
        self.assertNotIn("'count.of'", output)

    def test_a_fault_in_one_chinese_script_does_not_hide_the_other(self):
        item = complete()
        item["localizations"]["zh-Hans"] = unit("")
        item["localizations"]["zh-Hant"] = unit("開啟", "needs_review")
        result, output = self.run_catalog({"Open": item})
        self.assertEqual(result, 1)
        self.assertIn("zh-Hans 'Open' is blank", output)
        self.assertIn("zh-Hant 'Open' is marked needs_review", output)
        self.assertIn("2 faults", output)

    def test_a_blank_english_text_is_a_fault(self):
        for key, english in (("Open", unit(" ")), ("%lld items", plural(one="%lld item", other=""))):
            item = complete()
            if key == "%lld items":
                item["localizations"] = {language: plural(**{form: "%lld x" for form in forms})
                                         for language, forms in check.FORMS.items()}
            item["localizations"]["en"] = english
            with self.subTest(key):
                result, output = self.run_catalog({key: item})
                self.assertEqual(result, 1, output)
                self.assertIn("en %r is blank" % key, output)
                self.assertIn("\n1 faults", output)

    def test_an_entry_without_a_text_is_not_counted_as_done(self):
        item = complete()
        item["localizations"]["de"] = {}
        result, output = self.run_catalog({"Open": item})
        self.assertEqual(result, 1, output)
        self.assertRegex(output, r"de +0 of 1 texts")

    def test_the_english_entry_is_what_translations_are_compared_with(self):
        item = complete("Anhalten")
        item["localizations"]["en"] = unit("Pause")
        result, output = self.run_catalog({"media.pause…": item})
        self.assertEqual(result, 0, output)


class AddChecks(Folder):
    def setUp(self):
        super().setUp()
        self.save({"b %@": entry(ru=unit("б %@")), "Open": {"comment": "Button"}, "%lld items": {}})

    def add(self, translations, language="de", **kwargs):
        self.file.write_text(json.dumps(translations), encoding="utf-8")
        return quiet(check.add, language, self.file, path=self.path, **kwargs)

    def stored(self):
        return json.loads(self.path.read_text(encoding="utf-8"))["strings"]

    def test_good_translations_are_written_and_other_languages_kept(self):
        result, output = self.add({"b %@": "B %@", "%lld items": {"one": "Ein Objekt", "other": "%lld Objekte"}})
        self.assertEqual(result, 0)
        self.assertIn("1 texts still missing: ['Open']", output)
        stored = self.stored()
        self.assertEqual(stored["b %@"], entry(de=unit("B %@"), ru=unit("б %@")))
        self.assertEqual(stored["%lld items"], entry(de=plural(one="Ein Objekt", other="%lld Objekte")))
        self.assertEqual(stored["Open"], {"comment": "Button"})

    def test_one_wrong_translation_writes_nothing(self):
        before = self.path.read_bytes()
        with self.assertRaises(SystemExit) as stopped:
            self.add({"Open": "Öffnen", "b %@": "B"})
        self.assertIn("other values", str(stopped.exception.code))
        self.assertEqual(self.path.read_bytes(), before)

    def test_one_unknown_key_writes_nothing(self):
        before = self.path.read_bytes()
        with self.assertRaises(SystemExit) as stopped:
            self.add({"Open": "Öffnen", "Close": "Schließen"})
        self.assertIn("'Close' is not in the catalog", str(stopped.exception.code))
        self.assertEqual(self.path.read_bytes(), before)

    def test_a_translation_without_a_text_writes_nothing(self):
        before = self.path.read_bytes()
        with self.assertRaises(SystemExit) as stopped:
            self.add({"Open": {}})
        self.assertIn("'Open' has no text", str(stopped.exception.code))
        self.assertEqual(self.path.read_bytes(), before)

    def test_an_unknown_language_writes_nothing(self):
        before = self.path.read_bytes()
        with self.assertRaises(SystemExit):
            self.add({"Open": "Öppna"}, language="sv")
        self.assertEqual(self.path.read_bytes(), before)

    def test_without_save_nothing_is_written(self):
        before = self.path.read_bytes()
        result, output = self.add({"Open": "Öffnen"}, save=False)
        self.assertEqual(result, 0)
        self.assertIn("no faults", output)
        self.assertEqual(self.path.read_bytes(), before)

    def test_only_the_add_command_saves(self):
        for command, saves in (("try", False), ("add", True)):
            with mock.patch.object(check, "add") as add, mock.patch("sys.argv", ["x", command, "de", "f.json"]):
                check.main()
            add.assert_called_once_with("de", "f.json", save=saves)

    def test_keys_and_languages_are_sorted_in_the_layout_of_xcode(self):
        self.add({"b %@": "B %@", "Open": "Öffnen"})
        text = self.path.read_text(encoding="utf-8")
        stored = self.stored()
        self.assertEqual(list(stored), ["%lld items", "Open", "b %@"])
        self.assertEqual(list(stored["b %@"]["localizations"]), ["de", "ru"])
        self.assertIn('\n  "sourceLanguage" : "en",\n', text)
        self.assertIn('"value" : "Öffnen"', text)
        self.assertTrue(text.endswith("}\n"))


class UnreachedChecks(unittest.TestCase):
    def test_a_literal_for_our_own_view_is_found_with_its_line(self):
        source = 'import SwiftUI\n\nRowView(title: "Open history")\nlet a = "Delete"\n'
        self.assertEqual(check.unreached(source), [(3, "Open history"), (4, "Delete")])

    def test_a_message_with_a_value_is_found(self):
        self.assertEqual(found('RowView(title: "Removed from \\(app.name(of: id))")'),
                         ["Removed from \\(app.name(of: id))"])

    def test_words_inside_an_interpolation_do_not_count(self):
        self.assertEqual(found('RowView(title: "\\(value as Int)")'), [])

    def test_a_number_before_one_word_is_found(self):
        self.assertEqual(found('RowView(title: "\\(count) items")'), ["\\(count) items"])

    def test_values_without_words_are_skipped(self):
        self.assertEqual(found('RowView(title: "\\(a) \\(b)")'), [])

    def test_a_block_of_lines_is_found_once_at_its_opening_line(self):
        source = 'let a = 1\nRowView(text: """\n    Open the history\n    and pick an item\n    """)\nRowView("Delete")\n'
        self.assertEqual(check.unreached(source), [(2, "Open the history and pick an item"), (6, "Delete")])

    def test_a_verbatim_block_of_lines_is_skipped_and_later_lines_are_read(self):
        source = 'Text(verbatim: """\n    Open the history\n    """)\nRowView("Delete")\n'
        self.assertEqual(check.unreached(source), [(4, "Delete")])

    def test_texts_that_are_looked_up_are_skipped(self):
        for line in ('Text("Open history")', 'Button("Open history") {}', 'String(localized: "Open history")',
                     'String(localized: "a.b", defaultValue: "Open history", comment: "Menu item")',
                     '.help("Open history")', '.accessibilityLabel("Open history")',
                     'LocalizedStringResource("Open history")'):
            self.assertEqual(found(line), [], line)

    def test_internal_texts_are_skipped(self):
        for line in ('Text(verbatim: "Open history")', '.accessibilityIdentifier("History row")',
                     'row(identifier: "History row")', 'Image(systemName: "Gear")', 'Label(t, systemImage: "Gear")',
                     'defaults.set(1, forKey: "Open history")', 'appLog.error("Store failed to open")',
                     'logger.debug("Store failed to open")', 'fatalError("Store failed to open")'):
            self.assertEqual(found(line), [], line)

    def test_comment_lines_are_skipped(self):
        self.assertEqual(found('// RowView(title: "Open history")\n    /// Says "Open history"\n'), [])

    def test_debug_and_optional_code_is_left_out(self):
        for condition in ("DEBUG", "COPYFROST_LOGS", "DEBUG && COPYFROST_CODE_TOOLS"):
            source = '#if %s\nRowView("Debug only")\n#endif\nRowView("Every build")\n' % condition
            self.assertEqual(found(source), ["Every build"], condition)

    def test_auto_paste_and_negated_code_is_read(self):
        for condition in ("COPYFROST_AUTO_PASTE", "!DEBUG", "os(macOS)"):
            self.assertEqual(found('#if %s\nRowView("Every build")\n#endif\n' % condition), ["Every build"], condition)

    def test_the_else_branch_of_a_debug_block_is_read(self):
        source = '#if DEBUG\nRowView("Debug only")\n#else\nRowView("Release only")\n#endif\n'
        self.assertEqual(found(source), ["Release only"])

    def test_a_block_inside_a_debug_block_stays_left_out(self):
        source = '#if DEBUG\n#if os(macOS)\nRowView("Debug only")\n#endif\n#endif\nRowView("Every build")\n'
        self.assertEqual(found(source), ["Every build"])

    def test_a_literal_on_the_line_after_its_label_is_skipped(self):
        for source in ('let a = String(localized:\n    "Open history")',
                       'let a = String(\n    localized:\n    "Open history")',
                       'Text(\n    "Open history")',
                       'Text(\n    // why\n    "Open history")'):
            self.assertEqual(found(source), [], source)
        self.assertEqual(found('RowView(\n    "Open history")'), ["Open history"])


class ScreenChecks(Folder):
    CATALOG = {
        "Open history": entry(de=unit("Verlauf öffnen")),
        "%@ in History": entry(de=unit("%@ im Verlauf")),
        "Choose what CopyFrost saves from the clipboard.": entry(
            de=unit("Wähle, was CopyFrost aus der Zwischenablage sichert.")),
        "Settings": entry(de=unit("Einstellungen")),
        "Search settings": entry(de=unit("Einstellungen durchsuchen")),
        "Export…": entry(de=unit("Exportieren…")),
        "General": entry(de=unit("General")),
        "media.pause": entry(en=unit("Pause video"), de=unit("Video anhalten")),
    }

    def look(self, *lines, spoken=None, name="general"):
        self.save(self.CATALOG)
        folder = self.path.parent
        (folder / (name + ".txt")).write_text("\n".join(lines) + "\n", encoding="utf-8")
        (folder / (name + ".png")).touch()
        if spoken is not None:
            (folder / (name + ".launch")).write_text(spoken, encoding="utf-8")
        return quiet(check.screens, "de", folder, path=self.path)

    def assertNothing(self, result, output):
        self.assertEqual((result, output), (0, "0 places to look at\n"))

    def test_an_english_line_is_reported_with_its_picture(self):
        result, output = self.look("Verlauf öffnen", "Open history")
        self.assertEqual(result, 1)
        self.assertEqual(output, "general\n  shows English: Open history\n1 places to look at\n")

    def test_translated_lines_are_not_reported(self):
        self.assertNothing(*self.look("Verlauf öffnen", "Einstellungen", "Video anhalten", "Safari im Verlauf"))

    def test_the_english_value_of_a_dotted_key_is_what_counts(self):
        result, output = self.look("Pause video")
        self.assertEqual(result, 1)
        self.assertIn("shows English: Pause video", output)

    def test_an_english_text_with_a_value_is_reported(self):
        result, output = self.look("Safari in History")
        self.assertEqual(result, 1)
        self.assertIn("shows English: Safari in History", output)

    def test_a_wrapped_piece_of_an_english_sentence_is_reported(self):
        result, output = self.look("CopyFrost saves from the")
        self.assertEqual(result, 1)
        self.assertIn("shows English: CopyFrost saves from the", output)

    def test_a_wrapped_piece_of_a_translation_is_not_reported(self):
        self.assertNothing(*self.look("Wähle, was CopyFrost aus", "der Zwischenablage sichert."))

    def test_a_cut_off_translation_is_reported_with_its_whole_text(self):
        for mark in ("…", "..."):
            with self.subTest(mark):
                result, output = self.look("Einstellung" + mark)
                self.assertEqual(result, 1)
                self.assertIn("cuts off: Einstellung… (Einstellungen)", output)

    def test_a_text_that_ends_with_dots_on_purpose_is_not_reported(self):
        self.assertNothing(*self.look("Exportieren…", "Exportieren..."))

    def test_a_word_that_is_the_same_in_both_languages_is_not_reported(self):
        self.assertNothing(*self.look("General", "GENERAL"))

    def test_a_translation_that_reads_like_english_of_another_text_is_not_reported(self):
        self.CATALOG = {"Gift": entry(de=unit("Geschenk")), "Poison": entry(de=unit("Gift"))}
        self.assertNothing(*self.look("Gift"))

    def test_a_piece_that_english_and_a_translation_share_is_not_reported(self):
        self.CATALOG = {"Open the CopyFrost menu bar item": entry(de=unit("Zeige das CopyFrost menu bar item"))}
        self.assertNothing(*self.look("CopyFrost menu bar item"))

    def test_a_wrapped_line_that_ends_with_dots_inside_a_translation_is_not_reported(self):
        self.CATALOG = {"Wait a moment": entry(de=unit("Bitte warten… gleich geht es weiter")),
                        "Wait for the copy": entry(de=unit("Bitte warten auf die Kopie"))}
        self.assertNothing(*self.look("Bitte warten…"))

    def test_spoken_names_of_the_launch_file_are_read(self):
        result, output = self.look("Verlauf öffnen", spoken="other line\nCN_NAME Open history\nCN_NAME Einstellungen\n")
        self.assertEqual(result, 1)
        self.assertEqual(output, "general\n  says English: Open history\n1 places to look at\n")

    def test_a_line_that_stands_twice_is_reported_once(self):
        _, output = self.look("Open history", "Open history")
        self.assertIn("1 places to look at", output)

    def test_every_picture_is_read(self):
        self.look("Open history", name="a")
        _, output = self.look("Safari in History", name="b")
        self.assertIn("a\n  shows English: Open history", output)
        self.assertIn("b\n  shows English: Safari in History", output)
        self.assertIn("2 places to look at", output)

    def test_a_folder_without_pictures_is_a_failure(self):
        self.save(self.CATALOG)
        folder = self.path.parent
        result, output = quiet(check.screens, "de", folder, path=self.path)
        self.assertEqual((result, output), (1, "No pictures in %s\n" % folder))

    def test_a_text_without_its_picture_does_not_count(self):
        self.save(self.CATALOG)
        (self.path.parent / "general.txt").write_text("Open history\n", encoding="utf-8")
        result, output = quiet(check.screens, "de", self.path.parent, path=self.path)
        self.assertEqual(result, 1)
        self.assertIn("No pictures", output)
        self.assertNotIn("shows English", output)

    def test_a_picture_without_its_text_is_a_failure(self):
        self.save(self.CATALOG)
        folder = self.path.parent
        for name in ("general", "view"):
            (folder / (name + ".png")).touch()
        (folder / "general.txt").write_text("Open history\n", encoding="utf-8")
        result, output = quiet(check.screens, "de", folder, path=self.path)
        self.assertEqual((result, output), (1, "Pictures without their texts: view\n"))

    def test_the_result_folder_of_a_shots_job_and_its_shots_folder_both_work(self):
        self.save(self.CATALOG)
        shots = self.path.parent / "result" / "shots"
        shots.mkdir(parents=True)
        (shots / "general.txt").write_text("Open history\n", encoding="utf-8")
        (shots / "general.png").touch()
        for folder in (shots.parent, shots):
            with self.subTest(folder.name):
                result, output = quiet(check.screens, "de", folder, path=self.path)
                self.assertEqual(result, 1)
                self.assertIn("general\n  shows English: Open history", output)

    def test_a_picture_without_names_for_voiceover_is_reported(self):
        result, output = self.look("Verlauf \u00f6ffnen", spoken="other line\n")
        self.assertEqual(result, 1)
        self.assertEqual(output, "general\n  has no names for VoiceOver\n1 places to look at\n")

    def test_a_save_panel_of_macos_needs_no_names_for_voiceover(self):
        for name in ("files-do-save", "files-do-savepanel"):
            with self.subTest(name):
                self.assertNothing(*self.look("Verlauf \u00f6ffnen", spoken="", name=name))


class SyncChecks(Folder):
    def setUp(self):
        super().setUp()
        self.notes = self.path.parent / "release-notes.json"

    def texts(self, found):
        return {key: {"comments": [], "places": [], "value": None, **more} for key, more in found.items()}

    def compare(self, strings, found):
        """`sync --check`: the result and the output. The catalog must stay as it was."""
        self.save(strings)
        self.notes.write_text(json.dumps({"versions": {}}), encoding="utf-8")
        before = self.path.read_bytes()
        answer = quiet(check.sync, self.texts(found), path=self.path, release_notes=self.notes, save=False)
        self.assertEqual(self.path.read_bytes(), before)
        return answer

    def sync(self, strings, found, notes=()):
        self.save(strings)
        features = [{"title": title, "text": text} for title, text in notes]
        self.notes.write_text(json.dumps({"versions": {"1.0": {"features": features, "fixes": []}}}), encoding="utf-8")
        result, output = quiet(check.sync, self.texts(found), path=self.path, release_notes=self.notes)
        self.assertEqual(result, 0, output)
        return json.loads(self.path.read_text(encoding="utf-8"))["strings"], output

    def test_a_new_text_is_added_with_its_comment(self):
        stored, output = self.sync({}, {"Open": {"comments": ["Menu item", "Button"]}})
        self.assertEqual(stored, {"Open": {"comment": "Menu item\nButton"}})
        self.assertIn("New: 'Open'", output)

    def test_a_text_that_is_gone_is_removed_and_printed(self):
        stored, output = self.sync({"Old": entry(de=unit("Alt")), "Open": {}}, {"Open": {}, "Close": {}})
        self.assertEqual(sorted(stored), ["Close", "Open"])
        self.assertIn("Gone: 'Old'", output)
        self.assertIn("New: 'Close'", output)
        self.assertNotIn("'Open'", output)
        self.assertIn("2 texts", output)

    def test_translations_of_a_text_that_stays_are_kept(self):
        before = {"Open": {**entry(de=unit("Öffnen"), ru=unit("Открыть")), "comment": "Old place"}}
        stored, _ = self.sync(before, {"Open": {"comments": ["New place"]}})
        self.assertEqual(stored["Open"], {**entry(de=unit("Öffnen"), ru=unit("Открыть")), "comment": "New place"})

    def test_a_dotted_key_keeps_its_translations_while_the_english_stays(self):
        before = {"media.pause": entry(en=unit("Pause", "new"), de=unit("Anhalten"))}
        stored, _ = self.sync(before, {"media.pause": {"value": "Pause"}})
        self.assertEqual(stored["media.pause"]["localizations"],
                         {"de": unit("Anhalten"), "en": unit("Pause", "new")})
        self.assertEqual(stored["media.pause"]["extractionState"], "extracted_with_value")

    def test_a_dotted_key_with_new_english_loses_its_translations(self):
        before = {"media.pause": entry(en=unit("Pause", "new"), de=unit("Anhalten"), ru=unit("Пауза"))}
        stored, _ = self.sync(before, {"media.pause": {"value": "Pause video"}})
        self.assertEqual(stored["media.pause"]["localizations"], {"en": unit("Pause video", "new")})

    def test_a_text_without_letters_is_not_translated(self):
        stored, _ = self.sync({}, {"%lld × %lld": {}, "%@: %lf": {}, "•••": {}, "a.b": {"value": "%@ / %@"},
                                   "%lld items": {}, "中": {}})
        self.assertEqual({key for key, item in stored.items() if item.get("shouldTranslate") is False},
                         {"%lld × %lld", "%@: %lf", "•••", "a.b"})

    def test_a_translated_text_without_letters_stays_translatable(self):
        translated = entry(en=unit("%@, %@", "new"), ja=unit("%1$@\u3001%2$@"))
        for name, item in (("unmarked", translated), ("marked", {**translated, "shouldTranslate": False})):
            with self.subTest(name):
                stored, _ = self.sync({"text.list": item}, {"text.list": {"value": "%@, %@"}})
                self.assertNotIn("shouldTranslate", stored["text.list"])
                self.assertEqual(stored["text.list"]["localizations"]["ja"], unit("%1$@\u3001%2$@"))

    def test_should_translate_false_set_by_hand_stays(self):
        stored, _ = self.sync({"CopyFrost": {"shouldTranslate": False}}, {"CopyFrost": {}})
        self.assertIs(stored["CopyFrost"]["shouldTranslate"], False)

    def test_release_notes_are_added_as_manual_texts(self):
        stored, output = self.sync({}, {}, notes=[("Faster search", "Search opens at once.")])
        self.assertEqual(sorted(stored), ["Faster search", "Search opens at once."])
        for item in stored.values():
            self.assertEqual(item["extractionState"], "manual")
            self.assertEqual(item["comment"], "What\u2019s New, from release-notes.json")
        self.assertIn("New: 'Faster search'", output)

    def test_a_release_note_keeps_its_translations(self):
        before = {"Faster search": {**entry(de=unit("Schnellere Suche")), "extractionState": "manual"}}
        stored, output = self.sync(before, {}, notes=[("Faster search", "Search opens at once.")])
        self.assertEqual(stored["Faster search"]["localizations"], {"de": unit("Schnellere Suche")})
        self.assertNotIn("Gone", output)

    def test_other_english_of_a_dotted_key_is_named(self):
        before = {"media.pause": entry(en=unit("Pause", "new")), "media.play": entry(en=unit("Play", "new"))}
        _, output = self.sync(before, {"media.pause": {"value": "Pause video"}, "media.play": {"value": "Play"},
                                       "media.stop": {"value": "Stop"}})
        self.assertEqual(output, "New: 'media.stop'\nChanged: 'media.pause'\n3 texts\n")

    def test_new_english_decides_again_whether_a_text_is_translated(self):
        before = {"count.of": {**entry(en=unit("%@ / %@", "new")), "shouldTranslate": False},
                  "app.name": {**entry(en=unit("CopyFrost", "new")), "shouldTranslate": False}}
        stored, _ = self.sync(before, {"count.of": {"value": "%@ of %@"}, "app.name": {"value": "CopyFrost"}})
        self.assertNotIn("shouldTranslate", stored["count.of"])
        self.assertIs(stored["app.name"]["shouldTranslate"], False)

    def test_new_english_without_letters_is_no_longer_translated(self):
        before = {"count.of": entry(en=unit("%@ of %@", "new"), de=unit("%@ von %@"))}
        stored, _ = self.sync(before, {"count.of": {"value": "%@ / %@"}})
        self.assertIs(stored["count.of"]["shouldTranslate"], False)

    def test_check_finds_a_new_a_gone_and_a_changed_text(self):
        pause = {"media.pause": entry(en=unit("Pause", "new"))}
        for name, strings, found, line in (
                ("new", {}, {"Open": {}}, "New: 'Open'"),
                ("gone", {"Open": {}}, {}, "Gone: 'Open'"),
                ("changed", pause, {"media.pause": {"value": "Pause video"}}, "Changed: 'media.pause'")):
            with self.subTest(name):
                result, output = self.compare(strings, found)
                self.assertEqual(result, 1)
                self.assertIn(line, output)

    def test_check_accepts_a_catalog_that_fits_the_app(self):
        before = {"Open": entry(de=unit("\u00d6ffnen")), "media.pause": entry(en=unit("Pause", "new"))}
        result, output = self.compare(before, {"Open": {"comments": ["Moved"]}, "media.pause": {"value": "Pause"}})
        self.assertEqual((result, output), (0, "2 texts\n"))

    def test_the_command_saves_unless_it_only_checks(self):
        self.file.write_text(json.dumps(self.texts({"Open": {}})), encoding="utf-8")
        for flags, save in (([], True), (["--check"], False)):
            with self.subTest(flags), mock.patch.object(check, "sync", return_value=1) as sync, \
                    mock.patch("sys.argv", ["check_translations.py", "sync", *flags, str(self.file)]):
                self.assertEqual(check.main(), 1)
                sync.assert_called_once_with(self.texts({"Open": {}}), save=save)


class CollectChecks(Folder):
    def setUp(self):
        super().setUp()
        self.project = self.path.parent / "project"
        self.build = self.path.parent / "build"
        for name in ("First.swift", "Second.swift"):
            source = self.project / "Sources/App" / name
            source.parent.mkdir(parents=True, exist_ok=True)
            source.touch()

    def compiled(self, source, *items, configuration="Release", arch="arm64"):
        """One .stringsdata file of the compiler. An item is (key, comment, value, line)."""
        folder = self.build / "Intermediates.noindex/App.build" / configuration / "App.build" / arch
        folder.mkdir(parents=True, exist_ok=True)
        rows = [{"key": key, "comment": comment, "value": value, "location": {"startingLine": line}}
                for key, comment, value, line in items]
        name = source.rpartition("/")[2].replace(".swift", ".stringsdata")
        (folder / name).write_text(json.dumps({"source": "/build/copy/" + source, "tables": {"Localizable": rows}}),
                                   encoding="utf-8")

    def collected(self):
        return check.collect(self.build, project=self.project)

    def test_the_texts_of_a_release_build_are_read_with_comments_and_places(self):
        self.compiled("Sources/App/First.swift", ("Open", "Button", None, 3), ("media.pause", "", "Pause", 9))
        self.assertEqual(self.collected(), {
            "Open": {"comments": ["Button"], "places": ["Sources/App/First.swift:3"], "value": None},
            "media.pause": {"comments": [], "places": ["Sources/App/First.swift:9"], "value": "Pause"}})

    def test_only_files_of_a_release_folder_count(self):
        self.compiled("Sources/App/First.swift", ("Debug only", "", None, 1), configuration="Debug")
        self.compiled("Sources/App/Second.swift", ("Open", "", None, 2))
        self.assertEqual(list(self.collected()), ["Open"])

    def test_a_source_that_left_the_project_does_not_count(self):
        self.compiled("Sources/App/Gone.swift", ("Old", "", None, 1))
        self.assertEqual(self.collected(), {})

    def test_the_sources_of_other_packages_do_not_count(self):
        self.compiled("checkouts/Other/Sources/Other/File.swift", ("Theirs", "", None, 1))
        self.assertEqual(self.collected(), {})

    def test_comments_and_places_are_listed_once(self):
        for arch in ("arm64", "x86_64"):
            self.compiled("Sources/App/First.swift", ("Open", "Button", "Open", 3), arch=arch)
        self.compiled("Sources/App/Second.swift", ("Open", "Button", None, 7))
        text = self.collected()["Open"]
        self.assertEqual(text["comments"], ["Button"])
        self.assertEqual(sorted(text["places"]), ["Sources/App/First.swift:3", "Sources/App/Second.swift:7"])
        self.assertEqual(text["value"], "Open")

    def test_a_value_stays_when_a_later_use_of_the_text_has_none(self):
        self.compiled("Sources/App/First.swift", ("media.pause", "", "Pause", 1), ("media.pause", "", None, 2))
        self.assertEqual(self.collected()["media.pause"]["value"], "Pause")


class RealCatalogChecks(unittest.TestCase):
    def test_the_app_catalog_is_complete_and_without_faults(self):
        result, output = quiet(check.catalog)
        self.assertEqual(result, 0, output)

    def test_every_catalog_is_json_with_english_as_the_source(self):
        files = sorted(RESOURCES.glob("*.xcstrings"))
        self.assertIn(check.CATALOG, files)
        for path in files:
            data = json.loads(path.read_text(encoding="utf-8"))
            self.assertEqual(data["sourceLanguage"], "en", path.name)
            self.assertIsInstance(data["strings"], dict, path.name)

    def test_the_app_catalog_has_no_faults_but_missing_translations(self):
        strings = json.loads(check.CATALOG.read_text(encoding="utf-8"))["strings"]
        missing = sum(language not in item.get("localizations", {}) for item in strings.values()
                      if item.get("shouldTranslate", True) for language in check.FORMS)
        _, output = quiet(check.catalog)
        self.assertEqual(output.splitlines()[-1], "%d faults" % missing, output)

    def test_the_app_catalog_has_no_blank_or_unreviewed_english(self):
        # `catalog` doesn't check the state of the English entries.
        for key, item in json.loads(check.CATALOG.read_text(encoding="utf-8"))["strings"].items():
            for _, text in check.texts(item.get("localizations", {}).get("en", {})):
                self.assertTrue(text.get("value", "").strip(), key)
                self.assertIn(text.get("state"), ("translated", "new"), key)


if __name__ == "__main__":
    unittest.main()
