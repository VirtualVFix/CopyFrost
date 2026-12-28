// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import SwiftUI
import CopyFrostCore

/// Draws the content at its own size and scales the picture to the room it gets.
struct ScaledSample<Content: View>: View {
    let canvas: CGSize
    @ViewBuilder let content: Content

    var body: some View {
        GeometryReader { area in
            content
                .frame(width: canvas.width, height: canvas.height, alignment: .top)
                .scaleEffect(min(area.size.width / canvas.width, area.size.height / canvas.height))
                .frame(width: area.size.width, height: area.size.height)
        }
    }
}

/// The sample on its blue ground, at the design's proportions.
struct SetupPreviewFrame<Sample: View>: View {
    static var size: CGSize { CGSize(width: 440, height: 318) }

    let title: String
    var inset: CGFloat = 18
    let enlarge: () -> Void
    @ViewBuilder let sample: Sample

    var body: some View {
        Color.clear
            .overlay { sample.padding(.horizontal, inset).padding(.vertical, 15) }
            .samplePreviewGround(label: String(localized: "Enlarge \(title)"), identifier: "setup.preview.enlarge", enlarge: enlarge)
            .aspectRatio(Self.size.width / Self.size.height, contentMode: .fit)
            .frame(maxWidth: Self.size.width)
    }
}

struct SetupEnlargedPreview<Sample: View>: View {
    var note = String(localized: "Preview of the current selection. Changes are applied only after review.")
    let close: () -> Void
    @ViewBuilder let sample: Sample
    @Environment(\.paperNestPalette) private var palette

    /// The large view at its own size, or what a small screen has room for.
    nonisolated static func size(in screen: CGSize) -> CGSize {
        let room = CGSize(width: max(1, screen.width - 100), height: max(1, screen.height - 190))
        let full = SetupSampleWindow.size
        let scale = min(1, room.width / full.width, room.height / full.height)
        return CGSize(width: full.width * scale, height: full.height * scale)
    }

    var body: some View {
        let size = Self.size(in: NSScreen.main?.visibleFrame.size ?? CGSize(width: 1024, height: 700))
        VStack(alignment: .leading, spacing: 5) {
            Text("Your current choices").font(.system(size: 16, weight: .semibold)).accessibilityAddTraits(.isHeader)
            Text(note)
                .font(.system(size: 12)).foregroundStyle(palette.dim)
            sample.frame(width: size.width, height: size.height).padding(.vertical, 9)
            HStack {
                Spacer()
                Button("Done", action: close).buttonStyle(ReviewButtonStyle(primary: true))
                    .keyboardShortcut(.defaultAction).accessibilityIdentifier("setup.preview.done")
            }
        }
        .padding(18)
        .onExitCommand(perform: close)
        .background(ProtectedWindowAttachment())
        .background { PaperNestFill(role: \.plate) }
    }
}

/// What the privacy sample shows for the chosen settings. Nothing here reads History or a recording.
struct SetupPrivacySample: Equatable {
    struct Message: Equatable {
        let title: String
        let detail: String
        let symbol: String
        var warning = false
    }

    let afterLock: Bool
    let locked: Bool
    let masked: Bool
    let message: Message

    init(_ settings: AppSettings, afterLock: Bool, recording: Bool) {
        let detected = recording && !afterLock
        let manual = settings.recordingMode == .manualMask && settings.maskRecords
        self.afterLock = afterLock
        locked = afterLock && settings.lockOnScreenLock
        masked = manual || settings.recordingMode == .excludeAndMask && detected
        if afterLock {
            message = Message(title: String(localized: "You’re back on your Mac"),
                              detail: String(localized: "A screen lock alone leaves CopyFrost unlocked."),
                              symbol: "lock.open")
        } else if detected {
            let detail = switch settings.recordingMode {
            case .excludeAndMask: String(localized: "Masking is on. Compatible recorders omit this window.")
            case .exclude: String(localized: "Compatible recorders omit this window. Check the recording.")
            case .manualMask: manual ? String(localized: "Manual masking is on.")
                : String(localized: "Manual masking is off. Items stay visible.")
            }
            message = Message(title: String(localized: "Screen recording detected"), detail: detail,
                              symbol: "exclamationmark.triangle", warning: true)
        } else {
            message = Message(title: masked ? String(localized: "Manual masking is on") : String(localized: "No recording detected"),
                              detail: masked ? String(localized: "Reveal one record at a time.") : String(localized: "History stays visible."),
                              symbol: "checkmark.shield")
        }
    }

