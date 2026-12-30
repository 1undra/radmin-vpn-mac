// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI

/// Line icons drawn for this application in the style of the Windows client, on a 24-point grid.
enum RadminIcon: String {
    case chats, person, message, restrict, block, bell, speaker, muted, people, address
    case hidePanel, showPanel, send, trash, pencil, reply, copy, more, quote, language, palette, server

    var filled: Bool { self == .send || self == .more }
    var path: Path {
        var p = Path()
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        func line(_ points: (CGFloat, CGFloat)..., closed: Bool = false) {
            p.addLines(points.map { at($0.0, $0.1) })
            if closed { p.closeSubpath() }
        }
        func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) { p.addEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)) }
        func arc(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ from: Double, _ to: Double) {
            p.move(to: at(x + r * cos(from * .pi / 180), y + r * sin(from * .pi / 180)))
            p.addArc(center: at(x, y), radius: r, startAngle: .degrees(from), endAngle: .degrees(to), clockwise: false)
        }
        func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) { p.addRoundedRect(in: CGRect(x: x, y: y, width: w, height: h), cornerSize: CGSize(width: r, height: r)) }
        func pen(_ s: CGFloat, _ dx: CGFloat, _ dy: CGFloat) {
            let points: [(CGFloat, CGFloat)] = [(4, 20), (5, 15.5), (16, 4.5), (19.5, 8), (8.5, 19)]
            p.addLines(points.map { at($0.0 * s + dx, $0.1 * s + dy) }); p.closeSubpath()
            p.move(to: at(13.4 * s + dx, 7.1 * s + dy)); p.addLine(to: at(16.9 * s + dx, 10.6 * s + dy))
        }
        func cone() { line((3, 9.5), (6.5, 9.5), (11.5, 5), (11.5, 19), (6.5, 14.5), (3, 14.5), closed: true) }
        switch self {
        case .chats:
            p.move(to: at(5, 15.5)); p.addQuadCurve(to: at(2.8, 18), control: at(4.6, 17.2))
            p.addQuadCurve(to: at(7.6, 16.4), control: at(5.8, 18))
            p.addCurve(to: at(17.5, 9.7), control1: at(13, 17), control2: at(17.5, 14))
            p.addCurve(to: at(2, 9.7), control1: at(17.5, 1.2), control2: at(2, 1.2))
            p.addQuadCurve(to: at(5, 15.5), control: at(2, 13.4))
            p.move(to: at(19.3, 9.2)); p.addQuadCurve(to: at(19.6, 18.3), control: at(24.4, 13.8))
            p.addQuadCurve(to: at(21.4, 21), control: at(20, 20.2)); p.addQuadCurve(to: at(16.7, 19.4), control: at(18.4, 20.8))
            p.addQuadCurve(to: at(10, 18.6), control: at(13, 20.2))
        case .person:
            circle(12, 12, 10); circle(12, 9.3, 3.6)
            p.move(to: at(5.3, 19.2)); p.addCurve(to: at(18.7, 19.2), control1: at(6.8, 13.6), control2: at(17.2, 13.6))
        case .message:
            p.move(to: at(5, 19)); p.addLine(to: at(3, 21.5)); p.addLine(to: at(8, 20.7))
            p.addArc(center: at(12, 12), radius: 9.6, startAngle: .degrees(115), endAngle: .degrees(495 - 1), clockwise: true)
            for x in [8, 12, 16] as [CGFloat] { circle(x, 12, 0.6) }
        case .restrict: circle(12, 12, 10); pen(0.62, 4.6, 4.6); line((5.2, 5.2), (18.8, 18.8))
        case .block: circle(12, 12, 9.3); line((5.4, 5.4), (18.6, 18.6))
        case .bell:
            p.move(to: at(3.5, 18)); p.addQuadCurve(to: at(6, 10), control: at(6, 15.5))
            p.addCurve(to: at(18, 10), control1: at(6, 1.8), control2: at(18, 1.8)); p.addQuadCurve(to: at(20.5, 18), control: at(18, 15.5)); p.closeSubpath()
            line((12, 3.8), (12, 2)); arc(12, 18.4, 2.6, 10, 170)
        case .speaker: cone(); arc(12, 12, 3.6, -45, 45); arc(12, 12, 7, -48, 48)
        case .muted: cone(); arc(12, 12, 3.6, -45, 45); arc(12, 12, 7, -48, 48); line((3.5, 21), (20.5, 3))
        case .people:
            circle(8.5, 8, 3.4); circle(17, 9, 2.6)
            p.move(to: at(2, 19.5)); p.addCurve(to: at(15, 19.5), control1: at(2, 11.5), control2: at(15, 11.5)); p.closeSubpath()
            p.move(to: at(16, 14.2)); p.addQuadCurve(to: at(22, 19.5), control: at(22, 14.2)); p.addLine(to: at(18, 19.5))
        case .address:
            p.move(to: at(12, 22.5)); p.addCurve(to: at(3.5, 10), control1: at(8, 18), control2: at(3.5, 14.5))
            p.addArc(center: at(12, 10), radius: 8.5, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
            p.addCurve(to: at(12, 22.5), control1: at(20.5, 14.5), control2: at(16, 18))
            line((8.6, 7), (8.6, 13)); line((11.8, 13), (11.8, 7), (13.6, 7))
            p.addArc(center: at(13.6, 8.7), radius: 1.7, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: false); p.addLine(to: at(11.8, 10.4))
        case .hidePanel: box(3, 3.5, 18, 17, 0.5); line((15, 3.5), (15, 20.5)); line((7, 8.5), (11, 12), (7, 15.5), closed: true)
        case .showPanel: box(3, 3.5, 18, 17, 0.5); line((15, 3.5), (15, 20.5)); line((11, 8.5), (7, 12), (11, 15.5), closed: true)
        case .send: line((1.5, 4), (23, 12.2), (1.5, 20.5), (5.2, 12.2), closed: true)
        case .trash:
            line((4, 5.5), (20, 5.5)); line((9, 5.5), (9, 2.8), (15, 2.8), (15, 5.5)); line((5.6, 5.5), (5.6, 21.5), (18.4, 21.5), (18.4, 5.5))
            for x in [9.4, 12, 14.6] as [CGFloat] { line((x, 9), (x, 18)) }
        case .pencil: pen(1, 0, 0)
        case .reply:
            line((8.5, 3.5), (3, 9), (8.5, 14.5))
            p.move(to: at(3, 9)); p.addLine(to: at(12.5, 9)); p.addCurve(to: at(21, 20.5), control1: at(18.5, 9), control2: at(21, 13))
        case .copy:
            box(4, 6.5, 12, 15, 1.5)
            p.move(to: at(8, 3)); p.addLine(to: at(18, 3)); p.addQuadCurve(to: at(20, 5), control: at(20, 3)); p.addLine(to: at(20, 18))
        case .more: for x in [5, 12, 19] as [CGFloat] { circle(x, 12, 1.9) }
        case .quote: p.move(to: at(4, 22)); p.addLine(to: at(4, 15)); p.addQuadCurve(to: at(8, 11), control: at(4, 11)); p.addLine(to: at(22, 11))
        case .language:
            line((2, 5), (13, 5)); line((7.5, 2.5), (7.5, 5))
            p.move(to: at(11, 5)); p.addQuadCurve(to: at(2.5, 14.5), control: at(9.5, 11.5)); p.move(to: at(4.5, 5)); p.addQuadCurve(to: at(11.5, 13.5), control: at(6, 10.5))
            line((11, 21.5), (16.2, 9), (21.5, 21.5)); line((13, 17.2), (19.6, 17.2))
        case .palette:
            p.move(to: at(12, 2.5)); p.addCurve(to: at(12, 21.5), control1: at(-0.6, 2.5), control2: at(-0.6, 21.5))
            p.addCurve(to: at(14, 15.5), control1: at(15.8, 21.5), control2: at(11, 16.5))
            p.addCurve(to: at(21.5, 11.5), control1: at(17, 14.6), control2: at(21.5, 17)); p.addCurve(to: at(12, 2.5), control1: at(21.5, 6), control2: at(17, 2.5))
            for (x, y) in [(6.6, 11.5), (9, 7.2), (14, 6.6), (17.6, 10)] as [(CGFloat, CGFloat)] { circle(x, y, 1.2) }
        case .server:
            for y in [3, 13.5] as [CGFloat] { box(2.5, y, 19, 7.5, 1); line((6, y + 3.75), (7.4, y + 3.75)); line((9.6, y + 3.75), (11, y + 3.75)) }
        }
        return p
    }
}

