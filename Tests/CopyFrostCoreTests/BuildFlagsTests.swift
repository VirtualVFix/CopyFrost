// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

// dev only >>>
import XCTest

/// Runs scripts/check-build-flags.py on the build these tests belong to. The builds
/// with single features added or removed need the script's matrix command.
final class BuildFlagsTests: XCTestCase {
    #if DEBUG
    private static let configuration = "debug"
    #else
    private static let configuration = "release"
    #endif

    func testEveryFlagChoiceReachesTheRightTargets() throws {
        let result = try check(["manifest"])
        XCTAssertEqual(result.code, 0, result.output)
        XCTAssertEqual(result.output.components(separatedBy: "\n").filter { $0.hasPrefix("manifest ") }.count, 22)
    }

    func testThisBuildContainsOnlyItsFeatures() throws {
        // <scratch>/<triple>/<configuration>/CopyFrostPackageTests.xctest
        let products = Bundle(for: Self.self).bundleURL.deletingLastPathComponent()
        let plan = products.deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: Self.configuration + ".yaml")
        var arguments = ["product", products.appending(path: "CopyFrostApp").path,
                         "--configuration", Self.configuration, "--plan", plan.path]
        #if !COPYFROST_AUTO_PASTE
        arguments += ["--without", "COPYFROST_AUTO_PASTE"]
        #endif
        let result = try check(arguments)
        XCTAssertEqual(result.code, 0, result.output)
        XCTAssertTrue(result.output.contains("compiled conditions"), result.output)
    }

    private func check(_ arguments: [String]) throws -> (code: Int32, output: String) {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        process.arguments = ["-I", "-B", root.appending(path: "scripts/check-build-flags.py").path] + arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: data, as: UTF8.self))
    }
}
// <<< dev only
