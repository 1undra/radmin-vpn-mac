// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import SwiftUI
import RadminCore

enum RadminAppearance: String, CaseIterable {
    case light, dark, system
    var title: String { switch self { case .light: L("Светлая"); case .dark: L("Тёмная"); case .system: L("Автоматически") } }
    var scheme: ColorScheme? { switch self { case .light: .light; case .dark: .dark; case .system: nil } }
}

struct RadminColors {
    let dark: Bool
    static let teal = Color(red: 0.17, green: 0.73, blue: 0.82)
    var wordmark: Color { dark ? Color(red: 0.196, green: 0.733, blue: 0.835) : Color(red: 0.110, green: 0.690, blue: 0.871) }
    var titleBar: Color { dark ? card : .white }
    var text: Color { dark ? .white : Color(red: 0.129, green: 0.227, blue: 0.337) }
    var pill: Color { dark ? Color(red: 0.224, green: 0.573, blue: 0.635) : Color(red: 0.255, green: 0.784, blue: 0.886) }
    var panel: Color { dark ? Color(red: 0.094, green: 0.145, blue: 0.200) : Color(red: 0.824, green: 0.902, blue: 0.957) }
    var powerRing: Color { dark ? Color(red: 0.757, green: 0.882, blue: 0.937) : Color(red: 0.953, green: 0.976, blue: 0.988) }
    var powerEdge: Color { dark ? Color(red: 0.420, green: 0.471, blue: 0.525) : Color(red: 0.851, green: 0.918, blue: 0.965) }
    func power(on: Bool) -> [Color] {
        if !on { return [Color(red: 0.886, green: 0.549, blue: 0.471), Color(red: 0.788, green: 0.376, blue: 0.275)] }
        return dark ? [Color(red: 0.165, green: 0.694, blue: 0.792), Color(red: 0.145, green: 0.671, blue: 0.769)] : [Color(red: 0.431, green: 0.847, blue: 0.922), Color(red: 0.325, green: 0.804, blue: 0.894)]
    }
    var background: Color { dark ? Color(red: 0.055, green: 0.086, blue: 0.129) : Color(red: 0.851, green: 0.918, blue: 0.965) }
    var card: Color { dark ? Color(red: 0.145, green: 0.18, blue: 0.239) : .white }
    var selected: Color { dark ? Color(red: 0.17, green: 0.32, blue: 0.47) : Color.accentColor.opacity(0.17) }
}

struct RadminWindow: View {
    @ObservedObject var model: RuntimeModel
    @AppStorage("appearance") private var appearance = RadminAppearance.dark.rawValue
    var body: some View {
        RadminWindowContent(model: model)
            .preferredColorScheme(RadminAppearance(rawValue: appearance)?.scheme)
            .tint(RadminColors.teal)
    }
}

