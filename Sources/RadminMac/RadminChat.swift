// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import SwiftUI
import RadminCore

let chatWindowID = "chat"

/// Round initial of a member, with the color the Windows client gives them.
struct MemberAvatar {
    let id: UInt64, name: String
    var initial: String { String(name.prefix(1)).uppercased() }
    var color: Color { Color(rgb: AvatarColor.rgb(of: id)) }
}

/// Colors of the Windows chat, which differ a little from those of the main window.
struct ChatColors {
    let dark: Bool
    var page: Color { Color(rgb: dark ? 0x182533 : 0xD9EAF5) }
    var panel: Color { Color(rgb: dark ? 0x252E3D : 0xF0F9FF) }
    var text: Color { Color(rgb: dark ? 0xFFFFF3 : 0x222222) }
    var message: Color { Color(rgb: dark ? 0xF2F3F4 : 0x2E3338) }
    var secondary: Color { Color(rgb: dark ? 0xB0B2B5 : 0x4E5058) }
    var pending: Color { Color(rgb: dark ? 0x706E6E : 0xB0B0B0) }
    var selected: Color { Color(rgb: dark ? 0x2B5278 : 0xB9DEFF) }
    var hover: Color { Color(rgb: dark ? 0x2F3F4E : 0xDEEFFF) }
    var messageHover: Color { Color(rgb: dark ? 0x141F2B : 0xB5C3CC) }
    var accent: Color { Color(rgb: dark ? 0x4082BC : 0x40A7E3) }
    var restricted: Color { Color(rgb: dark ? 0xD80A07 : 0xF3100C) }
    var line: Color { Color(rgb: dark ? 0x303236 : 0xC7C9CC) }
    static let new = Color(rgb: 0xDA373C)
    static let danger = Color(rgb: 0xC44747)
}

/// Bubble of the Windows client: round, small tail at the bottom left, three dots cut out.
private struct ChatBubble: Shape {
    func path(in rect: CGRect) -> Path {
        let unit = min(rect.width, rect.height) / 15
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * unit, y: rect.minY + y * unit) }
        var tail = Path()
        tail.move(to: point(0.9, 8)); tail.addLine(to: point(1.1, 12.8)); tail.addLine(to: point(0, 15))
        tail.addLine(to: point(2.6, 14)); tail.addLine(to: point(8, 14)); tail.closeSubpath()
        var dots = Path()
        for x in [3.1, 6.6, 10.1] as [CGFloat] { dots.addEllipse(in: CGRect(origin: point(x, 6.1), size: CGSize(width: 1.8 * unit, height: 1.8 * unit))) }
        return Path(ellipseIn: CGRect(origin: point(0, 0), size: CGSize(width: 15 * unit, height: 14 * unit))).union(tail).subtracting(dots)
    }
}

/// Speech bubble beside the menus and on each network.
struct ChatButton: View {
    @ObservedObject var model: RuntimeModel
    var network: String?
    @State private var hovered = false
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        Button { model.openChat(network) } label: {
            let normal = network == nil ? Color(red: 0.290, green: 0.408, blue: 0.510) : Color(red: 0.337, green: 0.455, blue: 0.565)
            ChatBubble().fill(hovered ? RadminColors(dark: scheme == .dark).fieldFocus : normal).frame(width: 15, height: 15)
                .frame(width: 28, height: 24).contentShape(Rectangle())
        }.buttonStyle(.plain).onHover { hovered = $0 }.help(L("Открыть чат")).accessibilityLabel(L("Открыть чат"))
    }
}

struct MemberCircle: View {
    let id: UInt64, name: String
    var size: CGFloat = 35
    var body: some View {
        let avatar = MemberAvatar(id: id, name: name)
        Text(verbatim: avatar.initial).font(.system(size: size / 2, weight: .medium)).foregroundStyle(.white).frame(width: size, height: size)
            .background(avatar.color, in: Circle())
    }
}

