import SwiftUI

/// A straight progress bar (the menu bar popover's; the notch uses dials): a smooth capsule in a faint track, blue to
/// ice, glowing a little. It glides when the value changes. `height` is the row it sits in.
struct ThinBar: View {
    let fraction: Double
    var warn = false
    var height: CGFloat = 8

    private var value: CGFloat { CGFloat(min(max(fraction, 0), 1)) }

    var body: some View {
        GeometryReader { geo in
            let bar = max(3, (height * 0.5).rounded())
            ZStack(alignment: .leading) {
                Capsule().fill(Palette.unlit)
                Capsule()
                    .fill(LinearGradient(colors: warn ? [Palette.warn.opacity(0.6), Palette.warn] : [Palette.accent, Palette.ice],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: value > 0 ? max(bar, geo.size.width * value) : 0)
                    .shadow(color: (warn ? Palette.warn : Palette.accent).opacity(0.6), radius: 4)
            }
            .frame(height: bar)
            .frame(maxHeight: .infinity)
            .animation(Motion.smooth, value: value)
        }
        .frame(height: height)
        .accessibilityElement()
        .accessibilityValue("\(Int((fraction * 100).rounded())) percent")
    }
}

/// Buttons shrink a touch (0.96) while pressed; with Reduce Motion they don't move.
struct Pressable: ButtonStyle {
    @Environment(\.reduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1)
            .animation(Motion.quick, value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == Pressable {
    static var pressable: Pressable { Pressable() }
}

/// A round push-piece, like the ones on a watch case: polished ice for the main action, dark with a fine rim otherwise.
/// `lit` marks a switch that is on (shuffle, repeat).
struct RoundButton: View {
    let systemName: String
    var diameter: CGFloat = 28
    var main = false
    var lit = false
    var help: String = ""
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: (diameter * 0.38).rounded(), weight: .bold))
                .foregroundStyle(main ? Palette.onIce : lit || hovering ? Palette.ice : Palette.silver)
                .frame(width: diameter, height: diameter)
                .background {
                    if main {
                        PolishedPlate(radius: diameter / 2, hovering: hovering)
                    } else {
                        ControlPlate(radius: diameter / 2, on: lit || hovering)
                    }
                }
                .contentShape(Circle())
        }
        .buttonStyle(.pressable)
        .onHover { h in withAnimation(Motion.quick) { hovering = h } }
        .help(help)
        .accessibilityLabel(help)
    }
}

/// A button with a symbol and/or a title: dark with a fine rim, lit when hovered; the `active` one (the block's main
/// action) is polished ice.
struct CardButton: View {
    var systemName: String?
    var title: String?
    var active = false
    var height: CGFloat = 28
    var help: String = ""
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let systemName { Image(systemName: systemName).font(.system(size: 11, weight: .bold)) }
                if let title { Text(title).font(.app(13, .semibold)).lineLimit(1).minimumScaleFactor(0.85) }
            }
            .foregroundStyle(active ? Palette.onIce : Palette.text)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
            .background {
                if active { PolishedPlate(radius: height / 2, hovering: hovering) } else { ControlPlate(radius: height / 2, on: hovering) }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.pressable)
        .onHover { h in withAnimation(Motion.quick) { hovering = h } }
        .help(help)
    }
}

/// A length to start ("25/5"): a pill, lit when hovered or running, polished ice when it is the one to go for.
struct PresetButton: View {
    let title: String
    var selected = false
    var main = false
    var size: CGFloat = 13
    var height: CGFloat = 30
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.app(size, .semibold))
                .monospacedDigit()
                .foregroundStyle(main ? Palette.onIce : selected ? Palette.ice : Palette.text)
                .lineLimit(1)
                .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
                .background {
                    if main { PolishedPlate(radius: height / 2, hovering: hovering) } else { ControlPlate(radius: height / 2, on: selected || hovering) }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.pressable)
        .onHover { h in withAnimation(Motion.quick) { hovering = h } }
    }
}

/// Parts come in one after another, 30 ms apart (fade and a 5 pt rise); with Reduce Motion they just appear.
private struct CardAppear: ViewModifier {
    let index: Int
    @State private var shown = false
    @Environment(\.reduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(shown || reduceMotion ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 5)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(Motion.page.delay(Double(index) * 0.03)) { shown = true }
            }
    }
}

extension View {
    func cardAppear(_ index: Int) -> some View { modifier(CardAppear(index: index)) }
}
