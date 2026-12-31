// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import SwiftUI
import RadminCore

enum RadminAppearance: String, CaseIterable {
    case light, dark, system
    @MainActor var title: String { switch self { case .light: L("Светлая"); case .dark: L("Тёмная"); case .system: L("Автоматически") } }
    var scheme: ColorScheme? { switch self { case .light: .light; case .dark: .dark; case .system: nil } }
}

extension Color {
    init(rgb: UInt32) { self.init(red: Double(rgb >> 16 & 0xFF) / 255, green: Double(rgb >> 8 & 0xFF) / 255, blue: Double(rgb & 0xFF) / 255) }
}

struct RadminColors {
    let dark: Bool
    var hover: Color { Color(rgb: dark ? 0x2F3F4E : 0xDEEFFF) }
    static let alias = Color(rgb: 0x40A2B5)
    static let crowded = Color(red: 1.000, green: 0.310, blue: 0.310)
    static let badge = Color(red: 0.227, green: 0.459, blue: 0.686)
    var tab: Color { dark ? card : Color(red: 0.941, green: 0.976, blue: 1.000) }
    var tabInactive: Color { dark ? Color(red: 0.118, green: 0.149, blue: 0.192) : Color(red: 0.698, green: 0.918, blue: 1.000) }
    var list: Color { dark ? Color(red: 0.094, green: 0.149, blue: 0.200) : .white }
    var field: Color { dark ? Color(red: 0.173, green: 0.314, blue: 0.471) : .white }
    var fieldBorder: Color { dark ? Color(red: 0.243, green: 0.384, blue: 0.541) : Color(red: 0.745, green: 0.839, blue: 0.902) }
    var fieldFocus: Color { dark ? Color(red: 0.161, green: 0.510, blue: 0.855) : Color(red: 0.392, green: 0.753, blue: 1.000) }
    static let teal = Color(red: 0.17, green: 0.73, blue: 0.82)
    var wordmark: Color { dark ? Color(red: 0.196, green: 0.733, blue: 0.835) : Color(red: 0.110, green: 0.690, blue: 0.871) }
    var titleBar: Color { dark ? card : .white }
    var text: Color { dark ? .white : Color(red: 0.129, green: 0.227, blue: 0.337) }
    var pill: Color { dark ? Color(red: 0.224, green: 0.573, blue: 0.635) : Color(red: 0.255, green: 0.784, blue: 0.886) }
    var panel: Color { dark ? Color(red: 0.094, green: 0.145, blue: 0.200) : Color(red: 0.824, green: 0.902, blue: 0.957) }
    var powerRing: Color { dark ? Color(red: 0.757, green: 0.882, blue: 0.937) : Color(red: 0.953, green: 0.976, blue: 0.988) }
    var powerEdge: Color { dark ? Color(red: 0.420, green: 0.471, blue: 0.525) : Color(red: 0.851, green: 0.918, blue: 0.965) }
    func power(on: Bool, hovered: Bool = false) -> [Color] {
        if on, dark { return hovered ? [Color(rgb: 0x5CD2EF), Color(rgb: 0x16BADA)] : [Color(rgb: 0x44D2ED), Color(rgb: 0x20A5BD)] }
        if !on { return [Color(red: 0.886, green: 0.549, blue: 0.471), Color(red: 0.788, green: 0.376, blue: 0.275)] }
        return [Color(red: 0.431, green: 0.847, blue: 0.922), Color(red: 0.325, green: 0.804, blue: 0.894)]
    }
    var background: Color { dark ? Color(red: 0.055, green: 0.086, blue: 0.129) : Color(red: 0.851, green: 0.918, blue: 0.965) }
    var card: Color { dark ? Color(red: 0.145, green: 0.18, blue: 0.239) : .white }
    var disabledRow: Color { Color(rgb: dark ? 0x394958 : 0xD9D9D9) }
    var selected: Color { dark ? Color(red: 0.17, green: 0.32, blue: 0.47) : Color(red: 0.722, green: 0.867, blue: 1.000) }
}