struct RadminChatWindow: View {
    private struct Member: Identifiable { let id: UInt64, name: String, address: String, online: Bool, administrator: Bool }
    @ObservedObject var model: RuntimeModel
    @ObservedObject private var language = InterfaceLanguage.shared
    @AppStorage("appearance") private var appearance = RadminAppearance.dark.rawValue
    @AppStorage("mutedNetworks") private var muted = ""
    @Environment(\.colorScheme) private var scheme
    @State private var showMembers = true
    @State private var expanded = true
    @State private var privateExpanded = true
    /// Member whose card is open, and where the click was.
    @State private var profile: Member?
    @State private var profilePlace = CGPoint.zero
    @State private var profileInList = false
    @State private var cardSize = CGSize(width: 250, height: 200)
    /// Short confirmation at the bottom, such as "copied".
    @State private var notice: String?
    @State private var blocking: Member?
    @State private var hovered: String?
    @State private var drafts: [String: String] = [:]
    /// Message being answered, edited or confirmed for deletion.
    @State private var answering: ChatEntry?
    @State private var editing: ChatEntry?
    @State private var deleting: ChatEntry?
    @State private var showEmoji = false
    @FocusState private var typing: Bool
    /// Last message read before this visit; what follows is marked as new.
    @State private var readBefore: UInt64?
    private var colors: RadminColors { RadminColors(dark: scheme == .dark) }
    private var networks: [EngineNetwork] { model.snapshot?.networks ?? [] }
    private struct Conversation: Identifiable { let id: String, name: String, partner: Member? }
    private var conversations: [Conversation] {
        networks.map { Conversation(id: $0.id, name: $0.name, partner: nil) } + model.chat.privateChats(model.snapshot).map { chat in
            let peer = model.snapshot?.peers[String(chat.member)]
            let member = Member(id: chat.member, name: peer?.peer.name ?? chat.name, address: peer?.peer.vip ?? chat.address ?? "—",
                                online: peer.map { $0.status != "Offline" } ?? false, administrator: false)
            return Conversation(id: chat.id, name: member.name, partner: member)
        }
    }
    private var selected: Conversation? { conversations.first { $0.id == model.chatNetwork } }
    private var network: EngineNetwork? { networks.first { $0.id == model.chatNetwork } }
    private var chat: ChatColors { ChatColors(dark: scheme == .dark) }
    var body: some View {
        VStack(spacing: 0) {
            WindowBar(title: "RadminVPN Chat", resizable: true)
            panes
        }.overlay { profileLayer }.overlay(alignment: .bottom) { noticeLabel }.sheet(item: $blocking) { blockingDialog($0) }.sheet(item: $deleting) { deletionDialog($0) }
            .background(chat.page).onDisappear { model.visibleChat = nil }.frame(minWidth: 720, minHeight: 420).ignoresSafeArea(.container, edges: .top)
            .preferredColorScheme(RadminAppearance(rawValue: appearance)?.scheme).tint(RadminColors.teal)
            .environment(\.layoutDirection, InterfaceLanguage.direction)
    }
    @ViewBuilder private var panes: some View {
        if model.snapshot == nil {
            Text(L("Radmin VPN не в сети")).font(RadminFont.text(21)).foregroundStyle(chat.text).multilineTextAlignment(.center)
                .padding().frame(maxWidth: .infinity, maxHeight: .infinity)
        } else { chats }
    }
    private var chats: some View {
        HStack(spacing: 6) {
            list.frame(width: 215)
            if let selected {
                conversation(selected).id("\(selected.id) \(model.chatOpenings)").frame(maxWidth: .infinity)
                if showMembers {
                    if let network { details(network).frame(width: 250) }
                    else if let partner = selected.partner { details(partner, in: selected.id).frame(width: 250) }
                }
            } else {
                Text(L("Выберите чат, чтобы начать общение")).font(RadminFont.text(19)).multilineTextAlignment(.center)
                    .padding().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }.padding(6).font(RadminFont.text(14)).foregroundStyle(chat.text)
    }
    private var list: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                let all = conversations, privates = all.filter { $0.partner != nil }
                section(L("Групповые чаты"), $expanded, all.filter { $0.partner == nil })
                if !privates.isEmpty { section(L("Личные"), $privateExpanded, privates) }
            }
        }.frame(maxHeight: .infinity, alignment: .top).background(chat.panel, in: RoundedRectangle(cornerRadius: 6))
    }
    @ViewBuilder private func section(_ title: String, _ expanded: Binding<Bool>, _ items: [Conversation]) -> some View {
        Button { expanded.wrappedValue.toggle() } label: {
            HStack(spacing: 7) {
                Image(systemName: expanded.wrappedValue ? "chevron.down" : "chevron.right").font(.system(size: 11, weight: .bold)).foregroundStyle(RadminColors.teal).frame(width: 14)
                Text(title).lineLimit(1).foregroundStyle(chat.secondary)
                Spacer(minLength: 0)
            }.padding(.horizontal, 8).frame(height: 32).contentShape(Rectangle())
        }.buttonStyle(.plain)
        if expanded.wrappedValue {
            ForEach(items) { item in
                Button { model.chatNetwork = item.id } label: {
                    HStack(spacing: 11) {
                        if let partner = item.partner { MemberCircle(id: partner.id, name: partner.name, size: 28).overlay(alignment: .bottomTrailing) { dot(partner) } }
                        else { IconView(.chats, size: 22).opacity(0.75) }
                        Text(verbatim: item.name).font(RadminFont.text(14)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).foregroundStyle(item.id == selected?.id ? chat.text : chat.secondary)
                        Spacer(minLength: 0)
                    }.padding(.horizontal, 12).padding(.vertical, 4).frame(minHeight: 40).contentShape(Rectangle())
                        .modifier(HoverFill(fill: item.id == selected?.id ? chat.selected : nil, hover: chat.hover, shape: Rectangle()))
                }.buttonStyle(.plain).accessibilityAddTraits(item.id == selected?.id ? .isSelected : [])
                    .rightClickMenu {
                        let on = notifications(item.id).wrappedValue
                        return [MenuEntry(title: on ? L("Отключить уведомления") : L("Включить уведомления"), symbol: on ? .muted : .speaker) { notifications(item.id).wrappedValue = !on }]
                    }
            }
        }
    }
    private func conversation(_ selected: Conversation) -> some View {
        let entries = model.chat.entries.filter { $0.conversation == selected.id }
        let firstNew = readBefore.flatMap { read in entries.first { ChatLog.order($0.id) > read && $0.message?.sender != model.deviceRID }?.id }
        return VStack(spacing: 6) {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text(selected.name).font(RadminFont.text(15)).lineLimit(1).minimumScaleFactor(0.6).help(selected.name)
                    if let network { Text(L("Участники: %d", members(network).count)).font(RadminFont.text(12)).foregroundStyle(chat.secondary) }
                    else if let partner = selected.partner { Text(partner.online ? L("В сети") : L("Не в сети")).font(RadminFont.text(12)).foregroundStyle(chat.secondary) }
                }
                Spacer(minLength: 0)
                Button { showMembers.toggle() } label: {
                    IconView(showMembers ? .hidePanel : .showPanel, size: 20).foregroundStyle(chat.accent).frame(width: 30, height: 30).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel(network.map { L("Участники: %d", members($0).count) } ?? L("Профиль"))
            }.padding(.horizontal, 14).frame(height: 44).background(chat.panel, in: RoundedRectangle(cornerRadius: 6))
            ScrollViewReader { scroll in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        beginning(selected.id, oldest: entries.first?.id)
                        ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                            if entry.id == firstNew { newMark }
                            row(entry, after: index == 0 ? nil : entries[index - 1]).id(entry.id)
                        }
                        // Grey until the server confirms, as on Windows.
                        ForEach(model.chatRequests.filter { $0.conversation == selected.id && $0.text != nil }) { request in
                            Text(verbatim: request.text ?? "").foregroundStyle(chat.pending).padding(.leading, 54).padding(.top, 5)
                        }
                    }.padding(14)
                }.coordinateSpace(name: "chat").defaultScrollAnchor(.bottom)
                    .onChange(of: entries.last?.id) { old, last in
                        guard let last else { return }
                        guard model.visibleChat == selected.id else { scroll.scrollTo(last, anchor: .bottom); return }
                        // Nothing was new, and this message is seen as it arrives.
                        if let old, let read = readBefore, ChatLog.order(old) <= read { readBefore = ChatLog.order(last) }
                        model.markRead(selected.id, last)
                        scroll.scrollTo(last, anchor: .bottom)
                    }
                    // Stay on the same message when earlier ones are added above.
                    .onChange(of: entries.first?.id) { old, _ in if let old, entries.contains(where: { $0.id == old }) { scroll.scrollTo(old, anchor: .top) } }
            }
            composer(selected)
        }.onAppear {
            model.visibleChat = selected.id; answering = nil; stopEditing(); showEmoji = false; focusField()
            readBefore = model.lastRead(selected.id)
            if let last = entries.last { model.markRead(selected.id, last.id) }
        }
            .onChange(of: model.chatFailure?.id) {
                guard let failure = model.chatFailure, let place = failure.conversation, let text = failure.text, drafts[place, default: ""].isEmpty else { return }
                drafts[place] = text
            }
    }
    /// Loads earlier messages each time the top of the chat comes into view.
    @ViewBuilder private func beginning(_ conversation: String, oldest: String?) -> some View {
        let state = model.chatHistory[conversation]
        if state == .failed {
            Button { model.loadHistory(conversation) } label: { Text(L("Не удалось загрузить историю. Повторить")).underline().opacity(0.8).contentShape(Rectangle()) }
                .buttonStyle(.plain).frame(maxWidth: .infinity).padding(.vertical, 6)
        } else if state != .complete {
            // A lazy stack also keeps rows just out of view, so the position decides.
            GeometryReader { place in
                let visible = place.frame(in: .named("chat")).maxY > 0
                ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
                    .task(id: "\(oldest ?? "")\(state == .loading)\(visible)") {
                        guard visible else { return }
                        // Let the chat move to its place after a page was added.
                        if oldest != nil { do { try await Task.sleep(for: .milliseconds(300)) } catch { return } }
                        model.loadHistory(conversation)
                    }
            }.frame(height: 24)
        }
    }
    private var newMark: some View {
        HStack(spacing: 0) {
            Rectangle().fill(ChatColors.new).frame(height: 1)
            Text(L("НОВОЕ")).font(RadminFont.bold(9)).foregroundStyle(.white).padding(.leading, 9).padding(.trailing, 4).frame(height: 14)
                .background(ChatColors.new, in: UnevenRoundedRectangle(topLeadingRadius: 7, bottomLeadingRadius: 7, bottomTrailingRadius: 2, topTrailingRadius: 2))
        }.padding(.top, 8)
    }
    private func eventText(_ event: ChatEvent) -> String {
        let member = model.chat.name(of: event.member), target = event.target.map(model.chat.name)
        return switch event.kind {
        case .created: L("%@ создаёт чат", member)
        case .joined: target.map { L("%@ добавляет %@ в чат", member, $0) } ?? L("%@ присоединяется к чату", member)
        case .left: target.map { L("%@ удаляет %@ из чата", member, $0) } ?? L("%@ покидает чат", member)
        case .restricted: L("%@ ограничивает участника %@", member, target ?? "")
        case .allowed: L("%@ снимает ограничение с участника %@", member, target ?? "")
        }
    }
    private func composer(_ selected: Conversation) -> some View {
        let restricted = model.deviceRID.map { model.chat.restricted[selected.id]?.contains($0) == true } ?? false
        let draft = Binding { drafts[selected.id, default: ""] } set: { drafts[selected.id] = $0 }
        let ready = !draft.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && draft.wrappedValue.utf16.count <= 4000 && model.snapshot != nil
        return VStack(spacing: 2) {
            if let failure = model.chatFailure, failure.conversation == nil || failure.conversation == selected.id {
                context(nil, title: L("Сервер не выполнил запрос. Повторите попытку."), text: nil, color: Self.danger) { model.chatFailure = nil }
            }
            if let message = editing?.message { context(.pencil, title: L("Изменить сообщение"), text: message.text, color: chat.accent) { stopEditing() } }
            else if let message = answering?.message { context(.reply, title: L("Ответ для %@", message.name), text: message.text, color: nil) { answering = nil } }
            HStack(alignment: .bottom, spacing: 10) {
                if restricted { Text(L("Администратор запретил вам писать в этот чат")).lineLimit(2).opacity(0.6).frame(maxWidth: .infinity, minHeight: 24, alignment: .leading) }
                else {
                    TextField("", text: draft, prompt: Text(L("Сообщение в %@", (selected.partner == nil ? "#" : "@") + selected.name)), axis: .vertical)
                        .textFieldStyle(.plain).font(RadminFont.text(15)).lineLimit(1...6).focused($typing).padding(.vertical, 3)
                        .onSubmit { submit(selected) }
                        .onExitCommand { answering = nil; stopEditing(); showEmoji = false }
                    if draft.wrappedValue.utf16.count > 3800 { Text(verbatim: "\(4000 - draft.wrappedValue.utf16.count)").font(RadminFont.text(11)).foregroundStyle(draft.wrappedValue.utf16.count > 4000 ? Self.danger : chat.text).frame(height: 24) }
                    Button { showEmoji.toggle() } label: { Text(verbatim: "😀").font(.system(size: 21)).grayscale(showEmoji ? 0 : 1).frame(width: 26, height: 24).contentShape(Rectangle()) }
                        .buttonStyle(.plain).accessibilityLabel(L("Эмодзи"))
                    Button { submit(selected) } label: { IconView(.send, size: 22).foregroundStyle(chat.accent).opacity(ready ? 1 : 0.35).frame(width: 26, height: 24).contentShape(Rectangle()) }
                        .buttonStyle(.plain).disabled(!ready).accessibilityLabel(L("Отправить"))
                }
            }.padding(.horizontal, 13).padding(.vertical, 9).background(chat.panel, in: RoundedRectangle(cornerRadius: 6))
        }.overlay(alignment: .top) {
            Color.clear.frame(height: 0).overlay(alignment: .bottomTrailing) {
                if showEmoji && !restricted { EmojiPanel { drafts[selected.id, default: ""] += $0; typing = true }.padding(.bottom, 4) }
            }
        }
    }
    private func context(_ icon: RadminIcon?, title: String, text: String?, color: Color?, close: @escaping () -> Void) -> some View {
        HStack(spacing: 11) {
            if let icon { IconView(icon, size: 18) }
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: title).foregroundStyle(color ?? chat.text)
                if let text { Text(verbatim: text).lineLimit(1).opacity(0.75) }
            }.font(RadminFont.text(13))
            Spacer(minLength: 0)
            Button(action: close) { Image(systemName: "xmark").font(.system(size: 12)).frame(width: 24, height: 24).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel(L("Отмена"))
        }.padding(.horizontal, 11).padding(.vertical, 6).background(chat.panel, in: RoundedRectangle(cornerRadius: 6))
    }
    /// The field accepts the focus only once it is in the window.
    private func focusField() { Task { try? await Task.sleep(for: .milliseconds(100)); typing = true } }
    private func submit(_ selected: Conversation) {
        let text = drafts[selected.id, default: ""].trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.utf16.count <= 4000, model.snapshot != nil else { return }
        showEmoji = false
        if let entry = editing {
            if text != entry.message?.text { model.editMessage(entry.id, text, in: selected.id) }
            stopEditing()
        } else {
            drafts[selected.id] = ""
            model.postMessage(text, to: selected.id, answering: answering?.id)
            answering = nil
        }
        typing = true
    }
    private func edit(_ entry: ChatEntry) {
        answering = nil; editing = entry; drafts[entry.conversation] = entry.message?.text; typing = true
    }
    private func stopEditing() {
        if let entry = editing { drafts[entry.conversation] = "" }
        editing = nil
    }
    private func actions(_ entry: ChatEntry, _ message: ChatMessage) -> [MenuEntry] {
        let own = message.sender == model.deviceRID
        var entries = [MenuEntry(title: L("Ответить"), symbol: .reply) { stopEditing(); answering = entry; typing = true },
                       MenuEntry(title: L("Копировать"), symbol: .copy) { copy(message.text, L("Текст скопирован в буфер обмена")) }]
        if own { entries += [MenuEntry(title: L("Изменить"), symbol: .pencil) { edit(entry) }, .separator, MenuEntry(title: L("Удалить"), symbol: .trash, danger: true) { deleting = entry }] }
        else {
            let author = member(message.sender, message.name), blocked = model.blocked.contains(author.id)
            entries += [.separator, MenuEntry(title: blocked ? L("Разблокировать автора") : L("Заблокировать автора"), symbol: .block, danger: true) { toggleBlock(author) }]
        }
        return entries
    }
    /// Quick actions shown on the message under the pointer.
    private func toolbar(_ entry: ChatEntry, _ message: ChatMessage) -> some View {
        HStack(spacing: 0) {
            tool(.reply, L("Ответить")) { stopEditing(); answering = entry; typing = true }
            if message.sender == model.deviceRID { tool(.pencil, L("Изменить")) { edit(entry) } }
            tool(.more, L("Все действия")) { PopupMenu.shared.open(actions(entry, message), at: NSEvent.mouseLocation, dark: colors.dark) }
        }.background(chat.panel, in: RoundedRectangle(cornerRadius: 3)).shadow(color: .black.opacity(0.3), radius: 2)
    }
    private func tool(_ icon: RadminIcon, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { IconView(icon, size: 14).frame(width: 27, height: 22).contentShape(Rectangle()) }.buttonStyle(.plain).help(label).accessibilityLabel(label)
    }
    private func deletionDialog(_ entry: ChatEntry) -> some View {
        RadminDialog(title: L("Удалить сообщение"), width: 400, close: { deleting = nil }) {
            Text(L("Удалить это сообщение?")).fixedSize(horizontal: false, vertical: true)
        } buttons: {
            Button(L("Отмена")) { deleting = nil }.buttonStyle(RadminActionButton(dark: colors.dark, dialog: true))
            Button { model.deleteMessage(entry.id, in: entry.conversation); deleting = nil } label: { dangerLabel(L("Удалить")) }.buttonStyle(.plain)
        }.onExitCommand { deleting = nil }
    }
    private func dangerLabel(_ title: String) -> some View {
        Text(title).font(RadminFont.bold(15)).foregroundStyle(.white).padding(.horizontal, 14).frame(height: 33).background(Self.danger, in: RoundedRectangle(cornerRadius: 4))
    }
    @ViewBuilder private func row(_ entry: ChatEntry, after previous: ChatEntry?) -> some View {
        let newDay = previous.map { !Calendar.current.isDate($0.date, inSameDayAs: entry.date) } ?? true
        if newDay { day(entry.date).padding(.vertical, 6) }
        switch entry.content {
        case .event(let event): announcement(eventText(event), at: entry.date)
        case .message(let message):
            let name = message.name
            let answered = message.replyTo.map { id in model.chat.entries.first { $0.id == id }?.message }
            let grouped = !newDay && answered == nil && follows(previous, sender: message.sender, at: entry.date)
            HStack(alignment: .top, spacing: 14) {
                if grouped {
                    Text(entry.date.formatted(date: .omitted, time: .shortened)).font(RadminFont.text(11)).lineLimit(1).minimumScaleFactor(0.7)
                        .foregroundStyle(Color(rgb: 0xA9A9A9)).opacity(hovered == entry.id ? 1 : 0).frame(width: 40, alignment: .trailing).padding(.top, 2).accessibilityHidden(true)
                } else { MemberCircle(id: message.sender, name: name, size: 40).onTapGesture { show(member(message.sender, name)) } }
                VStack(alignment: .leading, spacing: 4) {
                    if !grouped {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(name).font(RadminFont.bold(14)).fixedSize(horizontal: false, vertical: true)
                                .foregroundStyle(MemberAvatar(id: message.sender, name: name).color).onTapGesture { show(member(message.sender, name)) }
                            Text(stamp(entry.date)).font(.custom("Arial", size: 11)).foregroundStyle(chat.secondary).fixedSize()
                        }
                    }
                    // Verbatim: text from the network must not become links or formatting.
                    if let answered {
                        HStack(spacing: 5) {
                            IconView(.quote, size: 13).opacity(0.6)
                            if let answered {
                                MemberCircle(id: answered.sender, name: answered.name, size: 14)
                                Text(verbatim: answered.name).font(RadminFont.bold(12))
                                Text(verbatim: answered.text)
                            } else { Text(verbatim: "…") }
                        }.font(RadminFont.text(12)).lineLimit(1).opacity(0.75)
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text(verbatim: message.text).font(isEmoji(message.text) ? .system(size: 40) : RadminFont.text(14)).foregroundStyle(chat.message).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                        if let edited = message.edited { Text(verbatim: "(" + L("изменено") + ")").font(RadminFont.text(11)).opacity(0.5).help(edited.formatted(date: .complete, time: .standard)) }
                    }
                }
                Spacer(minLength: 0)
            }.padding(.top, grouped ? 5 : 12).background(hovered == entry.id ? chat.messageHover : .clear).contentShape(Rectangle())
                .rightClickMenu { actions(entry, message) }
                .accessibilityElement(children: .combine)
                .overlay(alignment: .topTrailing) { if hovered == entry.id { toolbar(entry, message) } }
                .background(HoverArea { if $0 { hovered = entry.id } else if hovered == entry.id { hovered = nil } })
        }
    }
    private func announcement(_ text: String, at date: Date) -> some View {
        Text(text).font(RadminFont.text(13)).foregroundStyle(chat.message).multilineTextAlignment(.center)
            .padding(.horizontal, 9).padding(.vertical, 3).background((chat.dark ? chat.panel : .white).opacity(0.9), in: Capsule())
            .help(date.formatted(date: .omitted, time: .shortened)).frame(maxWidth: .infinity).padding(.vertical, 7)
    }
    /// As on Windows, up to three emoji alone are enlarged.
    private func isEmoji(_ text: String) -> Bool {
        (1...3).contains(text.count) && text.allSatisfy { character in
            character.unicodeScalars.contains { $0.properties.isEmojiPresentation || $0.value == 0xFE0F }
        }
    }
    private func show(_ member: Member, inList: Bool = false) {
        if let window = NSApp.windows.first(where: { $0.identifier?.rawValue.hasPrefix(chatWindowID) == true }), let height = window.contentView?.bounds.height {
            let point = window.convertPoint(fromScreen: NSEvent.mouseLocation)
            profilePlace = CGPoint(x: point.x, y: height - point.y)
        }
        profileInList = inList; profile = member
    }
    /// Beside the member list, or right of the avatar in the messages, and always inside the window.
    @ViewBuilder private var profileLayer: some View {
        if let member = profile {
            GeometryReader { area in
                let panel: CGFloat = 250 + 6 + 8, right = profilePlace.x > area.size.width / 2
                let x = profileInList ? (right ? area.size.width - panel - cardSize.width : panel) : profilePlace.x + 24
                Color.black.opacity(0.5).contentShape(Rectangle()).onTapGesture { profile = nil }.accessibilityHidden(true)
                MemberCard(id: member.id, name: member.name, address: member.address, own: member.id == model.deviceRID, blocked: model.blocked.contains(member.id), colors: chat,
                           copy: { copy(member.address, L("IP-адрес скопирован в буфер обмена")) },
                           message: { profile = nil; model.openPrivateChat(member.id) }, block: { profile = nil; toggleBlock(member) })
                    .environment(\.layoutDirection, InterfaceLanguage.direction)
                    .onGeometryChange(for: CGSize.self, of: \.size) { cardSize = $0 }
                    .offset(x: min(max(x, 6), max(6, area.size.width - cardSize.width - 6)), y: min(max(profilePlace.y - 30, RadminTitleBar.height), max(RadminTitleBar.height, area.size.height - cardSize.height - 6)))
            }.environment(\.layoutDirection, .leftToRight)
                .background { Button("") { profile = nil }.keyboardShortcut(.cancelAction).opacity(0).accessibilityHidden(true) }
        }
    }
    @ViewBuilder private var noticeLabel: some View {
        if let notice {
            Text(notice).font(RadminFont.text(13)).foregroundStyle(chat.message).padding(.horizontal, 14).padding(.vertical, 8)
                .background(chat.page, in: Capsule()).overlay(Capsule().strokeBorder(chat.accent, lineWidth: 1)).padding(.bottom, 70)
                .task(id: notice) { try? await Task.sleep(for: .seconds(2)); self.notice = nil }
        }
    }
    private func copy(_ text: String, _ confirmation: String) {
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text, forType: .string)
        notice = confirmation
    }
    private func toggleBlock(_ member: Member) {
        if model.blocked.contains(member.id) { model.setBlocked(member.id, false) } else { blocking = member }
    }
    /// Author of a message, who may have left since.
    private func member(_ id: UInt64, _ name: String) -> Member {
        if id == model.deviceRID { return Member(id: id, name: model.deviceName, address: model.snapshot?.vip ?? model.lastAddress ?? L("Н/Д"), online: true, administrator: false) }
        let peer = model.snapshot?.peers[String(id)]
        return Member(id: id, name: peer?.peer.name ?? name, address: peer?.peer.vip ?? L("Н/Д"), online: peer.map { $0.status != "Offline" } ?? false, administrator: false)
    }
    private func blockingDialog(_ member: Member) -> some View {
        RadminDialog(title: L("Заблокировать"), width: 400, close: { blocking = nil }) {
            Text(L("Заблокировать %@? Сообщения этого участника больше не будут появляться на этом Mac.", member.name)).fixedSize(horizontal: false, vertical: true)
        } buttons: {
            Button(L("Отмена")) { blocking = nil }.buttonStyle(RadminActionButton(dark: colors.dark, dialog: true))
            Button { model.setBlocked(member.id, true); blocking = nil } label: {
                dangerLabel(L("Заблокировать"))
            }.buttonStyle(.plain)
        }.onExitCommand { blocking = nil }
    }
    private static let danger = ChatColors.danger
    private func menu(_ member: Member) -> [MenuEntry] {
        var entries = [MenuEntry(title: L("Профиль"), symbol: .person) { show(member, inList: true) }]
        if member.id != model.deviceRID {
            let blocked = model.blocked.contains(member.id)
            entries.append(MenuEntry(title: L("Написать сообщение"), symbol: .message) { model.openPrivateChat(member.id) })
            if let network, !member.administrator, model.snapshot?.isAdministrator(model.deviceRID, of: network) == true {
                let restricted = model.chat.restricted[network.id]?.contains(member.id) == true
                entries.append(MenuEntry(title: restricted ? L("Снять ограничения с %@", member.name) : L("Ограничить %@", member.name), symbol: restricted ? .pencil : .restrict, danger: true) { model.restrict(member.id, !restricted, in: network.id) })
            }
            entries += [.separator, MenuEntry(title: blocked ? L("Разблокировать %@", member.name) : L("Блокировать %@", member.name), symbol: .block, danger: true) { toggleBlock(member) }]
        }
        return entries
    }
    /// Messages sent within five minutes share one heading.
    private func follows(_ previous: ChatEntry?, sender: UInt64, at date: Date) -> Bool {
        guard let previous, let last = previous.message else { return false }
        return last.sender == sender && date.timeIntervalSince(previous.date) < 300
    }
    private func stamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: InterfaceLanguage.current)
        formatter.dateStyle = .medium; formatter.timeStyle = .short; formatter.doesRelativeDateFormatting = true
        return formatter.string(from: date)
    }
    private func day(_ date: Date) -> some View {
        HStack(spacing: 8) {
            Rectangle().fill(chat.line).frame(height: 1)
            Text(date.formatted(Date.FormatStyle(date: .complete, time: .omitted, locale: Locale(identifier: InterfaceLanguage.current)))).font(RadminFont.text(11)).foregroundStyle(.gray).fixedSize()
            Rectangle().fill(chat.line).frame(height: 1)
        }
    }
    private func details(_ network: EngineNetwork) -> some View {
        let members = members(network)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 11) {
                IconView(.chats, size: 36).opacity(0.75)
                VStack(alignment: .leading, spacing: 2) {
                    Text(network.name).font(RadminFont.bold(15)).fixedSize(horizontal: false, vertical: true)
                    Text(L("Участники: %d", members.count)).font(RadminFont.text(12)).foregroundStyle(chat.secondary)
                }
            }
            Divider()
            Toggle(isOn: notifications(network.id)) { Label { Text(L("Уведомления")) } icon: { IconView(.bell) }.foregroundStyle(chat.secondary).frame(maxWidth: .infinity, alignment: .leading) }.toggleStyle(RadminSwitchStyle(described: false, chat: true))
            Divider()
            Label { Text(L("Участники: %d", members.count)) } icon: { IconView(.people) }.foregroundStyle(chat.secondary)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(members) { member in
                        Button { show(member, inList: true) } label: {
                        HStack(spacing: 8) {
                            MemberCircle(id: member.id, name: member.name)
                                .overlay(alignment: .bottomTrailing) { dot(member, restricted: model.chat.restricted[network.id]?.contains(member.id) == true) }
                            // The name is never cut: the role moves below it, then the name wraps.
                            ViewThatFits(in: .horizontal) {
                                HStack(spacing: 6) { identity(member, wraps: false); Spacer(minLength: 2); role(member) }
                                VStack(alignment: .leading, spacing: 1) { identity(member, wraps: true); role(member) }.frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }.padding(.horizontal, 5).padding(.vertical, 6).contentShape(Rectangle()).modifier(HoverFill(fill: nil, hover: chat.hover, shape: Rectangle()))
                        }.buttonStyle(.plain)
                            .help(model.chat.restricted[network.id]?.contains(member.id) == true ? L("Ограничен") : "")
                            .rightClickMenu { menu(member) }
                            .accessibilityElement(children: .combine).accessibilityValue(member.online ? L("В сети") : L("Не в сети"))
                    }
                }
            }
        }.padding(12).background(chat.panel, in: RoundedRectangle(cornerRadius: 6))
    }
    private func identity(_ member: Member, wraps: Bool) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(verbatim: member.name).font(RadminFont.text(13)).multilineTextAlignment(.leading).fixedSize(horizontal: !wraps, vertical: true)
            Text(verbatim: member.address).font(RadminFont.text(10))
        }.foregroundStyle(chat.secondary)
    }
    @ViewBuilder private func role(_ member: Member) -> some View {
        if member.administrator { Text(L("Администратор").lowercased()).font(RadminFont.text(11)).foregroundStyle(chat.accent).fixedSize() }
    }
    private func details(_ partner: Member, in conversation: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 11) { MemberCircle(id: partner.id, name: partner.name, size: 50); Text(verbatim: partner.name).font(RadminFont.text(15)).textSelection(.enabled).fixedSize(horizontal: false, vertical: true) }
            Divider()
            Toggle(isOn: notifications(conversation)) { Label { Text(L("Уведомления")) } icon: { IconView(.bell) }.foregroundStyle(chat.secondary).frame(maxWidth: .infinity, alignment: .leading) }.toggleStyle(RadminSwitchStyle(described: false, chat: true))
            Divider()
            Label { Text(verbatim: partner.address).textSelection(.enabled) } icon: { IconView(.address) }
            Spacer(minLength: 0)
            if partner.id != model.deviceRID {
                let blocked = model.blocked.contains(partner.id)
                Button { toggleBlock(partner) } label: {
                    Label { Text(blocked ? L("Разблокировать пользователя") : L("Заблокировать пользователя")) } icon: { IconView(.block) }.foregroundStyle(Self.danger).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }.padding(12).frame(maxWidth: .infinity, alignment: .leading).background(chat.panel, in: RoundedRectangle(cornerRadius: 6))
    }
    /// Blue when online, red when restricted, nothing for a member who is away.
    @ViewBuilder private func dot(_ member: Member, restricted: Bool = false) -> some View {
        if member.online || restricted {
            Circle().fill(restricted ? chat.restricted : chat.accent).frame(width: 12, height: 12).overlay(Circle().strokeBorder(chat.panel, lineWidth: 1.7))
        }
    }
    private func members(_ network: EngineNetwork) -> [Member] {
        guard let snapshot = model.snapshot else { return [] }
        let own = Member(id: model.deviceRID ?? 0, name: model.deviceName, address: snapshot.vip ?? model.lastAddress ?? "—", online: true,
                         administrator: snapshot.isAdministrator(model.deviceRID, of: network))
        return ([own] + snapshot.sortedPeers.filter { $0.peer.networkIds.contains(network.id) }.map {
            Member(id: $0.id, name: $0.peer.name, address: $0.peer.vip, online: $0.status != "Offline", administrator: snapshot.isAdministrator($0.id, of: network))
        }).sorted { $0.administrator && !$1.administrator }
    }
    private func notifications(_ conversation: String) -> Binding<Bool> {
        Binding { !muted.split(separator: ",").contains(Substring(conversation)) } set: { on in
            var ids = Set(muted.split(separator: ",").map(String.init))
            if on { ids.remove(conversation) } else { ids.insert(conversation) }
            muted = ids.sorted().joined(separator: ",")
        }
    }
}
