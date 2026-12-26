// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI
import RadminCore

private let panel = Color(red: 0.085, green: 0.11, blue: 0.15)

/// Closing the window quits, as in the Windows client's close button.
private final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = false
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

@main
struct RadminApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var model = RuntimeModel()
    var body: some Scene {
        WindowGroup {
            RadminWindow(model: model).frame(minWidth: 300, minHeight: 400)
                .environment(\.layoutDirection, interfaceLayoutDirection)
        }.windowStyle(.hiddenTitleBar).defaultSize(width: 308, height: 434)
        Settings { RadminPreferences(model: model).environment(\.layoutDirection, interfaceLayoutDirection) }
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu(L("Система")) {
                Button(model.active ? L("Отключить") : L("Подключить")) { if model.active { model.disconnect() } else { model.connect() } }
                Divider()
                SettingsLink { Text(L("Настройки…")) }
            }
            CommandMenu(L("Сеть")) {
                Button(L("Создать сеть…")) { model.showCreateNetwork = true }.keyboardShortcut("n").disabled(!model.serverConnected)
                Button(L("Присоединиться к сети…")) { model.showJoinNetwork = true }.keyboardShortcut("j").disabled(!model.serverConnected)
                Button(L("Повторить соединения")) { model.retryPeers() }.disabled(!model.serverConnected)
            }
        }
    }
}
