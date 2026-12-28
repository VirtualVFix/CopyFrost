// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import SwiftUI
import CopyFrostCore

enum TransformTextPresentation: Equatable {
    case styled, plain, oversized

    init(_ text: String) {
        let bytes = text.utf8.count
        if bytes > TransformLimits.bytes { self = .oversized }
        else if bytes > 4 * 1024 { self = .plain }
        else { self = .styled }
    }
}

struct TransformPreviewText: View {
    let text: String
    let maxHeight: CGFloat
    var terminal = false
    @State private var contentHeight: CGFloat = 40
    @Environment(\.paperNestPalette) private var palette

    var body: some View {
        let presentation = TransformTextPresentation(text)
        ScrollView {
            switch presentation {
            case .styled:
                Text(PreviewText.styled(text, syntax: PreviewText.language(text), link: palette.link))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12).padding(.vertical, 11)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
            case .plain:
                Text(verbatim: text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12).padding(.vertical, 11)
            case .oversized:
                EmptyView()
            }
        }
        .font(.system(size: terminal ? 11.5 : 12, design: .monospaced))
        .lineSpacing(3)
        .frame(height: presentation == .plain ? maxHeight : min(maxHeight, max(40, contentHeight)))
        .scrollBounceBehavior(.basedOnSize)
        .transformSurface(.field, radius: 7)
    }
}

/// Names the problem. No message quotes the text.
func transformFailureMessage(_ error: Error, for transform: Transform) -> String {
    if let failure = error as? TransformFailure { return failure.presentationMessage }
    return switch transform {
    case .builtin(.jsonPretty), .builtin(.jsonMinify): String(localized: "This text isn’t valid JSON.")
    case .builtin(.base64Decode): String(localized: "This isn’t valid Base64 text.")
    case .builtin(.urlDecode): String(localized: "This text isn’t valid URL encoding.")
    default: String(localized: "This transform isn’t available.")
    }
}

enum TransformNotice {
    case result, unchanged, terminal(canPaste: Bool), replacement

    func text(for output: String) -> String {
        let note = switch self {
        case .result:
            AppSettings.offersAutoPaste
                ? String(localized: "Paste or copy keeps the original. Choose Replace item to update history.")
                : String(localized: "Copying keeps the original. Choose Replace item to update history.")
        case .unchanged:
            String(localized: "This result already matches the stored text.")
        case .terminal(let canPaste):
            canPaste
                ? String(localized: "Paste keeps the original. Replace stored item saves the restored layout to History.")
                : String(localized: "Copy keeps the original. Replace stored item saves the restored layout to History.")
        case .replacement:
            String(localized: "Replaces the text and removes old text formats. Pin, order and media stay. Newly protected results may expire sooner. Nothing will be pasted.")
        }
        guard output.hasPrefix("device-cmyk(") else { return note }
        return [String(localized: "Approximate CMYK. No printer profile applied."), note].asSentences
    }
}

/// A confirmation applies only to the exact comparison the user opened.
struct TransformReview: Equatable {
    let source: Data
    let result: Data
    let transform: Transform
    let options: TransformOptions

    init?(original: String, output: String, transform: Transform, options: TransformOptions) {
        guard !output.isEmpty, !original.utf8.elementsEqual(output.utf8) else { return nil }
        source = Data(original.utf8)
        result = Data(output.utf8)
        self.transform = transform
        self.options = options
    }
}

/// Budget only the scrolling text. The consequence of confirming a replacement
/// stays in view even with a long original, large result or a small window.
struct TransformReviewHeights {
    let original: CGFloat
    let result: CGFloat

    /// `needed` is the height of the whole original text. The result gets what a short original leaves free.
    init(viewport: CGFloat, terminal: Bool, color: Bool, confirming: Bool, needed: CGFloat = .infinity) {
        let options: CGFloat = confirming ? 0 : terminal ? 67 : color ? 60 : 0
        let outerPadding: CGFloat = 17
        let twoCaptions: CGFloat = 2 * (18 + 5)
        let gap: CGFloat = 12
        let space = max(80, viewport - outerPadding - options - twoCaptions - gap)
        original = min(Self.originalLimit(terminal: terminal), max(40, floor(space * 0.41)))
        result = min(terminal ? 260 : 210, max(40, space - min(original, max(40, needed))))
    }

    static func originalLimit(terminal: Bool) -> CGFloat { terminal ? 102 : 143 }
}

public struct TransformPreviewPane: View {
    private let original: String
    private let sourceBytes: Data?
    private let transform: Transform
    private let options: TransformOptions
    private let onUse: (String, TransformOptions) -> Void
    private let onReplace: (String) -> Void
    private let onCancel: () -> Void
    private let canPaste: Bool
    private let allowsReplacement: Bool
    private let alternatives: [Transform]
    private let onChooseTransform: ((TransformID) -> Void)?
    private let onOpenSettings: ((SettingsRoute) -> Void)?
    /// A height for a window that fits its content, nil for the transform's usual size.
    private let onFit: ((CGFloat?) -> Void)?