private struct RadminWindowContent: View {
    private struct PeerRowSelection: Equatable {
        let network: String
        let peer: UInt64
    }
    @ObservedObject var model: RuntimeModel
    @Environment(\.colorScheme) private var scheme
    @State private var collapsed: Set<String> = []
    @State private var selection: PeerRowSelection?
    @State private var leaving: EngineNetwork?
    @State private var showDetails = false
    private var colors: RadminColors { RadminColors(dark: scheme == .dark) }
    private var address: String { model.snapshot?.vip ?? model.lastAddress ?? "—" }
    private var status: String {
        if model.serverConnected { return model.snapshot?.interfaceReady == true ? L("В сети") : L("Ожидание адаптера") }
        switch model.phase {
        case "stopped": return L("Не в сети")
        case "error": return L("Ошибка подключения")
        case "stopping": return L("Отключение…")
        case "provisioning": return L("Регистрация…")
        default: return L("Подключение…")
        }
    }
    var body: some View {
        VStack(spacing: 0) {
            RadminTitleBar(colors: colors)
            HStack(spacing: 10) {
                Menu(L("Система")) {
                    Button(model.active ? L("Отключить") : L("Подключить")) { power() }.disabled(model.phase == "stopping")
                    SettingsLink { Text(L("Настройки…")) }
                    Divider()
                    Button(L("Выход")) { NSApplication.shared.terminate(nil) }.keyboardShortcut("q")
                }
                Menu(L("Сеть")) {
                    Button(L("Создать сеть…")) { model.showCreateNetwork = true }.disabled(!model.serverConnected)
                    Button(L("Присоединиться к сети…")) { model.showJoinNetwork = true }.disabled(!model.serverConnected)
                    Divider()
                    Button(L("Повторить соединения")) { model.retryPeers() }.disabled(!model.serverConnected)
                }
                Menu(L("Справка")) {
                    Button(L("О программе и соединении")) { showDetails = true }
                }
                Spacer(minLength: 0)
            }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
                .font(.custom("Verdana", size: 13)).foregroundStyle(colors.text).lineLimit(1).padding(.horizontal, 15).frame(height: 35)

            HStack(spacing: 6) {
                Button(action: power) {
                    VStack(spacing: 1) {
                        Image(systemName: "power").font(.system(size: 18, weight: .heavy))
                        if model.active { Text("ON").font(.custom("Verdana-Bold", size: 13)) }
                    }.foregroundStyle(.white).frame(width: 68, height: 68)
                        .background { Circle().fill(RadialGradient(colors: colors.power(on: model.active), center: .center, startRadius: 0, endRadius: 34)) }
                        .padding(2.5).background(Circle().fill(colors.powerRing))
                        .padding(3).background(Circle().fill(colors.powerEdge))
                }.buttonStyle(.plain).disabled(model.engineURL == nil || model.phase == "stopping")
                    .accessibilityLabel(model.active ? L("Отключить VPN") : L("Подключить VPN"))
                    .help(model.active ? L("Отключить VPN") : L("Подключить VPN"))
                VStack(alignment: .leading, spacing: 3) {
                    Text(model.deviceName).font(.custom("Verdana-Bold", size: 15)).foregroundStyle(Color(red: 0.247, green: 0.635, blue: 0.710)).lineLimit(1)
                    Text(address).font(.custom("Verdana-Bold", size: 14)).foregroundStyle(colors.text).textSelection(.enabled)
                        .contextMenu { Button(L("Скопировать IP-адрес")) { copy(address) } }
                    Text(status).font(.custom("Verdana-Bold", size: 12)).lineLimit(1)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9).frame(height: 22)
                        .background(colors.pill, in: Capsule())
                }
                Spacer(minLength: 0)
            }.padding(.horizontal, 9).frame(maxWidth: .infinity, alignment: .leading).frame(height: 97)
                .background(colors.card, in: RoundedRectangle(cornerRadius: 10)).padding(.horizontal, 10).padding(.bottom, 8)
                .popover(isPresented: $showDetails) { connectionDetails.padding(18).frame(width: 280) }

            if let error = model.snapshot?.interfaceError {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    Text(EngineFailure.classify(error, during: .adapter).text).lineLimit(3).textSelection(.enabled)
                    Spacer(minLength: 0)
                    Button(L("Повторить")) { model.retryInterface() }
                }.font(.system(size: 10)).padding(10)
            } else if model.active && model.snapshot?.interfaceReady != true {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.mini)
                    Text(model.snapshot == nil ? model.connectionDetail : L("Подтвердите настройку адаптера в macOS")).lineLimit(2)
                    Spacer(minLength: 0)
                }.font(.system(size: 10)).foregroundStyle(.secondary).padding(10)
            } else if model.phase == "error" {
                Text(model.connectionDetail).font(.system(size: 11)).foregroundStyle(.red).textSelection(.enabled).padding(10)
            }

            ScrollView {
                VStack(spacing: 5) {
                    if let snapshot = model.snapshot, !snapshot.networks.isEmpty {
                        ForEach(snapshot.networks) { network in networkCard(network, snapshot: snapshot) }
                    } else {
                        if model.serverConnected {
                            VStack(spacing: 9) {
                                Button(L("Создать сеть")) { model.showCreateNetwork = true }.buttonStyle(RadminActionButton(dark: colors.dark, highlighted: true))
                                Button(L("Присоединиться к сети")) { model.showJoinNetwork = true }.buttonStyle(RadminActionButton(dark: colors.dark))
                            }.padding(12).frame(width: 220)
                                .background(colors.panel, in: RoundedRectangle(cornerRadius: 12))
                                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(colors.dark ? Color.black : .white, lineWidth: 2))
                                .frame(maxWidth: .infinity).padding(.top, 42)
                        } else if model.active {
                            Text(L("Ожидаем подключение…"))
                                .font(.custom("Verdana", size: 12)).foregroundStyle(.secondary)
                                .multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.top, 60)
                        }
                    }
                }.padding(.horizontal, 10).padding(.bottom, 10)
            }
            if !model.operationMessage.isEmpty {
                Text(model.operationMessage).lineLimit(2).help(model.operationMessage).font(.system(size: 10)).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 11).padding(.trailing, 20).padding(.bottom, 7)
            }
        }.background(colors.background).overlay(alignment: .bottomTrailing) { ResizeGrip() }
            .ignoresSafeArea(.container, edges: .top).navigationTitle("RadminVPN")
            .sheet(isPresented: $model.showJoinNetwork) { RadminNetworkSheet(model: model, creating: false) }
            .sheet(isPresented: $model.showCreateNetwork) { RadminNetworkSheet(model: model, creating: true) }
            .sheet(isPresented: $model.showBridgeSetup) {
                VStack(alignment: .leading, spacing: 16) {
                    Text(L("Однократная настройка адаптера")).font(.headline)
                    Text(L("Установите системный помощник Radmin VPN один раз. После этого подключение и переподключение не требуют пароля администратора для адаптера."))
                    Text(L("Помощник создаёт только адаптер Radmin. Движок и ключи остаются в вашем пользовательском процессе."))
                        .font(.caption).foregroundStyle(.secondary)
                    if !model.bridgeInstallMessage.isEmpty { Text(model.bridgeInstallMessage).font(.caption).textSelection(.enabled) }
                    HStack {
                        Button(L("Позже")) { model.showBridgeSetup = false }.disabled(model.bridgeInstallPending)
                        Spacer()
                        if model.bridgeInstallPending { ProgressView().controlSize(.small) }
                        Button(L("Установить и подключить")) { model.installBridgeService(connectAfter: true) }
                            .buttonStyle(.borderedProminent).disabled(model.bridgeInstallPending)
                    }
                }.fixedSize(horizontal: false, vertical: true).padding(16).frame(width: 292).interactiveDismissDisabled(model.bridgeInstallPending)
            }
            .confirmationDialog(L("Выйти из сети «%@»?", leaving?.name ?? ""), isPresented: Binding(get: { leaving != nil }, set: { if !$0 { leaving = nil } }), titleVisibility: .visible) {
                if let network = leaving { Button(L("Выйти из сети"), role: .destructive) { model.leave(network); leaving = nil } }
            } message: { Text(L("Для повторного входа в закрытую сеть понадобится её пароль.")) }
    }
    private func networkCard(_ network: EngineNetwork, snapshot: EngineSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Button {
                if !collapsed.insert(network.id).inserted { collapsed.remove(network.id) }
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: collapsed.contains(network.id) ? "chevron.right" : "chevron.down").font(.system(size: 8, weight: .bold)).frame(width: 8)
                    Text(network.name).font(.system(size: 12, weight: .bold)).lineLimit(1)
                    Spacer(minLength: 0)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain).padding(.horizontal, 10).padding(.top, 8).padding(.bottom, 3)
                .accessibilityLabel(collapsed.contains(network.id) ? L("Развернуть сеть %@", network.name) : L("Свернуть сеть %@", network.name))
                .contextMenu { Button(L("Выйти из сети…")) { leaving = network }.disabled(model.operationPending) }
            if !collapsed.contains(network.id) {
                let peers = snapshot.sortedPeers.filter { $0.peer.networkIds.contains(network.id) }
                if peers.isEmpty { Text(L("Нет других участников")).font(.system(size: 10)).foregroundStyle(.secondary).padding(.horizontal, 24).padding(.bottom, 3) }
                ForEach(peers) { peer in
                    Button {
                        selection = PeerRowSelection(network: network.id, peer: peer.id)
                    } label: {
                    HStack(spacing: 5) {
                        signal(peer)
                        Text(peer.peer.name).lineLimit(1)
                        Spacer(minLength: 3)
                        Text(peer.peer.vip).monospacedDigit().fixedSize()
                    }.font(.system(size: 10)).padding(.horizontal, 7).frame(height: 22)
                        .background(selection == PeerRowSelection(network: network.id, peer: peer.id) ? colors.selected : .clear, in: Capsule())
                        .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                        .simultaneousGesture(TapGesture(count: 2).onEnded { model.ping(peer) })
                        .contextMenu {
                            Text(transport(peer))
                            Button(L("Проверить связь")) { model.ping(peer) }.disabled(peer.status != "Connected")
                            Button(L("Скопировать IP-адрес")) { copy(peer.peer.vip) }
                        }.help("\(transport(peer)) · \(qualityDescription(peer))")
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("\(peer.peer.name), \(peer.peer.vip), \(transport(peer)), \(qualityDescription(peer))")
                        .accessibilityValue(selection == PeerRowSelection(network: network.id, peer: peer.id) ? L("Выбрано") : "")
                        .padding(.horizontal, 7)
                }
            }
        }.padding(.bottom, 7).background(colors.card, in: RoundedRectangle(cornerRadius: 8))
    }
    private func signal(_ peer: EnginePeerView) -> some View {
        let bars = peer.status == "Connected" ? model.peerQuality[peer.id]?.bars(at: ProcessInfo.processInfo.systemUptime) ?? 0 : 0
        return HStack(alignment: .center, spacing: 1) {
            Image(systemName: "xmark").font(.system(size: 6, weight: .bold)).foregroundStyle(.secondary)
                .frame(width: 6).opacity(peer.status == "Offline" ? 1 : 0)
            HStack(alignment: .bottom, spacing: 1) {
                ForEach(0..<4) { i in RoundedRectangle(cornerRadius: 0.5).fill(i < bars ? Color.green : Color.secondary.opacity(0.25)).frame(width: 2, height: CGFloat(3 + i * 2)) }
            }
        }.frame(width: 18, height: 12).accessibilityHidden(true)
    }
    private func qualityDescription(_ peer: EnginePeerView) -> String {
        guard peer.status == "Connected" else { return transport(peer) }
        guard let quality = model.peerQuality[peer.id], let bars = quality.bars(at: ProcessInfo.processInfo.systemUptime) else { return L("Задержка ещё не измерена") }
        guard let rtt = quality.rttMilliseconds else { return L("Нет ответа на проверку связи") }
        return L("Ping %.0f мс · %d из 4", rtt, bars)
    }
    private var connectionDetails: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(verbatim: "RadminVPN").font(.headline)
            LabeledContent(L("Адрес"), value: address)
            LabeledContent(L("Адаптер"), value: model.snapshot?.interfaceReady == true ? L("Подключён") : L("Не подключён"))
            LabeledContent(L("Отправлено"), value: ByteCountFormatter.string(fromByteCount: Int64(clamping: model.snapshot?.traffic.sentBytes ?? 0), countStyle: .binary) + " · " + rate(model.uploadRate))
            LabeledContent(L("Получено"), value: ByteCountFormatter.string(fromByteCount: Int64(clamping: model.snapshot?.traffic.receivedBytes ?? 0), countStyle: .binary) + " · " + rate(model.downloadRate))
            LabeledContent(L("Отброшено кадров"), value: String(model.snapshot?.traffic.dropped ?? 0))
            if let traffic = model.snapshot?.traffic, traffic.congestionWaits != nil {
                LabeledContent(L("Ожиданий окна UDP"), value: String(traffic.congestionWaits ?? 0))
                LabeledContent(L("Потери: вход / адаптер"), value: "\(traffic.receiveQueueDropped ?? 0) / \(traffic.interfaceDropped ?? 0)")
                LabeledContent(L("Потери: очередь / пересылка"), value: "\(traffic.forwardQueueDropped ?? 0) / \(traffic.forwardingDropped ?? 0)")
            }
            if !model.technicalError.isEmpty {
                Divider()
                Text(L("Технические сведения")).fontWeight(.semibold)
                Text(verbatim: model.technicalError).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(6).textSelection(.enabled)
            }
            Divider()
            Text(L("Независимый клиент · 0.3.3\nOpenRad 2.0.1 · GPL-3.0 / MIT\nНе связан с Famatech.")).font(.system(size: 10)).foregroundStyle(.secondary)
        }.font(.system(size: 11))
    }
    private func power() { if model.active { model.disconnect() } else { model.connect() } }
    private func copy(_ text: String) { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text, forType: .string) }
    private func rate(_ value: Double) -> String {
        if value >= 1_048_576 { return L("%.1f МБ/с", value / 1_048_576) }
        if value >= 1024 { return L("%.1f КБ/с", value / 1024) }
        return L("%.0f Б/с", max(0, value))
    }
    private func transport(_ peer: EnginePeerView) -> String {
        switch peer.transport {
        case "DirectTcp": return L("Прямое соединение · TCP")
        case "DirectUdp": return L("Прямое соединение · UDP")
        case "Relay": return L("Через сервер")
        default:
            switch peer.status {
            case "Offline": return L("Не в сети")
            case "Connecting": return L("Подключение…")
            case "Failed", "Refused": return L("Нет соединения")
            default: return L("В сети")
            }
        }
    }
}

