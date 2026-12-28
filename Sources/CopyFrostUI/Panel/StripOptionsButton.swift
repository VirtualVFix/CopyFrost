// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import CopyFrostCore

// Arrow navigation must also release the SwiftUI button that would receive Space.
struct StripKeyboardFocus: PreferenceKey, Equatable, Sendable {
    let id: UUID
    var isPreview = false
    let resign: @MainActor @Sendable () -> Void

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }

    static var defaultValue: Self? { nil }

    static func reduce(value: inout Self?, nextValue: () -> Self?) {
        value = value ?? nextValue()
    }
}

struct StripControlFocus: ViewModifier {
    var restoreFocus: UUID?
    /// An opaque button would hide a tint drawn behind it.
    var tintsAbove = false
    @FocusState private var focused: Bool
    @State private var keyboardFocus = false
    @State private var id = UUID()

    func body(content: Content) -> some View {
        let indicated = focused && keyboardFocus
        let control = StripKeyboardFocus(id: id) {
            keyboardFocus = false
            focused = false
        }
        let shape = RoundedRectangle(cornerRadius: 5)
        let tint = Color.accentColor.opacity(0.24)
        return content
            .focused($focused)
            .focusEffectDisabled()
            .onChange(of: restoreFocus) { _, request in
                guard request != nil else { return }
                keyboardFocus = true
                focused = true
            }
            .onChange(of: focused) { _, active in
                let event = NSApp.currentEvent
                let tab = (event?.type == .keyDown || event?.type == .keyUp) && event?.keyCode == 48
                keyboardFocus = active && (keyboardFocus || tab)
            }
            .preference(key: StripKeyboardFocus.self, value: indicated ? control : nil)
            .background(indicated && !tintsAbove ? tint : .clear, in: shape)
            .overlay { if indicated && tintsAbove { shape.fill(tint).allowsHitTesting(false) } }
    }
}

struct StripOptionsPresentation {
    enum KeyRoute: Equatable {
        case history, popover, dismiss, blockMenuCommand
        case focus(StripOption), activate(StripOption?)
    }

    var isPresented = false {
        didSet { if !isPresented { optionFocus = nil } }
    }
    var optionFocus: Binding<StripOption?>?
    private(set) var focusRequest: UUID?

    func route(key: UInt16, characters: String? = nil, modifiers: NSEvent.ModifierFlags,
               preferences: ShortcutPreferences = .init()) -> KeyRoute {
        guard isPresented else { return .history }
        if key == 53 && modifiers.isEmpty { return .dismiss }
        if modifiers.isEmpty, let optionFocus {
            switch key {
            case 125, 126: return .focus(StripOption.next(after: optionFocus.wrappedValue, down: key == 125))
            case 36, 76: return .activate(optionFocus.wrappedValue)
            default: break
            }
        }
        // Find and Save to File also have main-menu equivalents outside the panel monitor.
        if preferences.command(key: key, characters: characters, flags: modifiers) == .find ||
            (modifiers == [.command, .shift] && characters?.lowercased() == "s") {
            return .blockMenuCommand
        }
        return .popover
    }

    mutating func cancel() {
        isPresented = false
        focusRequest = UUID()
    }
}

struct StripOptionsButton: View {
    @ObservedObject var viewModel: HistoryPanelViewModel
    @Binding var options: StripOptionsPresentation

    var body: some View {
        let title = StripOption.rows(viewModel.settings.quickStripRows).title(pastes: viewModel.pastes)
        Button { options.isPresented.toggle() } label: {
            HStack(spacing: 6) {
                Image(systemName: "slider.horizontal.3").frame(width: 14)
                Text(verbatim: title)
            }
        }
        .buttonStyle(ReviewButtonStyle(.init(height: 25, fontSize: 11.5, padding: 10, radius: 7)))
        .fixedSize()
        .focusable()
        .modifier(StripControlFocus(restoreFocus: options.focusRequest, tintsAbove: true))
        .onKeyPress(.space) {
            guard !options.isPresented else { return .ignored }
            options.isPresented = true
            return .handled
        }
        .accessibilityLabel("Quick strip options")
        .accessibilityValue(Text(verbatim: title))
        .accessibilityIdentifier("strip.layout")
        .popover(isPresented: $options.isPresented, arrowEdge: .top) {
            StripOptionsPopover(viewModel: viewModel, options: $options)
                .onExitCommand { options.cancel() }
                .background(ProtectedWindowAttachment())
        }
        .onChange(of: viewModel.isPanelHidden) { _, hidden in
            if hidden { options.isPresented = false }
        }
    }
}

enum StripOption: Hashable {
    case rows(Int), icons, pasteOnClick, automaticPeek, settings

    static let choices: [Self] = [.rows(1), .rows(2), .rows(3), .rows(4), .icons, .pasteOnClick, .automaticPeek, .settings]

    static func next(after focused: Self?, down: Bool) -> Self {
        let index = focused.flatMap { choices.firstIndex(of: $0) } ?? (down ? -1 : 0)
        return choices[(index + (down ? 1 : -1) + choices.count) % choices.count]
    }