    public init(original: String, transform: Transform, options: TransformOptions,
                onUse: @escaping (String, TransformOptions) -> Void, onReplace: @escaping (String) -> Void,
                onCancel: @escaping () -> Void, canPaste: Bool = true, allowsReplacement: Bool = true,
                availableTransforms: [Transform] = [], onChooseTransform: ((TransformID) -> Void)? = nil,
                onOpenSettings: ((SettingsRoute) -> Void)? = nil, onFit: ((CGFloat?) -> Void)? = nil) {
        self.original = original
        sourceBytes = TransformTextPresentation(original) == .oversized ? nil : Data(original.utf8)
        self.transform = transform
        self.options = options
        self.onUse = onUse
        self.onReplace = onReplace
        self.onCancel = onCancel
        self.canPaste = canPaste
        self.allowsReplacement = allowsReplacement
        self.alternatives = availableTransforms.filter { choice in
            guard choice.id != transform.id else { return false }
            switch choice {
            case .builtin: return true
            case .recipe(let recipe): return recipe.enabled
            case .userScript: return false
            }
        }
        self.onChooseTransform = onChooseTransform
        self.onOpenSettings = onOpenSettings
        self.onFit = onFit
    }

    public static func preferredSize(for transform: Transform) -> CGSize {
        switch transform {
        case .builtin(.terminalLayout): CGSize(width: 680, height: 541)
        case .builtin(.colorFormat): CGSize(width: 550, height: 385)
        default: CGSize(width: 550, height: 470)
        }
    }

    private struct Input: Hashable {
        let text: Data?
        let transform: Transform
        let options: TransformOptions
    }

    public var body: some View {
        let size = Self.preferredSize(for: transform)
        // A new proposal must discard even unsaved width and format choices from the old review.
        Session(pane: self, options: options)
            .id(Input(text: sourceBytes, transform: transform, options: options))
            .frame(minWidth: 510, idealWidth: size.width, maxWidth: .infinity,
                   minHeight: 200, idealHeight: size.height, maxHeight: .infinity)
            .transformSurface(.plate)
    }

    private struct Preview {
        let input: Input
        let output: String?
        let failure: String?
    }

    private struct Session: View {
        @Environment(\.paperNestPalette) var palette
        let pane: TransformPreviewPane
        @State var options: TransformOptions
        @State var rendered: Preview? = nil
        @State var comparison: TransformReview? = nil
        @State var submitted = false
        @State var articleHeight: CGFloat = 0
        @State var footerHeight: CGFloat = 0
        @State var consequenceHeight: CGFloat = 0
        @State var originalHeight = CGFloat.infinity
        /// The height the window has now. Zero is the usual size.
        @State var fitted: CGFloat = 0

        private var confirming: Bool { comparison != nil }
        private var terminal: Bool { pane.transform == .builtin(.terminalLayout) }
        private var color: Bool { pane.transform == .builtin(.colorFormat) }
        private var input: Input {
            Input(text: pane.sourceBytes, transform: pane.transform, options: options)
        }
        private var preview: Preview? { rendered?.input == input ? rendered : nil }
        private var canChoose: Bool { pane.onChooseTransform != nil && !pane.alternatives.isEmpty }
        private var failed: Bool { preview?.failure != nil }
        /// Zero asks for the usual size. Nil leaves the window alone while a result is prepared.
        private var fittedHeight: CGFloat? {
            guard preview != nil, !confirming, footerHeight > 0 else { return nil }
            if failed {
                // The header, the footer and their two dividers surround the article.
                return articleHeight > 0 ? articleHeight + 53 + footerHeight + 2 : nil
            }
            // Long translations wrap the footer, and the short color window has no room to give up.
            let wrapped = max(0, footerHeight - 54) + (color ? max(0, consequenceHeight - 60) : 0)
            return wrapped > 0 ? TransformPreviewPane.preferredSize(for: pane.transform).height + ceil(wrapped) : 0
        }

