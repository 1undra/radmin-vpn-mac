// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI
import RadminCore

/// Text sizes measured on the Windows client's own screenshots.
enum RadminFont {
    static func text(_ size: CGFloat) -> Font { .custom("Tahoma", size: size) }
    static func bold(_ size: CGFloat) -> Font { .custom("Tahoma-Bold", size: size) }
}

/// A window of the Windows client: title, close button, content and bottom buttons.
struct RadminDialog<Content: View, Buttons: View>: View {
    let title: String
    var width: CGFloat = 437
    var closeDisabled = false
    let close: () -> Void
    @ViewBuilder let content: Content
    @ViewBuilder let buttons: Buttons
    @Environment(\.colorScheme) private var scheme
    private var colors: RadminColors { RadminColors(dark: scheme == .dark) }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text(title).font(RadminFont.text(17)).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                Button(action: close) {
                    Image(systemName: "xmark").font(.system(size: 15)).frame(width: 40, height: 40).contentShape(Rectangle())
                }.buttonStyle(.plain).disabled(closeDisabled).accessibilityLabel(L("Отмена"))
            }.padding(.leading, 12).frame(height: 40).background(colors.titleBar)
            VStack(alignment: .leading, spacing: 11) {
                content
                HStack(spacing: 6) { Spacer(minLength: 0); buttons }
            }.padding(11)
        }.font(RadminFont.text(15)).foregroundStyle(colors.text).frame(width: width)
            .fixedSize(horizontal: false, vertical: true).background(colors.background).tint(RadminColors.teal)
    }
}

/// Text box of the Windows client, with its blue outline while editing.
private struct RadminFieldBox: ViewModifier {
    let focused: Bool
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        let colors = RadminColors(dark: scheme == .dark)
        content.textFieldStyle(.plain).font(RadminFont.text(15)).foregroundStyle(colors.text)
            .padding(.horizontal, 7).frame(height: 30)
            .background(colors.field, in: RoundedRectangle(cornerRadius: 5))
            .overlay { RoundedRectangle(cornerRadius: 5).strokeBorder(focused ? colors.fieldFocus : colors.fieldBorder, lineWidth: 1) }
    }
}

