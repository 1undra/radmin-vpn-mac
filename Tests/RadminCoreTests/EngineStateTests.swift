// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Testing
@testable import RadminCore

@Test func decodesLiveEngineSchemaAndPreservesLargePeerIdentity() throws {
    let data = Data(#"{"vip":"26.1.2.3","networks":[{"name":"Synthetic","network_id":"abcd"}],"peers":{"18446744073709551614":{"peer":{"rid":18446744073709551614,"name":"Windows","vip":"26.4.5.6","state":1,"network_ids":["abcd"]},"status":"Connected","detail":"Authenticated","transport":"DirectTcp"}},"interface_ready":true,"interface_error":null,"traffic":{"sent_bytes":3200,"received_bytes":2400,"sent_frames":4,"received_frames":3,"dropped":1},"latency_ms":51}"#.utf8)
    let snapshot = try EngineSnapshot.decode(data)
    #expect(snapshot.interfaceReady)
    #expect(snapshot.networks[0].id == "abcd")
    #expect(snapshot.sortedPeers[0].id == UInt64.max - 1)
    #expect(snapshot.sortedPeers[0].transport == "DirectTcp")
    #expect(snapshot.traffic.receivedBytes == 2400)
}

@Test func leavingUsesTheNetworkIdentifierInsteadOfItsName() throws {
    let network = try JSONDecoder().decode(EngineNetwork.self, from: Data(#"{"name":"Synthetic","networkId":"00112233445566778899aabbccddeeff"}"#.utf8))
    #expect(network.leaveCommand == ["command": "leave", "name": "00112233445566778899aabbccddeeff"])
}

@Test func onlyTheSoleAdministratorDeletesTheNetworkByLeaving() throws {
    func snapshot(_ roles: String) throws -> EngineSnapshot {
        try EngineSnapshot.decode(Data(#"{"vip":null,"networks":[{"name":"Synthetic","network_id":"abcd"}],\#(roles)"peers":{},"interface_ready":true,"interface_error":null,"traffic":{"sent_bytes":0,"received_bytes":0,"sent_frames":0,"received_frames":0,"dropped":0},"latency_ms":0}"#.utf8))
    }
    let sole = try snapshot(#""roles":{"abcd":{"7":2,"8":1}},"#)
    #expect(sole.isLastAdministrator(7, of: sole.networks[0]))
    #expect(!sole.isLastAdministrator(8, of: sole.networks[0]))
    #expect(!sole.isLastAdministrator(nil, of: sole.networks[0]))
    let shared = try snapshot(#""roles":{"abcd":{"7":2,"8":2}},"#)
    #expect(!shared.isLastAdministrator(7, of: shared.networks[0]))
    let unknown = try snapshot("")
    #expect(!unknown.isLastAdministrator(7, of: unknown.networks[0]))
    #expect(sole.networks[0].deleteCommand == ["command": "delete", "name": "abcd"])
}

@Test func gameNetworksComeFromTheCatalogMostPopulatedFirst() throws {
    let catalog = try JSONSerialization.jsonObject(with: Data(#"[[{"name":"A","reported_count":3},{"name":"B","reported_count":150},{"name":"A","reported_count":3},{"name":"","reported_count":9}],42]"#.utf8))
    #expect(GameNetwork.list(catalog: catalog) == [GameNetwork(name: "B", reportedCount: 150), GameNetwork(name: "A", reportedCount: 3)])
    #expect(GameNetwork.list(catalog: nil).isEmpty)
    #expect(GameNetwork.list(catalog: ["unexpected"]).isEmpty)
}

@Test func memberPropertiesFollowTheWindowsClient() throws {
    func peer(_ transport: String?, _ endpoint: String?, status: String = "Connected", detail: String = "Authenticated · Outgoing", vip: String = "26.1.2.3") throws -> EnginePeerView {
        let optional = { (text: String?) in text.map { "\"\($0)\"" } ?? "null" }
        return try #require(try EngineSnapshot.decode(Data(#"{"vip":null,"networks":[],"peers":{"7":{"peer":{"rid":7,"name":"PC","vip":"\#(vip)","network_ids":[]},"status":"\#(status)","detail":"\#(detail)","transport":\#(optional(transport)),"endpoint":\#(optional(endpoint))}},"interface_ready":true,"interface_error":null,"traffic":{"sent_bytes":0,"received_bytes":0,"sent_frames":0,"received_frames":0,"dropped":0},"latency_ms":0}"#.utf8)).peers["7"])
    }
    #expect(try peer(nil, nil).peer.ipv6 == "fdfd::1a01:203")
    #expect(try peer(nil, nil, vip: "26.1.2").peer.ipv6 == nil)
    #expect(try peer("DirectUdp", "192.168.1.5:4000").channel == "UDP/local")
    #expect(try peer("DirectUdp", "172.32.0.1:4000").channel == "UDP/nat")
    #expect(try peer("DirectUdp", nil).channel == "UDP/nat")
    #expect(try peer("DirectTcp", nil).channel == "TCP/out")
    #expect(try peer("DirectTcp", nil, detail: "Authenticated · Incoming").channel == "TCP/in")
    #expect(try peer("Relay", nil).channel == "Relay")
    #expect(try peer("Relay", nil, status: "Offline").channel == nil)
}
