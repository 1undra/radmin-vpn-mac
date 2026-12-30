// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI

struct RadminPreferences: View {
    private enum Section { case theme, language, advanced, notifications }
    @ObservedObject var model: RuntimeModel
    @ObservedObject private var language = InterfaceLanguage.shared
    @AppStorage("appearance") private var appearance = RadminAppearance.dark.rawValue
    @AppStorage("checkUpdates") private var checkUpdates = true
    @AppStorage("notifications") private var notifications = true
    @AppStorage("notificationSound") private var notificationSound = true
    @Environment(\.colorScheme) private var scheme
    @State private var section = Section.theme
    @State private var query = ""
    @State private var proxy = ProxySettings()
    @State private var savedProxy = ProxySettings()
    private var colors: RadminColors { RadminColors(dark: scheme == .dark) }
    var body: some View {
        VStack(spacing: 0) {
            WindowBar(title: L("Настройки"))
            panes
        }.frame(maxWidth: .infinity, maxHeight: .infinity).background(colors.background).ignoresSafeArea(.container, edges: .top)
            // The hidden macOS title bar adds its own height to the window.
            .frame(width: 580, height: 492)
            .preferredColorScheme(RadminAppearance(rawValue: appearance)?.scheme).tint(RadminColors.teal)
            .environment(\.layoutDirection, InterfaceLanguage.direction)
            .onAppear { savedProxy = ProxySettings.load(); proxy = savedProxy }
    }
    private var panes: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(spacing: 0) {
                item(L("Тема"), image: .palette, .theme)
                item(L("Язык"), image: .language, .language)
                item(L("Дополнительно"), image: .server, .advanced)
                item(L("Уведомления"), image: .bell, .notifications)
                Spacer(minLength: 0)
            }.padding(.vertical, 4).frame(width: 175).background(colors.card, in: RoundedRectangle(cornerRadius: 6))
            Group {
                switch section {
                case .theme: page { themes }
                case .language: languages
                case .advanced: page { advanced }
                case .notifications: page { notificationOptions }
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }.padding(12).font(RadminFont.text(15)).foregroundStyle(colors.text)
    }
    /// Translations vary in length: wrap text fully and scroll if necessary.
    private func page(@ViewBuilder _ content: () -> some View) -> some View {
        ScrollView { VStack(alignment: .leading, spacing: 13) { content() }.frame(maxWidth: .infinity, alignment: .topLeading).padding(.trailing, 6) }.scrollIndicatorsFlash(onAppear: true)
    }
    @ViewBuilder private var themes: some View {
        Text(L("Выберите цветовую схему"))
        ForEach(RadminAppearance.allCases, id: \.rawValue) { theme in
            Button { appearance = theme.rawValue } label: { HStack(spacing: 8) { radio(appearance == theme.rawValue); Text(theme.title) }.contentShape(Rectangle()) }
                .buttonStyle(.plain).accessibilityAddTraits(appearance == theme.rawValue ? .isSelected : [])
        }
    }
    private var languages: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(L("Выберите язык"))
            TextField("", text: $query, prompt: Text(L("Поиск"))).modifier(RadminFieldBox(focused: false)).accessibilityLabel(L("Поиск"))
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if query.isEmpty { languageRow(nil, L("Автоматически"), "macOS") }
                    ForEach(InterfaceLanguage.available.filter { query.isEmpty || $0.native.localizedStandardContains(query) || $0.english.localizedStandardContains(query) }, id: \.code) {
                        languageRow($0.code, $0.native, $0.english)
                    }
                }.padding(6)
            }.background(colors.list, in: RoundedRectangle(cornerRadius: 6))
        }
    }
    private func languageRow(_ code: String?, _ title: String, _ detail: String) -> some View {
        Button { language.select(code) } label: {
            HStack(spacing: 10) {
                radio(language.code == code)
                VStack(alignment: .leading, spacing: 0) { Text(verbatim: title); Text(verbatim: detail).font(RadminFont.text(12)).opacity(0.6) }
                Spacer(minLength: 0)
            }.padding(.horizontal, 4).frame(height: 38).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(language.code == code ? .isSelected : [])
    }
    @ViewBuilder private var advanced: some View {
        toggle(L("Проверять обновления автоматически"), $checkUpdates).onChange(of: checkUpdates) { _, on in if on { model.checkForUpdate(force: true) } }
        toggle(L("Использовать прокси-сервер"), $proxy.enabled).onChange(of: proxy.enabled) { _, on in
            // Turning the proxy off needs no further confirmation.
            if !on && savedProxy.enabled { saveProxy() }
        }
        VStack(spacing: 7) {
            proxyRow(L("Адрес")) { TextField("", text: $proxy.host, prompt: Text(verbatim: "proxy.example.com")) }
            proxyRow(L("Порт")) { TextField("", text: $proxy.port, prompt: Text(verbatim: "443")) }
            Divider()
            proxyRow(L("Имя пользователя")) { TextField("", text: $proxy.user) }
            proxyRow(L("Пароль:")) { SecureField("", text: $proxy.password) }
            HStack {
                Spacer()
                Button(L("Сохранить"), action: saveProxy).buttonStyle(RadminActionButton(dark: colors.dark, highlighted: true, dialog: true)).disabled(!proxy.valid || proxy == savedProxy)
            }
        }.padding(11).background(colors.card, in: RoundedRectangle(cornerRadius: 9)).disabled(!proxy.enabled).opacity(proxy.enabled ? 1 : 0.55)
        Divider()
        toggle(L("Использовать только relay"), $model.forceRelay).disabled(model.active)
        note(model.active ? L("Для изменения способа соединения сначала отключите VPN кнопкой питания.") : L("Relay передаёт трафик через сервер, когда прямое соединение недоступно."))
        Divider()
        Text(model.bridgeService == .missing ? L("Адаптер без повторного пароля администратора") : model.bridgeService == .outdated ? L("Служба адаптера устарела") : L("Служба адаптера установлена"))
        Button(model.bridgeService == .missing ? L("Установить службу один раз…") : L("Обновить службу адаптера…")) { model.installBridgeService() }
            .buttonStyle(RadminActionButton(dark: colors.dark, highlighted: true, dialog: true))
            .disabled(model.active || model.bridgeInstallPending)
        note(model.bridgeInstallMessage.isEmpty ? L("Одно подтверждение администратора при установке. Затем переподключения используют системную службу.") : model.bridgeInstallMessage)
        Divider()
        toggle(L("Режим анализа чата"), Binding { model.analyzing } set: { model.setAnalysis($0) })
        note(L("Записывает нераспознанные данные Radmin в файл на этом Mac, включая текст сообщений. Ничего не отправляется."))
        Button(L("Показать файл")) { model.showAnalysis() }
            .buttonStyle(RadminActionButton(dark: colors.dark, highlighted: true, dialog: true)).disabled(!model.analyzing)
    }
    @ViewBuilder private var notificationOptions: some View {
        toggle(L("Уведомления на рабочем столе"), $notifications).onChange(of: notifications) { _, on in
            guard on else { return }
            Task {
                // macOS asks only once; after a refusal only its own settings can allow them again.
                if await !Notifier.shared.authorize() {
                    notifications = false
                    if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") { NSWorkspace.shared.open(url) }
                }
            }
        }
        toggle(L("Звук уведомлений"), $notificationSound).disabled(!notifications)
    }
    private func saveProxy() {
        proxy.save()
        savedProxy = proxy
        model.reconnect()
    }
    private func radio(_ selected: Bool) -> some View {
        Image(systemName: selected ? "largecircle.fill.circle" : "circle").font(.system(size: 17)).foregroundStyle(RadminColors.teal).accessibilityHidden(true)
    }
    private func toggle(_ title: String, _ value: Binding<Bool>) -> some View {
        Toggle(isOn: value) { Text(title).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading) }.toggleStyle(RadminSwitchStyle())
    }
    private func note(_ text: String) -> some View { Text(text).font(RadminFont.text(13)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).textSelection(.enabled) }
    private func proxyRow(_ label: String, @ViewBuilder field: () -> some View) -> some View {
        HStack(spacing: 8) {
            Text(label).fixedSize(horizontal: false, vertical: true).frame(width: 120, alignment: .leading).accessibilityHidden(true)
            field().modifier(RadminFieldBox(focused: false)).accessibilityLabel(label)
        }
    }
    private func item(_ title: String, image: RadminIcon, _ target: Section) -> some View {
        Button { section = target } label: {
            HStack(spacing: 8) {
                IconView(image, size: 18).frame(width: 22).foregroundStyle(section == target ? .white : RadminColors.teal)
                Text(title).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(section == target ? .white : colors.text)
                Spacer(minLength: 0)
            }.padding(.horizontal, 11).frame(height: 36).contentShape(Rectangle())
                .background(section == target ? RadminColors.badge : .clear)
        }.buttonStyle(.plain).accessibilityAddTraits(section == target ? .isSelected : [])
    }
}
