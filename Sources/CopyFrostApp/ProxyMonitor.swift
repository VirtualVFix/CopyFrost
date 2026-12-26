// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import Combine
import SwiftUI
import CopyFrostCore
import CopyFrostUI

/// Keep descriptors for a bounded set of originals. A missing path is never a delete event.
/// Active observations survive rescans, so a short visit to the Bin is distinct from a stale URL.
private actor OriginalFiles {
    struct Watch {
        let reference: FileReference
        let observation: FileObservation
        var state: FileAvailability
    }

    private var watches: [UUID: Watch] = [:]
    private let limit = 48
    private var cursor = 0

    func close() {
        for entry in watches.values { entry.observation.close() }
        watches.removeAll()
    }

    func scan(query: HistoryQuery, store: ClipStore, policy: ProxyPolicy,
              valid: @escaping @Sendable () -> Bool) async throws -> Set<UUID> {
        guard valid(), !Task.isCancelled else { return [] }
        let rows = try await query.proxyRows()
        let ids = Set(rows.map(\.id))
        for id in Array(watches.keys) where !ids.contains(id) {
            watches.removeValue(forKey: id)?.observation.close()
        }
        // Avoid retaining a descriptor for every entry in a 5,000-item vault.
        // Entries outside the working set are reconciled in bounded, rotating batches.
        let first = rows.prefix(limit)
        let tail = Array(rows.dropFirst(limit))
        let batch = tail.isEmpty ? [] : (0..<min(32, tail.count)).map { tail[(cursor + $0) % tail.count] }
        cursor = tail.isEmpty ? 0 : (cursor + batch.count) % tail.count
        let held = Set(first.map(\.id))
        for id in Array(watches.keys) where !held.contains(id) {
            watches.removeValue(forKey: id)?.observation.close()
        }
        var changed = Set<UUID>()
        for row in Array(first) + batch {
            guard valid(), !Task.isCancelled else { return changed }
            guard let revision = row.revision, row.isLive(at: Date()), !row.isProtected,
                  let ref = try? await query.fileReference(for: row.id, revision: revision),
                  let previous = row.fileAvailability else { continue }
            guard valid(), !Task.isCancelled else { return changed }
            if watches[row.id]?.reference != ref {
                watches.removeValue(forKey: row.id)?.observation.close()
            }
            let availability: FileAvailability
            var newlyObserved = false
            if var current = watches[row.id] {
                availability = current.observation.poll()
                newlyObserved = current.state != availability
                current.state = availability
                watches[row.id] = current
            } else if held.contains(row.id), let observation = try? FileResolver().observe(ref) {
                availability = observation.poll()
                watches[row.id] = Watch(reference: ref, observation: observation, state: availability)
            } else {
                availability = FileResolver().availability(of: ref)
            }
            guard valid(), !Task.isCancelled else { return changed }
            if availability == .unavailable { watches.removeValue(forKey: row.id)?.observation.close() }
            // Loss of access cannot erase a previously confirmed deletion.
            guard availability != previous, !(previous == .deleted && availability == .unavailable) else { continue }
            let updated: Bool
            if newlyObserved {
                updated = try await store.applyFileEvent(availability, id: row.id, revision: revision,
                                                          policy: policy, ifCurrent: valid)
            } else {
                updated = try await store.setFileAvailability(availability, id: row.id,
                                                              revision: revision, ifCurrent: valid)
            }
            if updated { changed.insert(row.id) }
        }
        return changed
    }
}

@MainActor
final class ProxyMonitor {
    private var observations = OriginalFiles()
    private var job: Task<Void, Never>?
    private var wakeup: Task<Void, Never>?
    private var needsScan = false
    private var epoch = UUID()

    func stop() {
        epoch = UUID()
        wakeup?.cancel()
        job?.cancel()
        job = nil
        wakeup = nil
        needsScan = false
        let retired = observations
        observations = OriginalFiles()
        Task { await retired.close() }
    }

    func reconcile(owner: AppDelegate, restart: Bool = false) {
        if restart { stop() }
        guard !owner.session.isLocked, !owner.recording.isMasked(owner.settings),
              !owner.settings.requireTouchIDOnOpen || (owner.panel?.isVisible == true && owner.panelVM?.isLocked == false),
              let query = owner.historyQuery, let store = owner.store else {
            stop()
            return
        }
        if job != nil { needsScan = true; return }
        wakeup?.cancel()
        let ticket = epoch
        let permit = owner.session.commitPermission()
        let state = observations, policy = owner.settings.proxyPolicy
        job = Task { [weak self, weak owner] in
            let changed = try? await state.scan(query: query, store: store, policy: policy, valid: permit)
            guard let self, ticket == epoch, !Task.isCancelled else { return }
            job = nil
            guard let owner else { stop(); return }
            if let changed, !changed.isEmpty, permit() {
                if let selected = owner.panelVM?.selectedID, changed.contains(selected) {
                    owner.cancelDelivery()
                    owner.endContentPresentation()
                }
                await owner.refreshPanelIfNeeded()
                owner.refreshMenuBarCount()
                owner.scheduleExpiry()
            }
            guard ticket == epoch, !Task.isCancelled else { return }
            if needsScan {
                needsScan = false
                reconcile(owner: owner)
                return
            }
            wakeup = Task { [weak self, weak owner] in
                do { try await Task.sleep(for: .seconds(5)) } catch { return }
                guard let self, let owner, ticket == epoch else { return }
                reconcile(owner: owner)
            }
        }
    }
}

extension AppDelegate {
    func reconcileProxies(restart: Bool = false) {
        if !savingFile { fileMonitor.reconcile(owner: self, restart: restart) }
    }
}
#endif
