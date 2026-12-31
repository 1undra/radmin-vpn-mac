// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import Combine
import Foundation
import RadminCore

@MainActor
final class RuntimeModel: ObservableObject {
    @Published var phase = "stopped"
    @Published var connectionDetail = L("Отключено")
    @Published var snapshot: EngineSnapshot?
    /// This device's address stays visible while disconnected.
    @Published private(set) var lastAddress = UserDefaults.standard.string(forKey: "lastAddress")
    @Published var deviceName = UserDefaults.standard.string(forKey: "deviceName") ?? Host.current().localizedName ?? "MacBook"
    @Published var renaming = false
    @Published var showAbout = false
    @Published var showDetails = false
    @Published private(set) var update: ReleaseCheck?
    struct MemberSelection: Identifiable {
        let peer: EnginePeerView
        let network: EngineNetwork
        var id: String { "\(network.id)-\(peer.id)" }
    }
    @Published var properties: MemberSelection?
    /// Member the person is asked to confirm removing.
    @Published var removal: MemberSelection?
    private var reconnectWhenStopped = false
    @Published var chatNetwork: String?
    @Published private(set) var chat = ChatLog()
    /// Request to the chat service that has no answer yet.
    struct ChatRequest: Identifiable {
        let id: UInt64, conversation: String?, text: String?
        /// Request for the end of the chat, or for the messages before the known ones.
        var history: Bool?
    }
    enum ChatHistory { case loading, more, complete, failed }
    /// Conversations whose earlier messages were requested since the connection.
    @Published private(set) var chatHistory: [String: ChatHistory] = [:]
    @Published private(set) var chatRequests: [ChatRequest] = []
    /// Request the service did not accept, with the text to give back.
    @Published var chatFailure: ChatRequest?
    /// Conversation on screen, whose messages need no notification.
    var visibleChat: String?
    /// A closed window keeps its views: each opening starts the chat again, on its last message.
    private(set) var chatOpenings = 0
    /// Members whose chat messages this Mac ignores.
    @Published private(set) var blocked = Set((UserDefaults.standard.stringArray(forKey: "blockedMembers") ?? []).compactMap { UInt64($0) })
    func setBlocked(_ member: UInt64, _ on: Bool) {
        if on { blocked.insert(member) } else { blocked.remove(member) }
        UserDefaults.standard.set(blocked.map { String($0) }.sorted(), forKey: "blockedMembers")
    }
    /// Set by the main window, since only SwiftUI views can open a window scene.
    var openChatWindow: () -> Void = {}
    var openSettings: () -> Void = {}
    /// Networks this device asked to leave, whose loss needs no notification.
    private var departing: Set<String> = []
    @Published var networkName = ""
    @Published var networkPassword = ""
    @Published var privateNetwork = true
    @Published var forceRelay = false
    /// Records unrecognized Radmin data in a local file. Always off when the application starts.
    @Published private(set) var analyzing = false
    private var profileDirectory: URL?
    private var analysisFile: URL? { profileDirectory?.appendingPathComponent("analysis.jsonl") }
    @Published var operationPending = false
    @Published var operationMessage = ""
    @Published var engineVersion = ""
    @Published var showJoinNetwork = false
    @Published var showCreateNetwork = false
    @Published var uploadRate: Double = 0
    @Published var downloadRate: Double = 0
    @Published var peerQuality: [UInt64: PeerLinkQuality] = [:]
    @Published var bridgeService = BridgeServiceInstaller.status
    /// The person chose to keep the previous service until the next launch.
    private var bridgeUpdatePostponed = false
    @Published var bridgeInstallPending = false
    @Published var bridgeInstallMessage = ""
    @Published var showBridgeSetup = false
    private var pingRequests: [UInt64: (peer: UInt64, automatic: Bool)] = [:]
    private var probeSchedule = PeerProbeSchedule()
    private var linkMonitorTask: Task<Void, Never>?
    private var updateTask: Task<Void, Never>?
    private var lastTraffic: (time: TimeInterval, sent: UInt64, received: UInt64)?
    private var process: Process?
    private var input: FileHandle?
    private var incoming = Data()
    private var sequence: UInt64 = 0
    private var generation = UUID()
    /// Network the person is asked to confirm leaving or deleting.
    @Published var departure: Departure?
    struct Departure: Identifiable {
        /// The last administrator cannot leave, only delete.
        enum Kind { case leave, refused, delete }
        let network: EngineNetwork
        let kind: Kind
        var id: String { "\(network.id)-\(kind)" }
    }
    @Published var networkProperties: EngineNetwork?
    /// Networks whose members this Mac neither contacts nor answers, without leaving them.
    @Published private(set) var disabledNetworks = Set(UserDefaults.standard.stringArray(forKey: "disabledNetworks") ?? [])
    func setNetwork(_ network: EngineNetwork, enabled: Bool) {
        if enabled { disabledNetworks.remove(network.id) } else { disabledNetworks.insert(network.id) }
        UserDefaults.standard.set(disabledNetworks.sorted(), forKey: "disabledNetworks")
        ServiceLog.shared.write("Network '\(network.name)' \(enabled ? "enabled" : "disabled")")
        guard serverConnected else { return }
        // Reconnecting applies the choice if the engine could not take it now.
        do { try send(["command": "disable_networks", "disabled_networks": disabledNetworks.sorted()]) } catch { reconnect() }
    }
    @Published private(set) var gameNetworks: [GameNetwork] = []
    @Published private(set) var searchPending = false
    private var searchRequest: UInt64?
    private var leavingNetwork: EngineNetwork?
    @Published private(set) var deviceRID: UInt64?
    private var networkOperation: UInt64?
    private var networkActivity = EngineFailure.Activity.other
    /// Untranslated text of the latest failure, kept for diagnosis.
    @Published private(set) var technicalError = ""
    /// Untranslated reason of the latest connection failure, read by ReconnectPolicy.
    private var connectionFailure = ""
    private var connectionDesired = false
    private var knownIdentity = false
    private var retryAttempt = 0
    private var onlineSince: TimeInterval?
    private var reconnectTask: Task<Void, Never>?
    var active: Bool { !["stopped", "error"].contains(phase) }
    var serverConnected: Bool { phase == "online" }
    var engineURL: URL? {
        guard let directory = Bundle.main.executableURL?.deletingLastPathComponent() else { return nil }
        let url = directory.appendingPathComponent("radmin-mac-engine")
        return FileManager.default.isExecutableFile(atPath: url.path) ? url : nil
    }
    var nativeHelperAvailable: Bool {
        guard let directory = Bundle.main.executableURL?.deletingLastPathComponent() else { return false }
        return FileManager.default.isExecutableFile(atPath: directory.appendingPathComponent("radmin-bridge").path)
    }
    init() {
        ServiceLog.shared.write("Application started, version \(AppInfo.version), \(ProcessInfo.processInfo.operatingSystemVersionString)")
        updateTask = Task { [weak self] in
            while !Task.isCancelled {
                self?.checkForUpdate()
                do { try await Task.sleep(for: .seconds(86_400)) } catch { return }
            }
        }
        linkMonitorTask = Task { [weak self] in
            while !Task.isCancelled {
                self?.refreshLinkQuality()
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
            }
        }
    }
    deinit { linkMonitorTask?.cancel(); updateTask?.cancel() }
    func reveal() { AppDelegate.showMainWindow() }
    func openChat(_ network: String?) {
        // The general button shows the list, without any chat selected.
        chatNetwork = network; chatOpenings += 1
        NSApp.setActivationPolicy(.regular)
        openChatWindow()
        NSApp.activate(ignoringOtherApps: true)
    }
    func postMessage(_ text: String, to conversation: String, answering message: String?) { requestChat("chat_send", in: conversation, ["text": text, "message": message ?? ""], text: text) }
    func editMessage(_ id: String, _ text: String, in conversation: String) { requestChat("chat_edit", in: conversation, ["message": id, "text": text]) }
    func deleteMessage(_ id: String, in conversation: String) { requestChat("chat_delete", in: conversation, ["message": id]) }
    func restrict(_ member: UInt64, _ on: Bool, in conversation: String) { requestChat("chat_restrict", in: conversation, ["peer": member, "enabled": on]) }
    /// Shows the private chat with a member, which the server creates when needed.
    func openPrivateChat(_ member: UInt64) {
        if let chat = chat.privateChats(snapshot).first(where: { $0.member == member }) { chatNetwork = chat.id }
        else { requestChat("chat_open", in: nil, ["peer": member]) }
    }
    func loadHistory(_ conversation: String) {
        let state = chatHistory[conversation]
        guard snapshot != nil, state != .loading, state != .complete, let id = chat.chatID(of: conversation, snapshot) else { return }
        let oldest = state == .more ? chat.entries.first { $0.conversation == conversation }?.id : nil
        chatHistory[conversation] = .loading
        do {
            let request = try send(["command": "chat_history", "chat": id, "message": oldest ?? ""])
            chatRequests.append(ChatRequest(id: request, conversation: conversation, text: nil, history: oldest == nil))
        } catch { chatHistory[conversation] = .failed }
    }
    /// Last message shown in each conversation, to mark what is new at the next visit.
    func lastRead(_ conversation: String) -> UInt64? { (UserDefaults.standard.dictionary(forKey: "chatRead")?[conversation] as? String).map(ChatLog.order) }
    func markRead(_ conversation: String, _ message: String) {
        var read = UserDefaults.standard.dictionary(forKey: "chatRead") ?? [:]
        read[conversation] = message
        UserDefaults.standard.set(read, forKey: "chatRead")
    }
    private func requestChat(_ command: String, in conversation: String?, _ fields: [String: Any], text: String? = nil) {
        chatFailure = nil
        var fields = fields; fields["command"] = command
        if let conversation { fields["chat"] = chat.chatID(of: conversation, snapshot) ?? "" }
        do { chatRequests.append(ChatRequest(id: try send(fields), conversation: conversation, text: text)) }
        catch { chatFailure = ChatRequest(id: 0, conversation: conversation, text: text) }
    }
    private func finishChat(_ id: UInt64?, failed: Bool, message: String) -> Bool {
        guard let index = chatRequests.firstIndex(where: { $0.id == id }) else { return false }
        let request = chatRequests.remove(at: index)
        if let place = request.conversation, request.history != nil {
            if failed { log(request.id, "Chat history failed: \(message)", .error) }
            if chatHistory[place] == .loading { chatHistory[place] = .failed }
        } else if failed { log(request.id, "Chat request failed: \(message)", .error); chatFailure = request }
        else if request.conversation == nil, !message.isEmpty { chatNetwork = "chat-" + message }
        return true
    }
    func checkForUpdate(force: Bool = false) {
        guard force || UserDefaults.standard.object(forKey: "checkUpdates") as? Bool ?? true,
              let url = URL(string: "https://api.github.com/repos/\(AppInfo.repository)/releases?per_page=20") else { return }
        Task {
            // A failed check is silent; the next one is a day later.
            guard let (data, response) = try? await URLSession.shared.data(from: url), (response as? HTTPURLResponse)?.statusCode == 200 else { return }
            update = ReleaseCheck.newer(than: AppInfo.version, in: data, repository: AppInfo.repository)
        }
    }
    /// The server learns the name when the session opens, so a change reconnects.
    func rename(_ name: String) {
        renaming = false
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.count <= 64, !name.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else {
            operationMessage = EngineFailure.invalidDeviceName.text; return
        }
        guard name != deviceName else { return }
        deviceName = name
        UserDefaults.standard.set(name, forKey: "deviceName")
        ServiceLog.shared.write("Device name changed to '\(name)'")
        reconnect()
    }
    /// Applies settings that only take effect when a session opens.
    func reconnect() {
        guard active, phase != "stopping" else { return }
        reconnectWhenStopped = true
        disconnect()
    }
    func manage(_ peer: EnginePeerView, in network: EngineNetwork, _ action: MemberAction) {
        guard !operationPending else { return }
        do {
            let id = try send(network.memberCommand(action, member: peer.id))
            networkOperation = id; networkActivity = .other
            operationPending = true; operationMessage = ""
            let node = "\(peer.id)/'\(peer.peer.name)'"
            switch action {
            case .kick: log(id, "Requested to remove \(node) from network '\(network.name)'")
            case .grantAdmin: log(id, "Requested to grant admin to \(node) in network '\(network.name)'")
            case .revokeAdmin: log(id, "Requested to revoke admin from \(node) in network '\(network.name)'")
            }
        } catch { operationMessage = explain(error, during: .other) }
    }
    private func log(_ request: UInt64?, _ text: String, _ level: LogLine.Level = .info) {
        ServiceLog.shared.write((request.map { "[req:\($0)] " } ?? "") + text, level)
    }
    private func announce(_ events: [EngineEvent]) {
        for event in events {
            let entry = event.logEntry
            ServiceLog.shared.write(entry.text, entry.level)
            switch event {
            case .joined(let member, let name, _):
                guard let network = snapshot?.networks.first(where: { $0.name == name }) else { break }
                let text = L("%@ присоединяется к чату", member.name)
                Notifier.shared.post(network: network, text: text, member: MemberAvatar(id: member.rid, name: member.name))
            case .left(let member, let name):
                guard let network = snapshot?.networks.first(where: { $0.name == name }) else { break }
                let text = L("%@ покидает чат", member.name)
                Notifier.shared.post(network: network, text: text, member: MemberAvatar(id: member.rid, name: member.name))
            case .networkLost(let network):
                if departing.remove(network.id) == nil { Notifier.shared.post(network: network, text: L("Эта сеть вам больше недоступна")) }
            default: break
            }
        }
    }
    func connect() {
        bridgeService = BridgeServiceInstaller.status
        guard bridgeService == .current || (bridgeService == .outdated && bridgeUpdatePostponed) else {
            bridgeInstallMessage = ""; showBridgeSetup = true; return
        }
        connectionDesired = true; retryAttempt = 0
        reconnectTask?.cancel(); reconnectTask = nil
        connectAttempt()
    }
    private func connectAttempt() {
        do {
            try startEngine()
            snapshot = nil; lastTraffic = nil; uploadRate = 0; downloadRate = 0
            onlineSince = nil
            peerQuality = [:]; pingRequests = [:]
            operationMessage = ""; phase = "connecting"
            connectionDetail = L("Подключение к Radmin…")
            var request: [String: Any] = ["command": "connect", "name": deviceName, "force_relay": forceRelay]
            if UserDefaults.standard.string(forKey: "deviceName") != nil { request["device_name"] = deviceName }
            if !disabledNetworks.isEmpty { request["disabled_networks"] = disabledNetworks.sorted() }
            if let proxy = ProxySettings.load().request { request["proxy"] = proxy }
            try send(request)
        } catch { failConnection(error); scheduleReconnect() }
    }
    func disconnect() {
        connectionDesired = false; reconnectTask?.cancel(); reconnectTask = nil
        if input == nil {
            phase = "stopped"; connectionDetail = L("Отключено")
            snapshot = nil; peerQuality = [:]; pingRequests = [:]
            lastTraffic = nil; uploadRate = 0; downloadRate = 0
            return
        }
        phase = "stopping"; connectionDetail = L("Отключение…")
        do { try send(["command": "disconnect"]) }
        catch { failConnection(error) }
    }
    /// Remembers the technical text and returns what the interface shows.
    private func explain(_ message: String, during activity: EngineFailure.Activity) -> String {
        technicalError = message
        return EngineFailure.classify(message, during: activity).text
    }
    private func explain(_ error: any Error, during activity: EngineFailure.Activity) -> String {
        guard let code = (error as? CocoaError)?.code else { return explain(error.localizedDescription, during: activity) }
        technicalError = error.localizedDescription
        switch code {
        case .fileNoSuchFile, .fileReadNoSuchFile, .fileReadCorruptFile: return EngineFailure.damagedApplication.text
        case .fileWriteInvalidFileName: return EngineFailure.invalidNetworkInput.text
        default: return EngineFailure.engineStopped.text
        }
    }
    private func failConnection(_ error: any Error) {
        phase = "error"; connectionFailure = error.localizedDescription
        connectionDetail = explain(error, during: .connection)
    }
    private func scheduleReconnect() {
        guard connectionDesired, reconnectTask == nil,
              let delay = ReconnectPolicy.delay(attempt: retryAttempt, knownIdentity: knownIdentity, error: connectionFailure) else { return }
        retryAttempt += 1
        phase = "reconnecting"
        connectionDetail = L("Связь потеряна. Повторное подключение через %d с…", Int(delay))
        reconnectTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(delay)) } catch { return }
            guard let self, self.connectionDesired else { return }
            self.reconnectTask = nil
            self.connectAttempt()
        }
    }
    func join() {
        guard !operationPending else { return }
        var request: [String: Any] = ["command": "join", "name": networkName]
        if privateNetwork { request["password"] = networkPassword }
        do {
            networkOperation = try send(request); networkActivity = .join
            log(networkOperation, "Requested to join network '\(networkName)'")
            operationPending = true; operationMessage = L("Вход в сеть…")
            networkPassword = ""
        } catch { operationMessage = explain(error, during: .join) }
    }
    func join(game: String) {
        guard !operationPending else { return }
        do {
            networkOperation = try send(["command": "join", "name": game]); networkActivity = .join
            log(networkOperation, "Requested to join network '\(game)'")
            operationPending = true; operationMessage = L("Вход в сеть…")
        } catch { operationMessage = explain(error, during: .join) }
    }
    func searchGames(_ query: String) {
        do { searchRequest = try send(["command": "search", "name": query]); searchPending = true }
        catch { operationMessage = explain(error, during: .other) }
    }
    func createNetwork(name: String, password: String) {
        guard !operationPending else { return }
        do {
            networkOperation = try send(["command": "create", "name": name, "password": password]); networkActivity = .create
            log(networkOperation, "Requested to create network '\(name)'")
            operationPending = true; operationMessage = L("Создание сети…")
        } catch { operationMessage = explain(error, during: .create) }
    }
    func requestDeparture(from network: EngineNetwork) {
        departure = Departure(network: network, kind: snapshot?.isLastAdministrator(deviceRID, of: network) == true ? .refused : .leave)
    }
    func leave(_ departure: Departure) {
        guard !operationPending else { return }
        let deletes = departure.kind == .delete
        do {
            networkOperation = try send(deletes ? departure.network.deleteCommand : departure.network.leaveCommand)
            networkActivity = .leave
            departing.insert(departure.network.id)
            log(networkOperation, "Requested to \(deletes ? "delete" : "leave") network '\(departure.network.name)'")
            leavingNetwork = deletes ? nil : departure.network
            operationPending = true; operationMessage = L("Выход из сети…")
        } catch { operationMessage = explain(error, during: .leave) }
    }
    func ping(_ peer: EnginePeerView) {
        guard peer.status == "Connected", !pingRequests.values.contains(where: { $0.peer == peer.id }) else { return }
        do {
            let id = try send(["command": "ping", "peer": peer.peer.rid])
            pingRequests[id] = (peer.id, false)
            probeSchedule.sent(to: peer.id, at: ProcessInfo.processInfo.systemUptime)
            operationMessage = L("Проверка %@…", peer.peer.vip)
        }
        catch { operationMessage = explain(error, during: .ping) }
    }
    func refreshLinkQuality() {
        guard serverConnected, let snapshot else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let pending = Set(pingRequests.values.map(\.peer))
        let connected = Set(snapshot.peers.values.filter { $0.status == "Connected" }.map(\.id))
        for peer in probeSchedule.due(connected: connected, pending: pending, at: now) {
            if let id = try? send(["command": "ping", "peer": peer]) {
                pingRequests[id] = (peer, true)
                probeSchedule.sent(to: peer, at: now)
            }
        }
    }
    func retryInterface() { do { try send(["command": "retry_interface"]) } catch { operationMessage = explain(error, during: .adapter) } }
    /// An older service still connects, so postponing its update must not block the VPN.
    func postponeBridgeSetup() {
        showBridgeSetup = false
        guard bridgeService == .outdated else { return }
        bridgeUpdatePostponed = true; connect()
    }
    func installBridgeService(connectAfter: Bool = false) {
        guard !active, !bridgeInstallPending else { return }
        bridgeInstallPending = true
        bridgeInstallMessage = L("Подтвердите однократную установку службы адаптера в системном окне.")
        Task {
            defer { bridgeInstallPending = false }
            do {
                bridgeInstallMessage = try await BridgeServiceInstaller.install()
                bridgeService = BridgeServiceInstaller.status
                if bridgeService == .current && connectAfter { showBridgeSetup = false; connect() }
            }
            catch { bridgeInstallMessage = explain(error, during: .installation) }
        }
    }
    func setAnalysis(_ on: Bool) {
        do {
            try startEngine()
            // Each study starts with an empty file.
            if on, let file = analysisFile, FileManager.default.fileExists(atPath: file.path) { try FileManager.default.removeItem(at: file) }
            try send(["command": "analyze", "enabled": on])
            analyzing = on
        } catch { analyzing = false; operationMessage = explain(error, during: .other) }
    }
    func showAnalysis() {
        guard let file = analysisFile, FileManager.default.fileExists(atPath: file.path) else { return }
        NSWorkspace.shared.activateFileViewerSelecting([file])
    }
    func retryPeers() { do { try send(["command": "retry_peers"]) } catch { operationMessage = explain(error, during: .other) } }

    private func startEngine() throws {
        if process?.isRunning == true { return }
        guard let executable = engineURL else { throw CocoaError(.fileNoSuchFile) }
        let child = Process(), stdin = Pipe(), stdout = Pipe(), stderr = Pipe()
        let profile = try ProfileLocation.resolve(
            home: FileManager.default.homeDirectoryForCurrentUser,
            override: ProcessInfo.processInfo.environment["RADMIN_PROFILE_DIR"],
            directoryExists: { FileManager.default.fileExists(atPath: $0.path) })
        child.executableURL = executable
        child.arguments = ["--stdio", "--profile", profile.path]
        let token = UUID(); generation = token; incoming = Data()
        child.standardInput = stdin; child.standardOutput = stdout; child.standardError = stderr
        stdout.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            Task { @MainActor in
                guard let self, self.generation == token else { return }
                self.consume(data)
            }
        }
        // Consume bounded diagnostics; credentials are never sent to this pipe.
        stderr.fileHandleForReading.readabilityHandler = { handle in _ = handle.availableData }
        child.terminationHandler = { [weak self] process in
            let status = process.terminationStatus
            Task { @MainActor in
                guard let self, self.generation == token else { return }
                stdout.fileHandleForReading.readabilityHandler = nil
                stderr.fileHandleForReading.readabilityHandler = nil
                self.input = nil; self.process = nil
                self.operationPending = false; self.snapshot = nil
                self.lastTraffic = nil; self.uploadRate = 0; self.downloadRate = 0
                self.peerQuality = [:]; self.pingRequests = [:]
                if self.phase != "error" {
                    self.phase = status == 0 ? "stopped" : "error"
                    self.connectionFailure = "engine exited with status \(status)"
                    if status == 0 { self.connectionDetail = L("Отключено") }
                    else {
                        self.technicalError = self.connectionFailure
                        self.connectionDetail = EngineFailure.engineStopped.text
                    }
                }
                self.scheduleReconnect()
            }
        }
        try child.run()
        process = child; input = stdin.fileHandleForWriting
        profileDirectory = profile
        if analyzing { try send(["command": "analyze", "enabled": true]) }
    }
    @discardableResult private func send(_ fields: [String: Any]) throws -> UInt64 {
        guard let input else { throw CocoaError(.fileWriteUnknown) }
        sequence += 1
        var value = fields; value["id"] = sequence
        var data = try JSONSerialization.data(withJSONObject: value)
        guard data.count < 65_536 else { throw CocoaError(.fileWriteInvalidFileName) }
        data.append(10)
        try input.write(contentsOf: data)
        return sequence
    }
    private func consume(_ data: Data) {
        incoming.append(data)
        guard incoming.count <= 4 * 1024 * 1024 else {
            phase = "error"; connectionFailure = "engine response exceeds size limit"; technicalError = connectionFailure
            connectionDetail = EngineFailure.engineStopped.text; process?.terminate(); return
        }
        while let newline = incoming.firstIndex(of: 10) {
            let line = incoming.prefix(upTo: newline)
            incoming.removeSubrange(...newline)
            guard let event = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
                  let kind = event["event"] as? String else { continue }
            switch kind {
            case "ready": engineVersion = event["engine"] as? String ?? "OpenRad"
            case "device":
                knownIdentity = true
                deviceRID = (event["rid"] as? NSNumber)?.uint64Value
                if let name = event["name"] as? String { deviceName = name }
                log(nil, "RID: \(deviceRID ?? 0), IP: \(event["vip"] as? String ?? "?")")
                if let address = event["vip"] as? String, address != lastAddress {
                    lastAddress = address
                    UserDefaults.standard.set(address, forKey: "lastAddress")
                }
            case "phase":
                let previous = phase
                phase = event["phase"] as? String ?? "error"
                let detail = event["detail"] as? String ?? ""
                if phase == "error" {
                    connectionFailure = detail
                    connectionDetail = explain(detail, during: .connection)
                } else { connectionDetail = L(detail) }
                if phase == "error" { log(nil, "Connection failed: \(detail)", .error) }
                else if phase == "stopped", previous != "stopped" { log(nil, "Disconnected from server") }
                if ["stopped", "error"].contains(phase) {
                    // The outcome is unknown: give the text back rather than losing it.
                    if let lost = chatRequests.last(where: { $0.text != nil }) { chatFailure = lost }
                    chatRequests = []; chatHistory = [:]
                    snapshot = nil; operationPending = false; lastTraffic = nil
                    searchRequest = nil; searchPending = false
                    uploadRate = 0; downloadRate = 0
                    peerQuality = [:]; pingRequests = [:]
                    departing = []; renaming = false
                    if phase == "error" { reconnectWhenStopped = false; scheduleReconnect() }
                    else if reconnectWhenStopped { reconnectWhenStopped = false; connect() }
                }
            case "state":
                if let value = event["snapshot"], let data = try? JSONSerialization.data(withJSONObject: value),
                   let state = try? EngineSnapshot.decode(data) {
                    let now = ProcessInfo.processInfo.systemUptime
                    if let previous = lastTraffic, now > previous.time,
                       state.traffic.sentBytes >= previous.sent, state.traffic.receivedBytes >= previous.received {
                        uploadRate = Double(state.traffic.sentBytes - previous.sent) / (now - previous.time)
                        downloadRate = Double(state.traffic.receivedBytes - previous.received) / (now - previous.time)
                    }
                    lastTraffic = (now, state.traffic.sentBytes, state.traffic.receivedBytes)
                    let connected = Set(state.peers.values.filter { $0.status == "Connected" }.map(\.id))
                    let changed = Set(state.peers.values.filter {
                        $0.status == "Connected" && (snapshot?.peers[String($0.id)]?.status != "Connected" || snapshot?.peers[String($0.id)]?.transport != $0.transport)
                    }.map(\.id))
                    peerQuality = peerQuality.filter { connected.contains($0.key) && !changed.contains($0.key) }
                    pingRequests = pingRequests.filter { connected.contains($0.value.peer) && !changed.contains($0.value.peer) }
                    probeSchedule.retain(connected)
                    for peer in changed { probeSchedule.forget(peer) }
                    if let error = state.interfaceError, error != snapshot?.interfaceError { technicalError = error }
                    let events = EngineEvent.changes(from: snapshot, to: state)
                    if snapshot == nil { log(nil, "Connected to server") }
                    if state.interfaceReady && snapshot?.interfaceReady != true { log(nil, "Virtual network adapter ready") }
                    snapshot = state
                    announce(events)
                    if phase != "stopping" { phase = "online" }
                    if onlineSince == nil { onlineSince = now }
                    if now - (onlineSince ?? now) >= 30 { retryAttempt = 0 }
                    connectionDetail = state.interfaceReady ? L("Подключено к Radmin") : L("Сервер подключён · ожидание адаптера")
                    if !changed.isEmpty { refreshLinkQuality() }
                }
            case "result":
                let message = event["message"] as? String ?? "", failed = event["error"] as? Bool ?? false
                if finishChat((event["id"] as? NSNumber)?.uint64Value, failed: failed, message: message) { break }
                if message == "Public networks updated" || (searchRequest != nil && (event["id"] as? NSNumber)?.uint64Value == searchRequest) {
                    // Answers to earlier searches are ignored.
                    guard (event["id"] as? NSNumber)?.uint64Value == searchRequest else { break }
                    searchRequest = nil; searchPending = false
                    if failed { operationMessage = explain(message, during: .other) }
                    else { gameNetworks = GameNetwork.list(catalog: event["catalog"]) }
                    break
                }
                let current = (event["id"] as? NSNumber)?.uint64Value == networkOperation
                if current {
                    operationPending = false
                    log(networkOperation, failed ? "Failed: \(message)" : "Succeeded", failed ? .error : .info)
                    networkOperation = nil
                    if failed { departing = [] }
                    if !failed { showJoinNetwork = false; showCreateNetwork = false }
                }
                operationMessage = failed ? explain(message, during: current ? networkActivity : .other) : localizedEngineMessage(message)
                // The server knows the current roles best: offer deletion if it refused.
                if current {
                    if failed, networkActivity == .leave, let network = leavingNetwork,
                       EngineFailure.classify(message, during: .leave) == .lastAdministrator {
                        departure = Departure(network: network, kind: .refused)
                    }
                    leavingNetwork = nil
                }
            case "reply":
                if event["ok"] as? Bool == false {
                    let id = (event["id"] as? NSNumber)?.uint64Value
                    if finishChat(id, failed: true, message: event["error"] as? String ?? "") { break }
                    let ping = id.flatMap { pingRequests.removeValue(forKey: $0) }
                    if ping?.automatic == true { break }
                    if id != nil && id == searchRequest { searchRequest = nil; searchPending = false }
                    let current = id != nil && id == networkOperation
                    operationMessage = explain(event["error"] as? String ?? "", during: current ? networkActivity : ping != nil ? .ping : .other)
                    if current {
                        log(id, "Failed: \(event["error"] as? String ?? "")", .error)
                        operationPending = false; networkOperation = nil; departing = []
                    }
                }
            case "ping":
                let id = (event["id"] as? NSNumber)?.uint64Value
                let request = id.flatMap { pingRequests.removeValue(forKey: $0) }
                guard let request, let peer = (event["peer"] as? NSNumber)?.uint64Value,
                      request.peer == peer, snapshot?.peers[String(peer)]?.status == "Connected" else { break }
                peerQuality[peer] = PeerLinkQuality(rttMilliseconds: event["rtt_ms"] as? Double, measuredAt: ProcessInfo.processInfo.systemUptime)
                if request.automatic { break }
                if let error = event["error"] as? String { operationMessage = explain(error, during: .ping) }
                else if let rtt = event["rtt_ms"] as? Double { operationMessage = L("Защищённый канал отвечает: %.1f мс", rtt) }
            case "names":
                let names = event["names"] as? [String: String] ?? [:]
                chat.learn(Dictionary(uniqueKeysWithValues: names.compactMap { id, name in UInt64(id).map { ($0, name) } }))
            case "history":
                guard let id = event["chat"] as? String, let page = event["entries"] as? [[String: Any]],
                      let request = chatRequests.first(where: { $0.history != nil && $0.conversation.flatMap { chat.chatID(of: $0, snapshot) } == id }),
                      let place = request.conversation, let latest = request.history else { break }
                let shown = page.filter { entry in
                    guard (entry["change"] as? [String: Any])?["text"] != nil, let sender = (entry["sender"] as? NSNumber)?.uint64Value else { return true }
                    return !blocked.contains(sender)
                }
                let added = chat.load(shown, latest: latest, in: place, snapshot: snapshot, own: deviceRID, ownName: deviceName)
                // A page without anything new is the beginning of the chat.
                chatHistory[place] = page.isEmpty || (!latest && added == 0) ? .complete : .more
            case "chat":
                // Restrictions by a blocked administrator still concern everyone.
                let content = (event["change"] as? [String: Any])?["text"] != nil
                if content, let sender = (event["sender"] as? NSNumber)?.uint64Value, blocked.contains(sender) { break }
                guard let entry = chat.receive(event, snapshot: snapshot, own: deviceRID, ownName: deviceName),
                      let message = entry.message, message.sender != deviceRID, visibleChat != entry.conversation else { break }
                let title = snapshot?.networks.first { $0.id == entry.conversation }?.name ?? message.name
                Notifier.shared.post(conversation: entry.conversation, title: title, text: title == message.name ? message.text : "\(message.name) : \(message.text)", member: MemberAvatar(id: message.sender, name: message.name))
            case "operation":
                let message = event["message"] as? String ?? ""
                operationMessage = event["error"] as? Bool == true ? explain(message, during: .other) : localizedEngineMessage(message)
            default: break
            }
        }
    }
}
