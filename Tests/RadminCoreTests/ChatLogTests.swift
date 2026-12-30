// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Testing
@testable import RadminCore

private func snapshot(shared: String, chats: String = "") throws -> EngineSnapshot {
    try EngineSnapshot.decode(Data("""
    {"vip":"26.0.0.1","networks":[{"name":"a","network_id":"aa"},{"name":"b","network_id":"bb"}],"roles":{},"chats":{\(chats)},
     "peers":{"5":{"peer":{"rid":5,"name":"PC","vip":"26.0.0.5","network_ids":[\(shared)]},"status":"Connected","detail":"","transport":null}},
     "interface_ready":true,"interface_error":null,"latency_ms":1,
     "traffic":{"sent_bytes":0,"received_bytes":0,"sent_frames":0,"received_frames":0,"dropped":0}}
    """.utf8))
}
private func event(_ id: String, chat: String = "9", time: Int = 1000, _ change: [String: Any] = ["kind": "posted", "text": "salut"]) -> [String: Any] {
    ["event": "chat", "chat": chat, "id": id, "sender": 5, "time_ms": time, "change": change]
}

@Test func messagesAreOrderedAndNeverRepeated() throws {
    var log = ChatLog()
    let state = try snapshot(shared: "\"aa\"")
    #expect(log.receive(event("2", time: 2000), snapshot: state, own: 1, ownName: "Mac")?.conversation == "aa")
    #expect(log.receive(event("1"), snapshot: state, own: 1, ownName: "Mac")?.message == ChatMessage(sender: 5, name: "PC", text: "salut", replyTo: nil))
    #expect(log.receive(event("1"), snapshot: state, own: 1, ownName: "Mac") == nil)
    #expect(log.entries.map(\.id) == ["1", "2"])
}
@Test func aChatOfUncertainNetworkIsKeptApart() throws {
    var log = ChatLog()
    let several = try snapshot(shared: "\"aa\",\"bb\"")
    #expect(log.receive(event("1"), snapshot: several, own: 1, ownName: "Mac")?.conversation == "chat-9")
    let one = try snapshot(shared: "\"aa\"")
    #expect(log.receive(event("2", chat: "8"), snapshot: one, own: 1, ownName: "Mac")?.conversation == "aa")
    #expect(log.receive(event("3", chat: "7"), snapshot: one, own: 1, ownName: "Mac")?.conversation == "chat-7")
    #expect(log.privateChats(one).map(\.id) == ["chat-7", "chat-9"])
}
@Test func messagesCanBeAnsweredEditedAndDeleted() throws {
    var log = ChatLog()
    let state = try snapshot(shared: "\"aa\"")
    func apply(_ id: String, _ change: [String: Any]) -> ChatEntry? { log.receive(event(id, change), snapshot: state, own: 1, ownName: "Mac") }
    _ = apply("1", ["kind": "posted", "text": "un"])
    #expect(apply("2", ["kind": "posted", "text": "deux", "reply_to": "1"])?.message?.replyTo == "1")
    #expect(apply("1", ["kind": "edited", "text": "UN", "time_ms": 9000]) == nil)
    #expect(log.entries.first?.message?.text == "UN" && log.entries.first?.message?.edited == Date(timeIntervalSince1970: 9))
    #expect(apply("2", ["kind": "deleted"]) == nil && apply("9", ["kind": "deleted"]) == nil)
    #expect(log.entries.map(\.id) == ["1"])
    #expect(apply("3", ["kind": "restriction", "target": 1, "lifted": false]) == nil)
    #expect(log.restricted["aa"] == [1] && log.entries.last?.content == .event(ChatEvent(kind: .restricted, member: 5, target: 1)))
    _ = apply("4", ["kind": "restriction", "target": 1, "lifted": true])
    #expect(log.restricted["aa"] == [])
}
@Test func theServerListSeparatesNetworkAndPrivateChats() throws {
    var log = ChatLog()
    let state = try snapshot(shared: "\"aa\"", chats: #""9":{"network":"bb"},"8":{"member":5,"name":"PC","vip":"26.0.0.5"},"6":{"network":"aa"}"#)
    func place(_ id: String, _ chat: String) -> String? { log.receive(event(id, chat: chat), snapshot: state, own: 1, ownName: "Mac")?.conversation }
    #expect(place("1", "9") == "bb" && place("2", "8") == "chat-8")
    #expect(log.chatID(of: "bb", state) == "9" && log.chatID(of: "chat-8", state) == "8" && log.chatID(of: "cc", state) == nil)
    // A chat started after the list: network "aa" already has its own.
    #expect(place("3", "7") == "chat-7")
    #expect(log.privateChats(state) == [PrivateChat(id: "chat-7", member: 5, name: "PC", address: nil), PrivateChat(id: "chat-8", member: 5, name: "PC", address: "26.0.0.5")])
}
@Test func historyIsPlacedBeforeNewerMessagesAndHidesNoGap() throws {
    var log = ChatLog()
    let state = try snapshot(shared: "\"aa\"", chats: #""9":{"network":"aa"}"#)
    func load(_ ids: [String], latest: Bool, _ change: [String: Any] = ["kind": "posted", "text": "a"]) -> Int {
        log.load(ids.map { event($0, change) }, latest: latest, in: "aa", snapshot: state, own: 1, ownName: "Mac")
    }
    #expect(load(["21", "20"], latest: true) == 2 && load(["11", "20"], latest: false) == 1)
    #expect(log.entries.map(\.id) == ["11", "20", "21"])
    // Overlapping, then after missed messages.
    #expect(load(["21", "22"], latest: true) == 1 && log.entries.count == 4)
    #expect(load(["40", "41"], latest: true) == 2 && log.entries.map(\.id) == ["40", "41"])
    // An older decision loaded later does not undo the newer one.
    #expect(load(["39"], latest: false, ["kind": "restriction", "target": 7, "lifted": true]) == 1)
    #expect(load(["38"], latest: false, ["kind": "restriction", "target": 7, "lifted": false]) == 1 && log.restricted["aa"] == [])
    #expect(load(["37"], latest: false, ["kind": "left", "target": 7]) == 1 && log.name(of: 7) == "7")
    log.learn([7: "HELL", 5: "BUREAU"])
    #expect(log.name(of: 7) == "HELL" && log.entries.last?.message?.name == "BUREAU")
}
