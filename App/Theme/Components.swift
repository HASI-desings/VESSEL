import AppKit
import SwiftUI
import VesselCore

// MARK: - Buttons

/// Primary call to action: molten gradient capsule with a soft glow that intensifies on hover.
struct EmberButtonStyle: ButtonStyle {
    var large = false
    func makeBody(configuration: Configuration) -> some View {
        EmberButtonBody(configuration: configuration, large: large)
    }
}

private struct EmberButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let large: Bool
    @State private var hovering = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        configuration.label
            .font(large ? Theme.label(15, weight: .heavy) : Theme.label(12, weight: .bold))
            .tracking(large ? 2 : 1)
            .textCase(.uppercase)
            .foregroundStyle(Theme.void)
            .padding(.horizontal, large ? 34 : 18)
            .padding(.vertical, large ? 15 : 9)
            .background(
                Capsule().fill(Theme.emberGradient)
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.35), lineWidth: 1).blendMode(.overlay))
            )
            .shadow(color: Theme.ember.opacity(isEnabled ? (hovering ? 0.75 : 0.45) : 0), radius: hovering ? 22 : 14, y: 6)
            .scaleEffect(configuration.isPressed ? 0.96 : (hovering && isEnabled ? 1.03 : 1))
            .opacity(isEnabled ? 1 : 0.4)
            .animation(Theme.snappy, value: configuration.isPressed)
            .animation(Theme.snappy, value: hovering)
            .onHover { hovering = $0 }
            .contentShape(Capsule())
    }
}

/// Secondary action: translucent glass capsule with hairline border.
struct GhostButtonStyle: ButtonStyle {
    var destructive = false
    func makeBody(configuration: Configuration) -> some View {
        GhostButtonBody(configuration: configuration, destructive: destructive)
    }
}

private struct GhostButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let destructive: Bool
    @State private var hovering = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        configuration.label
            .font(Theme.label(11, weight: .semibold))
            .tracking(0.8)
            .foregroundStyle(destructive ? Theme.danger : Theme.bone)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(
                Capsule().fill(Color.white.opacity(hovering && isEnabled ? 0.10 : 0.05))
                    .overlay(Capsule().strokeBorder(destructive ? Theme.danger.opacity(0.4) : Theme.hairlineStrong, lineWidth: 1))
            )
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(isEnabled ? 1 : 0.4)
            .animation(Theme.snappy, value: hovering)
            .onHover { hovering = $0 }
            .contentShape(Capsule())
    }
}

/// Icon-only round button.
struct IconButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        IconButtonBody(configuration: configuration)
    }
}

private struct IconButtonBody: View {
    let configuration: ButtonStyleConfiguration
    @State private var hovering = false

    var body: some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(hovering ? Theme.bone : Theme.ash)
            .frame(width: 30, height: 30)
            .background(Circle().fill(Color.white.opacity(hovering ? 0.10 : 0.04)))
            .overlay(Circle().strokeBorder(Theme.hairline))
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .animation(Theme.snappy, value: hovering)
            .onHover { hovering = $0 }
            .contentShape(Circle())
    }
}

// MARK: - Surfaces

struct GlassPanel: ViewModifier {
    var radius: CGFloat = Theme.panelRadius
    var padding: CGFloat = 20
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Theme.basalt.opacity(0.72))
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [Color.white.opacity(0.16), Color.white.opacity(0.03)],
                                                 startPoint: .top, endPoint: .bottom), lineWidth: 1)
            )
    }
}

extension View {
    func glassPanel(radius: CGFloat = Theme.panelRadius, padding: CGFloat = 20) -> some View {
        modifier(GlassPanel(radius: radius, padding: padding))
    }
}

/// Small uppercase overline used above section titles.
struct Overline: View {
    let text: String
    var color: Color = Theme.ember
    var body: some View {
        Text(text.uppercased())
            .font(Theme.label(10, weight: .bold))
            .tracking(2.2)
            .foregroundStyle(color)
    }
}

