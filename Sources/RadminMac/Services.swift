// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import RadminCore
import Security
import UserNotifications

enum AppInfo {
    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
    static let repository = "1undra/radmin-vpn-mac"
    static let website = URL(string: "https://github.com/1undra/radmin-vpn-mac")!
}

/// Pages opened by the Windows client's Help menu.
enum SupportPage {
    case help, bug, feature, community, discord
    @MainActor func open(device: UInt64?) {
        let locale = InterfaceLanguage.current
        let language = locale.split(separator: "-").first.map(String.init) ?? "en"
        // The site has its own list of languages and falls back to English.
        let translated = ["fr", "de", "es", "it", "ru", "ja", "ko", "pl", "tr", "nl"].contains(language)
        let site = "https://www.radmin-vpn.com/" + (translated ? language + "/" : "")
        let url: String, category: String?
        switch self {
        case .help: (url, category) = (site + "help/", nil)
        case .bug: (url, category) = (site + "support/", "bug")
        case .feature: (url, category) = (site + "support/", "feature")
        case .community: (url, category) = ("https://radmin-club.com/radmin-vpn/?sort=popular", nil)
        case .discord: (url, category) = ("https://www.radmin-vpn.com/link.php?page=discord", nil)
        }
        guard var parts = URLComponents(string: url) else { return }
        if let category {
            // The version is this application's own, so a report is never mistaken for the Windows client.
            parts.queryItems = [.init(name: "category", value: category), .init(name: "lng", value: locale.replacingOccurrences(of: "-", with: "_")),
                                .init(name: "ver", value: "\(AppInfo.version)-mac-unofficial"), .init(name: "beta", value: "n")]
            if let device { parts.queryItems?.append(.init(name: "rid", value: String(device))) }
        }
        if let page = parts.url { NSWorkspace.shared.open(page) }
    }
}

/// Text log in the format of the Windows client, readable by this user only.
@MainActor
final class ServiceLog {
    static let shared = ServiceLog()
    private let file = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/RadminVPN/service.log")
    private let limit: UInt64 = 1_048_576
    func write(_ text: String, _ level: LogLine.Level = .info) {
        let manager = FileManager.default
        try? manager.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        if let size = (try? manager.attributesOfItem(atPath: file.path))?[.size] as? UInt64, size > limit {
            let previous = file.deletingPathExtension().appendingPathExtension("old.log")
            try? manager.removeItem(at: previous)
            try? manager.moveItem(at: file, to: previous)
        }
        if !manager.fileExists(atPath: file.path) { manager.createFile(atPath: file.path, contents: nil, attributes: [.posixPermissions: 0o600]) }
        guard let handle = try? FileHandle(forWritingTo: file) else { return }
        defer { try? handle.close() }
        _ = try? handle.seekToEnd()
        try? handle.write(contentsOf: Data(LogLine.format(text, level: level, at: Date()).utf8))
    }
    func open() {
        if !FileManager.default.fileExists(atPath: file.path) { write("Log created") }
        NSWorkspace.shared.open(file)
    }
}

