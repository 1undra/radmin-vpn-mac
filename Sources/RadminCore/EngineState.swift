// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public struct EngineNetwork: Codable, Equatable, Sendable, Identifiable {
    public let name: String
    public let networkId: String
    public var id: String { networkId }
    /// The engine leaves a network by its hexadecimal ID, not its display name.
    public var leaveCommand: [String: String] { ["command": "leave", "name": networkId] }
    /// Acts on another member; the server allows it to administrators only.
    public func memberCommand(_ action: MemberAction, member: UInt64) -> [String: Any] {
        ["command": action.rawValue, "name": networkId, "peer": member]
    }
    /// Removes the network for every member; the server allows it to administrators only.
    public var deleteCommand: [String: String] { ["command": "delete", "name": networkId] }
}
public enum MemberAction: String, Sendable { case kick, grantAdmin = "grant_admin", revokeAdmin = "revoke_admin" }
/// Public game network and the number of members the server reports.
public struct GameNetwork: Identifiable, Equatable, Sendable {
    public let name: String
    public let reportedCount: Int
    public var id: String { name }
    /// The engine sends `[[{name, reported_count}, …], next page]`.
    public static func list(catalog: Any?) -> [GameNetwork] {
        guard let page = catalog as? [Any], let entries = page.first as? [[String: Any]] else { return [] }
        var names = Set<String>()
        return entries.compactMap { entry in
            guard let name = entry["name"] as? String, !name.isEmpty, names.insert(name).inserted else { return nil }
            return GameNetwork(name: name, reportedCount: (entry["reported_count"] as? NSNumber)?.intValue ?? 0)
        }.sorted { $0.reportedCount > $1.reportedCount }
    }
}
public struct EnginePeer: Codable, Sendable {
    public let rid: UInt64
    public let name: String
    public let vip: String
    public let networkIds: Set<String>
    /// Radmin gives every member an IPv6 address that ends with their IPv4 one.
    public var ipv6: String? {
        let parts = vip.split(separator: ".").compactMap { UInt16($0) }
        guard parts.count == 4, parts.allSatisfy({ $0 < 256 }) else { return nil }
        return "fdfd::" + String(parts[0] << 8 | parts[1], radix: 16) + ":" + String(parts[2] << 8 | parts[3], radix: 16)
    }
}
public struct EnginePeerView: Codable, Sendable, Identifiable {
    public let peer: EnginePeer
    public let status: String
    public let detail: String
    public let transport: String?
    public let endpoint: String?
    public var id: UInt64 { peer.rid }
    /// Channel as the Windows client names it; "local" is a path inside the same home or office network.
    public var channel: String? {
        guard status == "Connected" else { return nil }
        switch transport {
        case "DirectTcp": return detail.hasSuffix("Incoming") ? "TCP/in" : "TCP/out"
        case "DirectUdp": return endpoint.map(Self.isLocal) == true ? "UDP/local" : "UDP/nat"
        case "Relay": return "Relay"
        default: return nil
        }
    }
    static func isLocal(_ endpoint: String) -> Bool {
        let parts = endpoint.split(separator: ":").first?.split(separator: ".").compactMap { UInt8($0) } ?? []
        guard parts.count == 4 else { return endpoint.lowercased().hasPrefix("[fe80:") || endpoint.lowercased().hasPrefix("[fd") }
        return parts[0] == 10 || (parts[0] == 172 && (16...31).contains(parts[1])) || (parts[0] == 192 && parts[1] == 168) || (parts[0] == 169 && parts[1] == 254)
    }
}
/// Place of a chat: a network, or a private talk with one member.
public struct EngineChat: Codable, Equatable, Sendable {
    public let network: String?
    public let member: UInt64?
    public let name: String?
    public let vip: String?
}
public struct EngineTraffic: Codable, Sendable {
    public let sentBytes: UInt64
    public let receivedBytes: UInt64
    public let sentFrames: UInt64
    public let receivedFrames: UInt64
    public let dropped: UInt64
    public let receiveQueueDropped: UInt64?
    public let interfaceDropped: UInt64?
    public let invalidInboundDropped: UInt64?
    public let forwardQueueDropped: UInt64?
    public let forwardingDropped: UInt64?
    public let congestionWaits: UInt64?
}
public struct EngineSnapshot: Codable, Sendable {
    public let vip: String?
    public let networks: [EngineNetwork]
    /// Role of each member by network ID and member RID; 2 is an administrator.
    public let roles: [String: [String: Int]]?
    public let peers: [String: EnginePeerView]
    /// Chats the server listed, by chat ID.
    public let chats: [String: EngineChat]?
    public let interfaceReady: Bool
    public let interfaceError: String?
    public let traffic: EngineTraffic
    public let latencyMs: UInt32
    public var sortedPeers: [EnginePeerView] {
        peers.values.sorted { ($0.peer.name, $0.peer.rid) < ($1.peer.name, $1.peer.rid) }
    }
    public func isAdministrator(_ rid: UInt64?, of network: EngineNetwork) -> Bool {
        guard let rid else { return false }
        return roles?[network.networkId]?[String(rid)] == 2
    }
    public func isLastAdministrator(_ rid: UInt64?, of network: EngineNetwork) -> Bool {
        guard let rid, let members = roles?[network.networkId] else { return false }
        return members.filter { $0.value == 2 }.map(\.key) == [String(rid)]
    }
    public static func decode(_ data: Data) throws -> Self {
        let decoder = JSONDecoder(); decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(Self.self, from: data)
    }
}
