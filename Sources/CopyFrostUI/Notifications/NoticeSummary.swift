// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import CopyFrostCore

struct RecordingWarning: View {
    let detected: Bool
    let masked: Bool
    var compact = false
    var onSettings: (() -> Void)? = nil
    var onMaskingOff: (() -> Void)? = nil
    /// The Quick strip has margins of its own.
    var strip = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.paperNestPalette) private var palette

    var body: some View {
        // The menu's switch and status line already say that records are masked.
        if compact {
            if detected { status }
        } else if detected || masked {
            VStack(spacing: 8) {
                if detected { status }
                if masked { maskedBanner }
            }
            .padding(.horizontal, strip ? 0 : 12)
            .padding(.top, strip ? 0 : 8)
        }
    }

    private var status: some View {
        NoticeCard(tone: .caution, compact: compact, quiet: compact, topIcon: !compact) {
            NoticeText(quiet: compact) {
                Text("Screen recording detected")
                    .foregroundStyle(compact ? NoticeTone.warning(scheme) : Color.primary)
                    .accessibilityIdentifier("recording.warning")
            } detail: {
                detail
            }
        } actions: {
            if let onSettings { settings(onSettings) }
        }
    }

    /// The menu has room for an icon only. The panel names where the link leads.
    @ViewBuilder private func settings(_ action: @escaping () -> Void) -> some View {
        Group {
            if compact {
                Button(action: action) { Image(systemName: "gearshape") }
                    .buttonStyle(ReviewIconStyle(size: 23))
            } else {
                Button("Privacy", action: action)
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(palette.link)
                    .fixedSize()
            }
        }
        .help("Screen recording settings")
        .accessibilityLabel("Screen recording settings")
        .accessibilityIdentifier("recording.settings")
    }

    private var maskedBanner: some View {
        NoticeCard(tone: .info, symbol: "eye.slash", topIcon: true) {
            NoticeText {
                Text("Records masked").accessibilityIdentifier("recording.masked")
            } detail: {
                Text("Reveal one record to inspect it. Export stays off until masking is off.")
            }
        } actions: {
            if let onMaskingOff {
                Button("Masking off", action: onMaskingOff)
                    .buttonStyle(ReviewButtonStyle.notice())
                    .fixedSize()
                    .accessibilityIdentifier("recording.maskingOff")
            }
        }
    }

    @ViewBuilder private var detail: some View {
        if compact && masked {
            Text("Reveal one item at a time.").accessibilityIdentifier("recording.masked")
        } else {
            Text("Check your recorder’s preview.")
        }
    }
}

extension HistoryPanelViewModel {
    /// The panel only asks. The app owns the recording policy and applies it.
    func turnOffMasking() {
        guard isMaskedForRecording, !isLocked, !isPanelHidden, !isAuthenticating else { return }
        onTurnOffMasking?()
    }
}

extension UserNotice {
    /// Sanitize the message and action titles together. Callbacks still refer to the original notice.
    var concealedPresentation: UserNotice {
        let safe: Detail
        switch detail {
        case .oversizedWatchedImage(let bytes): safe = .oversizedWatchedImage(limitBytes: bytes)
        case .oversizedImage(let bytes, _): safe = .oversizedImage(limitBytes: bytes, sourceApp: nil)
        case .oversizedText(let bytes, _): safe = .oversizedText(limitBytes: bytes, sourceApp: nil)
        case .captureFailed(let reason, _): safe = .captureFailed(reason: reason, sourceApp: nil)
        case .watchedFolderAccessLost(let id, _):
            let folder = String(localized: "this folder", comment: "Stands where a notice would name the watched folder")
            safe = .watchedFolderAccessLost(folderID: id, folderDisplayName: folder)
        default: return self
        }
        return UserNotice(kind: kind, detail: safe, count: count)
    }
}

struct NoticeSummary: View {
    let entries: [NoticeEntry]
    let concealed: Bool
    var focusedID: String? = nil
    /// The menu's notices are boxes. History keeps a flat band.
    var boxed = false
    var onOpen: ((UserNotice) -> Void)? = nil
    let onAction: (NoticeAction, UserNotice) -> Void
    @State private var reviewing = false
    @Environment(\.paperNestPalette) private var palette

    nonisolated static func unresolved(_ entries: [NoticeEntry]) -> [NoticeEntry] {
        var seen = Set<String>()
        return entries.filter { $0.state != .closed && seen.insert($0.id).inserted }
    }

    private var issues: [NoticeEntry] { Self.unresolved(entries) }