    var title: String {
        afterLock ? String(localized: "After Mac unlock")
            : masked ? String(localized: "Masked preview") : String(localized: "Privacy preview")
    }
}

/// The capture and privacy samples: one plain window with five fixed records and no actions.
struct SetupSampleWindow: View {
    nonisolated static let size = CGSize(width: 778, height: 557)

    let snapshot: SetupSnapshot
    let status: SetupStatus
    /// `nil` draws the capture sample.
    let privacy: SetupPrivacySample?
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        SampleWindowContent(snapshot: snapshot, status: status, privacy: privacy)
            .frame(width: Self.size.width, height: Self.size.height)
            .sampleWindow(artwork: false)
            .allowsHitTesting(false)
            .accessibilityElement(children: .contain)
            // The draft's appearance shows here first, so System needs the desktop's scheme, not the window's.
            .paperNestAppearance(snapshot.settings.appAppearance)
            .environment(\.colorScheme, CopyFrostAppearance.shared.systemScheme ?? scheme)
    }

    struct Record: Identifiable, Equatable {
        /// English in every language, so it can identify the record.
        let id: String
        let name: String
        let type: PrimaryType
        let detail: String
        var included = true
    }

    nonisolated static func records(_ snapshot: SetupSnapshot) -> [Record] {
        let settings = snapshot.settings
        let movieBytes = 126_000_000, audioSeconds = 8
        let proxy = settings.proxyPolicy.largeFilesEnabled && settings.proxyPolicy.thresholdBytes <= movieBytes
        let time = settings.categoryTTLs[.credential] ?? .minutes(10)
        let movie: [String] = [String(localized: "Video"), proxy ? String(localized: "Proxy") : String(localized: "Full copy"),
                               ByteCountFormatter.string(fromByteCount: Int64(movieBytes), countStyle: .decimal)]
        let audio: [String] = [String(localized: "Audio"), String(localized: "\(audioSeconds) sec")]
        let secret: [String] = [String(localized: "Secret"),
                                time == .forever ? String(localized: "Never expires") : time.selectionTitle]
        return [
            Record(id: "Review notes", name: String(localized: "Review notes", comment: "Made-up sample record in Setup"),
                   type: .text, detail: String(localized: "Text")),
            Record(id: "Evening sail.jpg",
                   name: String(localized: "Evening sail.jpg", comment: "Made-up sample record in Setup"),
                   type: .image, detail: String(localized: "Image"),
                   included: snapshot.keepsMedia(\.captureClipboardImages)),
            Record(id: "Harbor cut.mp4",
                   name: String(localized: "Harbor cut.mp4", comment: "Made-up sample record in Setup"),
                   type: .video, detail: movie.joined(separator: " · "),
                   included: snapshot.keepsMedia(\.captureVideo)),
            Record(id: "Low Tide.wav", name: String(localized: "Low Tide.wav", comment: "Made-up sample record in Setup"),
                   type: .music, detail: audio.joined(separator: " · "),
                   included: snapshot.keepsMedia(\.captureAudio)),
            Record(id: "Protected item", name: String(localized: "Protected item"), type: .credential,
                   detail: secret.joined(separator: " · "))
        ]
    }

    nonisolated static func captureFooter(_ settings: AppSettings) -> String {
        settings.proxyPolicy.largeFilesEnabled ? String(localized: "Proxies from \(settings.proxyPolicy.sizeLabel)")
            : String(localized: "Full file copies")
    }
}

extension View {
    /// The plate, edge and shadow of a sample window.
    func sampleWindow(artwork: Bool = true) -> some View {
        background { WindowPlate(artwork: artwork) }
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay { PaperNestOutline(radius: 12) }
            .shadow(color: Color(.sRGB, red: 6/255, green: 23/255, blue: 51/255).opacity(0.23), radius: 13, y: 8)
    }
}

private struct PaperNestOutline: View {
    let radius: CGFloat
    @Environment(\.paperNestPalette) private var palette

    var body: some View { RoundedRectangle(cornerRadius: radius).strokeBorder(palette.edge) }
}

/// The title bar of a sample window, with its three window buttons.
struct SampleTitleBar: View {
    let title: String
    var height: CGFloat = 41
    var inset: CGFloat = 14
    @Environment(\.paperNestPalette) private var palette

