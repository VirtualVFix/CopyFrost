// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import CopyNestCore

struct RecordingWarning: View {
    let detected: Bool
    let masked: Bool

    var body: some View {
        if detected || masked {
            HStack(spacing: 9) {
                Image(systemName: detected ? "record.circle" : "eye.slash")
                    .foregroundStyle(detected ? Color.red : Color.accentColor)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    if detected {
                        Text("Screen recording detected")
                            .foregroundStyle(Color.orange)
                            .font(.system(size: 12, weight: .semibold))
                            .accessibilityLabel("Screen recording detected. Some recorders may still show this window.")
                            .accessibilityIdentifier("recording.warning")
                    }
                    if masked {
                        Text("Records are masked")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(detected ? Color.primary : Color.accentColor)
                            .accessibilityIdentifier("recording.masked")
                    }
                    Text(masked ? "Reveal one item at a time. A recorder may see it."
                                : "Some recorders may still show this window.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background((detected ? Color.orange : Color.accentColor).opacity(0.10),
                        in: RoundedRectangle(cornerRadius: 7))
        }
    }
}

extension UserNotice {
    /// Sanitize the message and action titles together. Callbacks still refer to the original notice.
    var concealedPresentation: UserNotice {
        let safe: Detail
        switch detail {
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

    var body: some View {
        if let leading = issues.first {
            HStack(spacing: 8) {
                Label(leading.notice.title, systemImage: leading.notice.iconName)
                    .foregroundStyle(leading.notice.accent)
                    .font(.callout.weight(.medium))
                    .lineLimit(2)
                Spacer(minLength: 0)
                Button(issues.count == 1 ? "Review" : "Review all (\(issues.count))") {
                    onOpen?(leading.notice)
                    reviewing = true
                }
                .controlSize(.small)
            }
            .padding(8)
            .background(leading.notice.accent.opacity(0.08))
            .onAppear { if focusedID != nil { reviewing = true } }
            .onChange(of: focusedID) { _, id in if id != nil { reviewing = true } }
            .sheet(isPresented: $reviewing) {
                VStack {
                    HStack {
                        Text("Notices").font(.headline)
                        Spacer()
                        Button("Done") { reviewing = false }.keyboardShortcut(.cancelAction)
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