/// Turning arc of a member whose connection is being set up.
private struct ConnectingArc: View {
    @State private var turning = false
    var body: some View {
        Circle().trim(from: 0, to: 0.72).stroke(AngularGradient(colors: [RadminColors.teal.opacity(0), RadminColors.teal], center: .center, startAngle: .zero, endAngle: .degrees(260)), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
            .frame(width: 11, height: 11).rotationEffect(.degrees(turning ? 360 : 0))
            .animation(.linear(duration: 1).repeatForever(autoreverses: false), value: turning).onAppear { turning = true }
    }
}

struct RadminWindow: View {
    @ObservedObject var model: RuntimeModel
    @ObservedObject private var language = InterfaceLanguage.shared
    @AppStorage("appearance") private var appearance = RadminAppearance.dark.rawValue
    var body: some View {
        RadminWindowContent(model: model).id(language.code)
            .environment(\.layoutDirection, InterfaceLanguage.direction)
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
    @Environment(\.openWindow) private var openWindow
    @Environment(\.colorScheme) private var scheme
    @State private var collapsed: Set<String> = []
    @State private var selection: PeerRowSelection?
    @State private var powerHovered = false
    @Environment(\.controlActiveState) private var active
    private var colors: RadminColors { RadminColors(dark: scheme == .dark) }
    private var address: String { model.snapshot?.vip ?? model.lastAddress ?? "—" }
    private var status: String {
        if model.serverConnected, model.snapshot?.interfaceReady == true { return L("В сети") }
        switch model.phase {
        case "stopped": return L("Не в сети")
        case "error": return L("Ошибка подключения")
        case "stopping": return L("Отключение…")
        default: return L("Подключение…")
        }
    }
    var body: some View {
        VStack(spacing: 0) {
            RadminTitleBar(colors: colors)
            HStack(spacing: 2) {
                MenuTitle(title: L("Система")) { model.systemMenu + [.separator, model.quitEntry] }
                MenuTitle(title: L("Сеть")) { model.networkMenu }
                MenuTitle(title: L("Справка")) { model.helpMenu }
                Spacer(minLength: 0)
                ChatButton(model: model).padding(.trailing, -6)
            }.font(RadminFont.text(15)).foregroundStyle(active == .inactive ? Color(white: 0.565) : colors.text).lineLimit(1).padding(.leading, 10).padding(.trailing, 15).frame(height: 35)

            HStack(spacing: 6) {
                Button(action: power) {
                    VStack(spacing: 1) {
                        Image(systemName: "power").font(.system(size: 18, weight: .heavy))
                        if model.active { Text("ON").font(RadminFont.bold(14)) }
                    }.foregroundStyle(.white).frame(width: 68, height: 68)
                        .background { Circle().fill(RadialGradient(colors: colors.power(on: model.active, hovered: powerHovered), center: .center, startRadius: 0, endRadius: 34)) }
                        .padding(2.5).background(Circle().fill(colors.powerRing))
                        .padding(3).background(Circle().fill(colors.powerEdge))
                }.buttonStyle(.plain).onHover { powerHovered = $0 }.disabled(model.engineURL == nil || model.phase == "stopping")
                    .accessibilityLabel(model.active ? L("Отключить VPN") : L("Подключить VPN"))
                    .help(model.active ? L("Отключить VPN") : L("Подключить VPN"))
                VStack(alignment: .leading, spacing: 3) {
                    DeviceNameField(model: model)
                    Text(address).font(.custom("Tahoma-Bold", size: 17)).foregroundStyle(colors.text).textSelection(.enabled)
                        .rightClickMenu { model.addressMenu(address) }
                    Text(status).font(.custom("Tahoma-Bold", size: 15)).lineLimit(1).minimumScaleFactor(0.75)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9).frame(height: 22)
                        .background(colors.pill, in: Capsule())
                        // As on Windows, the badge alone tells the progress; the step is in its tooltip.
                        .help(model.connectionDetail)
                }
                Spacer(minLength: 0)
            }.padding(.horizontal, 9).frame(maxWidth: .infinity, alignment: .leading).frame(height: 97)
                .background(colors.card, in: RoundedRectangle(cornerRadius: 10)).padding(.horizontal, 10).padding(.bottom, 8)

            if let update = model.update {
                HStack(spacing: 6) {
                    Text(L("Доступна версия %@", update.version)).lineLimit(2)
                    Spacer(minLength: 0)
                    Button(L("Скачать")) { NSWorkspace.shared.open(update.page) }.buttonStyle(RadminActionButton(dark: colors.dark, highlighted: true, dialog: true))
                }.font(RadminFont.text(12)).padding(.horizontal, 10).padding(.bottom, 8)
            }
            if let error = model.snapshot?.interfaceError {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    Text(EngineFailure.classify(error, during: .adapter).text).lineLimit(3).textSelection(.enabled)
                    Spacer(minLength: 0)
                    Button(L("Повторить")) { model.retryInterface() }.buttonStyle(RadminActionButton(dark: colors.dark, dialog: true))
                }.font(RadminFont.text(12)).padding(10)
            } else if model.phase == "error" {
                Text(model.connectionDetail).font(RadminFont.text(13)).foregroundStyle(.red).textSelection(.enabled).padding(10)
            }

            ScrollView {
                VStack(spacing: 5) {
                    if let snapshot = model.snapshot, !snapshot.networks.isEmpty {
                        ForEach(snapshot.networks) { network in networkCard(network, snapshot: snapshot) }
                    } else {
                        if model.serverConnected {
                            RadminGroup(title: L("Совет:")) {
                                Text(L("Подключитесь к одной сети, чтобы играть или общаться с другом")).font(RadminFont.text(13)).foregroundStyle(colors.text)
                                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity)
                            }.padding(.horizontal, 10).padding(.top, 14)
                            VStack(spacing: 9) {
                                Button(L("Создать сеть")) { model.showCreateNetwork = true }.buttonStyle(RadminActionButton(dark: colors.dark, highlighted: true))
                                Button(L("Присоединиться к сети")) { model.showJoinNetwork = true }.buttonStyle(RadminActionButton(dark: colors.dark))
                            }.padding(12).frame(width: 220)
                                .background(colors.panel, in: RoundedRectangle(cornerRadius: 12))
                                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(colors.dark ? Color.black : .white, lineWidth: 2))
                                .frame(maxWidth: .infinity).padding(.top, 42)
                        }
                    }
                }.padding(.horizontal, 10).padding(.bottom, 10)
            }
            if !model.operationMessage.isEmpty {
                Text(model.operationMessage).lineLimit(2).help(model.operationMessage).font(RadminFont.text(12)).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 11).padding(.trailing, 20).padding(.bottom, 7)
            }
        }.background(colors.background).overlay(alignment: .bottomTrailing) { ResizeGrip() }
            .ignoresSafeArea(.container, edges: .top).navigationTitle("RadminVPN")
            .onAppear {
                let open = openWindow
                model.openChatWindow = { open(id: chatWindowID) }
                model.openSettings = {
                    NSApp.setActivationPolicy(.regular)
                    open(id: settingsWindowID)
                    NSApp.activate(ignoringOtherApps: true)
                }
                let target = model
                Notifier.shared.open = { [weak target] in target?.openChat($0) }
            }
            .sheet(isPresented: $model.showJoinNetwork) { RadminNetworkSheet(model: model, creating: false) }
            .sheet(isPresented: $model.showCreateNetwork) { RadminNetworkSheet(model: model, creating: true) }
            .sheet(isPresented: $model.showBridgeSetup) { RadminBridgeDialog(model: model) }
            .sheet(isPresented: $model.showDetails) {
                RadminDialog(title: L("Сведения о соединении"), width: 360, close: { model.showDetails = false }) { connectionDetails } buttons: { EmptyView() }
                    .onExitCommand { model.showDetails = false }
            }
            .sheet(isPresented: $model.showAbout) { RadminAboutDialog(model: model) }
            .sheet(item: $model.properties) { MemberPropertiesDialog(model: model, selection: $0) }
            .sheet(item: $model.networkProperties) { NetworkPropertiesDialog(model: model, network: $0) }
            .sheet(item: $model.removal) { selection in
                let member = selection.peer, network = selection.network
                ConfirmationDialog(title: L("Удалить"), question: L("Удалить %@ из сети %@?", member.peer.name, network.name), names: [member.peer.name, network.name], close: { model.removal = nil }) {
                    model.manage(member, in: network, .kick)
                }
            }
            .sheet(item: $model.departure) { RadminDepartureDialog(model: model, departure: $0) }
    }
    private func networkCard(_ network: EngineNetwork, snapshot: EngineSnapshot) -> some View {
        let disabled = model.disabledNetworks.contains(network.id), row = PeerRowSelection(network: network.id, peer: 0)
        return VStack(alignment: .leading, spacing: 3) {
            // Side by side rather than one over the other, so assistive tools reach both.
            HStack(spacing: 0) {
                Button {
                    selection = row
                    if !collapsed.insert(network.id).inserted { collapsed.remove(network.id) }
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: collapsed.contains(network.id) ? "arrowtriangle.right.fill" : "arrowtriangle.down.fill").font(.system(size: 8)).frame(width: 10)
                        Text(network.name).font(RadminFont.bold(15)).lineLimit(2).foregroundStyle(disabled ? Color(rgb: 0x8AA0B0) : colors.text)
                        Spacer(minLength: 0)
                    }.padding(.leading, 7).padding(.vertical, 3).contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .accessibilityLabel(collapsed.contains(network.id) ? L("Развернуть сеть %@", network.name) : L("Свернуть сеть %@", network.name))
                    .rightClickMenu { selection = row; return model.membershipMenu(network) }
                    .accessibilityValue(disabled ? L("Сеть отключена") : "")
                ChatButton(model: model, network: network.id).padding(.trailing, 3)
            }.modifier(HoverFill(fill: selection == row ? colors.selected : disabled ? colors.disabledRow : nil, hover: colors.hover, shape: RoundedRectangle(cornerRadius: 12)))
                .padding(.horizontal, 4).padding(.top, 4).help(disabled ? L("Сеть отключена") : "")
            if !collapsed.contains(network.id) {
                let peers = snapshot.sortedPeers.filter { $0.peer.networkIds.contains(network.id) }
                if peers.isEmpty { Text(L("Нет других участников")).font(RadminFont.text(13)).foregroundStyle(.secondary).padding(.horizontal, 24).padding(.bottom, 3) }
                ForEach(peers) { peer in
                    Button {
                        selection = PeerRowSelection(network: network.id, peer: peer.id)
                    } label: {
                    HStack(spacing: 5) {
                        signal(peer)
                        Text(peer.peer.name).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 3)
                        Text(peer.peer.vip).monospacedDigit().fixedSize()
                    }.font(RadminFont.text(13)).foregroundStyle(colors.text).opacity(disabled ? 0.5 : 1).padding(.horizontal, 7).padding(.vertical, 3).frame(minHeight: 26)
                        .modifier(HoverFill(fill: selection == PeerRowSelection(network: network.id, peer: peer.id) ? colors.selected : nil, hover: colors.hover, shape: RoundedRectangle(cornerRadius: 13)))
                        .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                        .simultaneousGesture(TapGesture(count: 2).onEnded { model.ping(peer) })
                        .help("\(transport(peer)) · \(qualityDescription(peer))")
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("\(peer.peer.name), \(peer.peer.vip), \(transport(peer)), \(qualityDescription(peer))")
                        .accessibilityValue(selection == PeerRowSelection(network: network.id, peer: peer.id) ? L("Выбрано") : "")
                        .rightClickMenu {
                            selection = PeerRowSelection(network: network.id, peer: peer.id)
                            return model.memberMenu(peer, in: network)
                        }
                        .padding(.horizontal, 7)
                }
            }
        }.padding(.bottom, 7).background(colors.card, in: RoundedRectangle(cornerRadius: 8))
    }
    @ViewBuilder private func signal(_ peer: EnginePeerView) -> some View {
        if peer.status == "Connecting" { ConnectingArc().frame(width: 18, height: 14).accessibilityHidden(true) } else { bars(peer) }
    }
    private func bars(_ peer: EnginePeerView) -> some View {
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
            Text(verbatim: "RadminVPN").font(RadminFont.bold(15))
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
                Text(verbatim: model.technicalError).font(RadminFont.text(12)).foregroundStyle(.secondary).lineLimit(6).textSelection(.enabled)
            }
        }.font(RadminFont.text(13))
    }
    private func power() { if model.active { model.disconnect() } else { model.connect() } }
    private func rate(_ value: Double) -> String {
        if value >= 1_048_576 { return L("%.1f МБ/с", value / 1_048_576) }
        if value >= 1024 { return L("%.1f КБ/с", value / 1024) }
        return L("%.0f Б/с", max(0, value))
    }
    private func transport(_ peer: EnginePeerView) -> String {
        switch peer.transport {
        case "DirectTcp": return L("Прямое соединение · TCP")
        case "DirectUdp": return L("Прямое соединение · UDP")
        case "Relay": return "Relay/TCP"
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
