// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public struct ChatEntry: Identifiable, Equatable, Sendable {
    public enum Content: Equatable, Sendable {
        case event(ChatEvent)
        case message(ChatMessage)
    }
    public let id: String
    public let date: Date
    /// Network ID, or a "chat-…" ID for a private chat.
    public let conversation: String
    public internal(set) var content: Content
    public var message: ChatMessage? { if case .message(let message) = content { message } else { nil } }
}
/// Membership change or restriction; `target` is the member another one acted on.
public struct ChatEvent: Equatable, Sendable {
    public enum Kind: String, Sendable { case created, joined, left, restricted, allowed }
    public let kind: Kind
    public let member: UInt64
    public let target: UInt64?
}
public struct ChatMessage: Equatable, Sendable {
    public let sender: UInt64
    public internal(set) var name: String
    public internal(set) var text: String
    /// ID of the message this one answers.
    public let replyTo: String?
    public internal(set) var edited: Date?
}

public struct PrivateChat: Identifiable, Equatable, Sendable {
    public let id: String
    public let member: UInt64
    public let name: String
    public let address: String?
}
/// Conversations of this session, in memory only.
public struct ChatLog: Sendable {
    public private(set) var entries: [ChatEntry] = []
    /// Chats that belong to no known network, by conversation; the member is the first sender.
    private var unlisted: [String: PrivateChat] = [:]
    /// Members an administrator stopped from writing, by conversation.
    public private(set) var restricted: [String: Set<UInt64>] = [:]
    private var conversations: [String: String] = [:]
    /// Names seen so far, kept after a member leaves.
    private var names: [UInt64: String] = [:]
    private let limit: Int
    public init(limit: Int = 5000) { self.limit = limit }

