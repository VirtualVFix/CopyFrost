// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import Foundation
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI
@testable import CopyFrostTransformRuntime

/// Package tests show English, so these read the catalog from the source tree.
@MainActor
final class TranslationTests: XCTestCase {
    private static let languages = ["de", "ja", "fr", "es", "zh-Hans", "ko", "ru", "it", "zh-Hant", "pt-BR", "nl"]
    /// Scripts without spaces between words. The width sample has nothing to wrap there.
    private static let unspaced: Set<String> = ["ja", "zh-Hans", "zh-Hant"]

    private struct Catalog {
        let file: URL
        let strings: [String: [String: Any]]

        func value(_ key: String, _ language: String) -> String? {
            let translation = (strings[key]?["localizations"] as? [String: Any])?[language] as? [String: Any]
            return (translation?["stringUnit"] as? [String: Any])?["value"] as? String
        }

        func keys(commented part: String) -> [String] {
            strings.filter { ($0.value["comment"] as? String)?.contains(part) == true }.keys.sorted()
        }
    }

    private func catalog() throws -> Catalog {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appending(path: "Sources/CopyFrostApp/Resources/Localizable.xcstrings")
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        return Catalog(file: file, strings: try XCTUnwrap(json["strings"] as? [String: [String: Any]]))
    }

    private func translated(_ key: String, _ language: String, in catalog: Catalog,
                            file: StaticString = #filePath, line: UInt = #line) -> String {
        guard let value = catalog.value(key, language), !value.isEmpty else {
            XCTFail("\(language) has no text for \(key.debugDescription)", file: file, line: line)
            return key
        }
        return value
    }

    /// The app puts marks, spaces and fixed lines around the translated part of a sample.
    private func localized(_ sample: String, _ language: String, _ catalog: Catalog,
                           used: inout Set<String>) -> String {
        var result = sample
        let keys = catalog.keys(commented: "sample text").sorted { $0.count > $1.count }
        for key in keys where result.contains(key) {
            used.insert(key)
            result = result.replacingOccurrences(of: key, with: translated(key, language, in: catalog))
        }
        return result
    }

    func testTransformExamplesStillWorkOnEveryTranslatedSample() throws {
        let catalog = try catalog()
        var used: Set<String> = []
        let options = TransformOptions()
        for language in Self.languages {
            for example in BuiltinTransform.allCases {
                let english = TransformsSettingsPane.sample(for: example)
                let sample = localized(english, language, catalog, used: &used)
                let name = "\(language) \(example.rawValue) \(sample.debugDescription)"
                do {
                    let output = try example.apply(sample, options: options)
                    XCTAssertFalse(output.isEmpty, name)
                    if try !example.apply(english, options: options).utf8.elementsEqual(english.utf8) {
                        XCTAssertFalse(output.utf8.elementsEqual(sample.utf8), "Unchanged: " + name)
                    }
                } catch {
                    XCTFail("\(name): \(error)")
                }
            }
        }
    }

    func testTerminalRepairChangesTheSimulatedCopyInEveryLanguage() throws {
        let catalog = try catalog()
        let address = "https://example.invalid/reference"
        let key = "To do: 1. Review the list. 2. Open %@ for more information."
        var config = TransformConfig()
        config.restoreTerminalOnCopy = true
        for language in ["en"] + Self.languages {
            let format = language == "en" ? key : translated(key, language, in: catalog)
            let sample = String(format: format, address)
            let output = config.restoredTerminalText(sample, sourceBundleID: "com.apple.Terminal")
            XCTAssertNotNil(output, "\(language) stays unchanged: \(sample)")
            XCTAssertTrue(output?.contains(address) == true, "\(language) keeps the address: \(output ?? "")")
            XCTAssertTrue(output?.contains("\n2.") == true, "\(language) starts the second item on a line: \(output ?? "")")
        }
    }