    var body: some View {
        HStack(spacing: 8) {
            ForEach([0xff5f57, 0xc6c7cc, 0x28c840] as [UInt32], id: \.self) { color in
                Circle().fill(Color(.sRGB, red: Double(color >> 16) / 255, green: Double((color >> 8) & 255) / 255,
                                    blue: Double(color & 255) / 255))
                    .frame(width: 12, height: 12)
            }
            Spacer()
        }
        .padding(.horizontal, inset).accessibilityHidden(true)
        .overlay { Text(title).font(.system(size: 13, weight: .semibold)) }
        .frame(height: height)
        .background(palette.chrome)
        .overlay(alignment: .bottom) { palette.edge.frame(height: 1) }
    }
}

private func sampleColor(_ value: UInt32) -> Color {
    Color(.sRGB, red: Double(value >> 16) / 255, green: Double((value >> 8) & 255) / 255,
          blue: Double(value & 255) / 255)
}

/// The colored note above the sample's rows. It keeps every line of its text when the window is full.
struct SampleCallout: View {
    let message: SetupPrivacySample.Message
    @Environment(\.paperNestPalette) private var palette
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 11)
        let fill = message.warning ? sampleColor(0xe8a225).opacity(0.08)
            : Color.accentColor.opacity(scheme == .dark ? 0.208 : 0.086)
        let edge = message.warning ? sampleColor(0xdf961f).opacity(0.26) : Color.accentColor.opacity(0.2)
        HStack(spacing: 9) {
            Image(systemName: message.symbol).font(.system(size: 18))
                .foregroundStyle(message.warning ? sampleColor(scheme == .dark ? 0xf0b34a : 0xb56f0c) : palette.link)
                .frame(width: 21)
            VStack(alignment: .leading, spacing: 2) {
                Text(message.title).font(.system(size: 17, weight: .semibold)).frame(minHeight: 23)
                Text(message.detail).font(.system(size: 15)).lineSpacing(2.7).foregroundStyle(palette.dim)
                    .frame(minHeight: 20.5)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12).background(fill, in: shape).overlay { shape.strokeBorder(edge) }
        .accessibilityElement(children: .contain)
    }
}

private struct SampleWindowContent: View {
    let snapshot: SetupSnapshot
    let status: SetupStatus
    let privacy: SetupPrivacySample?
    @Environment(\.paperNestPalette) private var palette
    @Environment(\.colorScheme) private var scheme

    private var settings: AppSettings { snapshot.settings }

    var body: some View {
        VStack(spacing: 0) {
            titleBar
            if privacy?.locked == true {
                locked
            } else {
                state
                message
                ForEach(SetupSampleWindow.records(snapshot)) { row($0) }
                footer
            }
        }
    }

    private var titleBar: some View {
        SampleTitleBar(title: String(localized: "History") + " · " +
            (privacy == nil ? String(localized: "Capture preview") : String(localized: "Privacy preview")))
    }

    private var line: some View { palette.edge.frame(height: 1) }

    private var state: some View {
        HStack(spacing: 12) {
            Image(systemName: privacy == nil ? "clipboard" : "checkmark.shield")
                .font(.system(size: 17)).foregroundStyle(palette.link).frame(width: 20)
            Text(privacy == nil ? String(localized: "Sample copies")
                    : privacy?.afterLock == true ? String(localized: "After Mac unlock") : String(localized: "Privacy preview"))
                .fontWeight(.semibold)
            Spacer()
            Text(privacy == nil ? String(localized: "\(settings.maxItems) unpinned + pins") : String(localized: "Sample items"))
        }
        .font(.system(size: 16)).padding(.horizontal, 19).frame(height: 55)
    }

    private var message: some View {
        SampleCallout(message: privacy?.message ?? .init(title: status.captureTitle, detail: status.captureNote,
                                                         symbol: status.paused ? "pause.circle" : "clipboard"))
            .padding(.init(top: 3, leading: 18, bottom: 12, trailing: 18))
    }

