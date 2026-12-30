// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import SwiftUI
import RadminCore

let settingsWindowID = "settings"

/// Menu contents shared by the window and the macOS menu bar, in the Windows client's order.
extension RuntimeModel {
    var systemMenu: [MenuEntry] {
        [MenuEntry(title: L("Изменить имя")) { self.reveal(); self.renaming = true },
         // macOS has no per-adapter exceptions; its own firewall panel manages applications.
         MenuEntry(title: L("Исключения брандмауэра…")) {
             if let url = URL(string: "x-apple.systempreferences:com.apple.Network-Settings.extension?Firewall") { NSWorkspace.shared.open(url) }
         },
         MenuEntry(title: L("Настройки…")) { self.openSettings() }]
    }
    var quitEntry: MenuEntry { MenuEntry(title: L("Выход")) { NSApplication.shared.terminate(nil) } }
    var networkMenu: [MenuEntry] {
        [MenuEntry(title: L("Создать сеть…"), shortcut: "⌘N", key: KeyboardShortcut("n"), enabled: serverConnected) { self.reveal(); self.showCreateNetwork = true },
         MenuEntry(title: L("Присоединиться к сети…"), shortcut: "⌘J", key: KeyboardShortcut("j"), enabled: serverConnected) { self.reveal(); self.showJoinNetwork = true },
         .separator,
         MenuEntry(title: L("Повторить соединения"), enabled: serverConnected) { self.retryPeers() }]
    }
    var helpMenu: [MenuEntry] {
        [MenuEntry(title: L("Справка"), shortcut: "F1", key: KeyboardShortcut(KeyEquivalent("\u{F704}"), modifiers: [])) { SupportPage.help.open(device: nil) },
         MenuEntry(title: L("Показать журнал")) { ServiceLog.shared.open() },
         MenuEntry(title: L("Сведения о соединении")) { self.reveal(); self.showDetails = true },
         .separator,
         MenuEntry(title: L("Сообщить об ошибке")) { SupportPage.bug.open(device: self.deviceRID) },
         MenuEntry(title: L("Предложить функцию")) { SupportPage.feature.open(device: self.deviceRID) },
         MenuEntry(title: L("Сообщество")) { SupportPage.community.open(device: nil) },
         MenuEntry(title: "Discord") { SupportPage.discord.open(device: nil) },
         .separator,
         MenuEntry(title: L("О программе")) { self.reveal(); self.showAbout = true }]
    }
    func addressMenu(_ address: String) -> [MenuEntry] {
        [MenuEntry(title: L("Скопировать IP-адрес")) { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(address, forType: .string) }]
    }
    func memberMenu(_ peer: EnginePeerView, in network: EngineNetwork) -> [MenuEntry] {
        var entries = addressMenu(peer.peer.vip)
        if peer.status == "Connected" {
            entries += [.separator, MenuEntry(title: "Ping") { self.ping(peer) },
                        MenuEntry(title: L("Общие папки")) { if let url = URL(string: "smb://\(peer.peer.vip)") { NSWorkspace.shared.open(url) } }]
        }
        if snapshot?.isAdministrator(deviceRID, of: network) == true {
            let administrator = snapshot?.isAdministrator(peer.id, of: network) == true
            entries += [.separator, MenuEntry(title: L("Удалить"), enabled: !operationPending) { self.removal = .init(peer: peer, network: network) },
                        MenuEntry(title: administrator ? L("Отозвать права администратора") : L("Предоставить права администратора"), enabled: !operationPending) {
                            self.manage(peer, in: network, administrator ? .revokeAdmin : .grantAdmin)
                        }]
        }
        return entries + [.separator, MenuEntry(title: L("Свойства")) { self.properties = .init(peer: peer, network: network) }]
    }
    func membershipMenu(_ network: EngineNetwork) -> [MenuEntry] {
        [MenuEntry(title: L("Открыть чат")) { self.openChat(network.id) }, .separator,
         MenuEntry(title: L("Выйти из сети…"), enabled: !operationPending) { self.requestDeparture(from: network) }]
    }
}