        var body: some View {
            // Without a result the footer is short, and the replacement question has its own texts.
            // Neither may change the height that the window returns to.
            let measures = preview != nil && !confirming
            VStack(spacing: 0) {
                header
                Divider()
                GeometryReader { geo in
                    let heights = TransformReviewHeights(viewport: geo.size.height, terminal: terminal,
                                                         color: color, confirming: confirming,
                                                         needed: originalHeight)
                    ScrollView {
                        article(heights).padding(.horizontal, 18).padding(.top, 17)
                            .padding(.bottom, failed ? 12 : 0)
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { articleHeight = $0 }
                    }
                }
                if let output = preview?.output {
                    consequence(output)
                        .font(.system(size: 12))
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 18).padding(.top, 12).padding(.bottom, 15)
                        .onGeometryChange(for: CGFloat.self) { measures ? $0.size.height : 0 } action: {
                            if $0 > 0 { consequenceHeight = $0 }
                        }
                }
                Divider()
                footer.onGeometryChange(for: CGFloat.self) { measures ? $0.size.height : 0 } action: {
                    if $0 > 0 { footerHeight = $0 }
                }
            }
            .disabled(submitted)
            .onExitCommand {
                if confirming { comparison = nil } else { cancel() }
            }
            .onChange(of: fittedHeight) { _, height in
                guard let height, height != fitted else { return }
                fitted = height
                pane.onFit?(height > 0 ? height : nil)
            }
            .onDisappear {
                comparison = nil
                rendered = nil
            }
            .task(id: input) {
                let request = input
                comparison = nil
                rendered = nil
                let result: Preview
                do {
                    let output = try await TransformEngine().apply(request.transform, to: pane.original, options: request.options)
                    result = Preview(input: request, output: output, failure: nil)
                } catch {
                    let failure = transformFailureMessage(error, for: request.transform)
                    result = Preview(input: request, output: nil, failure: failure)
                }
                if !Task.isCancelled && !submitted && request == input { rendered = result }
            }
        }

        private var header: some View {
            HStack(spacing: 8) {
                if confirming {
                    TransformTile(symbol: "exclamationmark.triangle", tint: .orange)
                } else if color {
                    TransformTile(symbol: "paintpalette", tint: .indigo)
                } else {
                    TransformTile(symbol: terminal ? "terminal" : "wand.and.stars")
                }
                Text(confirming ? String(localized: "Replace stored item?")
                     : color ? String(localized: "Color format") : pane.transform.displayTitle)
                    .font(.system(size: 13, weight: .bold)).lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("transform.title")
                Spacer(minLength: 0)
                Button(action: cancel) { Image(systemName: "xmark") }
                    .buttonStyle(ReviewIconStyle())
                    .accessibilityLabel("Close transform")
                    .accessibilityIdentifier("transform.close")
            }
            .padding(.horizontal, 15).frame(height: 53)
            .transformSurface(.group)
        }

