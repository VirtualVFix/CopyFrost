// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import CopyNestCore

/// A local gesture avoids creating a drag pasteboard, thumbnail or transferable payload.
@MainActor
final class ClipReorder: ObservableObject {
    @Published private(set) var source: UUID?
    @Published private(set) var target: UUID?
    @Published private(set) var edge = 0
    private var cancelled = false
    private var location: CGPoint?
    private var startingIDs: [UUID] = []

    var dragging: Bool { source != nil }
    private var finishing = false
    var blocksActivation: Bool { dragging || finishing }

    func update(start: CGPoint, location: CGPoint, frames: [UUID: CGRect], ids: [UUID],
                viewport: CGRect, horizontal: Bool) {
        guard !cancelled else { return }
        if source == nil {
            guard let id = frames.first(where: { $0.value.contains(start) })?.key, ids.contains(id) else {
                cancelled = true
                return
            }
            source = id
            startingIDs = ids
        }
        guard ids == startingIDs else { cancel(); return }
        self.location = location
        retarget(frames: frames, viewport: viewport, horizontal: horizontal)
    }

    func retarget(frames: [UUID: CGRect], viewport: CGRect, horizontal: Bool) {
        guard let location, dragging, !cancelled else { return }
        guard viewport.contains(location) else {
            target = nil
            edge = 0
            return
        }
        let coordinate = horizontal ? location.x : location.y
        let minEdge = horizontal ? viewport.minX : viewport.minY
        let maxEdge = horizontal ? viewport.maxX : viewport.maxY
        let direction = coordinate < minEdge + 22 ? -1 : coordinate > maxEdge - 22 ? 1 : 0
        if edge != direction { edge = direction }
        let id = frames.first { $0.value.contains(location) }?.key
        if target != id { target = id }
    }

    func cancel() {
        cancelled = true
        target = nil
        edge = 0
    }

    func finish(ids: [UUID], move: (UUID, UUID) -> Void) {
        defer { reset() }
        if dragging {
            // Keep the drop's mouse-up from activating the row in the same event turn.
            finishing = true
            DispatchQueue.main.async { [weak self] in self?.finishing = false }
        }
        guard !cancelled, let source, let target, source != target, ids == startingIDs,
              ids.contains(target) else { return }
        move(source, target)
    }

    func reset() {
        source = nil
        target = nil
        edge = 0
        location = nil
        cancelled = false
        startingIDs = []
    }
}

private struct ClipFrames: PreferenceKey {
    static let defaultValue: [UUID: CGRect] = [:]
    static func reduce(value: inout [UUID: CGRect], nextValue: () -> [UUID: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, latest in latest })
    }
}

extension View {
    @MainActor func reorderItem(_ id: UUID, ids: [UUID], drag: ClipReorder, horizontal: Bool = false) -> some View {
        background {
            GeometryReader { geo in
                Color.clear.preference(key: ClipFrames.self, value: [id: geo.frame(in: .global)])
            }
        }
        .overlay {
            if drag.target == id, let source = drag.source, source != id,
               let from = ids.firstIndex(of: source), let to = ids.firstIndex(of: id) {
                if horizontal {
                    Color.accentColor.frame(width: 2)
                        .frame(maxWidth: .infinity, alignment: from < to ? .trailing : .leading)
                } else {
                    Color.accentColor.frame(height: 2)
                        .frame(maxHeight: .infinity, alignment: from < to ? .bottom : .top)
                }
            }
        }
        .id(id)
    }
}

struct ReorderRegion: ViewModifier {
    @ObservedObject var drag: ClipReorder
    let ids: [UUID]
    let proxy: ScrollViewProxy
    var horizontal = false
    var enabled = true
    let move: (UUID, UUID) -> Void
    @State private var frames: [UUID: CGRect] = [:]
    @State private var viewport: CGRect = .zero

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { viewport = $0 }
            .onPreferenceChange(ClipFrames.self) { frames = $0 }
            .onChange(of: frames) { _, latest in
                drag.retarget(frames: latest, viewport: viewport, horizontal: horizontal)
            }
            .onChange(of: enabled) { _, enabled in if !enabled && drag.dragging { drag.cancel() } }
            .onChange(of: ids) { _, _ in if drag.dragging { drag.cancel() } }
            .onDisappear { drag.reset() }
            .simultaneousGesture(DragGesture(minimumDistance: 6, coordinateSpace: .global)
                .onChanged { value in
                    guard enabled else { return }
                    drag.update(start: value.startLocation, location: value.location, frames: frames,
                                ids: ids, viewport: viewport, horizontal: horizontal)
                }
                .onEnded { value in
                    guard enabled else { drag.reset(); return }
                    if drag.dragging {
                        drag.update(start: value.startLocation, location: value.location, frames: frames,
                                    ids: ids, viewport: viewport, horizontal: horizontal)
                    }
                    drag.finish(ids: ids, move: move)
                })
            .task(id: drag.edge) {
                while drag.edge != 0 && !Task.isCancelled {
                    let visible = ids.indices.filter { frames[ids[$0]]?.intersects(viewport) == true }
                    let forward = drag.edge > 0
                    if let boundary = forward ? visible.last : visible.first {
                        let next = boundary + drag.edge
                        if ids.indices.contains(next) {
                            proxy.scrollTo(ids[next], anchor: horizontal
                                           ? (forward ? .trailing : .leading) : (forward ? .bottom : .top))
                        }
                    }
                    try? await Task.sleep(for: .milliseconds(110))
                }
            }
    }
}
#endif
