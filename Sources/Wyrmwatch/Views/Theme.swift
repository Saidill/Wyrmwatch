import AppKit
import QuartzCore
import SwiftUI

// MARK: - Colours & type

/// Calibre: a watch dial of midnight-blue dragon hide on pure black, its sub-dials sunk into it, lit by ice and one
/// electric blue. Always dark, whatever the system appearance.
enum Palette {
    static let bg = Color.black
    /// The floor of a recess (a dial, a list): near-black, with a breath of navy where the light gets in.
    static let wellTop = Color(hex: 0x02040A)
    static let wellBottom = Color(hex: 0x070D1C)
    /// The few solid plates: cover placeholders, chart tracks.
    static let card = Color(hex: 0x0C1426)
    /// Controls at rest, and the fill of something on (selected, hovered).
    static let button = Color(hex: 0x9EC0FF).opacity(0.09)
    static let buttonHi = Color(hex: 0x9EC0FF).opacity(0.20)
    static let text = Color(hex: 0xF1F5FD)
    static let text2 = Color(hex: 0x9AA7C2)
    /// Faintest text (hints, counters).
    static let text3 = Color(hex: 0x6C789A)
    /// Rings, rims and the visualizer: a soft ice blue.
    static let silver = Color(hex: 0x9EC0FF)
    /// Hands, lit numerals, the active tab.
    static let ice = Color(hex: 0xDCE8FF)
    /// The accent, electric blue: Claude working, a running timer, the lit part of a scale.
    static let accent = Color(hex: 0x4F8CFF)
    /// Something nearly out: usage over 90%, a reset close by. The one warm colour.
    static let warn = Color(hex: 0xFF7A66)
    /// 1 pt lines: rules, outlines.
    static let hairline = Color(hex: 0x1D2539)
    /// The unlit part of a scale or bar.
    static let unlit = Color(hex: 0x9EC0FF).opacity(0.16)
    /// The main action of a page: polished ice, with navy on it.
    static let polished = LinearGradient(colors: [.white, Color(hex: 0xB9D1FF)], startPoint: .top, endPoint: .bottom)
    static let onIce = Color(hex: 0x07122C)
    /// The edge of a recess: dark where it falls away at the top, catching the light at the bottom.
    static let wellRim = LinearGradient(stops: [.init(color: .black.opacity(0.9), location: 0),
                                                .init(color: silver.opacity(0.10), location: 0.45),
                                                .init(color: silver.opacity(0.40), location: 1)],
                                        startPoint: .top, endPoint: .bottom)

    // Older names, kept so every view speaks the same palette.
    static let glass = card
    static let line = hairline
    static let track = unlit
    static let hover = button
    static let red = accent
    static let silverBright = ice
    static let steel = text2
    static let onSilver = onIce
    static let silverGradient = polished
    static let rim = LinearGradient(colors: [silver.opacity(0.10), silver.opacity(0.28)], startPoint: .top, endPoint: .bottom)
    static let confetti: [Color] = [.white, silver, ice, accent]

    /// Usage colour: `base` below the threshold, the warning colour from it on.
    static func level(_ percent: Double, base: Color, warn threshold: Double = 90) -> Color {
        percent >= threshold ? warn : base
    }

    /// The colour of a lit tick at `t` (0…1) of the way to the hand: electric blue at the start, ice at the hand.
    static func heat(_ t: Double) -> Color {
        let k = pow(min(max(t, 0), 1), 2.2) * 0.85
        func mix(_ from: Double, _ to: Double) -> Double { (from + (to - from) * k) / 255 }
        return Color(red: mix(0x4F, 0xDC), green: mix(0x8C, 0xE8), blue: 1)
    }
}