struct IconView: View {
    let icon: RadminIcon
    var size: CGFloat = 18
    init(_ icon: RadminIcon, size: CGFloat = 18) { self.icon = icon; self.size = size }
    var body: some View {
        let path = icon.path.applying(CGAffineTransform(scaleX: size / 24, y: size / 24))
        ZStack {
            if icon.filled { path.fill() }
            else { path.stroke(style: StrokeStyle(lineWidth: max(1, size / 24 * 1.6), lineCap: .round, lineJoin: .round)) }
        }.frame(width: size, height: size).accessibilityHidden(true)
    }
}

/// Emoji panel of the message field.
struct EmojiPanel: View {
    let choose: (String) -> Void
    @AppStorage("recentEmoji") private var recent = ""
    @State private var group = 0
    @Environment(\.colorScheme) private var scheme
    private static let groups: [(String, [ClosedRange<UInt32>])] = [
        ("😀", [0x1F600...0x1F64F, 0x1F910...0x1F917, 0x1F920...0x1F92F, 0x1F970...0x1F976, 0x1F978...0x1F97A, 0x1FAE0...0x1FAE8]),
        ("👋", [0x1F440...0x1F450, 0x1F466...0x1F487, 0x1F90C...0x1F90F, 0x1F918...0x1F91F, 0x1F930...0x1F93E, 0x1F9B5...0x1F9B9, 0x1F9D0...0x1F9DF]),
        ("🐻", [0x1F400...0x1F43F, 0x1F980...0x1F9AE, 0x1F330...0x1F344, 0x1F30D...0x1F31F]),
        ("🍜", [0x1F345...0x1F37F, 0x1F950...0x1F96F, 0x1F9C0...0x1F9CB]),
        ("⚽", [0x1F380...0x1F393, 0x1F3A0...0x1F3CC, 0x1F3CF...0x1F3D3, 0x1F947...0x1F94F, 0x26BD...0x26BE]),
        ("✈️", [0x1F680...0x1F6C5, 0x1F6EB...0x1F6EC, 0x1F6F4...0x1F6FC, 0x1F3E0...0x1F3F0, 0x1F5FB...0x1F5FF]),
        ("💡", [0x1F4A1...0x1F4FC, 0x1F500...0x1F53D, 0x1F9E0...0x1F9FF, 0x1F451...0x1F465]),
        ("❤️", [0x1F493...0x1F49F, 0x1F4A0...0x1F4AF, 0x1F90D...0x1F90E, 0x1F5A4...0x1F5A4, 0x1F7E0...0x1F7EB, 0x2753...0x2755, 0x2795...0x2797]),
    ]
    private static func emoji(_ group: Int) -> [String] {
        var seen = Set<UInt32>()
        return groups[group].1.joined().compactMap { value in
            guard let scalar = Unicode.Scalar(value), scalar.properties.isEmojiPresentation, !scalar.properties.isEmojiModifier, seen.insert(value).inserted else { return nil }
            return String(Character(scalar))
        }
    }
    var body: some View {
        let colors = RadminColors(dark: scheme == .dark)
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                tab("🕘", -1)
                ForEach(Self.groups.indices, id: \.self) { tab(Self.groups[$0].0, $0) }
            }.padding(.vertical, 5)
            Rectangle().fill(Color.black.opacity(0.3)).frame(height: 1)
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(38), spacing: 2), count: 8), spacing: 4) {
                    ForEach(group < 0 ? recent.map(String.init) : Self.emoji(group), id: \.self) { emoji in
                        Button {
                            recent = String((emoji + recent.replacingOccurrences(of: emoji, with: "")).prefix(40))
                            choose(emoji)
                        } label: { Text(emoji).font(.system(size: 26)).frame(width: 38, height: 38).contentShape(Rectangle()) }.buttonStyle(.plain)
                    }
                }.padding(8)
            }.id(group)
        }.frame(width: 340, height: 300).background(colors.card, in: RoundedRectangle(cornerRadius: 6)).shadow(color: .black.opacity(0.4), radius: 8, y: 2)
    }
    private func tab(_ emoji: String, _ index: Int) -> some View {
        Button { group = index } label: {
            Text(emoji).font(.system(size: 17)).grayscale(group == index ? 0 : 1).opacity(group == index ? 1 : 0.6).frame(maxWidth: .infinity).frame(height: 26).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(group == index ? .isSelected : [])
    }
}
