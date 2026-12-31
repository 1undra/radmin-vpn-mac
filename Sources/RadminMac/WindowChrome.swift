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

/// Keeps the macOS buttons over the title bar each window draws; only the chat has the green one.
struct WindowConfigurator: NSViewRepresentable {
    var resizable = false
    final class Probe: NSView {
        var resizable = false
        private var behavior: NSKeyValueObservation?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else { return }
            window.isMovableByWindowBackground = true
            window.isRestorable = false
            window.titlebarAppearsTransparent = true
            window.titlebarSeparatorStyle = .none
            window.titleVisibility = .hidden
            // An empty toolbar gives the title bar the height that centers the buttons.
            window.toolbar = NSToolbar()
            window.toolbarStyle = .unifiedCompact
            guard !resizable else { return }
            window.standardWindowButton(.zoomButton)?.isHidden = true
            // These windows have neither a full-screen nor a maximize mode.
            // SwiftUI restores its own behavior later, so the choice is reapplied on each change.
            behavior = window.observe(\.collectionBehavior, options: [.initial]) { window, _ in
                MainActor.assumeIsolated {
                    guard !window.collectionBehavior.contains(.fullScreenNone) || window.collectionBehavior.contains(.fullScreenPrimary) else { return }
                    window.collectionBehavior = window.collectionBehavior.subtracting([.fullScreenPrimary, .fullScreenAuxiliary]).union(.fullScreenNone)
                }
            }
        }
    }
    func makeNSView(context: Context) -> Probe { let probe = Probe(); probe.resizable = resizable; return probe }
    func updateNSView(_ view: Probe, context: Context) {}
}

/// Background of a row: its own color, or the hover color under the pointer.
struct HoverFill<S: Shape>: ViewModifier {
    let fill: Color?, hover: Color, shape: S
    @State private var hovered = false
    func body(content: Content) -> some View { content.background(fill ?? (hovered ? hover : .clear), in: shape).onHover { hovered = $0 } }
}

/// Title bar of the settings and chat windows.
struct WindowBar: View {
    let title: String
    var resizable = false
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let colors = RadminColors(dark: scheme == .dark)
        HStack(spacing: 0) {
            Text(title).font(RadminFont.text(16)).foregroundStyle(colors.text).lineLimit(1)
            Spacer(minLength: 0)
        }.padding(.leading, 82).padding(.trailing, 13).frame(height: 38).background(colors.titleBar).background(WindowConfigurator(resizable: resizable))
    }
}

/// Switch of the Windows client, with its state written beside it when needed.
struct RadminSwitchStyle: ToggleStyle {
    var described = true
    /// Blue switch of the Windows chat instead of the teal one of the settings.
    var chat = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.colorScheme) private var scheme
    private func track(_ on: Bool) -> Color {
        if chat { return on ? Color(rgb: 0x2196F3).opacity(0.5) : (scheme == .dark ? Color.white : Color.black).opacity(0.3) }
        return on ? Color(red: 0.08, green: 0.42, blue: 0.49) : (scheme == .dark ? Color(red: 0.12, green: 0.17, blue: 0.24) : Color(white: 0.75))
    }
    private func knob(_ on: Bool) -> some View {
        ZStack(alignment: on ? .trailing : .leading) {
            Capsule().fill(track(on)).frame(width: 30, height: 11)
            Circle().fill(on ? (chat ? Color(rgb: 0x2196F3) : Color(red: 0.0, green: 0.72, blue: 0.83)) : chat && scheme == .dark ? Color(rgb: 0xBDBDBD) : .white).frame(width: 17, height: 17).shadow(color: .black.opacity(0.3), radius: 1)
        }.frame(width: 32, height: 18).animation(.easeOut(duration: 0.12), value: on)
    }
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            Group {
                if described {
                    VStack(alignment: .leading, spacing: 8) {
                        configuration.label
                        HStack(spacing: 8) { knob(configuration.isOn); Text(configuration.isOn ? L("Включено") : L("Выключено")) }
                    }
                } else { HStack { configuration.label; Spacer(minLength: 4); knob(configuration.isOn) } }
            }.contentShape(Rectangle()).opacity(enabled ? 1 : 0.5)
        }.buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityAddTraits(.isToggle)
            .accessibilityValue(configuration.isOn ? L("Включено") : L("Выключено"))
    }
}

struct RadminTitleBar: View {
    static let height: CGFloat = 40
    let colors: RadminColors
    @Environment(\.controlActiveState) private var active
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
            .padding(.leading, 66).frame(maxWidth: .infinity).frame(height: Self.height)
            .background(active == .inactive && colors.dark ? colors.panel : colors.titleBar)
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
