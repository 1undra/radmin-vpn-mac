// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import SwiftUI

/// Looks up interface text in the language macOS selected for this app.
/// Keys are the original Russian text; see packaging/Localizations.
func L(_ key: String, _ arguments: any CVarArg...) -> String {
    let format = Bundle.main.localizedString(forKey: key, value: key, table: nil)
    return arguments.isEmpty ? format : String(format: format, locale: .current, arguments: arguments)
}

/// Arabic and Hebrew mirror the window even if only this app uses that language.
let interfaceLayoutDirection: LayoutDirection = {
    let language = Bundle.main.preferredLocalizations.first ?? "en"
    return Locale.Language(identifier: language).characterDirection == .rightToLeft ? .rightToLeft : .leftToRight
}()

/// Translates the engine's common English results. Unknown text, including
/// technical errors, is shown unchanged so that no detail is lost.
func localizedEngineMessage(_ message: String) -> String {
    for (prefix, key) in [("Joined ", "Вы вошли в сеть %@"), ("Created ", "Сеть %@ создана")] where message.hasPrefix(prefix) {
        return L(key, String(message.dropFirst(prefix.count)))
    }
    let approval = "; waiting for administrator approval"
    if message.hasPrefix("Requested membership in "), message.hasSuffix(approval) {
        return L("Запрос на вход в сеть %@ отправлен; ожидается одобрение администратора",
                 String(message.dropFirst("Requested membership in ".count).dropLast(approval.count)))
    }
    if message.hasPrefix("Network join refused (server status ") { return L("Вход в сеть отклонён. Проверьте имя сети и пароль.") + " (\(message))" }
    if message.hasPrefix("Network operation refused (server error ") { return L("Сервер отклонил операцию с сетью.") + " (\(message))" }
    if message.hasSuffix(" peer retries queued with adaptive recovery.") { return L("Повторное соединение с участниками запущено.") }
    switch message {
    case "Left network": return L("Вы вышли из сети")
    case "Network password authentication failed; check the password": return L("Неверный пароль сети.")
    case "Too many network commands are waiting. Try again shortly.": return L("Слишком много команд в очереди. Повторите чуть позже.")
    case "Administrator authorization was cancelled or native interface setup failed": return L("Запрос администратора отменён или адаптер не удалось настроить.")
    case "Interface authorization timed out": return L("Время ожидания разрешения для адаптера истекло.")
    default: return message
    }
}