struct ProxySettings: Equatable {
    var enabled = false, host = "", port = "443", user = "", password = ""
    private static let service = "dev.radminvpn.mac.proxy"
    private static var query: [String: Any] { [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: "proxy"] }
    var valid: Bool {
        let host = host.trimmingCharacters(in: .whitespaces)
        return !host.isEmpty && !host.contains(where: \.isWhitespace) && !host.contains("/") && (UInt16(port) ?? 0) > 0 && !user.contains(":")
    }
    static func load() -> ProxySettings {
        let store = UserDefaults.standard
        var settings = ProxySettings(enabled: store.bool(forKey: "proxyEnabled"), host: store.string(forKey: "proxyHost") ?? "",
                                     port: store.string(forKey: "proxyPort") ?? "443", user: store.string(forKey: "proxyUser") ?? "")
        // The Keychain is only read when a password was actually saved.
        if store.bool(forKey: "proxyHasPassword") {
            var request = query, item: CFTypeRef?
            request[kSecReturnData as String] = true
            if SecItemCopyMatching(request as CFDictionary, &item) == errSecSuccess, let data = item as? Data { settings.password = String(decoding: data, as: UTF8.self) }
        }
        return settings
    }
    @discardableResult func save() -> Bool {
        let store = UserDefaults.standard
        SecItemDelete(Self.query as CFDictionary)
        var saved = true
        if !password.isEmpty {
            var item = Self.query
            item[kSecValueData as String] = Data(password.utf8)
            saved = SecItemAdd(item as CFDictionary, nil) == errSecSuccess
        }
        store.set(!password.isEmpty && saved, forKey: "proxyHasPassword")
        store.set(enabled, forKey: "proxyEnabled"); store.set(host.trimmingCharacters(in: .whitespaces), forKey: "proxyHost")
        store.set(port, forKey: "proxyPort"); store.set(user, forKey: "proxyUser")
        return saved
    }
    var request: [String: Any]? {
        guard enabled, valid, let port = UInt16(port) else { return nil }
        return ["host": host.trimmingCharacters(in: .whitespaces), "port": Int(port), "user": user, "password": password]
    }
}

/// Desktop notifications; clicking one opens the main window.
@MainActor
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Notifier()
    /// Notifications need an application bundle, which a bare development build lacks.
    private let center = Bundle.main.bundleIdentifier == nil ? nil : UNUserNotificationCenter.current()
    /// Receives the network the notification is about.
    var open: @MainActor (String?) -> Void = { _ in }
    static var enabled: Bool { UserDefaults.standard.object(forKey: "notifications") as? Bool ?? true }
    static var sound: Bool { UserDefaults.standard.object(forKey: "notificationSound") as? Bool ?? true }
    func start() { center?.delegate = self }
    /// Asks macOS once; later calls return the existing decision.
    func authorize() async -> Bool {
        guard let center else { return false }
        return (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
    }
    /// As on Windows: the network is the title, with the member's initial beside it.
    func post(network: EngineNetwork, text: String, member: String? = nil) { post(conversation: network.id, title: network.name, text: text, member: member) }
    func post(conversation: String, title: String, text: String, member: String?) {
        let muted = (UserDefaults.standard.string(forKey: "mutedNetworks") ?? "").split(separator: ",").map(String.init)
        guard Self.enabled, !muted.contains(conversation), let center else { return }
        let content = UNMutableNotificationContent()
        content.title = title; content.body = text; content.threadIdentifier = conversation
        content.userInfo = ["network": conversation]
        if Self.sound { content.sound = .default }
        if let member, let image = Self.avatar(member), let attachment = try? UNNotificationAttachment(identifier: "avatar", url: image) { content.attachments = [attachment] }
        Task {
            guard await authorize() else { return }
            try? await center.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
        }
    }
    private static func avatar(_ name: String) -> URL? {
        let side = 128
        guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                            isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        NSColor(hue: MemberAvatar.hue(name), saturation: MemberAvatar.saturation, brightness: MemberAvatar.brightness, alpha: 1).setFill()
        NSBezierPath(ovalIn: NSRect(x: 0, y: 0, width: side, height: side)).fill()
        let letter = NSAttributedString(string: MemberAvatar.initial(name), attributes: [.font: NSFont.systemFont(ofSize: 68), .foregroundColor: NSColor.white])
        let size = letter.size()
        letter.draw(at: NSPoint(x: (CGFloat(side) - size.width) / 2, y: (CGFloat(side) - size.height) / 2))
        NSGraphicsContext.restoreGraphicsState()
        // The system moves the file into its own store when the notification is added.
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).png")
        guard let data = bitmap.representation(using: .png, properties: [:]), (try? data.write(to: url)) != nil else { return nil }
        return url
    }
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions { [.banner, .list, .sound] }
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let network = response.notification.request.content.userInfo["network"] as? String
        await MainActor.run { Notifier.shared.open(network) }
    }
}
