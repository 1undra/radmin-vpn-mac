// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI
import RadminCore

let mainWindowID = "main"
private let panel = Color(red: 0.085, green: 0.11, blue: 0.15)

/// Closing the window keeps the VPN running, as the Windows client does in its
/// tray: the Dock icon disappears and the menu bar icon reopens the window.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = false
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(windowWillClose), name: NSWindow.willCloseNotification, object: nil)
        center.addObserver(self, selector: #selector(windowDidBecomeMain), name: NSWindow.didBecomeMainNotification, object: nil)
        Notifier.shared.start()
    }
    /// Chat and settings open only on request, never by themselves at launch.
    @MainActor func applicationDidFinishLaunching(_ notification: Notification) {
        for window in NSApp.windows where [chatWindowID, settingsWindowID].contains(window.identifier?.rawValue) {
            window.isRestorable = false
            window.close()
        }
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
    @MainActor private static var mainWindow: NSWindow? { NSApp.windows.first { $0.identifier?.rawValue == mainWindowID } }
    /// SwiftUI keeps the closed window, so it can be shown again from anywhere.
    @MainActor static func showMainWindow() {
        NSApp.setActivationPolicy(.regular)
        if mainWindow?.isMiniaturized == true { mainWindow?.deminiaturize(nil) }
        mainWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
    /// SwiftUI does not bring a closed `Window` back on its own.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        guard let window = Self.mainWindow else { return true }
        // A minimized window is restored by AppKit; an open Settings window does not count.
        guard !window.isVisible, !window.isMiniaturized else { return true }
        Self.showMainWindow()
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
        }.windowStyle(.hiddenTitleBar).defaultSize(width: 308, height: 434)
        Window("RadminVPN Chat", id: chatWindowID) { RadminChatWindow(model: model) }.windowStyle(.hiddenTitleBar).defaultSize(width: 940, height: 640)
        Window("RadminVPN Settings", id: settingsWindowID) { RadminPreferences(model: model) }.windowStyle(.hiddenTitleBar).windowResizability(.contentSize)
        .commands { RadminCommands(model: model) }
        MenuBarExtra { RadminStatusMenu(model: model) } label: {
            if let icon = RadminAssets.statusIcon { Image(nsImage: icon).accessibilityLabel("RadminVPN") }
            else { Image(systemName: "network").accessibilityLabel("RadminVPN") }
        }
    }
}

private struct RadminCommands: Commands {
    @ObservedObject var model: RuntimeModel
    @ObservedObject private var language = InterfaceLanguage.shared
    var body: some Commands {
        CommandGroup(replacing: .newItem) {}
        CommandGroup(replacing: .appInfo) { Button(L("О программе")) { model.reveal(); model.showAbout = true } }
        CommandGroup(replacing: .appSettings) { Button(L("Настройки…")) { model.openSettings() }.keyboardShortcut(",") }
        CommandGroup(replacing: .help) { NativeMenuItems(entries: model.helpMenu) }
        CommandMenu(L("Система")) {
            Button(model.active ? L("Отключить") : L("Подключить")) { if model.active { model.disconnect() } else { model.reveal(); model.connect() } }
            Divider()
            NativeMenuItems(entries: model.systemMenu)
        }
        CommandMenu(L("Сеть")) { NativeMenuItems(entries: model.networkMenu) }
    }
}

/// Counterpart of the Windows tray menu, available while the window is closed.
private struct RadminStatusMenu: View {
    @ObservedObject var model: RuntimeModel
    @ObservedObject private var language = InterfaceLanguage.shared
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
    private func showWindow() { model.reveal() }
}
