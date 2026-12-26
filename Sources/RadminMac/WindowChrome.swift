// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import SwiftUI

/// Logo and wordmark copied into the application's Resources by build-app.sh.
enum RadminAssets {
    @MainActor static let logo = Bundle.main.image(forResource: "RadminLogo")
    @MainActor static let banner = Bundle.main.image(forResource: "RadminBanner")
}

/// Aligns the standard macOS close, minimize and zoom buttons with the taller
/// colored title bar. An empty compact toolbar makes AppKit center them.
struct WindowConfigurator: NSViewRepresentable {
    final class Probe: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else { return }
            window.isMovableByWindowBackground = true
            window.titlebarAppearsTransparent = true
            window.titlebarSeparatorStyle = .none
            if window.toolbar == nil { window.toolbar = NSToolbar(identifier: "RadminTitleBar") }
            window.toolbarStyle = .unifiedCompact
        }
    }
    func makeNSView(context: Context) -> Probe { Probe() }
    func updateNSView(_ view: Probe, context: Context) {}
}

struct RadminTitleBar: View {
    static let height: CGFloat = 40
    let colors: RadminColors
    var body: some View {
        HStack(spacing: 6) {
            if let logo = RadminAssets.logo {
                Image(nsImage: logo).resizable().interpolation(.high).scaledToFit().frame(height: 31)
            }
            (Text("R").font(.custom("Verdana-Bold", size: 18)).foregroundColor(colors.wordmark)
                + Text("ADMIN").font(.custom("Verdana-Bold", size: 14)).foregroundColor(colors.wordmark)
                + Text(" VPN").font(.custom("Verdana", size: 18)).foregroundColor(Color(red: 0.353, green: 0.459, blue: 0.533)))
                .lineLimit(1).fixedSize()
        }.environment(\.layoutDirection, .leftToRight)
            .accessibilityElement(children: .ignore).accessibilityLabel("Radmin VPN")
            .padding(.leading, 26) // Keep clear of the window buttons.
            .frame(maxWidth: .infinity).frame(height: Self.height).background(colors.titleBar)
            .background(WindowConfigurator())
    }
}

/// The two large blue actions shown while no network has been joined.
struct RadminActionButton: ButtonStyle {
    let dark: Bool
    var highlighted = false
    private var fill: Color {
        if !dark { return Color(red: 0.698, green: 0.918, blue: 1.000) }
        return highlighted ? Color(red: 0.239, green: 0.482, blue: 0.725) : Color(red: 0.220, green: 0.435, blue: 0.655)
    }
    private var border: Color {
        if dark { return highlighted ? Color(white: 0.91) : .clear }
        return highlighted ? Color(red: 0.392, green: 0.753, blue: 1.000) : Color(red: 0.627, green: 0.843, blue: 0.941)
    }
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.custom("Verdana-Bold", size: 13)).foregroundStyle(dark ? .white : Color(red: 0.157, green: 0.282, blue: 0.408))
            .lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 8)
            .frame(maxWidth: .infinity).frame(height: 33)
            .background(fill.opacity(configuration.isPressed ? 0.7 : 1), in: RoundedRectangle(cornerRadius: 5))
            .overlay { RoundedRectangle(cornerRadius: 5).strokeBorder(border, lineWidth: highlighted ? 2 : 1) }
            .contentShape(Rectangle())
    }
}

/// Dotted corner used by the Windows client; the native window edge resizes.
struct ResizeGrip: View {
    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            ForEach(1..<4) { count in
                HStack(spacing: 2) { ForEach(0..<count, id: \.self) { _ in Rectangle().frame(width: 2, height: 2) } }
            }
        }.foregroundStyle(.secondary).padding(4).allowsHitTesting(false).accessibilityHidden(true)
    }
}
