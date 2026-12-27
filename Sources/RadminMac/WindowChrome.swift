// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import SwiftUI

/// Logo and wordmark copied into the application's Resources by build-app.sh.
enum RadminAssets {
    @MainActor static let logo = Bundle.main.image(forResource: "RadminLogo")
    @MainActor static let banner = Bundle.main.image(forResource: "RadminBanner")
    @MainActor static let statusIcon: NSImage? = {
        guard let logo, logo.size.height > 0, let icon = logo.copy() as? NSImage else { return nil }
        icon.size = NSSize(width: 18 * logo.size.width / logo.size.height, height: 18)
        return icon
    }()
}

/// Aligns the standard macOS close and minimize buttons with the taller
/// colored title bar. An empty compact toolbar makes AppKit center them.
struct WindowConfigurator: NSViewRepresentable {
    final class Probe: NSView {
        private var behavior: NSKeyValueObservation?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else { return }
            window.isMovableByWindowBackground = true
            window.titlebarAppearsTransparent = true
            window.titlebarSeparatorStyle = .none
            if window.toolbar == nil { window.toolbar = NSToolbar(identifier: "RadminTitleBar") }
            window.toolbarStyle = .unifiedCompact
            // The Windows client has neither a full-screen nor a maximize button.
            // SwiftUI restores its own behavior later, so the choice is reapplied on each change.
            behavior = window.observe(\.collectionBehavior, options: [.initial]) { window, _ in
                MainActor.assumeIsolated {
                    guard !window.collectionBehavior.contains(.fullScreenNone) || window.collectionBehavior.contains(.fullScreenPrimary) else { return }
                    window.collectionBehavior = window.collectionBehavior.subtracting([.fullScreenPrimary, .fullScreenAuxiliary]).union(.fullScreenNone)
                }
            }
            window.standardWindowButton(.zoomButton)?.isHidden = true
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
    /// Dialog buttons keep a common minimum width instead of filling the panel.
    var dialog = false
    private struct Label: View {
        let configuration: Configuration
        let style: RadminActionButton
        @Environment(\.isEnabled) private var enabled
        var body: some View {
            configuration.label.font(RadminFont.bold(15)).foregroundStyle(style.dark ? .white : Color(red: 0.157, green: 0.282, blue: 0.408))
                .opacity(enabled ? 1 : 0.55)
                .lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 10)
                .frame(minWidth: style.dialog ? 110 : 0, maxWidth: style.dialog ? nil : .infinity).frame(height: 33)
                .background(enabled ? style.fill.opacity(configuration.isPressed ? 0.7 : 1) : style.disabled, in: RoundedRectangle(cornerRadius: 5))
                .overlay { if enabled { RoundedRectangle(cornerRadius: 5).strokeBorder(style.border, lineWidth: style.highlighted ? 2 : 1) } }
                .contentShape(Rectangle())
        }
    }
    private var disabled: Color { dark ? Color(red: 0.133, green: 0.165, blue: 0.208) : Color(red: 0.784, green: 0.867, blue: 0.922) }
    func makeBody(configuration: Configuration) -> some View { Label(configuration: configuration, style: self) }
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