/// The Settings window: the same blues, in the solid fills a regular window wants.
enum SettingsPalette {
    static let card = Color(hex: 0x101828)
    static let button = Color(hex: 0x1A2440)
    static let text = Palette.text
    static let text2 = Palette.text2
    static let text3 = Palette.text3
    static let silver = Palette.silver
    static let glass = card
    static let line = button
    static let steel = text2
    static let onSilver = Color(hex: 0x0A101D)
    static let rose = Palette.accent
    static let silverGradient = LinearGradient(colors: [silver, silver], startPoint: .top, endPoint: .bottom)
    static let rim = LinearGradient(colors: [card, card], startPoint: .top, endPoint: .bottom)
}

/// Corner radii, all continuous.
enum Radius {
    static let card: CGFloat = 16
    static let button: CGFloat = 11
    static let preset: CGFloat = 12
    static let tab: CGFloat = 9

    static func shape(_ r: CGFloat) -> Plate { Plate(radius: r) }
}

extension View {
    /// Small secondary label (11 pt).
    func cardLabel() -> some View {
        font(.app(11)).foregroundStyle(Palette.text2).lineLimit(1).truncationMode(.tail)
    }

    /// Song title (13 pt semibold).
    func songTitle() -> some View {
        font(.app(13, .semibold)).foregroundStyle(Palette.text).lineLimit(1).truncationMode(.tail)
    }

    /// Text written straight on the hide: a soft black halo keeps the scales (and the pointer's light) off it.
    func onHide() -> some View {
        shadow(color: .black.opacity(0.95), radius: 3).shadow(color: .black.opacity(0.8), radius: 9)
    }
}

/// One set of curves so everything moves the same calm way. Every module uses these; none makes its own.
enum Motion {
    /// The notch growing to live, pop or expanded: an unhurried spring that settles softly.
    static let open = Animation.spring(response: 0.46, dampingFraction: 0.8)
    /// The notch shrinking: a touch quicker and with no bounce, so it tucks away calmly.
    static let close = Animation.spring(response: 0.36, dampingFraction: 1)
    /// Content easing in a beat after the shape starts to grow.
    static let contentIn = Animation.easeOut(duration: 0.32).delay(0.07)
    /// Content fading out before the shape shrinks.
    static let contentOut = Animation.easeIn(duration: 0.14)
    /// The live row's sides fading in once the shape has widened.
    static let liveIn = Animation.easeOut(duration: 0.25).delay(0.1)
    /// Value changes: rings, progress, colours.
    static let smooth = Animation.smooth(duration: 0.28)
    /// Button hover and press.
    static let quick = Animation.snappy(duration: 0.18, extraBounce: 0)
    /// Small celebratory pop-in (a badge or ember lighting up).
    static let popIn = Animation.snappy(duration: 0.3, extraBounce: 0.15)
    /// A dial's hand sweeping up from zero when its page appears.
    static let sweep = Animation.smooth(duration: 0.75).delay(0.06)
    /// Side panels (the playlist) sliding in and out.
    static let slide = Animation.spring(response: 0.4, dampingFraction: 0.86)
    /// The open notch growing or shrinking to fit the page, and the tab capsule gliding.
    static let resize = Animation.spring(response: 0.45, dampingFraction: 0.8)
    /// A page swapping in when the tab changes (fade, 5 pt shift).
    static let page = Animation.easeOut(duration: 0.22)
    /// What springs become with Reduce Motion on.
    static let reduced = Animation.easeInOut(duration: 0.2)

    // The same calm curves for the light on the hide, which Core Animation draws (`HideView`).

    /// One wave of light running out from the camera: the notch opening, a session finishing.
    static let wave: CFTimeInterval = 1.15
    /// One breath while Claude works: a slower wave, then a rest.
    static let breath: CFTimeInterval = 2.8, breathRest: CFTimeInterval = 1.4
    static let light = CAMediaTimingFunction(name: .easeOut)
    /// The pointer's light coming up and going out.
    static let lamp: CFTimeInterval = 0.3

    /// The hide turning like a bezel, one click per tab, to rest at zero.
    static func click(from angle: CGFloat) -> CASpringAnimation {
        let turn = CASpringAnimation(perceptualDuration: 0.42, bounce: 0.24)
        turn.keyPath = "transform.rotation.z"
        turn.fromValue = angle
        turn.toValue = 0
        turn.duration = turn.settlingDuration
        return turn
    }
}

