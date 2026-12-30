// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// What changed between two engine states, for the log and for notifications.
public enum EngineEvent: Equatable, Sendable {
    public struct Member: Equatable, Sendable {
        public let rid: UInt64
        public let name: String
        public init(rid: UInt64, name: String) { self.rid = rid; self.name = name }
    }
    case connected(Member, via: String)
    case channelReplaced(Member, by: String)
    case disconnected(Member)
    case joined(Member, network: String, administrator: Bool)
    case left(Member, network: String)
    case roleChanged(Member, network: String, administrator: Bool)
    /// This device is no longer a member, whoever caused it.
    case networkLost(EngineNetwork)

    /// Without an earlier state only connections are reported: members and
    /// networks that were already there have not just joined.
    public static func changes(from old: EngineSnapshot?, to new: EngineSnapshot) -> [EngineEvent] {
        var events: [EngineEvent] = []
        for view in new.sortedPeers where view.status == "Connected" {
            let member = Member(rid: view.id, name: view.peer.name), path = channel(view.transport)
            let earlier = old?.peers[String(view.id)]
            if earlier?.status != "Connected" { events.append(.connected(member, via: path)) }
            else if earlier?.transport != view.transport { events.append(.channelReplaced(member, by: path)) }
        }
        guard let old else { return events }
        let remaining = Set(new.networks.map(\.id))
        let common = old.networks.filter { remaining.contains($0.id) }
        for view in old.sortedPeers {
            let member = Member(rid: view.id, name: view.peer.name), current = new.peers[String(view.id)]
            if view.status == "Connected", current?.status != "Connected" { events.append(.disconnected(member)) }
            for network in common where view.peer.networkIds.contains(network.id) && current?.peer.networkIds.contains(network.id) != true {
                events.append(.left(member, network: network.name))
            }
        }
        for view in new.sortedPeers {
            let member = Member(rid: view.id, name: view.peer.name)
            for network in common where view.peer.networkIds.contains(network.id) {
                let administrator = new.isAdministrator(view.id, of: network)
                if old.peers[String(view.id)]?.peer.networkIds.contains(network.id) != true {
                    events.append(.joined(member, network: network.name, administrator: administrator))
                } else if old.roles?[network.id]?[String(view.id)] != nil, old.isAdministrator(view.id, of: network) != administrator {
                    events.append(.roleChanged(member, network: network.name, administrator: administrator))
                }
            }
        }
        return events + old.networks.filter { !remaining.contains($0.id) }.map(EngineEvent.networkLost)
    }
    private static func channel(_ transport: String?) -> String {
        switch transport {
        case "DirectTcp": "TCP"
        case "DirectUdp": "UDP"
        case "Relay": "TcpRelay"
        default: transport ?? "unknown"
        }
    }
    /// Level and wording follow the Windows client's service log.
    public var logEntry: (level: LogLine.Level, text: String) {
        func node(_ member: Member) -> String { "\(member.rid)/'\(member.name)'" }
        switch self {
        case .connected(let member, let path): return (.info, "Connected to \(node(member)) via \(path)")
        case .channelReplaced(let member, let path): return (.info, "Channel to \(node(member)) is replaced by \(path)")
        case .disconnected(let member): return (.info, "Node \(node(member)) disconnected")
        case .joined(let member, let network, let admin): return (.update, "Node \(node(member)) joined network '\(network)' as \(admin ? "Admin" : "Member")")
        case .left(let member, let network): return (.update, "Node \(node(member)) left network '\(network)'")
        case .roleChanged(let member, let network, let admin): return (.update, "Node \(node(member)) role in network '\(network)' changed to \(admin ? "Admin" : "Member")")
        case .networkLost(let network): return (.update, "You are no longer a member of network '\(network.name)'")
        }
    }
}

public enum LogLine {
    public enum Level: String, Sendable { case info = "INFO", update = "UPDATE", warning = "WARNING", error = "ERROR" }
    /// Names come from other people: a line break in one must not forge an entry.
    public static func format(_ text: String, level: Level, at date: Date, in zone: TimeZone = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.timeZone = zone
        formatter.dateFormat = "yyyy.MM.dd HH:mm:ss.SSS"
        let safe = String(text.unicodeScalars.map { CharacterSet.controlCharacters.contains($0) || CharacterSet.newlines.contains($0) ? " " : Character($0) })
        return "\(formatter.string(from: date))\t\(level.rawValue)\t\(safe)\n"
    }
}