    private func row(_ record: SetupSampleWindow.Record) -> some View {
        let masked = privacy?.masked == true
        return HStack(spacing: 12) {
            tile(record, masked: masked)
            VStack(alignment: .leading, spacing: 2) {
                Text(masked ? "••••••••••" : record.name).font(.system(size: 17, weight: .semibold))
                    .frame(minHeight: 23)
                Text(masked ? String(localized: "Masked record") : record.detail).font(.system(size: 15)).foregroundStyle(palette.dim)
                    .frame(minHeight: 20.5)
            }
            Spacer(minLength: 4)
            if privacy == nil {
                badge(record.included)
            } else if masked || record.type == .credential {
                Image(systemName: masked ? "eye" : "lock").font(.system(size: 14)).accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 19).frame(maxHeight: .infinity)
        .overlay(alignment: .top) { line }
        .accessibilityElement(children: .combine)
    }

    /// A masked record gets the same grey tile whatever it holds.
    @ViewBuilder private func tile(_ record: SetupSampleWindow.Record, masked: Bool) -> some View {
        if masked {
            symbolTile("eye.slash", 0x727780)
        } else {
            switch record.type {
            case .credential: symbolTile("lock", 0xdc5757)
            case .image, .video:
                SampleArtwork(movie: record.type == .video, size: CGSize(width: 36, height: 36))
                    .clipShape(RoundedRectangle(cornerRadius: 9)).accessibilityHidden(true)
            default: ClipCategoryChip(type: record.type, size: 36)
            }
        }
    }

    private func symbolTile(_ symbol: String, _ color: UInt32, size: CGFloat = 36) -> some View {
        Image(systemName: symbol).font(.system(size: size * 0.49, weight: .medium)).foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(sampleColor(color), in: RoundedRectangle(cornerRadius: size / 4))
            .accessibilityHidden(true)
    }

    private func badge(_ included: Bool) -> some View {
        Text(included ? String(localized: "sample.included", defaultValue: "Included", comment: "Badge of a sample copy that History keeps, the other one is Skipped")
             : String(localized: "Skipped")).font(.system(size: 14, weight: .medium))
            .foregroundStyle(included ? palette.link : palette.dim)
            .padding(.horizontal, 9).padding(.vertical, 4)
            .background(included ? Color.accentColor.opacity(scheme == .dark ? 0.208 : 0.086) : palette.subtle,
                        in: RoundedRectangle(cornerRadius: 6))
    }

    private var footer: some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark.shield").font(.system(size: 17)).frame(width: 20).accessibilityHidden(true)
            if privacy == nil {
                Text(SetupSampleWindow.captureFooter(settings))
                Spacer()
                button(settings.pastes(allowed: status.canPaste) ? String(localized: "Paste") : String(localized: "Copy"),
                       size: 14, height: 31, width: 95)
            } else {
                Text(!settings.requireTouchIDForCredentials ? String(localized: "Reveal without verification") :
                        settings.credentialRevealPolicy == .everyTime ? String(localized: "Verify every reveal")
                        : String(localized: "Verify once after unlocking"))
                Spacer()
                Text(settings.lockOnScreenLock ? String(localized: "Locks with macOS") : String(localized: "Separate lock"))
            }
        }
        .font(.system(size: 16)).foregroundStyle(palette.dim)
        .padding(.horizontal, 19).frame(height: 55)
        .overlay(alignment: .top) { line }
        .accessibilityElement(children: .combine)
    }

    private var locked: some View {
        VStack(spacing: 15) {
            symbolTile("lock", 0x1780e2, size: 58)
            Text("CopyFrost is locked").font(.system(size: 25, weight: .bold))
            Text("You unlocked your Mac. Unlock CopyFrost separately to see your saved items.")
                .font(.system(size: 17)).foregroundStyle(palette.dim).multilineTextAlignment(.center)
                .frame(maxWidth: 390)
            button(String(localized: "Unlock CopyFrost"), size: 16, height: 38, width: 148).accessibilityHidden(true)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Drawn like the real button. It has no action, so the sample can never ask for authentication.
    private func button(_ title: String, size: CGFloat, height: CGFloat, width: CGFloat) -> some View {
        Text(title).font(.system(size: size, weight: .medium)).foregroundStyle(.white)
            .padding(.horizontal, 12).frame(minWidth: width, minHeight: height)
            .background(LinearGradient(colors: ReviewButtonStyle.primaryColors(scheme), startPoint: .top, endPoint: .bottom),
                        in: RoundedRectangle(cornerRadius: 7))
    }
}

extension ProxyPolicy {
    var sizeLabel: String { ByteCountFormatter.string(fromByteCount: Int64(thresholdBytes), countStyle: .decimal) }
}
#endif
