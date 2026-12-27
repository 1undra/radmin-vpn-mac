// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI
import RadminCore

private let mainWindowID = "main"
private let panel = Color(red: 0.085, green: 0.11, blue: 0.15)

/// Closing the window keeps the VPN running, as the Windows client does in its
/// tray: the Dock icon disappears and the menu bar icon reopens the window.
private final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = false
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(windowWillClose), name: NSWindow.willCloseNotification, object: nil)
        center.addObserver(self, selector: #selector(windowDidBecomeMain), name: NSWindow.didBecomeMainNotification, object: nil)
    }
    /// Leaves the Dock once neither the main window nor Settings remains open.
    @MainActor @objc private func windowWillClose(_ notification: Notification) {
        guard let closing = notification.object as? NSWindow, closing.canBecomeMain else { return }
        let remaining = NSApp.windows.contains { $0 !== closing && $0.canBecomeMain && ($0.isVisible || $0.isMiniaturized) }
        if !remaining { NSApp.setActivationPolicy(.accessory) }
    }
    @MainActor @objc private func windowDidBecomeMain(_ notification: Notification) {
        if NSApp.activationPolicy() != .regular { NSApp.setActivationPolicy(.regular) }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    /// SwiftUI does not bring a closed `Window` back on its own.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        guard let window = sender.windows.first(where: { $0.identifier?.rawValue == mainWindowID }) else { return true }
        // A minimized window is restored by AppKit; an open Settings window does not count.
        guard !window.isVisible, !window.isMiniaturized else { return true }
        sender.setActivationPolicy(.regular)
        window.makeKeyAndOrderFront(nil)
        sender.activate(ignoringOtherApps: true)
        return false
    }
}

@main
struct RadminApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var model = RuntimeModel()
    var body: some Scene {
        Window("RadminVPN", id: mainWindowID) {
            RadminWindow(model: model).frame(minWidth: 300, minHeight: 400)
                .environment(\.layoutDirection, interfaceLayoutDirection)
        }.windowStyle(.hiddenTitleBar).defaultSize(width: 308, height: 434)
        Settings { RadminPreferences(model: model).environment(\.layoutDirection, interfaceLayoutDirection) }
        .commands { RadminCommands(model: model) }
        MenuBarExtra { RadminStatusMenu(model: model) } label: {
            if let icon = RadminAssets.statusIcon { Image(nsImage: icon).accessibilityLabel("RadminVPN") }
            else { Image(systemName: "network").accessibilityLabel("RadminVPN") }
        }
    }
}

private struct RadminCommands: Commands {
    @ObservedObject var model: RuntimeModel
    @Environment(\.openWindow) private var openWindow
    var body: some Commands {
        CommandGroup(replacing: .newItem) {}
        CommandMenu(L("Система")) {
            Button(model.active ? L("Отключить") : L("Подключить")) { if model.active { model.disconnect() } else { showWindow(); model.connect() } }
            Divider()
            SettingsLink { Text(L("Настройки…")) }
        }
        CommandMenu(L("Сеть")) {
            Button(L("Создать сеть…")) { showWindow(); model.showCreateNetwork = true }.keyboardShortcut("n").disabled(!model.serverConnected)
            Button(L("Присоединиться к сети…")) { showWindow(); model.showJoinNetwork = true }.keyboardShortcut("j").disabled(!model.serverConnected)
            Button(L("Повторить соединения")) { model.retryPeers() }.disabled(!model.serverConnected)
        }
    }
    /// Dialogs are attached to the main window, which may have been closed.
    private func showWindow() { openWindow(id: mainWindowID) }
}

/// Counterpart of the Windows tray menu, available while the window is closed.
private struct RadminStatusMenu: View {
    @ObservedObject var model: RuntimeModel
    @Environment(\.openWindow) private var openWindow
    var body: some View {
        Button("RadminVPN") { showWindow() }
        Divider()
        Button(model.active ? L("Отключить") : L("Подключить")) {
            if model.active { model.disconnect(); return }
            model.connect()
            // The adapter setup dialog needs its window.
            if model.showBridgeSetup { showWindow() }
        }.disabled(model.phase == "stopping")
        Divider()
        Button(L("Выход")) { NSApplication.shared.terminate(nil) }
    }
    private func showWindow() {
        NSApp.setActivationPolicy(.regular)
        openWindow(id: mainWindowID)
        NSApp.activate(ignoringOtherApps: true)
    }
}