    /// The list sample is also what a copy from Terminal would look like.
    func testTerminalListSampleIsRepairedByTheAutomaticRulesToo() throws {
        let catalog = try catalog()
        var config = TransformConfig()
        config.restoreTerminalOnCopy = true
        var used: Set<String> = []
        for language in ["en"] + Self.languages {
            let english = TransformsSettingsPane.sample(for: .terminalLayout)
            let sample = language == "en" ? english : localized(english, language, catalog, used: &used)
            XCTAssertNotNil(config.restoredTerminalText(sample, sourceBundleID: "com.apple.Terminal"),
                            "\(language) stays unchanged: \(sample)")
        }
    }

    func testWidthPickerSampleWrapsWhereTheScriptHasSpaces() throws {
        let catalog = try catalog()
        let key = "Reviewed the menu, keyboard shortcuts and history preview. The default width stays in place until you save a new one."
        var options = TransformOptions()
        options.terminalWidth = .columns(20)
        for language in Self.languages {
            let sample = translated(key, language, in: catalog)
            let output = try BuiltinTransform.terminalLayout.apply(sample, options: options)
            if !Self.unspaced.contains(language) {
                XCTAssertTrue(output.contains("\n"), "\(language) stays on one line: \(sample)")
            }
        }
    }

    func testEditorExamplesStillChangeTheirTranslatedSamples() throws {
        let catalog = try catalog()
        var used: Set<String> = []
        let examples = TransformExample.examples(for: .steps)
        XCTAssertGreaterThanOrEqual(examples.count, 4)
        for language in Self.languages {
            for example in examples {
                for english in [example.sample, example.counter] {
                    let sample = localized(english, language, catalog, used: &used)
                    let name = "\(language) \(example.title) \(sample.debugDescription)"
                    let before = run(example.source, english)
                    let after = run(example.source, sample)
                    XCTAssertNotNil(after, name)
                    if let before, !before.utf8.elementsEqual(english.utf8) {
                        XCTAssertFalse(after?.utf8.elementsEqual(sample.utf8) == true, "Unchanged: " + name)
                    }
                }
            }
        }
    }

    private func run(_ source: String, _ input: String) -> String? {
        let reply = RecipeWorker.evaluate(mode: 1, source: Data(source.utf8), input: Data(input.utf8))
        return reply.code == 0 ? String(data: reply.output, encoding: .utf8) : nil
    }

    /// A new sample that none of the tests above reaches would go unchecked.
    func testEverySampleTextOfTheCatalogBelongsToOneOfTheChecks() throws {
        let catalog = try catalog()
        var used: Set<String> = [
            "To do: 1. Review the list. 2. Open %@ for more information.",
            "Reviewed the menu, keyboard shortcuts and history preview. The default width stays in place until you save a new one."
        ]
        for example in BuiltinTransform.allCases {
            _ = localized(TransformsSettingsPane.sample(for: example), "de", catalog, used: &used)
        }
        for example in TransformExample.examples(for: .steps) {
            _ = localized(example.sample, "de", catalog, used: &used)
            _ = localized(example.counter, "de", catalog, used: &used)
        }
        var draft: Set<String> = []
        _ = localized(TransformDraft().sample, "de", catalog, used: &draft)
        XCTAssertEqual(draft, ["Draft title"])
        let samples = Set(catalog.keys(commented: "sample text"))
        XCTAssertGreaterThan(samples.count, 25)
        XCTAssertEqual(samples.subtracting(used.union(draft)).sorted(), [])
    }

    func testDraftSampleKeepsSomethingToTrimInEveryLanguage() throws {
        let catalog = try catalog()
        let source = TransformDraft().source
        for language in Self.languages {
            let sample = "  " + translated("Draft title", language, in: catalog) + "  "
            let output = run(source, sample)
            XCTAssertNotNil(output, language)
            XCTAssertNotEqual(output, sample, language)
        }
    }

