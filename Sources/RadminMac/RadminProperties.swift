// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI
import RadminCore

/// Frame of the Windows client, whose title interrupts the upper edge.
struct RadminGroup<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let colors = RadminColors(dark: scheme == .dark)
        VStack(alignment: .leading, spacing: 7) { content }
            .padding(.horizontal, 9).padding(.top, 15).padding(.bottom, 11).frame(maxWidth: .infinity, alignment: .leading)
            .background(colors.panel, in: RoundedRectangle(cornerRadius: 11))
            .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(colors.dark ? .black : .white, lineWidth: 1.5))
            .overlay(alignment: .topLeading) {
                Text(title).font(RadminFont.text(14)).foregroundStyle(colors.dark ? Color(rgb: 0x3D7BB9) : Color(rgb: 0x07ADCC)).fixedSize()
                    .padding(.horizontal, 3).background(alignment: .bottom) { colors.panel.frame(height: 9) }
                    .padding(.leading, 11).offset(y: -9)
            }.padding(.top, 9)
    }
}

/// Labels of one width, and values that wrap instead of being cut.
private struct PropertyGrid: View {
    let rows: [(label: String, value: String)]
    var body: some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 7, verticalSpacing: 7) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                GridRow {
                    Text(row.label).fixedSize()
                    Text(verbatim: row.value).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                }.accessibilityElement(children: .combine)
            }
        }.font(RadminFont.text(14))
    }
}

struct MemberPropertiesDialog: View {
    @ObservedObject var model: RuntimeModel
    let selection: RuntimeModel.MemberSelection
    var body: some View {
        let peer = model.snapshot?.peers[String(selection.peer.id)] ?? selection.peer
        RadminDialog(title: L("Свойства: %@", peer.peer.name), width: 340, close: { model.properties = nil }) {
            RadminGroup(title: L("Свойства")) {
                PropertyGrid(rows: [(L("Имя:"), peer.peer.name), ("ID:", String(peer.id)), ("IPv4:", peer.peer.vip), ("IPv6:", peer.peer.ipv6 ?? L("Н/Д"))])
            }
            RadminGroup(title: L("Состояние сети")) {
                PropertyGrid(rows: [(L("Имя сети:"), selection.network.name), (L("Роль:"), model.snapshot?.isAdministrator(peer.id, of: selection.network) == true ? L("Администратор") : L("Участник"))])
            }
            RadminGroup(title: L("Статус подключения")) {
                PropertyGrid(rows: [(L("Статус:"), state(peer)), (L("Тип канала:"), peer.channel ?? L("Н/Д"))])
            }
        } buttons: { EmptyView() }.onExitCommand { model.properties = nil }
    }
    private func state(_ peer: EnginePeerView) -> String {
        switch peer.status {
        case "Offline", "Unavailable": L("Не в сети")
        case "Connecting": L("Подключение…")
        default: L("В сети")
        }
    }
}

struct NetworkPropertiesDialog: View {
    @ObservedObject var model: RuntimeModel
    let network: EngineNetwork
    var body: some View {
        let others = model.snapshot?.peers.values.filter { $0.peer.networkIds.contains(network.id) }.count ?? 0
        RadminDialog(title: L("Свойства: %@", network.name), width: 340, close: { model.networkProperties = nil }) {
            RadminGroup(title: L("Информация")) {
                PropertyGrid(rows: [(L("Имя сети:"), network.name), (L("Роль в сети:"), model.snapshot?.isAdministrator(model.deviceRID, of: network) == true ? L("Администратор") : L("Участник")),
                                    (L("Участники сети:"), String(others + 1))])
            }
            if model.disabledNetworks.contains(network.id) { Text(L("Сеть отключена")).font(RadminFont.text(14)) }
        } buttons: { EmptyView() }.onExitCommand { model.networkProperties = nil }
    }
}

/// "Confirm action" question of the Windows client. The names it is about are in bold.
struct ConfirmationDialog: View {
    let title: String, question: String
    var names: [String] = []
    var accept = L("Да"), refuse = L("Нет")
    /// Off when nothing can be undone: the Return key must not decide.
    var returnAccepts = true
    let close: () -> Void, action: () -> Void
    @Environment(\.colorScheme) private var scheme
    private var text: AttributedString {
        var text = AttributedString(question)
        for name in names { if let range = text.range(of: name) { text[range].font = RadminFont.bold(13) } }
        return text
    }
    var body: some View {
        let dark = scheme == .dark
        RadminDialog(title: title, width: 330, close: close) {
            HStack(alignment: .top, spacing: 16) {
                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 20)).foregroundStyle(Color(rgb: 0xF97A2F), .white)
                    .frame(width: 40, height: 40).background(Color(rgb: 0xF97A2F), in: Circle()).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 10) {
                    Text(L("Подтвердить действие")).font(RadminFont.text(17))
                    Text(text).font(RadminFont.text(13)).fixedSize(horizontal: false, vertical: true)
                }
            }.padding(.top, 5).padding(.bottom, 3)
        } buttons: {
            Button(accept) { close(); action() }.buttonStyle(RadminActionButton(dark: dark, highlighted: true, dialog: true)).keyboardShortcut(returnAccepts ? .defaultAction : nil)
            Button(refuse, action: close).buttonStyle(RadminActionButton(dark: dark, dialog: true))
        }.onExitCommand(perform: close)
    }
}