    func title(pastes: Bool) -> String {
        switch self {
        case .rows(1): String(localized: "One row")
        case .rows(let count): String(localized: "Up to \(count) rows")
        case .icons: String(localized: "Show item icons")
        case .pasteOnClick: pastes ? String(localized: "Paste on click") : String(localized: "Copy on click")
        case .automaticPeek: String(localized: "Automatic Peek")
        case .settings: String(localized: "Quick strip settings…")
        }
    }

    func symbol(pastes: Bool) -> String {
        switch self {
        case .rows: "rectangle.grid.1x2"
        case .icons: "photo"
        case .pasteOnClick: RowDeliveryLabels(autoPasteEnabled: pastes).symbol
        case .automaticPeek: "eye"
        case .settings: "gearshape"
        }
    }

    var identifier: String {
        switch self {
        case .rows(let count): "strip.rows.\(count)"
        case .icons: "strip.showIcons"
        case .pasteOnClick: "strip.pasteOnClick"
        case .automaticPeek: "strip.automaticPeek"
        case .settings: "strip.openSettings"
        }
    }

    func checked(in settings: AppSettings) -> Bool {
        switch self {
        case .rows(let count): count == settings.quickStripRows
        case .icons: settings.quickStripShowsIcons
        case .pasteOnClick: settings.stripPasteOnClick
        case .automaticPeek: settings.stripAutomaticPeek
        case .settings: false
        }
    }

    @MainActor func apply(to viewModel: HistoryPanelViewModel) {
        guard !viewModel.isLocked, !viewModel.isPanelHidden, viewModel.displayMode == .strip else { return }
        let settings = viewModel.settingsBinding
        switch self {
        case .rows(let count): settings.quickStripRows.wrappedValue = count
        case .icons: settings.quickStripShowsIcons.wrappedValue.toggle()
        case .pasteOnClick: settings.stripPasteOnClick.wrappedValue.toggle()
        case .automaticPeek: settings.stripAutomaticPeek.wrappedValue.toggle()
        case .settings: viewModel.onStripSettings?()
        }
    }
}

struct StripOptionsPopover: View {
    @ObservedObject var viewModel: HistoryPanelViewModel
    @Binding var options: StripOptionsPresentation
    @FocusState private var focused: StripOption?
    @State private var hovered: StripOption?
    @Environment(\.paperNestPalette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear.frame(width: 215, height: 0)
            Text("Quick strip")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(palette.dim)
                .padding(.horizontal, 9)
                .frame(height: 25)
            ForEach(StripOption.choices, id: \.self) { option in
                if option == .icons {
                    Divider().padding(.horizontal, 4).padding(.vertical, 5)
                }
                command(option)
            }
        }
        .fixedSize(horizontal: true, vertical: false)
        .padding(5)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("strip.options")
        // Outside the element, or the fill's overreach widens its frame.
        .popoverFill()
        .onAppear {
            // The panel can still receive keys before a popover button becomes first responder.
            guard options.isPresented else { return }
            let focus = $focused
            options.optionFocus = Binding(get: { focus.wrappedValue }, set: { focus.wrappedValue = $0 })
        }
        .onMoveCommand { direction in
            guard direction == .up || direction == .down else { return }
            focused = StripOption.next(after: focused, down: direction == .down)
            hovered = nil
        }
        .onChange(of: focused) { _, _ in hovered = nil }
    }

    private func command(_ option: StripOption) -> some View {
        let title = option.title(pastes: viewModel.pastes)
        let checked = option.checked(in: viewModel.settings)
        // Return stays with the focused button even while the pointer moves elsewhere.
        let active = (focused ?? hovered) == option
        let hoverFill = hovered == option ? Color.accentColor.opacity(0.16) : .clear
        return Button { choose(option) } label: {
            HStack(spacing: 9) {
                Image(systemName: option.symbol(pastes: viewModel.pastes))
                    .foregroundStyle(active ? Color.white : palette.dim)
                    .frame(width: 15)
                Text(verbatim: title)
                Spacer(minLength: 0)
                if checked { Image(systemName: "checkmark").foregroundStyle(active ? Color.white : palette.dim) }
            }
            .font(.system(size: 12.5))
            .foregroundStyle(active ? Color.white : .primary)
            .padding(.horizontal, 9)
            .frame(height: 26)
            .background(active ? Color.accentColor : hoverFill, in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable()
        .focused($focused, equals: option)
        .focusEffectDisabled()
        .onHover { inside in
            if inside { hovered = option }
            else if hovered == option { hovered = nil }
        }
        .onKeyPress(.return) {
            guard focused == option else { return .ignored }
            choose(option)
            return .handled
        }
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityAddTraits(checked ? .isSelected : [])
        .accessibilityIdentifier(option.identifier)
    }

    private func choose(_ option: StripOption) {
        options.isPresented = false
        option.apply(to: viewModel)
    }
}
#endif