    func testSuggestedForKeepsTheSetNameFindableInEveryLanguage() throws {
        let catalog = try catalog()
        let setup = PaperNestCatalog.make(available: BuiltinTransform.allCases.map(Transform.builtin))
        let names = ([setup.basic] + setup.activities).map(\.choice.name)
        XCTAssertGreaterThan(names.count, 2)
        for language in Self.languages {
            let format = translated("Suggested for %@", language, in: catalog)
            let parts = format.components(separatedBy: "%@")
            XCTAssertEqual(parts.count, 2, "\(language) names the set once: \(format)")
            let shownNames = names.map { translated($0, language, in: catalog) }
            for shown in shownNames + [shownNames.suffix(2).joined(separator: " + ")] {
                let message = String(format: format, shown)
                // SetupDraft.context splits the sentence at the first place that reads as the name.
                guard let place = message.range(of: shown) else {
                    XCTFail("\(language): \(shown) is not in \(message)")
                    continue
                }
                XCTAssertEqual(String(message[..<place.lowerBound]), parts.first, "\(language) \(shown)")
                XCTAssertEqual(String(message[place.upperBound...]), parts.last, "\(language) \(shown)")
            }
        }
    }

    func testSampleFileNamesStayFileNames() throws {
        let catalog = try catalog()
        // No space before the dot: "files ending in .pdf" is a sentence.
        let pattern = #"^[^().:/]*[^().:/ ]\.(docx|pdf|txt|jpg|jpeg|png|mp4|mov|m4a|wav|md|key|zip)$"#
        let names = catalog.strings.keys.filter { $0.range(of: pattern, options: .regularExpression) != nil }.sorted()
        XCTAssertGreaterThan(names.count, 10, "\(names)")
        for required in ["Coastlines.pdf", "Evening sail.jpg", "Harbor cut.mp4"] {
            XCTAssertTrue(names.contains(required), required)
        }
        for name in names where catalog.strings[name]?["shouldTranslate"] as? Bool != false {
            let ending = (name as NSString).pathExtension
            for language in Self.languages {
                let shown = translated(name, language, in: catalog)
                XCTAssertEqual((shown as NSString).pathExtension, ending, "\(language) \(shown)")
                XCTAssertFalse((shown as NSString).deletingPathExtension.isEmpty, "\(language) \(shown)")
                XCTAssertFalse(shown.contains("/") || shown.contains(":"), "\(language) \(shown)")
            }
        }
    }