        private func article(_ heights: TransformReviewHeights) -> some View {
            VStack(alignment: .leading, spacing: 12) {
                if !confirming && terminal {
                    TransformRow(title: String(localized: "Line width"),
                                 note: String(localized: "List breaks are inferred. Check the preview before applying.")) {
                        HStack(spacing: 22) {
                            settingsLink(String(localized: "Terminal settings…"))
                            TerminalWidthPicker(width: $options.terminalWidth, forReview: true)
                        }
                    }
                    .frame(minHeight: 55)
                    .transformSurface(.group, radius: 7)
                } else if !confirming && color {
                    TransformRow(title: String(localized: "Output format")) {
                        HStack(spacing: 22) {
                            settingsLink(String(localized: "Color settings…"))
                            ColorFormatPicker(format: $options.colorFormat)
                        }
                    }
                    .transformSurface(.group, radius: 7)
                }
                if pane.sourceBytes != nil {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            if color { TransformSwatch(source: pane.original) }
                            Text("Original · Text")
                                .accessibilityIdentifier("transform.original.label")
                        }
                        .foregroundStyle(.secondary).frame(height: 18)
                        // A fitted window follows the text, so the text can't follow the window.
                        TransformPreviewText(text: pane.original,
                                             maxHeight: failed ? TransformReviewHeights.originalLimit(terminal: terminal)
                                                               : heights.original,
                                             terminal: terminal)
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { originalHeight = $0 }
                            .accessibilityIdentifier("transform.original")
                    }
                }
                if let output = preview?.output {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Result · \(resultLabel(for: output))")
                            .foregroundStyle(.secondary).frame(height: 18)
                            .accessibilityIdentifier("transform.result.label")
                        TransformPreviewText(text: output, maxHeight: heights.result, terminal: terminal)
                            .accessibilityIdentifier("transform.result")
                    }
                } else if let failure = preview?.failure {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(failure).font(.system(size: 13, weight: .bold)).foregroundStyle(palette.danger)
                            .frame(minHeight: 18)
                            .accessibilityIdentifier("transform.error")
                        Text(canChoose ? String(localized: "Nothing was pasted or saved. Choose a different transform or cancel.")
                                       : String(localized: "Nothing was pasted or saved."))
                            .foregroundStyle(.secondary)
                            .frame(minHeight: 18)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(13)
                    .transformSurface(.group, radius: 9)
                } else {
                    ProgressView().controlSize(.small).accessibilityLabel("Preparing result")
                }
            }
            .font(.system(size: 12))
        }

        @ViewBuilder private func consequence(_ output: String) -> some View {
            if confirming {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle").font(.system(size: 13)).frame(width: 15)
                        .foregroundStyle(.orange).accessibilityHidden(true)
                    Text(TransformNotice.replacement.text(for: output))
                        .lineSpacing(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("transform.note")
                }
                .padding(10).background(.orange.opacity(0.13), in: RoundedRectangle(cornerRadius: 7))
            } else {
                Text(pane.allowsReplacement ? notice(for: output).text(for: output)
                     : String(localized: "Using this result leaves the original file unchanged."))
                    .foregroundStyle(.secondary).lineSpacing(3)
                    .accessibilityIdentifier("transform.note")
            }
        }

        @ViewBuilder private func settingsLink(_ title: String) -> some View {
            if let open = pane.onOpenSettings {
                Button(title) {
                    guard !submitted, !confirming else { return }
                    submitted = true
                    rendered = nil
                    open(.transformFormat)
                }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(palette.link)
                .fixedSize()
                .accessibilityIdentifier("transform.settings")
            }
        }

        private func resultLabel(for output: String) -> String {
            if color { return options.colorFormat.rawValue }
            return terminal ? lineCountLabel(output) : String(localized: "Plain text")
        }

        private func notice(for output: String) -> TransformNotice {
            if pane.original.utf8.elementsEqual(output.utf8) { return .unchanged }
            return terminal ? .terminal(canPaste: pane.canPaste) : .result
        }

        private func cancel() {
            guard !submitted else { return }
            submitted = true
            comparison = nil
            rendered = nil
            pane.onCancel()
        }

        private var footer: some View {
            SplitRow {
                HStack(spacing: 8) { otherTransforms }
                HStack(spacing: 8) { footerButtons }
            }
            .padding(.horizontal, 15).padding(.vertical, 12).frame(minHeight: 54)
            .transformSurface(.group)
        }

        @ViewBuilder private var otherTransforms: some View {
            if !confirming, canChoose, let choose = pane.onChooseTransform {
                Menu {
                    ForEach(pane.alternatives, id: \.id) { item in
                        Button(item.displayTitle) {
                            guard !submitted, !confirming else { return }
                            submitted = true
                            rendered = nil
                            choose(item.id)
                        }
                        .accessibilityIdentifier("transform.choose.\(item.id.rawValue)")
                    }
                } label: {
                    Text("Other transforms…").foregroundStyle(palette.link)
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().tint(palette.link)
                .accessibilityIdentifier("transform.other")
            }
        }

        @ViewBuilder private var footerButtons: some View {
            if !confirming {
                Button("Cancel", action: cancel)
                    .buttonStyle(ReviewButtonStyle())
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("transform.cancel")
            }
            if let output = preview?.output { actions(output) }
        }

        private func isCurrent(_ request: Input, output: String) -> Bool {
            guard !submitted, request == input, rendered?.input == request,
                  let latest = rendered?.output else { return false }
            return latest.utf8.elementsEqual(output.utf8)
        }

        @ViewBuilder private func actions(_ output: String) -> some View {
            let request = input
            let current = TransformReview(original: pane.original, output: output, transform: pane.transform, options: options)
            if confirming {
                Button("Back") { comparison = nil }
                    .buttonStyle(ReviewButtonStyle())
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("transform.back")
                Button("Replace stored item", role: .destructive) {
                    guard pane.allowsReplacement, isCurrent(request, output: output), let current, comparison == current else { return }
                    submitted = true
                    comparison = nil
                    pane.onReplace(output)
                }
                .buttonStyle(ReviewButtonStyle(primary: true))
                .accessibilityIdentifier("transform.confirm")
            } else {
                if pane.allowsReplacement && (terminal || current != nil) {
                    Button(terminal ? String(localized: "Replace stored item…") : String(localized: "Replace item…")) {
                        guard !confirming, isCurrent(request, output: output) else { return }
                        comparison = current
                    }
                    .buttonStyle(ReviewButtonStyle())
                    .overlay {
                        if terminal && current != nil {
                            RoundedRectangle(cornerRadius: 6).strokeBorder(Color.accentColor.opacity(0.45))
                                .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 6))
                                .allowsHitTesting(false)
                        }
                    }
                    .disabled(current == nil)
                    .accessibilityIdentifier("transform.replace")
                }
                Button(pane.canPaste ? String(localized: "Paste result") : String(localized: "Copy result")) {
                    guard !confirming, isCurrent(request, output: output) else { return }
                    submitted = true
                    pane.onUse(output, request.options)
                }
                .buttonStyle(ReviewButtonStyle(primary: true))
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("transform.use")
            }
        }
    }
}