struct SectionTitle: View {
    let overline: String
    let title: String
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Overline(text: overline)
            Text(title)
                .font(Theme.display(28))
                .foregroundStyle(Theme.bone)
        }
    }
}

struct Pill: View {
    let text: String
    var symbol: String?
    var color: Color = Theme.ash
    var body: some View {
        HStack(spacing: 5) {
            if let symbol { Image(systemName: symbol).font(.system(size: 9, weight: .bold)) }
            Text(text.uppercased()).font(Theme.label(9, weight: .bold)).tracking(1)
        }
        .foregroundStyle(color)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Capsule().fill(color.opacity(0.12)))
        .overlay(Capsule().strokeBorder(color.opacity(0.3), lineWidth: 1))
    }
}

/// Badge shown on games whose folders contain anti-cheat software.
struct AntiCheatBadge: View {
    let ids: [String]
    var compact = false
    var body: some View {
        if !ids.isEmpty {
            let names = ids.compactMap { AntiCheatDetector.system(id: $0)?.name }
            Pill(text: compact ? "Anti-cheat" : names.joined(separator: " · "),
                 symbol: "exclamationmark.shield.fill", color: Theme.warning)
                .help("Online modes protected by \(names.joined(separator: ", ")) won't run under Wine. Story modes may still work.")
        }
    }
}

// MARK: - Progress

/// Thin molten progress bar with a travelling sheen. `nil` = indeterminate.
struct EmberProgressBar: View {
    var value: Double?
    var height: CGFloat = 6
    @State private var phase: CGFloat = -1

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.07))
                if let value {
                    Capsule().fill(Theme.emberGradient)
                        .frame(width: max(height, geo.size.width * CGFloat(min(max(value, 0), 1))))
                        .shadow(color: Theme.ember.opacity(0.6), radius: 8)
                        .animation(.easeOut(duration: 0.25), value: value)
                } else {
                    Capsule().fill(Theme.emberGradient)
                        .frame(width: geo.size.width * 0.3)
                        .offset(x: phase * geo.size.width)
                }
                LinearGradient(colors: [.clear, .white.opacity(0.45), .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: 60)
                    .offset(x: phase * (geo.size.width + 60))
                    .blendMode(.overlay)
            }
            .clipShape(Capsule())
        }
        .frame(height: height)
        .onAppear {
            withAnimation(.linear(duration: 1.6).repeatForever(autoreverses: false)) { phase = 1 }
        }
    }
}

/// Spinning ember arc for small inline busy states.
struct EmberSpinner: View {
    var size: CGFloat = 18
    @State private var spin = false
    var body: some View {
        Circle()
            .trim(from: 0.1, to: 0.8)
            .stroke(AngularGradient(colors: [Theme.ember.opacity(0), Theme.solar], center: .center),
                    style: StrokeStyle(lineWidth: size / 7, lineCap: .round))
            .frame(width: size, height: size)
            .rotationEffect(.degrees(spin ? 360 : 0))
            .onAppear { withAnimation(.linear(duration: 0.9).repeatForever(autoreverses: false)) { spin = true } }
            .accessibilityLabel("Working")
    }
}

// MARK: - States

/// Polished empty state: pulsing concentric rings around a glyph.
struct EmptyStateView<Actions: View>: View {
    let symbol: String
    let title: String
    let message: String
    @ViewBuilder var actions: Actions
    @State private var pulse = false

