// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

public enum CredentialRevealPolicy: String, Codable, Hashable, Sendable, CaseIterable {
    case onceUntilLock, everyTime
}

public enum RecordingMode: String, Sendable, Hashable, CaseIterable {
    case exclude, manualMask, excludeAndMask

    public var requestsExclusion: Bool { self != .manualMask }
    public var supportsMasking: Bool { self != .exclude }
    /// The only mode that depends on seeing a recording, and so on the Screen Recording permission.
    public var masksOnDetection: Bool { self == .excludeAndMask }
}

/// A detection is a warning, not a lock or capture-policy transition.
/// Only combined mode has a temporary override, scoped to one detected session.
public struct RecordingPresentation: Equatable, Sendable {
    public private(set) var isDetected = false
    public private(set) var override: Bool?

    public init() {}

    public mutating func recordDetection(_ active: Bool) {
        guard active != isDetected else { return }
        isDetected = active
        override = nil
    }

    public mutating func resetOverride() { override = nil }

    public func isMasked(_ settings: AppSettings) -> Bool {
        switch settings.recordingMode {
        case .exclude: return false
        case .manualMask: return settings.maskRecords
        case .excludeAndMask: return override ?? isDetected
        }
    }

    public mutating func toggle(_ settings: inout AppSettings) {
        switch settings.recordingMode {
        case .exclude: break
        case .manualMask: settings.maskRecords.toggle()
        case .excludeAndMask: override = !isMasked(settings)
        }
    }
}

/// A proxy keeps a protected reference to a file. The two eligibility rules are independent.
public struct ProxyPolicy: Codable, Hashable, Sendable {
    public static let bytesPerMB = 1_000_000
    public static let supportedMedia: Set<PrimaryType> = [.image, .video, .music]
    public var largeFilesEnabled: Bool
    public var thresholdBytes: Int
    public var mediaTypes: Set<PrimaryType>
    public var removeOnBin: Bool
    public var removeOnDelete: Bool

    public init(largeFilesEnabled: Bool = true, thresholdBytes: Int = 10_000_000,
                mediaTypes: Set<PrimaryType> = ProxyPolicy.supportedMedia, removeOnBin: Bool = false,
                removeOnDelete: Bool = false) {
        self.largeFilesEnabled = largeFilesEnabled
        self.thresholdBytes = thresholdBytes
        self.mediaTypes = mediaTypes
        self.removeOnBin = removeOnBin
        self.removeOnDelete = removeOnDelete
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        largeFilesEnabled = try values.decodeIfPresent(Bool.self, forKey: .largeFilesEnabled) ?? largeFilesEnabled
        thresholdBytes = try values.decodeIfPresent(Int.self, forKey: .thresholdBytes) ?? thresholdBytes
        // An explicitly empty selection is an opt-out, including on profiles predating cleanup.
        mediaTypes = try values.decodeIfPresent(Set<PrimaryType>.self, forKey: .mediaTypes) ?? mediaTypes
        removeOnBin = try values.decodeIfPresent(Bool.self, forKey: .removeOnBin) ?? removeOnBin
        removeOnDelete = try values.decodeIfPresent(Bool.self, forKey: .removeOnDelete) ?? removeOnDelete
    }

    var isValid: Bool {
        thresholdBytes > 0 && mediaTypes.isSubset(of: Self.supportedMedia)
    }

    func usesProxy(for type: PrimaryType, size: Int) -> Bool {
        mediaTypes.contains(type) || matchesSize(size)
    }

    func matchesSize(_ size: Int) -> Bool {
        largeFilesEnabled && size >= thresholdBytes
    }
}

public extension AppSettings {
    /// Preserve the original maskWhileRecording key when reading or downgrading an existing profile.
    var recordingMode: RecordingMode {
        get { manualMaskingEnabled ? .manualMask : maskWhileRecording ? .excludeAndMask : .exclude }
        set {
            guard newValue != recordingMode else { return }
            manualMaskingEnabled = newValue == .manualMask
            maskWhileRecording = newValue == .excludeAndMask
            maskRecords = newValue == .manualMask
        }
    }
}
