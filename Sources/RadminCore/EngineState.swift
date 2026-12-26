// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public struct EngineNetwork: Codable, Sendable, Identifiable {
    public let name: String
    public let networkId: String
    public var id: String { networkId }
    /// The engine leaves a network by its hexadecimal ID, not its display name.
    public var leaveCommand: [String: String] { ["command": "leave", "name": networkId] }
    /// Removes the network for every member; the server allows it to administrators only.
    public var deleteCommand: [String: String] { ["command": "delete", "name": networkId] }
}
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
}
public struct EnginePeerView: Codable, Sendable, Identifiable {
    public let peer: EnginePeer
    public let status: String
    public let detail: String
    public let transport: String?
    public var id: UInt64 { peer.rid }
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
    public let interfaceReady: Bool
    public let interfaceError: String?
    public let traffic: EngineTraffic
    public let latencyMs: UInt32
    public var sortedPeers: [EnginePeerView] {
        peers.values.sorted { ($0.peer.name, $0.peer.rid) < ($1.peer.name, $1.peer.rid) }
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