struct RadminNetworkSheet: View {
    private enum Field { case name, password, confirmation, search }
    @ObservedObject var model: RuntimeModel
    let creating: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @FocusState private var focus: Field?
    @State private var password = ""
    @State private var confirmation = ""
    @State private var query = ""
    @State private var game: String?
    private var colors: RadminColors { RadminColors(dark: scheme == .dark) }
    private var needsPassword: Bool { creating || model.privateNetwork }
    private var valid: Bool {
        guard needsPassword else { return game != nil }
        return !model.networkName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            password.utf16.count >= 6 && password.utf16.count <= 256 && (!creating || password == confirmation)
    }
    private var hint: String? {
        if needsPassword && !password.isEmpty {
            if password.utf16.count < 6 || password.utf16.count > 256 { return L("Пароль: от 6 до 256 символов.") }
            if creating && !confirmation.isEmpty && password != confirmation { return L("Пароли не совпадают.") }
        }
        return model.operationMessage.isEmpty ? nil : model.operationMessage
    }
    var body: some View {
        RadminDialog(title: creating ? L("Создать сеть") : L("Присоединиться к сети"), closeDisabled: model.operationPending, close: { dismiss() }) {
            if creating {
                fields.padding(.top, 2)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .bottom, spacing: 3) {
                        tab(L("Частная сеть"), privateNetwork: true)
                        tab(L("Игровая сеть"), privateNetwork: false)
                    }
                    Group { if model.privateNetwork { fields } else { games } }
                        .padding(11).frame(maxWidth: .infinity, alignment: .leading)
                        .background(colors.tab, in: UnevenRoundedRectangle(bottomLeadingRadius: 10, bottomTrailingRadius: 10, topTrailingRadius: 10))
                }
            }
            if let hint {
                Text(hint).font(RadminFont.text(13)).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            }
        } buttons: {
            if model.operationPending { ProgressView().controlSize(.small) }
            Button(creating ? L("Создать") : L("Подключиться"), action: submit)
                .buttonStyle(RadminActionButton(dark: colors.dark, highlighted: true, dialog: true))
                .keyboardShortcut(.defaultAction).disabled(!valid || model.operationPending)
            Button(L("Отмена")) { dismiss() }.buttonStyle(RadminActionButton(dark: colors.dark, dialog: true))
                .keyboardShortcut(.cancelAction).disabled(model.operationPending)
        }
        .interactiveDismissDisabled(model.operationPending)
        .onAppear { model.operationMessage = ""; focus = needsPassword ? .name : .search }
        .onDisappear { password = ""; confirmation = ""; model.networkPassword = "" }
    }
    private var fields: some View {
        VStack(spacing: 6) {
            row(L("Имя сети:")) { TextField("", text: $model.networkName).focused($focus, equals: .name).modifier(RadminFieldBox(focused: focus == .name)) }
            row(L("Пароль:")) { SecureField("", text: $password).focused($focus, equals: .password).modifier(RadminFieldBox(focused: focus == .password)) }
            if creating {
                row(L("Повторите пароль:")) { SecureField("", text: $confirmation).focused($focus, equals: .confirmation).modifier(RadminFieldBox(focused: focus == .confirmation)) }
            }
        }.disabled(model.operationPending)
    }
    private func row(_ label: String, @ViewBuilder field: () -> some View) -> some View {
        HStack(spacing: 6) {
            Text(label).fixedSize(horizontal: false, vertical: true).frame(width: creating ? 132 : 122, alignment: .leading).accessibilityHidden(true)
            field().accessibilityLabel(label)
        }
    }
    private var games: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 6) {
                Text(L("В какую игру хотите сыграть?")).lineLimit(2).minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                HStack(spacing: 4) {
                    TextField("", text: $query, prompt: Text(L("Поиск"))).focused($focus, equals: .search).accessibilityLabel(L("Поиск"))
                    Image(systemName: "magnifyingglass").font(.system(size: 16, weight: .semibold)).accessibilityHidden(true)
                }.modifier(RadminFieldBox(focused: focus == .search)).frame(width: 172)
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(model.gameNetworks) { network in
                        Button { game = network.name } label: {
                            HStack(spacing: 5) {
                                Text(verbatim: "\(network.reportedCount)").font(RadminFont.bold(11)).foregroundStyle(.white)
                                    .frame(minWidth: 30).frame(height: 15)
                                    .background(network.reportedCount >= 150 ? RadminColors.crowded : RadminColors.badge, in: Capsule())
                                Text(network.name).lineLimit(1)
                                Spacer(minLength: 0)
                            }.padding(.horizontal, 6).frame(height: 22)
                                .background(game == network.name ? colors.selected : .clear, in: RoundedRectangle(cornerRadius: 4)).contentShape(Rectangle())
                        }.buttonStyle(.plain).simultaneousGesture(TapGesture(count: 2).onEnded { game = network.name; submit() })
                            .accessibilityAddTraits(game == network.name ? .isSelected : [])
                    }
                }.padding(4)
            }.frame(height: 340).background(colors.list, in: RoundedRectangle(cornerRadius: 6))
                .overlay {
                    if model.searchPending && model.gameNetworks.isEmpty { ProgressView().controlSize(.small) }
                    else if model.gameNetworks.isEmpty { Text(L("Ничего не найдено")).font(RadminFont.text(13)).opacity(0.7) }
                }
        }.disabled(model.operationPending)
            .task(id: query) {
                // Wait for a pause in typing before asking the server.
                do { try await Task.sleep(for: .milliseconds(query.isEmpty ? 0 : 400)) } catch { return }
                game = nil
                model.searchGames(query.trimmingCharacters(in: .whitespacesAndNewlines))
            }
    }
    private func tab(_ title: String, privateNetwork: Bool) -> some View {
        let selected = model.privateNetwork == privateNetwork
        return Button { model.privateNetwork = privateNetwork; model.operationMessage = ""; focus = privateNetwork ? .name : .search } label: {
            Text(title).font(RadminFont.bold(15)).lineLimit(1).padding(.horizontal, 11).frame(height: selected ? 30 : 26)
                .background(selected ? colors.tab : colors.tabInactive, in: UnevenRoundedRectangle(topLeadingRadius: 9, topTrailingRadius: 9))
                .opacity(selected || !colors.dark ? 1 : 0.75).contentShape(Rectangle())
        }.buttonStyle(.plain).disabled(model.operationPending).accessibilityAddTraits(selected ? .isSelected : [])
    }
    private func submit() {
        guard valid, !model.operationPending else { return }
        if creating { model.createNetwork(name: model.networkName, password: password) }
        else if model.privateNetwork { model.networkPassword = password; model.join() }
        else if let game { model.join(game: game) }
        password = ""; confirmation = ""
    }
}