    var body: some View {
        VStack(spacing: 22) {
            ZStack {
                ForEach(0..<3, id: \.self) { ring in
                    Circle()
                        .strokeBorder(Theme.ember.opacity(0.35 - Double(ring) * 0.1), lineWidth: 1)
                        .frame(width: 90 + CGFloat(ring) * 44, height: 90 + CGFloat(ring) * 44)
                        .scaleEffect(pulse ? 1.06 : 0.94)
                        .animation(.easeInOut(duration: 2.4).repeatForever().delay(Double(ring) * 0.3), value: pulse)
                }
                Circle().fill(Theme.emberDiagonal).frame(width: 74, height: 74)
                    .shadow(color: Theme.ember.opacity(0.6), radius: 24)
                Image(systemName: symbol).font(.system(size: 30, weight: .bold)).foregroundStyle(Theme.void)
            }
            .frame(height: 190)
            VStack(spacing: 8) {
                Text(title).font(Theme.display(24)).foregroundStyle(Theme.bone)
                Text(message).font(.system(size: 14)).foregroundStyle(Theme.ash)
                    .multilineTextAlignment(.center).frame(maxWidth: 440)
            }
            HStack(spacing: 12) { actions }
        }
        .padding(40)
        .onAppear { pulse = true }
    }
}

/// Inline error card with the human message, the suggested fix and actions.
struct ErrorCard: View {
    let message: String
    let suggestion: String?
    var retry: (() -> Void)?
    var dismiss: (() -> Void)?

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 18)).foregroundStyle(Theme.danger)
            VStack(alignment: .leading, spacing: 6) {
                Text(message).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.bone)
                    .fixedSize(horizontal: false, vertical: true)
                if let suggestion {
                    Label(suggestion, systemImage: "lightbulb")
                        .font(.system(size: 12)).foregroundStyle(Theme.ash)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if retry != nil || dismiss != nil {
                    HStack {
                        if let retry { Button("Retry", action: retry).buttonStyle(GhostButtonStyle()) }
                        if let dismiss { Button("Dismiss", action: dismiss).buttonStyle(GhostButtonStyle()) }
                    }
                    .padding(.top, 4)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.danger.opacity(0.08)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.danger.opacity(0.35)))
    }
}

/// Wordmark: the app name set wide with an ember slash.
struct Wordmark: View {
    var size: CGFloat = 20
    var body: some View {
        HStack(spacing: size * 0.35) {
            VesselGlyph().frame(width: size * 1.1, height: size * 1.1)
            Text(AppIdentity.name)
                .font(Theme.display(size, weight: .black))
                .tracking(size * 0.22)
                .foregroundStyle(Theme.bone)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(AppIdentity.name)
    }
}

/// The VESSEL mark: a chalice-like V cut from an ember gradient.
struct VesselGlyph: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack {
                Path { p in
                    p.move(to: CGPoint(x: 0.04 * w, y: 0.12 * h))
                    p.addLine(to: CGPoint(x: 0.34 * w, y: 0.12 * h))
                    p.addLine(to: CGPoint(x: 0.5 * w, y: 0.58 * h))
                    p.addLine(to: CGPoint(x: 0.66 * w, y: 0.12 * h))
                    p.addLine(to: CGPoint(x: 0.96 * w, y: 0.12 * h))
                    p.addLine(to: CGPoint(x: 0.56 * w, y: 0.92 * h))
                    p.addLine(to: CGPoint(x: 0.44 * w, y: 0.92 * h))
                    p.closeSubpath()
                }
                .fill(Theme.emberDiagonal)
                Path { p in
                    p.move(to: CGPoint(x: 0.04 * w, y: 0.12 * h))
                    p.addLine(to: CGPoint(x: 0.96 * w, y: 0.12 * h))
                }
                .stroke(Theme.solar.opacity(0.9), lineWidth: max(1, h * 0.05))
            }
            .shadow(color: Theme.ember.opacity(0.55), radius: h * 0.25)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

/// Keyboard-friendly text field styled for dark panels.
struct FieldStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .textFieldStyle(.plain)
            .font(.system(size: 13))
            .foregroundStyle(Theme.bone)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.black.opacity(0.35)))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.hairlineStrong))
    }
}

extension View {
    func vesselField() -> some View { modifier(FieldStyle()) }
}

extension Int64 {
    var byteString: String { ByteCountFormatter.string(fromByteCount: self, countStyle: .file) }
}
