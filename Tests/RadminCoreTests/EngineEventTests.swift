// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Testing
@testable import RadminCore

private func state(networks: [String] = ["home"], _ peers: [(rid: Int, status: String, path: String?, networks: [String])], admins: Set<Int> = []) throws -> EngineSnapshot {
    var roles: [String: [String: Int]] = [:]
    for network in networks { for peer in peers where peer.networks.contains(network) { roles[network, default: [:]][String(peer.rid)] = admins.contains(peer.rid) ? 2 : 1 } }
    let value: [String: Any] = [
        "networks": networks.map { ["name": $0, "network_id": $0] }, "roles": roles,
        "peers": Dictionary(uniqueKeysWithValues: peers.map { peer in
            (String(peer.rid), ["peer": ["rid": peer.rid, "name": "PC\(peer.rid)", "vip": "26.0.0.1", "network_ids": peer.networks],
                                "status": peer.status, "detail": "", "transport": peer.path as Any? ?? NSNull()] as [String: Any])
        }),
        "interface_ready": true, "latency_ms": 0,
        "traffic": ["sent_bytes": 0, "received_bytes": 0, "sent_frames": 0, "received_frames": 0, "dropped": 0]
    ]
    return try EngineSnapshot.decode(JSONSerialization.data(withJSONObject: value))
}
private func member(_ rid: UInt64) -> EngineEvent.Member { .init(rid: rid, name: "PC\(rid)") }

@Test func reconnectingDoesNotAnnounceExistingMembers() throws {
    let current = try state([(1, "Connected", "Relay", ["home"]), (2, "Offline", nil, ["home"])])
    #expect(EngineEvent.changes(from: nil, to: current) == [.connected(member(1), via: "TcpRelay")])
    #expect(EngineEvent.changes(from: current, to: current).isEmpty)
    // Members of a network this device has just joined were there before it.
    #expect(EngineEvent.changes(from: try state(networks: [], []), to: current) == [.connected(member(1), via: "TcpRelay")])
}

@Test func membershipAndChannelChangesAreReported() throws {
    let old = try state([(1, "Connected", "Relay", ["home"]), (2, "Connected", "DirectTcp", ["home"]), (3, "Offline", nil, ["home"])])
    let new = try state([(1, "Connected", "DirectUdp", ["home"]), (3, "Offline", nil, ["home"]), (4, "Online", nil, ["home"])], admins: [3])
    #expect(EngineEvent.changes(from: old, to: new) == [
        .channelReplaced(member(1), by: "UDP"), .disconnected(member(2)), .left(member(2), network: "home"),
        .roleChanged(member(3), network: "home", administrator: true), .joined(member(4), network: "home", administrator: false)
    ])
    let lost = EngineEvent.changes(from: old, to: try state(networks: [], []))
    #expect(lost.count == 3)
    guard case .networkLost(let network) = try #require(lost.last) else { Issue.record("network loss not reported"); return }
    #expect(network.name == "home")
}

@Test func logLinesMatchTheWindowsFormatAndStayOnOneLine() throws {
    let entry = EngineEvent.joined(.init(rid: 7, name: "PC\nfake"), network: "home", administrator: false).logEntry
    let line = LogLine.format(entry.text, level: entry.level, at: Date(timeIntervalSince1970: 0.5), in: try #require(TimeZone(identifier: "UTC")))
    #expect(line == "1970.01.01 00:00:00.500\tUPDATE\tNode 7/'PC fake' joined network 'home' as Member\n")
}

@Test func onlyNewerReleasesOfThisProjectAreOffered() throws {
    func check(_ releases: [[String: Any]], from version: String = "0.3.4") throws -> ReleaseCheck? {
        ReleaseCheck.newer(than: version, in: try JSONSerialization.data(withJSONObject: releases), repository: "a/b")
    }
    func release(_ tag: String, repository: String = "a/b", draft: Bool = false) -> [String: Any] {
        ["tag_name": tag, "draft": draft, "prerelease": true, "html_url": "https://github.com/\(repository)/releases/tag/\(tag)"]
    }
    #expect(try check([release("v0.3.4"), release("v0.3.10"), release("v0.3.9")])?.version == "0.3.10")
    #expect(try check([release("v0.3.4"), release("v0.3.3")]) == nil)
    #expect(try check([release("v0.4", repository: "x/y"), release("v0.5", draft: true), release("nightly")]) == nil)
    #expect(try check([release("v0.4")])?.version == "0.4")
    #expect(ReleaseCheck.newer(than: "0.3.4", in: Data("oops".utf8), repository: "a/b") == nil)
}