struct RadminDepartureDialog: View {
    @ObservedObject var model: RuntimeModel
    let departure: RuntimeModel.Departure
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let dark = scheme == .dark
        RadminDialog(title: L("Выйти из сети"), width: 400, close: { model.departure = nil }) {
            Text(L("Выйти из сети «%@»?", departure.network.name)).font(RadminFont.bold(15)).fixedSize(horizontal: false, vertical: true)
            Text(departure.deletes ? L("Вы последний администратор. При выходе сеть будет удалена для всех участников.") : L("Для повторного входа в закрытую сеть понадобится её пароль."))
                .fixedSize(horizontal: false, vertical: true)
        } buttons: {
            Button(departure.deletes ? L("Выйти и удалить сеть") : L("Выйти из сети")) { model.departure = nil; model.leave(departure) }
                .buttonStyle(RadminActionButton(dark: dark, dialog: true))
            // Return keeps the network: leaving, and above all deleting, needs a deliberate click.
            Button(L("Отмена")) { model.departure = nil }.buttonStyle(RadminActionButton(dark: dark, highlighted: true, dialog: true))
                .keyboardShortcut(.defaultAction)
        }.onExitCommand { model.departure = nil }
    }
}

struct RadminBridgeDialog: View {
    @ObservedObject var model: RuntimeModel
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let dark = scheme == .dark
        let outdated = model.bridgeService == .outdated
        RadminDialog(title: outdated ? L("Служба адаптера устарела") : L("Однократная настройка адаптера"), closeDisabled: model.bridgeInstallPending, close: { model.showBridgeSetup = false }) {
            Text(outdated ? L("Приложение обновлено, а служба адаптера — нет. Обновите её, чтобы исправления заработали.") : L("Установите системный помощник Radmin VPN один раз. После этого подключение и переподключение не требуют пароля администратора для адаптера.")).fixedSize(horizontal: false, vertical: true)
            Text(L("Помощник создаёт только адаптер Radmin. Движок и ключи остаются в вашем пользовательском процессе.")).font(RadminFont.text(13)).opacity(0.8).fixedSize(horizontal: false, vertical: true)
            if !model.bridgeInstallMessage.isEmpty { Text(model.bridgeInstallMessage).font(RadminFont.text(13)).fixedSize(horizontal: false, vertical: true).textSelection(.enabled) }
        } buttons: {
            if model.bridgeInstallPending { ProgressView().controlSize(.small) }
            Button(L("Установить и подключить")) { model.installBridgeService(connectAfter: true) }
                .buttonStyle(RadminActionButton(dark: dark, highlighted: true, dialog: true)).keyboardShortcut(.defaultAction).disabled(model.bridgeInstallPending)
            Button(L("Позже")) { model.postponeBridgeSetup() }.buttonStyle(RadminActionButton(dark: dark, dialog: true))
                .keyboardShortcut(.cancelAction).disabled(model.bridgeInstallPending)
        }.interactiveDismissDisabled(model.bridgeInstallPending)
    }
}