    public func name(of member: UInt64) -> String { names[member] ?? String(member) }
    public mutating func learn(_ names: [UInt64: String]) {
        self.names.merge(names) { $1 }
        for index in entries.indices {
            guard var message = entries[index].message, let name = names[message.sender], name != message.name else { continue }
            message.name = name
            entries[index].content = .message(message)
        }
    }
    /// Adds a page of earlier messages and returns how many were unknown. The `latest` page
    /// replaces what was known before it when messages in between were missed.
    public mutating func load(_ page: [[String: Any]], latest: Bool, in conversation: String, snapshot: EngineSnapshot?, own: UInt64?, ownName: String) -> Int {
        let ids = Set(page.compactMap { $0["id"] as? String })
        let known = entries.filter { $0.conversation == conversation }
        if latest, !ids.isEmpty, !known.contains(where: { ids.contains($0.id) }) {
            let oldest = ids.map(Self.order).min() ?? 0
            entries.removeAll { $0.conversation == conversation && Self.order($0.id) < oldest }
        }
        let before = Set(entries.map(\.id))
        for event in page { _ = receive(event, snapshot: snapshot, own: own, ownName: ownName) }
        return entries.count { !before.contains($0.id) }
    }
    /// Returns the new entry, or nil for an edit, a deletion or an invalid or known message.
    public mutating func receive(_ event: [String: Any], snapshot: EngineSnapshot?, own: UInt64?, ownName: String) -> ChatEntry? {
        guard let chat = event["chat"] as? String, let id = event["id"] as? String, let change = event["change"] as? [String: Any],
              let sender = (event["sender"] as? NSNumber)?.uint64Value, let time = (event["time_ms"] as? NSNumber)?.doubleValue else { return nil }
        let known = entries.firstIndex { $0.id == id }
        if change["kind"] as? String == "deleted" { if let known { entries.remove(at: known) }; return nil }
        let target = (change["target"] as? NSNumber)?.uint64Value
        for member in [sender, target].compactMap({ $0 }) {
            if let name = member == own ? ownName : snapshot?.peers[String(member)]?.peer.name { names[member] = name }
        }
        func place() -> String {
            conversation(chat, sender: sender, name: name(of: sender), listed: snapshot?.chats ?? [:],
                         networks: sender == own ? Set(snapshot?.networks.map(\.id) ?? []) : snapshot?.peers[String(sender)]?.peer.networkIds ?? [])
        }
        let date = Date(timeIntervalSince1970: time / 1000)
        let label = change["kind"] as? String ?? ""
        if let kind = label == "restriction" ? (change["lifted"] as? Bool == true ? .allowed : .restricted) : ChatEvent.Kind(rawValue: label) {
            guard known == nil else { return nil }
            let conversation = place()
            insert(ChatEntry(id: id, date: date, conversation: conversation, content: .event(ChatEvent(kind: kind, member: sender, target: target))))
            if [.allowed, .restricted].contains(kind) { restricted[conversation] = restrictions(in: conversation) }
            return nil
        }
        guard let text = change["text"] as? String else { return nil }
        let edited = change["kind"] as? String == "edited" ? Date(timeIntervalSince1970: ((change["time_ms"] as? NSNumber)?.doubleValue ?? time) / 1000) : nil
        if let known {
            if edited != nil, var message = entries[known].message {
                message.text = text; message.edited = edited
                entries[known].content = .message(message)
            }
            return nil
        }
        let entry = ChatEntry(id: id, date: date, conversation: place(),
                              content: .message(ChatMessage(sender: sender, name: name(of: sender), text: text, replyTo: change["reply_to"] as? String, edited: edited)))
        insert(entry)
        return edited == nil ? entry : nil
    }
    /// Private chats the server listed, and those started since.
    public func privateChats(_ snapshot: EngineSnapshot?) -> [PrivateChat] {
        var chats = unlisted
        for (id, chat) in snapshot?.chats ?? [:] {
            guard let member = chat.member else { continue }
            chats["chat-" + id] = PrivateChat(id: "chat-" + id, member: member, name: chat.name ?? String(member), address: chat.vip)
        }
        return chats.values.sorted { ($0.name, $0.id) < ($1.name, $1.id) }
    }
    /// Chat ID the server knows a conversation by.
    public func chatID(of conversation: String, _ snapshot: EngineSnapshot?) -> String? {
        if conversation.hasPrefix("chat-") { return String(conversation.dropFirst(5)) }
        return snapshot?.chats?.first { $0.value.network == conversation }?.key ?? conversations.first { $0.value == conversation }?.key
    }
    /// A record carries only a chat ID. Without the server's list, only an unambiguous network is used.
    private mutating func conversation(_ chat: String, sender: UInt64, name: String, listed: [String: EngineChat], networks: Set<String>) -> String {
        if let place = listed[chat] { return place.network ?? "chat-" + chat }
        if let known = conversations[chat] { return known }
        let result: String
        if networks.count == 1, let network = networks.first, !conversations.values.contains(network),
           !listed.values.contains(where: { $0.network == network }) { result = network }
        else { result = "chat-" + chat; unlisted[result] = PrivateChat(id: result, member: sender, name: name, address: nil) }
        conversations[chat] = result
        return result
    }
    /// The latest decision counts, whatever the order of arrival.
    private func restrictions(in conversation: String) -> Set<UInt64> {
        var members = Set<UInt64>()
        for entry in entries where entry.conversation == conversation {
            guard case .event(let event) = entry.content, let target = event.target else { continue }
            if event.kind == .restricted { members.insert(target) } else if event.kind == .allowed { members.remove(target) }
        }
        return members
    }
    /// Message IDs grow with time.
    public static func order(_ id: String) -> UInt64 { UInt64(id) ?? 0 }
    private mutating func insert(_ entry: ChatEntry) {
        let index = entries.lastIndex { Self.order($0.id) <= Self.order(entry.id) }.map { $0 + 1 } ?? 0
        entries.insert(entry, at: index)
        if entries.count > limit { entries.removeFirst(entries.count - limit) }
    }
}
