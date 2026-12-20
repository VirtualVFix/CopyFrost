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

    var body: some View {
        if detected || masked {
            HStack(spacing: 9) {
                Image(systemName: detected ? "record.circle" : "eye.slash")
                    .foregroundStyle(detected ? Color.red : Color.accentColor)
                    .accessibilityHidden(true)
                if compact {
                    VStack(alignment: .leading, spacing: 2) { title; detail }
                } else {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 10) { title; detail }.fixedSize()
                        VStack(alignment: .leading, spacing: 2) { title; detail }
                    }
                }
                Spacer(minLength: 0)
                if let onSettings {
                    Button(action: onSettings) { Image(systemName: "gearshape") }
                        .buttonStyle(ReviewIconStyle(size: 23))
                        .help("Screen recording settings")
                        .accessibilityLabel("Screen recording settings")
                        .accessibilityIdentifier("recording.settings")
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .frame(minHeight: 39)
            .background((detected ? Color.orange : Color.accentColor).opacity(0.10),
                        in: RoundedRectangle(cornerRadius: compact ? 7 : 0))
        }
    }

    private var title: some View {
        Text(detected ? "Screen recording detected" : "Records are masked")
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(detected ? Color.orange : Color.accentColor)
            .accessibilityIdentifier(detected ? "recording.warning" : "recording.masked")
    }

    @ViewBuilder private var detail: some View {
        if detected && masked {
            Text("Records are masked. Reveal one at a time.")
                .font(.system(size: 11)).foregroundStyle(.secondary)
                .accessibilityIdentifier("recording.masked")
        } else {
            Text(masked ? "A camera can see what you reveal." : "Check the recorder’s preview.")
                .font(.system(size: 11)).foregroundStyle(.secondary)
        }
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
    var onOpen: ((UserNotice) -> Void)? = nil
    let onAction: (NoticeAction, UserNotice) -> Void
    @State private var reviewing = false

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
                Image(systemName: item.iconName)
                    .foregroundStyle(item.accent)
                    .frame(width: 26, height: 26)
                    .background(item.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 6))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: item.title).font(.system(size: 12, weight: .medium)).lineLimit(2)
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
                    .foregroundStyle(Color.accentColor)
                    .frame(minHeight: 25).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("notices.review")
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(item.accent.opacity(0.08))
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
            if let window { ScreenCaptureExclusion.apply(to: window) }
        }
    }

    func makeNSView(context: Context) -> Attachment { Attachment() }
    func updateNSView(_ nsView: Attachment, context: Context) {}
}
#endif
