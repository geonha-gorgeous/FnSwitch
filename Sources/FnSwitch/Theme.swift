import SwiftUI

/// FnSwitch colors in sRGB for light and dark appearances. System focus rings remain enabled.
enum Theme {
    static let paper = color(0xffffff, 0x18151c)
    static let surface = color(0xf5f3f5, 0x27222b)
    static let ink = color(0x211d26, 0xfaf6fb)
    static let muted = color(0x65606b, 0xc4b9c7)
    static let line = color(0xd7d2da, 0x514858)
    static let control = color(0x897f8b, 0xa698ac)
    static let action = color(0xc60064, 0xff84bf)
    static let pressed = color(0xa20052, 0xffabd3)
    static let selected = color(0xfff0f6, 0x54213c)
    static let error = color(0xa62a22, 0xffaaa1)
    static let errorSurface = color(0xfff0f0, 0x452023)

    private static func color(_ light: Int, _ dark: Int) -> Color {
        Color(
            nsColor: NSColor(name: nil) { appearance in
                let value = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
                return NSColor(
                    srgbRed: CGFloat(value >> 16) / 255,
                    green: CGFloat((value >> 8) & 255) / 255,
                    blue: CGFloat(value & 255) / 255, alpha: 1)
            })
    }
}

struct PressStyle: ButtonStyle {
    var primary = false
    @Environment(\.accessibilityReduceMotion) private var reduce

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(primary ? Theme.paper : Theme.ink)
            .padding(.horizontal, primary ? 16 : 0)
            .frame(minHeight: primary ? 44 : 0)
            .background(
                primary ? (configuration.isPressed ? Theme.pressed : Theme.action) : Color.clear,
                in: RoundedRectangle(cornerRadius: 12)
            )
            .opacity(!primary && configuration.isPressed ? 0.64 : 1)
            .scaleEffect(configuration.isPressed && !reduce ? 0.985 : 1)
            .animation(reduce ? nil : .easeOut(duration: 0.1), value: configuration.isPressed)
    }
}

struct KeyLabel: View {
    let slot: Slot
    var zoom: CGFloat = 1

    var body: some View {
        HStack(spacing: 5) {
            key("fn", width: 34)
            Image(systemName: "plus").font(.system(size: 9 * zoom, weight: .semibold)).foregroundStyle(Theme.muted)
            key(String(slot.rawValue), width: 27)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(slot.name)
    }

    private func key(_ value: String, width: CGFloat) -> some View {
        Text(value).font(.system(size: 14 * zoom, weight: .medium, design: .rounded)).monospacedDigit()
            .foregroundStyle(Theme.ink)
            .frame(width: width * zoom, height: 26 * zoom)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.line, lineWidth: 1))
    }
}

struct TargetIcon: View {
    let target: Destination
    var size: CGFloat = 32

    var body: some View {
        Group {
            if let path = iconPath {
                Image(nsImage: NSWorkspace.shared.icon(forFile: path)).resizable().interpolation(.high)
            } else {
                Image(systemName: symbol)
                    .font(.system(size: size * 0.57, weight: .medium))
                    .foregroundStyle(Theme.muted)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private var symbol: String {
        switch target.kind {
        case .desktop: "macwindow"
        case .session: "bubble.left.and.bubble.right"
        default: "link"
        }
    }

    private var iconPath: String? {
        switch target.kind {
        case .session: Applications.appURL(AppIdentity.codex)?.path
        case .chromeTab: Applications.appURL(AppIdentity.chrome)?.path
        case .meridianTab: Applications.appURL(AppIdentity.meridian)?.path
        case .link, .desktop: nil
        default: target.value
        }
    }
}

struct WarningLine: View {
    let text: String
    var stacked = false
    var retry: (() -> Void)?
    var dismiss: (() -> Void)?

    var body: some View {
        let layout =
            stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
        layout {
            HStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle").accessibilityHidden(true)
                Text(text).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let retry { Button(L10n.text("action.retry"), action: retry) }
            if let dismiss {
                Button(action: dismiss) { Image(systemName: "xmark").frame(width: 24, height: 24) }
                    .buttonStyle(.plain).accessibilityLabel(L10n.text("action.dismiss"))
            }
        }
        .foregroundStyle(Theme.error).padding(12)
        .background(Theme.errorSurface, in: RoundedRectangle(cornerRadius: 8))
    }
}

/// Native switch semantics with the same checked color in key and inactive preference windows.
struct ActionSwitch: ToggleStyle {
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            HStack(spacing: 8) {
                configuration.label
                Capsule()
                    .fill(configuration.isOn ? Theme.action : Theme.control)
                    .frame(width: 40, height: 24)
                    .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                        Circle().fill(Theme.paper).frame(width: 18, height: 18).padding(3)
                    }
                    .animation(reduce ? nil : .easeInOut(duration: 0.16), value: configuration.isOn)
            }
            .frame(minHeight: 28).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.5)
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.switch)
        }
    }
}
