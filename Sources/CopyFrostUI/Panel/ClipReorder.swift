// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import CopyFrostCore

typealias ClipReorder = ListReorder<UUID>

/// A local gesture avoids creating a drag pasteboard, thumbnail or transferable payload.
@MainActor
final class ListReorder<ID: Hashable & Sendable>: ObservableObject {
    @Published private(set) var source: ID?
    @Published private(set) var target: ID?
    /// The insertion line sits on the far side of the target.
    @Published private(set) var after = false
    @Published private(set) var edge = 0
    private var cancelled = false
    private var location: CGPoint?
    private var startingIDs: [ID] = []
    private let splitsRows: Bool

    /// With `splitsRows` the pointer half decides between above and below a row.
    /// Otherwise the dragged item takes the place of its target.
    init(splitsRows: Bool = false) { self.splitsRows = splitsRows }

    var dragging: Bool { source != nil }
    private var finishing = false
    var blocksActivation: Bool { dragging || finishing }

    func update(start: CGPoint, location: CGPoint, frames: [ID: CGRect], ids: [ID],
                viewport: CGRect, horizontal: Bool, trailingControl: CGFloat = 0) {
        guard !cancelled else { return }
        if source == nil {
            guard let (id, frame) = frames.first(where: { $0.value.contains(start) }), ids.contains(id),
                  start.x < frame.maxX - trailingControl else {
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

    func retarget(frames: [ID: CGRect], viewport: CGRect, horizontal: Bool) {
        guard let location, dragging, !cancelled else { return }
        guard viewport.contains(location) else {
            target = nil
            after = false
            edge = 0
            return
        }
        let coordinate = horizontal ? location.x : location.y
        let minEdge = horizontal ? viewport.minX : viewport.minY
        let maxEdge = horizontal ? viewport.maxX : viewport.maxY
        let direction = coordinate < minEdge + 22 ? -1 : coordinate > maxEdge - 22 ? 1 : 0
        if edge != direction { edge = direction }
        let row = frames.first { $0.value.contains(location) }
        if target != row?.key { target = row?.key }
        let far = row.map { id, frame in
            splitsRows ? coordinate >= (horizontal ? frame.midX : frame.midY) : isAhead(id)
        } ?? false
        if after != far { after = far }
    }

    private func isAhead(_ id: ID) -> Bool {
        guard let source, let from = startingIDs.firstIndex(of: source),
              let to = startingIDs.firstIndex(of: id) else { return false }
        return from < to
    }

    /// The item whose place the source takes, or nil when nothing would move.
    private func destination(in ids: [ID]) -> ID? {
        guard let source, let target, source != target, let from = ids.firstIndex(of: source),
              let to = ids.firstIndex(of: target) else { return nil }
        guard splitsRows else { return target }
        let gap = to + (after ? 1 : 0)
        let index = gap - (from < gap ? 1 : 0)
        return index == from ? nil : ids[index]
    }

    func cancel() {
        cancelled = true
        target = nil
        edge = 0
    }

    func finish(ids: [ID], move: (ID, ID) -> Void) {
        defer { reset() }
        if dragging {
            // Keep the drop's mouse-up from activating the row in the same event turn.
            finishing = true
            DispatchQueue.main.async { [weak self] in self?.finishing = false }
        }
        guard !cancelled, ids == startingIDs, let source, let place = destination(in: ids) else { return }
        move(source, place)
    }

    func reset() {
        source = nil
        target = nil
        after = false
        edge = 0
        location = nil
        cancelled = false
        startingIDs = []
    }
}

private struct ReorderFrames<ID: Hashable & Sendable>: PreferenceKey {
    static var defaultValue: [ID: CGRect] { [:] }
    static func reduce(value: inout [ID: CGRect], nextValue: () -> [ID: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, latest in latest })
    }
}

extension View {
    @MainActor func reorderItem<ID: Hashable & Sendable>(_ id: ID, ids: [ID], drag: ListReorder<ID>,
                                                         horizontal: Bool = false) -> some View {
        background {
            GeometryReader { geo in
                Color.clear.preference(key: ReorderFrames<ID>.self, value: [id: geo.frame(in: .global)])
            }
        }
        .overlay {
            if drag.target == id, let source = drag.source, source != id, ids.contains(source) {
                if horizontal {
                    Color.accentColor.frame(width: 2)
                        .frame(maxWidth: .infinity, alignment: drag.after ? .trailing : .leading)
                } else {
                    Color.accentColor.frame(height: 2)
                        .frame(maxHeight: .infinity, alignment: drag.after ? .bottom : .top)
                }
            }
        }
        .id(id)
    }
}

struct ReorderRegion<ID: Hashable & Sendable>: ViewModifier {
    @ObservedObject var drag: ListReorder<ID>
    let ids: [ID]
    let proxy: ScrollViewProxy
    var horizontal = false
    var enabled = true
    /// Width at the end of each row where a control, not a drag, owns the pointer.
    var trailingControl: CGFloat = 0
    let move: (ID, ID) -> Void
    @State private var frames: [ID: CGRect] = [:]
    @State private var viewport: CGRect = .zero

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { viewport = $0 }
            .onPreferenceChange(ReorderFrames<ID>.self) { frames = $0 }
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
                                ids: ids, viewport: viewport, horizontal: horizontal,
                                trailingControl: trailingControl)
                }
                .onEnded { value in
                    guard enabled else { drag.reset(); return }
                    if drag.dragging {
                        drag.update(start: value.startLocation, location: value.location, frames: frames,
                                    ids: ids, viewport: viewport, horizontal: horizontal,
                                    trailingControl: trailingControl)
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
