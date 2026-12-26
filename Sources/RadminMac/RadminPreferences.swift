// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI

struct RadminPreferences: View {
    @ObservedObject var model: RuntimeModel
    @AppStorage("appearance") private var appearance = RadminAppearance.dark.rawValue
    @Environment(\.colorScheme) private var scheme
    @State private var section = 0
    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 4) {
                item(L("Тема"), image: "paintpalette", index: 0)
                item(L("Подключение"), image: "server.rack", index: 1)
                item(L("О программе"), image: "info.circle", index: 2)
                Spacer()
            }.padding(10).frame(width: 175).background(.quaternary.opacity(0.35))
            Divider()
            // Translations vary in length: wrap text fully and scroll if necessary.
            ScrollView { VStack(alignment: .leading, spacing: 18) {
                switch section {
                case 0:
                    Text(L("Выберите цветовую схему")).font(.headline)
                    Picker(L("Тема"), selection: $appearance) {
                        ForEach(RadminAppearance.allCases, id: \.rawValue) { Text($0.title).tag($0.rawValue) }
                    }.pickerStyle(.radioGroup).labelsHidden()
                case 1:
                    Text(L("Параметры подключения")).font(.headline)
                    LabeledContent(L("Устройство"), value: model.deviceName)
                    Toggle(L("Использовать только relay"), isOn: $model.forceRelay).disabled(model.active)
                    Text(model.active ? L("Для изменения способа соединения сначала отключите VPN кнопкой питания.") : L("Relay передаёт трафик через сервер, когда прямое соединение недоступно."))
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                    Divider()
                    Text(model.bridgeServiceInstalled ? L("Служба адаптера установлена") : L("Адаптер без повторного пароля администратора")).font(.system(size: 12, weight: .medium))
                    Button(model.bridgeServiceInstalled ? L("Обновить службу адаптера…") : L("Установить службу один раз…")) { model.installBridgeService() }
                        .disabled(model.active || model.bridgeInstallPending)
                    Text(model.bridgeInstallMessage.isEmpty ? L("Одно подтверждение администратора при установке. Затем переподключения используют системную службу.") : model.bridgeInstallMessage)
                        .font(.system(size: 11)).foregroundStyle(.secondary).textSelection(.enabled)
                    Divider()
                    Text(L("Язык интерфейса: русский")).font(.system(size: 12))
                    Text(L("Прокси-сервер и автоматическое обновление в этой версии не поддерживаются."))
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                default:
                    if let logo = scheme == .dark ? RadminAssets.logo : RadminAssets.banner { Image(nsImage: logo).resizable().interpolation(.high).scaledToFit().frame(height: 64).accessibilityHidden(true) }
                    Text(L("Radmin VPN для macOS")).font(.headline)
                    Text(L("Версия 0.3.3 · SwiftUI · OpenRad 2.0.1"))
                    Text(L("Независимый совместимый клиент. Не связан с Famatech. Нативное подключение без Wine и Windows-компонентов."))
                        .font(.system(size: 12)).foregroundStyle(.secondary)
                    Link(L("Исходный движок OpenRad"), destination: URL(string: "https://github.com/gringoestrangeiro/openrad")!)
                    Text(L("Лицензии: GPL-3.0 и MIT. Полные уведомления о зависимостях находятся в Resources внутри приложения."))
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }.fixedSize(horizontal: false, vertical: true).padding(24).frame(maxWidth: .infinity, alignment: .topLeading) }
        }.frame(width: 560, height: 500).navigationTitle(L("Настройки"))
            .preferredColorScheme(RadminAppearance(rawValue: appearance)?.scheme).tint(RadminColors.teal)
    }
    private func item(_ title: String, image: String, index: Int) -> some View {
        Button { section = index } label: {
            HStack(spacing: 8) {
                Image(systemName: image).font(.system(size: 15)).frame(width: 20).foregroundStyle(RadminColors.teal)
                Text(title).font(.system(size: 12)).lineLimit(1).fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 0)
            }.padding(.horizontal, 8).frame(height: 34).contentShape(Rectangle())
                .background(section == index ? Color.accentColor.opacity(0.2) : .clear, in: RoundedRectangle(cornerRadius: 6))
        }.buttonStyle(.plain)
    }
}