extension Color {
    init(hex: UInt32) { self.init(nsColor: NSColor(hex: hex)) }
}

extension NSColor {
    convenience init(hex: UInt32) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

extension Font {
    /// The notch's only text sizes: 11 label, 13 body, 16 title, 28 and 38 the main numbers; weights regular and
    /// semibold. (Settings keeps its own system sizes.)
    static let scale: [CGFloat] = [11, 13, 16, 28, 38]

    static func app(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        // The main numbers in SF Expanded, wide like the numerals on a dial; everything else in SF.
        let font = Font.system(size: size, weight: weight)
        return size >= 28 ? font.width(.expanded) : font
    }
}

// MARK: - Containers

/// Frosted glass behind the whole window.
struct GlassBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

extension View {
    /// A block sunk into the hide, as tall as its content unless `fillHeight` stretches it to the row's height
    /// (blocks side by side).
    func card(active: Bool = false, fillHeight: Bool = false) -> some View {
        modifier(CardSurface(active: active, fillHeight: fillHeight))
    }

    /// The filled card of the Settings window (unchanged).
    func settingsCard() -> some View {
        padding(12)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(SettingsPalette.card))
    }
}

/// A Settings card's title (unchanged): small capitals.
struct CardTitle<Trailing: View>: View {
    let text: String
    let trailing: Trailing

    init(_ text: String, @ViewBuilder trailing: () -> Trailing) {
        self.text = text
        self.trailing = trailing()
    }

    var body: some View {
        HStack {
            Text(text.uppercased())
                .font(.app(10.5, .semibold))
                .tracking(1.2)
                .foregroundStyle(SettingsPalette.text2)
                .lineLimit(1)
            Spacer(minLength: 4)
            trailing
        }
    }
}

extension CardTitle where Trailing == EmptyView {
    init(_ text: String) { self.init(text) { EmptyView() } }
}

/// A section's name in the notch and the menu bar popover: a plain 11 pt label (no capitals, no letter spacing),
/// with something on the right.
struct SectionTitle<Trailing: View>: View {
    let text: String
    let trailing: Trailing

    init(_ text: String, @ViewBuilder trailing: () -> Trailing) {
        self.text = text
        self.trailing = trailing()
    }

    var body: some View {
        HStack {
            Text(text).cardLabel()
            Spacer(minLength: 4)
            trailing
        }
    }
}

extension SectionTitle where Trailing == EmptyView {
    init(_ text: String) { self.init(text) { EmptyView() } }
}

// MARK: - Controls

/// Round toolbar button that lights up on hover.
struct IconButton: View {
    let systemName: String
    let help: String
    var rotation: Double = 0
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(hovering ? Palette.text : Palette.text2)
                .rotationEffect(.degrees(rotation))
                .frame(width: 28, height: 28)
                .background(ControlPlate(radius: 14, on: hovering))
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(Motion.quick) { hovering = h } }
        .help(help)
    }
}

/// Segmented control: a recess, with a lit plate that glides to the chosen option.
struct PillToggle: View {
    let options: [String]
    @Binding var selection: Int
    /// Stretch the segments to fill the available width (used for the main tab bar).
    var fill = false
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options.indices, id: \.self) { i in
                Text(options[i])
                    .font(.app(11, selection == i ? .semibold : .regular))
                    .foregroundStyle(selection == i ? Palette.ice : Palette.text2)
                    .padding(.horizontal, 8)
                    .padding(.vertical, fill ? 6 : 4)
                    .frame(maxWidth: fill ? .infinity : nil)
                    .background {
                        if selection == i {
                            ControlPlate(radius: 20, on: true).matchedGeometryEffect(id: "pill", in: ns)
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { withAnimation(Motion.quick) { selection = i } }
            }
        }
        .padding(2)
        .background(Recess(radius: 20))
    }
}

