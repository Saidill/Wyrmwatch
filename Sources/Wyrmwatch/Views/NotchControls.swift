import SwiftUI

/// The progress bar: a smooth capsule in a faint track, filled with a gradient of `color` that glows a little.
/// It glides when the value changes. `height` is the row it sits in; the bar itself is three quarters of it.
struct ThinBar: View {
    let fraction: Double
    var color: Color = Palette.accent
    var height: CGFloat = 8

    private var value: CGFloat { CGFloat(min(max(fraction, 0), 1)) }

    var body: some View {
        GeometryReader { geo in
            let bar = max(3, (height * 0.75).rounded())
            ZStack(alignment: .leading) {
                Capsule().fill(Palette.scaleEmpty)
                Capsule()
                    .fill(LinearGradient(colors: [color.opacity(0.65), color], startPoint: .leading, endPoint: .trailing))
                    .frame(width: value > 0 ? max(bar, geo.size.width * value) : 0)
                    .shadow(color: color.opacity(0.45), radius: 4)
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

/// Round button with an SF Symbol: a faint white fill, brighter on hover.
struct RoundButton: View {
    let systemName: String
    var diameter: CGFloat = 30
    var help: String = ""
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: diameter * 0.36, weight: .semibold))
                .foregroundStyle(Palette.text)
                .frame(width: diameter, height: diameter)
                .background(Circle().fill(hovering ? Palette.buttonHi : Palette.button))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(Motion.quick) { hovering = h } }
        .help(help)
    }
}

/// A plain icon button for the player row: grey, brighter on hover.
struct GlyphButton: View {
    let systemName: String
    var size: CGFloat = 13
    var active = false
    var help: String = ""
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(active || hovering ? Palette.text : Palette.text2)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(Motion.quick) { hovering = h } }
        .help(help)
    }
}

/// Capsule chip: a faint fill; the selected one is blue.
struct NotchChip: View {
    let title: String
    var selected = false
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.app(11))
                .foregroundStyle(selected ? Palette.onSilver : Palette.text)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity, minHeight: 28)
                .background(Capsule().fill(selected ? Palette.accent : (hovering ? Palette.buttonHi : Palette.button)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(Motion.quick) { hovering = h } }
    }
}

/// Song progress you can drag to seek: elapsed | 4 pt bar | length. Ticks once a second while playing and in view.
struct SeekRow: View {
    @ObservedObject var bridge: MusicBridge
    var probePrefix: String? = nil
    @Environment(\.animationsPaused) private var paused
    @State private var dragging: Double?

    var body: some View {
        let duration = max(bridge.track?.duration ?? 0, 1)
        TimelineView(.animation(minimumInterval: 1, paused: paused || !bridge.isPlaying || dragging != nil)) { context in
            let now = dragging ?? bridge.currentPosition(at: context.date)
            HStack(spacing: 8) {
                Text(Self.format(now))
                    .frame(width: 32, alignment: .leading)
                    .probe(probePrefix.map { $0 + "elapsed" } ?? "")
                GeometryReader { geo in
                    ThinBar(fraction: now / duration, color: Palette.text)
                        .frame(maxHeight: .infinity)
                        .contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance: 0)
                            .onChanged { g in dragging = min(max(g.location.x / geo.size.width, 0), 1) * duration }
                            .onEnded { _ in
                                if let dragging { bridge.seek(to: dragging) }
                                dragging = nil
                            })
                }
                .frame(height: 12)
                .probe(probePrefix.map { $0 + "progress" } ?? "")
                Text(Self.format(duration))
                    .frame(width: 32, alignment: .trailing)
                    .probe(probePrefix.map { $0 + "length" } ?? "")
            }
            .font(.app(11))
            .foregroundStyle(Palette.text2)
            .monospacedDigit()
            .lineLimit(1)
        }
    }

    static func format(_ seconds: Double) -> String {
        let s = Int(max(seconds, 0).rounded(.down))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

// MARK: - Card controls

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

/// A button inside a tile (radius 11): a faint fill, brighter when hovered; an `active` one (the tile's main
/// action) is solid blue. Shows a symbol and/or a title.
struct CardButton: View {
    var systemName: String?
    var title: String?
    var active = false
    var height: CGFloat = 30
    var help: String = ""
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let systemName { Image(systemName: systemName).font(.system(size: 13, weight: .semibold)) }
                if let title { Text(title).font(.app(13, .semibold)).lineLimit(1).minimumScaleFactor(0.85) }
            }
            .foregroundStyle(Palette.text)
            .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
            .background {
                if active {
                    Radius.shape(Radius.button)
                        .fill(LinearGradient(colors: [Palette.accent, Palette.accentDeep], startPoint: .top, endPoint: .bottom))
                        .brightness(hovering ? 0.06 : 0)
                } else {
                    ControlPlate(radius: Radius.button, on: hovering)
                }
            }
            .contentShape(Radius.shape(Radius.button))
        }
        .buttonStyle(.pressable)
        .onHover { h in withAnimation(Motion.quick) { hovering = h } }
        .help(help)
    }
}

/// A preset (radius 12, 32 pt tall); the selected one has a blue rim.
struct PresetButton: View {
    let title: String
    var selected = false
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.app(13, .semibold))
                .monospacedDigit()
                .foregroundStyle(Palette.text)
                .lineLimit(1)
                .frame(maxWidth: .infinity, minHeight: 32, maxHeight: 32)
                .background(ControlPlate(radius: Radius.preset, on: selected || hovering))
                .overlay { if selected { Radius.shape(Radius.preset).strokeBorder(Palette.accent.opacity(0.8), lineWidth: 1) } }
                .contentShape(Radius.shape(Radius.preset))
        }
        .buttonStyle(.pressable)
        .onHover { h in withAnimation(Motion.quick) { hovering = h } }
    }
}

/// Cards come in one after another, 30 ms apart (fade and a 5 pt rise); with Reduce Motion they just appear.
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