/// Device name; "Change Name" or a double click edits it in place.
struct DeviceNameField: View {
    @ObservedObject var model: RuntimeModel
    @State private var draft = ""
    @FocusState private var focused: Bool
    var body: some View {
        if model.renaming {
            TextField("", text: $draft).focused($focused).modifier(RadminFieldBox(focused: focused)).frame(height: 24)
                .accessibilityLabel(L("Изменить имя"))
                .onAppear { draft = model.deviceName; DispatchQueue.main.async { focused = true; NSApp.keyWindow?.firstResponder?.tryToPerform(#selector(NSText.selectAll(_:)), with: nil) } }
                .onSubmit { model.rename(draft) }
                .onExitCommand { model.renaming = false }
                .onChange(of: focused) { _, now in if !now { model.renaming = false } }
        } else {
            Text(model.deviceName).font(.custom("Tahoma-Bold", size: 17)).foregroundStyle(Color(red: 0.247, green: 0.635, blue: 0.710)).lineLimit(1)
                .contentShape(Rectangle()).onTapGesture(count: 2) { model.renaming = true }.help(L("Изменить имя"))
        }
    }
}

private struct PropertyRow: View {
    let label: String, value: String
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(label).opacity(0.75).frame(width: 150, alignment: .leading)
            Text(verbatim: value).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }.accessibilityElement(children: .combine)
    }
}

struct RadminPropertiesDialog: View {
    @ObservedObject var model: RuntimeModel
    let selection: RuntimeModel.MemberSelection
    let connection: (EnginePeerView) -> String
    var body: some View {
        let peer = model.snapshot?.peers[String(selection.peer.id)] ?? selection.peer
        RadminDialog(title: L("Свойства"), width: 400, close: { model.properties = nil }) {
            PropertyRow(label: L("Устройство"), value: peer.peer.name)
            PropertyRow(label: L("Адрес"), value: peer.peer.vip)
            PropertyRow(label: L("Идентификационный код"), value: String(peer.id))
            PropertyRow(label: L("Сеть"), value: selection.network.name)
            PropertyRow(label: L("Роль"), value: model.snapshot?.isAdministrator(peer.id, of: selection.network) == true ? L("Администратор") : L("Участник"))
            PropertyRow(label: L("Подключение"), value: connection(peer))
        } buttons: { EmptyView() }.onExitCommand { model.properties = nil }
    }
}

struct RadminRemovalDialog: View {
    @ObservedObject var model: RuntimeModel
    let selection: RuntimeModel.MemberSelection
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let dark = scheme == .dark
        RadminDialog(title: L("Удалить"), width: 400, close: { model.removal = nil }) {
            Text(L("Удалить участника «%@» из сети «%@»?", selection.peer.peer.name, selection.network.name)).fixedSize(horizontal: false, vertical: true)
        } buttons: {
            Button(L("Удалить")) { model.removal = nil; model.manage(selection.peer, in: selection.network, .kick) }.buttonStyle(RadminActionButton(dark: dark, dialog: true))
            Button(L("Отмена")) { model.removal = nil }.buttonStyle(RadminActionButton(dark: dark, highlighted: true, dialog: true)).keyboardShortcut(.defaultAction)
        }.onExitCommand { model.removal = nil }
    }
}

struct RadminAboutDialog: View {
    @ObservedObject var model: RuntimeModel
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        RadminDialog(title: L("О программе"), width: 470, close: { model.showAbout = false }) {
            HStack(alignment: .top, spacing: 14) {
                if let logo = RadminAssets.logo { Image(nsImage: logo).resizable().interpolation(.high).scaledToFit().frame(width: 84).accessibilityHidden(true).padding(.top, 18) }
                VStack(alignment: .leading, spacing: 10) {
                    Text(verbatim: "RadminVPN \(AppInfo.version) · macOS").font(RadminFont.bold(15))
                    VStack(alignment: .leading, spacing: 8) {
                        LabeledContent(L("Лицензия"), value: "GPL-3.0")
                        LabeledContent(L("Идентификационный код"), value: model.deviceRID.map { String($0) } ?? "—").textSelection(.enabled)
                        LabeledContent(L("Веб-сайт")) { Link(String("GitHub"), destination: AppInfo.website).foregroundStyle(RadminColors.teal) }
                        LabeledContent(String("OpenRad 2.0.1")) { Link(String("GitHub"), destination: URL(string: "https://github.com/gringoestrangeiro/openrad")!).foregroundStyle(RadminColors.teal) }
                    }.padding(11).background(RadminColors(dark: scheme == .dark).card, in: RoundedRectangle(cornerRadius: 9))
                    Text(L("Независимый совместимый клиент. Не связан с Famatech. Нативное подключение без Wine и Windows-компонентов.")).font(RadminFont.text(12)).fixedSize(horizontal: false, vertical: true)
                    Text(L("Лицензии: GPL-3.0 и MIT. Полные уведомления о зависимостях находятся в Resources внутри приложения.")).font(RadminFont.text(12)).opacity(0.75).fixedSize(horizontal: false, vertical: true)
                }
            }
        } buttons: { EmptyView() }.onExitCommand { model.showAbout = false }
    }
}