struct Chip: View {
    let label: String
    let value: String
    let color: Color

    var body: some View {
        HStack(spacing: 8) {
            Circle().fill(color).frame(width: 4, height: 4)
            Text(label).foregroundStyle(Palette.text2)
            Spacer(minLength: 2)
            Text(value).fontWeight(.medium).foregroundStyle(Palette.text).monospacedDigit()
        }
        .font(.app(11))
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .background(ControlPlate(radius: 20))
    }
}

// MARK: - Gauges

/// Slim progress bar for one plan limit. It glides when the value changes.
struct LimitBar: View {
    let title: String
    let percent: Double?
    let subtitle: String

    private var value: Double { min(max(percent ?? 0, 0), 100) }
    private var warning: Color? { value < 70 ? nil : Palette.level(value, base: Palette.silver) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.app(13, .semibold)).foregroundStyle(Palette.text)
                Text(subtitle).font(.app(11)).foregroundStyle(Palette.text3)
                Spacer()
                Text(percent == nil ? "–" : "\(Int(value.rounded()))%")
                    .font(.app(16))
                    .foregroundStyle(warning ?? Palette.text)
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
            ThinBar(fraction: value / 100, warn: value >= 90)
        }
        .animation(Motion.smooth, value: value)
    }
}

/// "Working" badge for a busy session row: a slowly breathing ellipsis.
struct WorkingBadge: View {
    var hovering = false
    @Environment(\.animationsPaused) private var paused

    var body: some View {
        // Core Animation dots: a repeating SwiftUI symbol effect redrew the panel every frame (about 20% CPU).
        LayerWorkingDots(running: !paused, color: NSColor(Palette.silver))
            .frame(width: WorkingDotsHost.size.width, height: WorkingDotsHost.size.height)
            .allowsHitTesting(false)
    }
}

/// Bar chart whose bars rise in one by one; hovering a bar reports its index.
struct InteractiveBars: View {
    let values: [Int]
    /// Evenly spaced axis labels; values.count should be a multiple of labels.count.
    let labels: [String]
    let current: Int
    var future: Int? = nil
    var height: CGFloat = 60
    @Binding var hovered: Int?

    @State private var grown = false

    var body: some View {
        let maxValue = max(values.max() ?? 0, 1)
        VStack(spacing: 8) {
            HStack(alignment: .bottom, spacing: values.count > 12 ? 3 : 6) {
                ForEach(values.indices, id: \.self) { i in
                    bar(i, maxValue: maxValue)
                }
            }
            HStack(spacing: 4) {
                ForEach(labels.indices, id: \.self) { i in
                    Text(labels[i])
                        .font(.app(11))
                        .foregroundStyle(Palette.text3)
                        .frame(maxWidth: .infinity, alignment: labels.count == values.count ? .center : .leading)
                }
            }
        }
        .onAppear { grown = true }
    }

    private func bar(_ i: Int, maxValue: Int) -> some View {
        let barHeight: CGFloat = values[i] > 0 ? max(4, CGFloat(values[i]) / CGFloat(maxValue) * height) : 0
        let isFuture = future.map { i >= $0 } ?? false
        return ZStack(alignment: .bottom) {
            Capsule().fill(Palette.silver.opacity(isFuture ? 0.04 : 0.09))
            Capsule()
                .fill(color(i))
                .frame(height: grown ? barHeight : 0)
                .animation(.smooth(duration: 0.4).delay(Double(i) * 0.008), value: grown)
        }
        .frame(height: height)
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .onHover { h in
            withAnimation(Motion.quick) {
                if h { hovered = i } else if hovered == i { hovered = nil }
            }
        }
    }

    private func color(_ i: Int) -> AnyShapeStyle {
        if hovered == i { return AnyShapeStyle(Color.white) }
        if i == current { return AnyShapeStyle(Palette.polished) }
        return AnyShapeStyle(LinearGradient(colors: [Palette.accent, Palette.accent.opacity(0.35)], startPoint: .top, endPoint: .bottom))
    }
}