    func testCountsTakeTheRightFormInTheCompiledCatalog() throws {
        let catalog = try catalog()
        let folder = FileManager.default.temporaryDirectory.appending(path: "translations-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let compiler = Process()
        compiler.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
        compiler.arguments = ["xcstringstool", "compile", catalog.file.path, "--output-directory", folder.path]
        try compiler.run()
        compiler.waitUntilExit()
        XCTAssertEqual(compiler.terminationStatus, 0)

        func count(_ key: String, _ language: String, _ number: Int) throws -> String {
            let bundle = try XCTUnwrap(Bundle(url: folder.appending(path: language + ".lproj")), language)
            let format = bundle.localizedString(forKey: key, value: "missing", table: "Localizable")
            return String(format: format, locale: Locale(identifier: language), number)
        }

        let russian = [
            "%lld items": ["0 записей", "1 запись", "2 записи", "5 записей", "11 записей", "21 запись", "101 запись"],
            "%lld days ago": ["0 дней назад", "1 день назад", "2 дня назад", "5 дней назад", "11 дней назад",
                              "21 день назад", "101 день назад"],
            "%lld lines": ["0 строк", "1 строка", "2 строки", "5 строк", "11 строк", "21 строка", "101 строка"]
        ]
        for (key, expected) in russian {
            XCTAssertEqual(try [0, 1, 2, 5, 11, 21, 101].map { try count(key, "ru", $0) }, expected, key)
        }
        let oneAndTwo = [
            "de": ["1 Eintrag", "2 Einträge"], "fr": ["1 élément", "2 éléments"],
            "es": ["1 elemento", "2 elementos"], "nl": ["1 onderdeel", "2 onderdelen"],
            "ja": ["1件", "2件"], "ko": ["항목 1개", "항목 2개"],
            "zh-Hans": ["1 个项目", "2 个项目"], "zh-Hant": ["1 個項目", "2 個項目"]
        ]
        for (language, expected) in oneAndTwo {
            XCTAssertEqual(try [1, 2].map { try count("%lld items", language, $0) }, expected, language)
        }
        for language in ["it", "pt-BR"] {
            let one = try count("%lld items", language, 1), two = try count("%lld items", language, 2)
            XCTAssertNotEqual(one.replacingOccurrences(of: "1", with: ""),
                              two.replacingOccurrences(of: "2", with: ""), "\(language) \(one) \(two)")
        }
    }

    func testSentencesAndSpokenPartsJoinNoneOneTwoAndThree() {
        let parts = ["Saved.", "Locked.", "Paused."]
        XCTAssertEqual([String]().asSentences, "")
        XCTAssertEqual([String]().asSpokenParts, "")
        XCTAssertEqual(Array(parts.prefix(1)).asSentences, "Saved.")
        XCTAssertEqual(Array(parts.prefix(1)).asSpokenParts, "Saved.")
        XCTAssertEqual(Array(parts.prefix(2)).asSentences, "Saved. Locked.")
        XCTAssertEqual(parts.asSentences, "Saved. Locked. Paused.")
        XCTAssertEqual(["Pinned", "Link"].asSpokenParts, "Pinned. Link")
        XCTAssertEqual(["Pinned", "Link", "Safari"].asSpokenParts, "Pinned. Link. Safari")
    }

    func testTheJoiningPatternsKeepBothPartsInOrder() throws {
        let catalog = try catalog()
        for language in Self.languages {
            let spaceless = Self.unspaced.contains(language)
            XCTAssertEqual(String(format: translated("text.sentences", language, in: catalog), "A", "B"),
                           spaceless ? "AB" : "A B", language)
            XCTAssertEqual(String(format: translated("text.parts", language, in: catalog), "A", "B"),
                           spaceless ? "A。B" : "A. B", language)
        }
    }
}

/// Names that are saved or compared stay the same in every language.
extension TranslationTests {
    /// "Pinned" was once free for a custom filter, because its built-in name had become a catalog key.
    func testNoCustomFilterCanTakeTheNameOfABuiltInOne() {
        XCTAssertTrue(ActivityFilterRule(name: "Clients of Northwind", conditions: []).hasValidName(excluding: []))
        XCTAssertFalse(ActivityFilterRule(name: "Pinned", conditions: []).hasValidName(excluding: []))
        for filter in ActivityFilterCatalog.builtIns {
            XCTAssertFalse(filter.englishName.contains("."), filter.id)
            XCTAssertFalse(ActivityFilterRule(name: filter.englishName, conditions: []).hasValidName(excluding: []),
                           filter.englishName)
        }
    }

    /// Package tests run in English, where the shown name of a watched folder is the saved one.
    func testASearchLooksForTheSavedSourceOnceInEnglish() {
        XCTAssertEqual(WatcherSource.searchNames(nil), [])
        XCTAssertEqual(WatcherSource.searchNames("Safari"), ["Safari"])
        for source: WatcherSource in [.folder, .screenshots] {
            XCTAssertEqual(WatcherSource.searchNames(source.rawValue), [source.rawValue])
        }
    }

    func testLoggedByteCountsAreShortEnglish() {
        for (bytes, expected) in [(10 * 1_048_576, "10 MB"), (1_572_864, "1.5 MB")] {
            let text = LogMessage.formatBytes(bytes)
            XCTAssertEqual(text, expected, text.unicodeScalars.map { String($0.value, radix: 16) }.joined(separator: " "))
        }
    }
}
#endif