    static func summary(_ entries: [NoticeEntry]) -> String {
        let open = unresolved(entries)
        let count = open.count
        let needed = open.filter { $0.notice.severity == .permission }.count
        let advisory = count - needed
        var parts = [count == 1 ? String(localized: "1 unresolved alert")
                        : String(localized: "\(count) unresolved alerts")]
        if needed > 0 {
            parts.append(needed == 1 ? String(localized: "1 needs attention")
                            : String(localized: "\(needed) need attention"))
        }
        if advisory > 0 {
            parts.append(advisory == 1 ? String(localized: "1 advisory") : String(localized: "\(advisory) advisories"))
        }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        if let leading = issues.first(where: { $0.notice.severity == .permission }) ?? issues.first {
            let item = concealed ? leading.notice.concealedPresentation : leading.notice
            HStack(spacing: boxed ? 8 : 9) {
                Image(systemName: item.bannerIconName)
                    .foregroundStyle(item.severity == .permission ? palette.danger : item.accent)
                    .frame(width: 24, height: 24)
                    .background(palette.subtle, in: RoundedRectangle(cornerRadius: 7))
                    .accessibilityHidden(true)
                if boxed {
                    // The link shares the title's line, so the summary gets the full width.
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 4) {
                            title(item).frame(maxWidth: .infinity, alignment: .leading)
                            review(leading.notice)
                        }
                        summaryLine
                    }
                } else {
                    VStack(alignment: .leading, spacing: 3) {
                        title(item)
                        summaryLine
                    }
                    Spacer(minLength: 0)
                    review(leading.notice)
                }
            }
            .padding(.horizontal, boxed ? 9 : 12).padding(.vertical, boxed ? 6 : 8)
            .background {
                if boxed {
                    let shape = RoundedRectangle(cornerRadius: 11)
                    let tint = item.severity == .permission
                        ? Color(.sRGB, red: 1, green: 103/255, blue: 82/255) : item.accent
                    shape.fill(tint.opacity(0.08)).overlay { shape.strokeBorder(palette.edge) }
                } else {
                    item.accent.opacity(0.08)
                }
            }
            .onAppear { if focusedID != nil { reviewing = true } }
            .onChange(of: focusedID) { _, id in if id != nil { reviewing = true } }
            .sheet(isPresented: $reviewing) {
                VStack {
                    HStack {
                        Text("Notices").font(.headline)
                        Spacer()
                        Button("Done") { reviewing = false }.keyboardShortcut(.cancelAction)
                            .accessibilityIdentifier("notices.done")
                    }
                    ScrollViewReader { reader in
                        ScrollView {
                            VStack(spacing: 6) {
                                ForEach(issues) { entry in
                                    UserNoticeView(notice: concealed ? entry.notice.concealedPresentation : entry.notice,
                                                   state: entry.state) { action, _ in
                                        onAction(action, entry.notice)
                                    }
                                    .id(entry.id)
                                    HistoryRule()
                                }
                            }
                        }
                        .onAppear { if let focusedID { reader.scrollTo(focusedID) } }
                    }
                }
                .padding()
                .frame(width: 440, height: 360)
                .background(ProtectedWindowAttachment())
            }
        }
    }

    private func title(_ item: UserNotice) -> some View {
        Text(verbatim: item.title).font(.system(size: 12.5, weight: .semibold)).lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("notices.title")
    }

    private var summaryLine: some View {
        let summary = Self.summary(issues)
        // A line ends between two counts, never between a number and its word.
        let parts = summary.components(separatedBy: " · ").map { $0.replacingOccurrences(of: " ", with: "\u{a0}") }
        return Text(verbatim: parts.joined(separator: " · ")).font(.system(size: boxed ? 10.5 : 11)).foregroundStyle(palette.dim)
            .accessibilityLabel(summary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(minHeight: boxed ? 14 : nil)
            .accessibilityIdentifier("notices.summary")
    }

    private func review(_ leading: UserNotice) -> some View {
        Button {
            onOpen?(leading)
            reviewing = true
        } label: {
            HStack(spacing: 4) {
                Text(issues.count == 1 ? String(localized: "Review") : String(localized: "Review all"))
                Image(systemName: "chevron.right").font(.system(size: 10))
            }
            .font(.system(size: boxed ? 11.5 : 12, weight: .medium))
            .foregroundStyle(palette.link)
            .padding(.horizontal, boxed ? 6 : 0)
            .frame(minHeight: 25).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("notices.review")
    }
}

struct ProtectedWindowAttachment: NSViewRepresentable {
    final class Attachment: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window { CopyFrostAppearance.prepare(window) }
        }
    }

    func makeNSView(context: Context) -> Attachment { Attachment() }
    func updateNSView(_ nsView: Attachment, context: Context) {}
}
#endif