/// A gentle shower of silver flakes each time `trigger` changes.
struct ConfettiView: View {
    let trigger: Int

    private struct Piece {
        let vx: Double, vy: Double, spin: Double, size: CGSize, color: Color, round: Bool
    }

    @State private var start: Date?
    @State private var pieces: [Piece] = []
    @Environment(\.reduceMotion) private var reduceMotion
    private let lifetime = 2.4

    var body: some View {
        TimelineView(.animation(minimumInterval: nil, paused: start == nil)) { context in
            Canvas { ctx, size in
                guard let start else { return }
                let t = context.date.timeIntervalSince(start)
                guard t < lifetime else { return }
                for p in pieces {
                    let x = size.width / 2 + p.vx * t
                    let y = 50 + p.vy * t + 0.5 * 320 * t * t
                    var piece = ctx
                    // Fade in quickly, then out slowly.
                    piece.opacity = min(t / 0.2, 1) * (1 - t / lifetime)
                    piece.translateBy(x: x, y: y)
                    piece.rotate(by: .radians(p.spin * t))
                    let rect = CGRect(origin: CGPoint(x: -p.size.width / 2, y: -p.size.height / 2), size: p.size)
                    piece.fill(p.round ? Path(ellipseIn: rect) : Path(rect), with: .color(p.color))
                }
            }
        }
        .allowsHitTesting(false)
        .onChange(of: trigger) { _, _ in burst() }
    }

    private func burst() {
        guard !reduceMotion else { return }
        pieces = (0..<30).map { _ in
            let angle = Double.random(in: -Double.pi * 0.9 ... -Double.pi * 0.1)
            let speed = Double.random(in: 90...220)
            return Piece(
                vx: cos(angle) * speed,
                vy: sin(angle) * speed,
                spin: Double.random(in: -4...4),
                size: CGSize(width: Double.random(in: 3...6), height: Double.random(in: 2...4)),
                color: Palette.confetti.randomElement()!,
                round: Bool.random()
            )
        }
        start = Date()
        Task {
            try? await Task.sleep(for: .seconds(lifetime))
            start = nil
        }
    }
}

// MARK: - Menu bar

enum MenuBarIcon {
    /// Ring that fills with the session limit. `dot` adds a centre dot while Claude is working.
    static func ring(fraction: Double, dot: Bool = false) -> NSImage {
        draw { center, radius in
            stroke(arcFrom: 90, sweep: 360, center: center, radius: radius, alpha: 0.3)
            let f = min(max(fraction, 0), 1)
            if f > 0 { stroke(arcFrom: 90, sweep: 360 * f, center: center, radius: radius, alpha: 1) }
            if dot {
                NSColor.black.setFill()
                NSBezierPath(ovalIn: NSRect(x: center.x - 2, y: center.y - 2, width: 4, height: 4)).fill()
            }
        }
    }

    static func done() -> NSImage {
        let image = NSImage(systemSymbolName: "checkmark.circle.fill", accessibilityDescription: "Done")!
        image.isTemplate = true
        return image
    }

    private static func draw(_ body: @escaping (NSPoint, CGFloat) -> Void) -> NSImage {
        let image = NSImage(size: NSSize(width: 16, height: 16), flipped: false) { _ in
            body(NSPoint(x: 8, y: 8), 6.25)
            return true
        }
        image.isTemplate = true
        return image
    }

    private static func stroke(arcFrom start: Double, sweep: Double, center: NSPoint, radius: CGFloat, alpha: CGFloat) {
        let path = NSBezierPath()
        path.appendArc(withCenter: center, radius: radius,
                       startAngle: CGFloat(start), endAngle: CGFloat(start - sweep), clockwise: true)
        path.lineWidth = 2
        path.lineCapStyle = .round
        NSColor.black.withAlphaComponent(alpha).setStroke()
        path.stroke()
    }
}
