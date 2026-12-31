// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import SwiftUI

/// One line of a menu, drawn by the window's own menus and by the macOS menu bar.
struct MenuEntry {
    var title: String?
    var shortcut = ""
    var key: KeyboardShortcut?
    var enabled = true
    var symbol: RadminIcon?
    var danger = false
    var action: @MainActor () -> Void = {}
    static let separator = MenuEntry(title: nil)
}

struct NativeMenuItems: View {
    let entries: [MenuEntry]
    var body: some View {
        ForEach(Array(entries.enumerated()), id: \.offset) { _, entry in
            if let title = entry.title { Button(title, action: entry.action).keyboardShortcut(entry.key).disabled(!entry.enabled) } else { Divider() }
        }
    }
}

/// Menus of the Windows client: flat panel, thin separators, blue highlight.
@MainActor
final class PopupMenu: ObservableObject {
    static let shared = PopupMenu()
    static let margin: CGFloat = 4
    /// Menus of the chat have icons, taller lines and thick separators.
    static func isChat(_ entries: [MenuEntry]) -> Bool { entries.contains { $0.symbol != nil } }
    static func height(_ entry: MenuEntry, chat: Bool) -> CGFloat { entry.title == nil ? (chat ? 12 : 9) : (chat ? 34 : 26) }
    /// Title of the menu bar entry that is open, if any.
    @Published private(set) var owner: String?
    @Published fileprivate(set) var highlighted: Int?
    fileprivate private(set) var entries: [MenuEntry] = []
    private var panel: NSPanel?
    private var monitors: [Any] = []
    private var resignation: NSObjectProtocol?

    /// `point` is the top left corner in screen coordinates.
    func open(_ entries: [MenuEntry], at point: NSPoint, dark: Bool, owner: String? = nil) {
        close()
        self.entries = entries; self.owner = owner
        let content = MenuInputView(rootView: AnyView(PopupMenuContent(menu: self, entries: entries, dark: dark).environment(\.layoutDirection, InterfaceLanguage.direction)))
        let size = content.fittingSize
        let area = (NSScreen.screens.first { $0.frame.contains(point) } ?? NSScreen.main)?.visibleFrame ?? .zero
        let x = min(max(point.x, area.minX), max(area.minX, area.maxX - size.width))
        // Open upwards when there is no room below.
        let y = point.y - size.height >= area.minY ? point.y - size.height : min(point.y, area.maxY - size.height)
        let panel = NSPanel(contentRect: NSRect(x: x, y: y, width: size.width, height: size.height), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = true; panel.level = .popUpMenu
        panel.isReleasedWhenClosed = false; panel.contentView = content
        panel.setAccessibilityRole(.menu)
        panel.orderFrontRegardless()
        self.panel = panel
        // As in any menu, a click elsewhere only closes it.
        if let monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown, .scrollWheel], handler: { [weak self] event in
            guard let self, let panel = self.panel else { return event }
            if event.type == .keyDown { self.press(event.keyCode); return nil }
            if event.window === panel { return event }
            self.close()
            return nil
        }) { monitors.append(monitor) }
        if let monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] _ in MainActor.assumeIsolated { self?.close() } }) { monitors.append(monitor) }
        resignation = NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.close() } }
    }
    func close() {
        monitors.forEach(NSEvent.removeMonitor); monitors = []
        if let resignation { NotificationCenter.default.removeObserver(resignation) }
        resignation = nil
        panel?.orderOut(nil); panel = nil
        entries = []; owner = nil; highlighted = nil
    }
    fileprivate func highlight(at y: CGFloat) {
        var top = Self.margin
        let chat = Self.isChat(entries)
        for (index, entry) in entries.enumerated() {
            let height = Self.height(entry, chat: chat)
            if y >= top && y < top + height { select(entry.title != nil && entry.enabled ? index : nil); return }
            top += height
        }
        select(nil)
    }
    fileprivate func select(_ index: Int?) { if highlighted != index { highlighted = index } }
    fileprivate func activate(_ index: Int? = nil) {
        guard let index = index ?? highlighted, entries.indices.contains(index), entries[index].title != nil, entries[index].enabled else { return }
        let action = entries[index].action
        close()
        action()
    }
    private func press(_ key: UInt16) {
        let usable = entries.indices.filter { entries[$0].title != nil && entries[$0].enabled }
        switch key {
        case 53: close()
        case 36, 76, 49: activate()
        case 125: highlighted = usable.first { $0 > highlighted ?? -1 } ?? usable.first
        case 126: highlighted = usable.last { $0 < highlighted ?? .max } ?? usable.last
        default: break
        }
    }
}

/// The panel never becomes key, so it follows the pointer itself.
private final class MenuInputView: NSHostingView<AnyView> {
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    private func follow(_ event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        PopupMenu.shared.highlight(at: isFlipped ? point.y : bounds.height - point.y)
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }
    override func mouseMoved(with event: NSEvent) { follow(event) }
    override func mouseEntered(with event: NSEvent) { follow(event) }
    override func mouseExited(with event: NSEvent) { PopupMenu.shared.select(nil) }
    override func mouseDown(with event: NSEvent) { follow(event) }
    override func mouseDragged(with event: NSEvent) { follow(event) }
    override func mouseUp(with event: NSEvent) { follow(event); PopupMenu.shared.activate() }
    override func rightMouseDown(with event: NSEvent) { follow(event) }
    override func rightMouseUp(with event: NSEvent) { follow(event); PopupMenu.shared.activate() }
}

