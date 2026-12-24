// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import CopyNestCore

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
        HStack(spacing: 9) {
            HStack(alignment: .top, spacing: 9) {
                NoticeIcon(tone: .caution)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Screen recording detected")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(compact ? NoticeTone.warning(scheme) : Color.primary)
                        .accessibilityIdentifier("recording.warning")
                    detail
                }
            }
            Spacer(minLength: 0)
            if let onSettings { settings(onSettings) }
        }
        .padding(9)
        .frame(minHeight: compact ? nil : HistoryNoticeLayout.height)
        .modifier(NoticeCallout(tone: .caution))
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
        HStack(spacing: 9) {
            HStack(alignment: .top, spacing: 9) {
                NoticeIcon(tone: .info, symbol: "eye.slash")
                VStack(alignment: .leading, spacing: 3) {
                    Text("Records masked")
                        .font(.system(size: 12, weight: .semibold))
                        .accessibilityIdentifier("recording.masked")
                    Text("Reveal one record to inspect it. Export stays off until masking is off.")
                        .font(.system(size: 11.5)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            if let onMaskingOff {
                Button("Masking off", action: onMaskingOff)
                    .buttonStyle(ReviewButtonStyle(compact: true))
                    .fixedSize()
                    .accessibilityIdentifier("recording.maskingOff")
            }
        }
        .padding(9)
        .frame(minHeight: HistoryNoticeLayout.height)
        .modifier(NoticeCallout(tone: .info))
    }

    @ViewBuilder private var detail: some View {
        if compact && masked {
            Text("Reveal one item at a time.")
                .font(.system(size: 11.5)).foregroundStyle(.secondary)
                .accessibilityIdentifier("recording.masked")
        } else {
            Text("Check your recorder’s preview.")
                .font(.system(size: 11.5)).foregroundStyle(.secondary)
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
            safe = .watchedFolderAccessLost(folderID: id, folderDisplayName: "this folder")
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
        var parts = ["\(count) unresolved " + (count == 1 ? "alert" : "alerts")]
        if needed > 0 { parts.append("\(needed) need" + (needed == 1 ? "s" : "") + " attention") }
        if advisory > 0 { parts.append("\(advisory) " + (advisory == 1 ? "advisory" : "advisories")) }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        if let leading = issues.first(where: { $0.notice.severity == .permission }) ?? issues.first {
            let item = concealed ? leading.notice.concealedPresentation : leading.notice
            HStack(spacing: 9) {
                Image(systemName: item.bannerIconName)
                    .foregroundStyle(item.severity == .permission ? palette.danger : item.accent)
                    .frame(width: 24, height: 24)
                    .background(palette.subtle, in: RoundedRectangle(cornerRadius: 7))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: item.title).font(.system(size: 12.5, weight: .semibold)).lineLimit(2)
                        .accessibilityIdentifier("notices.title")
                    Text(verbatim: Self.summary(issues)).font(.system(size: 11)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("notices.summary")
                }
                Spacer(minLength: 0)
                Button {
                    onOpen?(leading.notice)
                    reviewing = true
                } label: {
                    HStack(spacing: 4) {
                        Text(issues.count == 1 ? "Review" : "Review all")
                        Image(systemName: "chevron.right").font(.system(size: 10))
                    }
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(palette.link)
                    .frame(minHeight: 25).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("notices.review")
            }
            .padding(.horizontal, boxed ? 8 : 12).padding(.vertical, 8)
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
                                    Divider()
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
