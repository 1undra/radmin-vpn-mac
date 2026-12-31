// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import SwiftUI
import RadminCore

/// Small card about a member, beside the place that was clicked, over the dimmed chat.
struct MemberCard: View {
    let id: UInt64, name: String, address: String
    /// Nothing can be sent to, or blocked on, one's own device.
    let own: Bool, blocked: Bool
    let colors: ChatColors
    let copy: () -> Void, message: () -> Void, block: () -> Void
    /// The full name decides the width; only an extreme one wraps.
    private var nameWidth: CGFloat {
        let font = NSFont(name: "Tahoma", size: 16) ?? .systemFont(ofSize: 16)
        return min(max(ceil((name as NSString).size(withAttributes: [.font: font]).width) + 4, 150), 340)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                MemberCircle(id: id, name: name, size: 50)
                Text(verbatim: name).font(RadminFont.text(16)).foregroundStyle(colors.text).textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true).frame(width: nameWidth, alignment: .leading)
            }.padding(.bottom, 11)
            Rectangle().fill(colors.page).frame(height: 2).padding(.bottom, 6)
            line(.address, address, colors.secondary, copy).help(L("Скопировать IP-адрес"))
            if !own {
                line(nil, L("Написать сообщение"), colors.text, message)
                line(.block, blocked ? L("Разблокировать пользователя") : L("Заблокировать пользователя"), ChatColors.danger, block).padding(.top, 22)
            }
        }.padding(14).fixedSize().background(colors.panel, in: RoundedRectangle(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(colors.dark ? .black : .white, lineWidth: 1))
            .shadow(color: .black.opacity(0.35), radius: 8, y: 3)
            .accessibilityElement(children: .contain).accessibilityLabel(L("Профиль"))
    }
    private func line(_ icon: RadminIcon?, _ title: String, _ color: Color, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Group { if let icon { IconView(icon, size: 18) } else { Color.clear } }.frame(width: 20, height: 18)
                Text(verbatim: title).font(RadminFont.text(14)).fixedSize()
                Spacer(minLength: 0)
            }.foregroundStyle(color).padding(.horizontal, 5).frame(height: 32).contentShape(Rectangle())
                .modifier(HoverFill(fill: nil, hover: colors.hover, shape: RoundedRectangle(cornerRadius: 7)))
        }.buttonStyle(.plain).padding(.horizontal, -5)
    }
}