private struct PopupMenuContent: View {
    @ObservedObject var menu: PopupMenu
    let entries: [MenuEntry]
    let dark: Bool
    var body: some View {
        let colors = RadminColors(dark: dark)
        let chat = PopupMenu.isChat(entries), chatColors = ChatColors(dark: dark)
        let line = chat ? chatColors.panel : dark ? Color.black.opacity(0.45) : colors.fieldBorder
        let shape = RoundedRectangle(cornerRadius: chat ? 5 : 0)
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(entries.enumerated()), id: \.offset) { index, entry in
                if let title = entry.title {
                    HStack(spacing: 28) {
                        HStack(spacing: 9) {
                            if let symbol = entry.symbol { IconView(symbol, size: 17) }
                            Text(title).lineLimit(1).fixedSize()
                        }
                        Spacer(minLength: 0)
                        if !entry.shortcut.isEmpty { Text(verbatim: entry.shortcut).opacity(0.75).fixedSize() }
                    }.padding(.leading, entry.symbol == nil ? 26 : 12).padding(.trailing, 18).frame(height: PopupMenu.height(entry, chat: chat))
                        .foregroundStyle(entry.danger ? Color(rgb: 0xDA373C) : menu.highlighted == index && dark ? .white : colors.text).opacity(entry.enabled ? 1 : 0.4)
                        .background(menu.highlighted == index ? (chat ? chatColors.hover : dark ? RadminColors.badge : colors.selected) : .clear)
                        .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton).accessibilityAction { menu.activate(index) }
                } else {
                    Rectangle().fill(line).frame(height: chat ? 4 : 1).padding(.horizontal, chat ? 0 : 6).frame(height: PopupMenu.height(entry, chat: chat))
                }
            }
        }.padding(.vertical, PopupMenu.margin).font(RadminFont.text(14)).fixedSize()
            .background(chat ? chatColors.page : dark ? Color(red: 0.169, green: 0.239, blue: 0.314) : .white, in: shape)
            .overlay(shape.strokeBorder(dark ? Color(red: 0.10, green: 0.15, blue: 0.20) : colors.fieldBorder, lineWidth: 1))
    }
}

/// Gives SwiftUI content its position on screen.
private final class AnchorBox { weak var view: NSView? }
private struct Anchor: NSViewRepresentable {
    let box: AnchorBox
    func makeNSView(context: Context) -> NSView { let view = NSView(); box.view = view; return view }
    func updateNSView(_ view: NSView, context: Context) { box.view = view }
}

/// Entry of the window's menu bar. While one menu is open, pointing at another opens it.
struct MenuTitle: View {
    let title: String
    let entries: () -> [MenuEntry]
    @ObservedObject private var menu = PopupMenu.shared
    @State private var anchor = AnchorBox()
    @State private var hovered = false
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let active = menu.owner == title || hovered
        Button(action: open) {
            Text(title).lineLimit(1).padding(.horizontal, 5).frame(height: 24)
                .background(active ? RadminColors(dark: scheme == .dark).selected : .clear, in: RoundedRectangle(cornerRadius: 3)).contentShape(Rectangle())
        }.buttonStyle(.plain).background(Anchor(box: anchor))
            .onHover { inside in
                hovered = inside
                if inside, let owner = menu.owner, owner != title { open() }
            }
    }
    private func open() {
        guard let view = anchor.view, let window = view.window else { return }
        let frame = window.convertToScreen(view.convert(view.bounds, to: nil))
        menu.open(entries(), at: NSPoint(x: frame.minX, y: frame.minY), dark: scheme == .dark, owner: title)
    }
}

/// Right click (or Control-click) menu; every other event reaches the content.
private struct RightClickArea: NSViewRepresentable {
    let open: (NSPoint) -> Void
    final class Catcher: NSView {
        var open: (NSPoint) -> Void = { _ in }
        override func hitTest(_ point: NSPoint) -> NSView? {
            guard let event = NSApp.currentEvent, event.type == .rightMouseDown || (event.type == .leftMouseDown && event.modifierFlags.contains(.control)) else { return nil }
            return super.hitTest(point)
        }
        override func rightMouseDown(with event: NSEvent) { open(NSEvent.mouseLocation) }
        override func mouseDown(with event: NSEvent) { open(NSEvent.mouseLocation) }
    }
    func makeNSView(context: Context) -> Catcher { let view = Catcher(); view.open = open; return view }
    func updateNSView(_ view: Catcher, context: Context) { view.open = open }
}
/// Pointer tracking for rows with selectable text, where `onHover` is not called.
struct HoverArea: NSViewRepresentable {
    let change: (Bool) -> Void
    final class Tracker: NSView {
        var change: (Bool) -> Void = { _ in }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            trackingAreas.forEach(removeTrackingArea)
            addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect], owner: self))
        }
        override func mouseEntered(with event: NSEvent) { change(true) }
        override func mouseExited(with event: NSEvent) { change(false) }
    }
    func makeNSView(context: Context) -> Tracker { let view = Tracker(); view.change = change; return view }
    func updateNSView(_ view: Tracker, context: Context) { view.change = change }
}
private struct RightClickMenu: ViewModifier {
    let entries: () -> [MenuEntry]
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        content.overlay(RightClickArea { PopupMenu.shared.open(entries(), at: $0, dark: scheme == .dark) }.accessibilityHidden(true))
            .accessibilityActions { NativeMenuItems(entries: entries().filter { $0.title != nil && $0.enabled }.map { MenuEntry(title: $0.title, action: $0.action) }) }
    }
}
extension View {
    func rightClickMenu(_ entries: @escaping () -> [MenuEntry]) -> some View { modifier(RightClickMenu(entries: entries)) }
}
