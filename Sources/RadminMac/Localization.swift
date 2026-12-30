// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RadminCore
import SwiftUI

/// Looks up interface text in the language chosen in the settings, or by macOS.
/// Keys are the original Russian text; see packaging/Localizations.
@MainActor func L(_ key: String, _ arguments: any CVarArg...) -> String {
    let format = InterfaceLanguage.bundle.localizedString(forKey: key, value: key, table: nil)
    return arguments.isEmpty ? format : String(format: format, locale: .current, arguments: arguments)
}

@MainActor
final class InterfaceLanguage: ObservableObject {
    static let shared = InterfaceLanguage()
    static private(set) var bundle = Bundle.main
    /// nil follows macOS.
    @Published private(set) var code: String?
    static var current: String { shared.code ?? Bundle.main.preferredLocalizations.first ?? "en" }
    /// Arabic and Hebrew mirror the window even if only this app uses that language.
    static var direction: LayoutDirection { Locale.Language(identifier: current).characterDirection == .rightToLeft ? .rightToLeft : .leftToRight }
    static let available: [(code: String, native: String, english: String)] = Bundle.main.localizations.filter { $0 != "Base" }.map { code in
        let native = Locale(identifier: code).localizedString(forIdentifier: code) ?? code
        return (code, native.prefix(1).uppercased() + native.dropFirst(), Locale(identifier: "en").localizedString(forIdentifier: code) ?? code)
    }.sorted { $0.english < $1.english }
    private init() {
        let saved = UserDefaults.standard.string(forKey: "interfaceLanguage")
        if let saved, let bundle = Self.load(saved) { code = saved; Self.bundle = bundle }
    }
    private static func load(_ code: String) -> Bundle? { Bundle.main.path(forResource: code, ofType: "lproj").flatMap(Bundle.init(path:)) }
    func select(_ choice: String?) {
        guard choice != code else { return }
        let store = UserDefaults.standard
        if let choice {
            guard let bundle = Self.load(choice) else { return }
            Self.bundle = bundle
            store.set(choice, forKey: "interfaceLanguage")
            // Standard macOS menus follow at the next launch.
            store.set([choice], forKey: "AppleLanguages")
        } else {
            Self.bundle = .main
            store.removeObject(forKey: "interfaceLanguage"); store.removeObject(forKey: "AppleLanguages")
        }
        code = choice
    }
}

/// Translates the engine's successful results.
@MainActor func localizedEngineMessage(_ message: String) -> String {
    for (prefix, key) in [("Joined ", "Вы вошли в сеть %@"), ("Created ", "Сеть %@ создана")] where message.hasPrefix(prefix) {
        return L(key, String(message.dropFirst(prefix.count)))
    }
    let approval = "; waiting for administrator approval"
    if message.hasPrefix("Requested membership in "), message.hasSuffix(approval) {
        return L("Запрос на вход в сеть %@ отправлен; ожидается одобрение администратора",
                 String(message.dropFirst("Requested membership in ".count).dropLast(approval.count)))
    }
    if message.hasSuffix(" peer retries queued with adaptive recovery.") { return L("Повторное соединение с участниками запущено.") }
    if message == "Left network" { return L("Вы вышли из сети") }
    if message == "Deleted network" { return L("Сеть удалена") }
    // The member list already shows the outcome.
    if message.hasSuffix(" completed") { return "" }
    return message
}

@MainActor extension EngineFailure {
    /// Plain explanation without codes; the original text is in the connection details.
    var text: String {
        switch self {
        case .nameTaken: return L("Это имя сети уже занято. Выберите другое.")
        case .createRefused: return L("Не удалось создать сеть. Проверьте имя и пароль и повторите попытку.")
        case .joinRefused: return L("Вход в сеть отклонён. Проверьте имя сети и пароль.")
        case .leaveRefused: return L("Не удалось выйти из сети. Повторите попытку позже.")
        case .lastAdministrator: return L("Вы последний администратор. При выходе сеть будет удалена для всех участников.")
        case .operationRefused: return L("Сервер отклонил операцию с сетью.")
        case .wrongPassword: return L("Неверный пароль сети.")
        case .passwordLength: return L("Пароль: от 6 до 256 символов.")
        case .invalidNetworkInput: return L("Недопустимое имя сети или пароль. Сократите их или уберите специальные символы.")
        case .invalidDeviceName: return L("Недопустимое имя устройства. Проверьте имя этого Mac.")
        case .busyQueue: return L("Слишком много команд в очереди. Повторите чуть позже.")
        case .noAnswer: return L("Сервер не ответил вовремя. Повторите попытку.")
        case .serverUnreachable: return L("Сервер Radmin недоступен. Проверьте подключение к Интернету.")
        case .connectionLost: return L("Связь с сервером Radmin прервана. Подключитесь снова.")
        case .keychain: return L("Нет доступа к данным устройства в Связке ключей. Разблокируйте её и повторите попытку.")
        case .registration: return L("Не удалось подтвердить регистрацию устройства. Новая регистрация не выполнена, чтобы сохранить прежнюю.")
        case .proxy: return L("Прокси-сервер недоступен или отклонил соединение. Проверьте его настройки.")
        case .adapterUnavailable: return L("Служба адаптера недоступна. Переустановите её в настройках.")
        case .adapterBusy: return L("Адаптер занят другим сеансом Radmin. Сначала отключите его.")
        case .adapterFailed: return L("Не удалось настроить сетевой адаптер. Повторите попытку.")
        case .adapterTimeout: return L("Время ожидания разрешения для адаптера истекло.")
        case .administratorCancelled: return L("Запрос администратора отменён или адаптер не удалось настроить.")
        case .installationFailed: return L("Не удалось установить службу адаптера. Повторите попытку.")
        case .serviceOwnedByAnotherUser: return L("Служба адаптера принадлежит другому пользователю этого Mac.")
        case .damagedApplication: return L("Приложение повреждено. Установите его заново.")
        case .peerNotResponding: return L("Участник не отвечает. Возможно, его брандмауэр блокирует соединение.")
        case .peerNotConnected: return L("Нет соединения")
        case .engineStopped: return L("Движок VPN неожиданно остановился. Подключитесь снова.")
        case .unknown: return L("Что-то пошло не так. Повторите попытку.")
        }
    }
}