struct RadminNetworkSheet: View {
    @ObservedObject var model: RuntimeModel
    let creating: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var password = ""
    @State private var confirmation = ""
    private var valid: Bool {
        !model.networkName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        (!(creating || model.privateNetwork) || (password.utf16.count >= 6 && password.utf16.count <= 256)) &&
        (!creating || password == confirmation)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 17) {
            Text(creating ? L("Создать сеть") : L("Присоединиться к сети")).font(.system(size: 16, weight: .semibold))
            if !creating {
                Picker(L("Тип сети"), selection: $model.privateNetwork) {
                    Text(L("Частная сеть")).tag(true)
                    Text(L("Игровая сеть")).tag(false)
                }.pickerStyle(.segmented).labelsHidden()
            }
            Form {
                TextField(L("Имя сети:"), text: $model.networkName)
                if creating || model.privateNetwork {
                    SecureField(L("Пароль:"), text: $password)
                    if creating { SecureField(L("Повторите пароль:"), text: $confirmation) }
                }
            }.formStyle(.columns).disabled(model.operationPending)
            if !creating && !model.privateNetwork {
                Text(L("Введите точное название публичной игровой сети Radmin. Пароль для неё не требуется.")).font(.system(size: 11)).foregroundStyle(.secondary)
            }
            if creating || model.privateNetwork {
                Text(creating && !confirmation.isEmpty && password != confirmation ? L("Пароли не совпадают.") : L("Пароль: от 6 до 256 символов."))
                    .font(.system(size: 10)).foregroundStyle(.secondary)
            }
            if !model.operationMessage.isEmpty { Text(model.operationMessage).font(.system(size: 11)).foregroundStyle(.secondary).textSelection(.enabled) }
            HStack {
                if model.operationPending { ProgressView().controlSize(.small) }
                Spacer()
                Button(L("Отмена")) { dismiss() }.keyboardShortcut(.cancelAction).disabled(model.operationPending)
                Button(creating ? L("Создать") : L("Подключиться")) {
                    if creating { model.createNetwork(name: model.networkName, password: password) }
                    else { model.networkPassword = password; model.join() }
                    password = ""; confirmation = ""
                }.keyboardShortcut(.defaultAction).disabled(!valid || model.operationPending)
            }
        }.fixedSize(horizontal: false, vertical: true).padding(16).frame(width: 292).tint(RadminColors.teal)
            .onAppear { model.operationMessage = "" }
            .onDisappear { password = ""; confirmation = ""; model.networkPassword = "" }
    }
}
