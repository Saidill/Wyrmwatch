import SwiftUI

/// The recess a dial sits in: near-black, the lower half of its rim catching the light like a turned edge.
struct Well: View {
    private static let rays: [Gradient.Stop] = {
        let ray = Palette.silver.opacity(0.10), dark = Palette.silver.opacity(0)
        return [.init(color: dark, location: 0), .init(color: ray, location: 0.13), .init(color: dark, location: 0.28),
                .init(color: dark, location: 0.5), .init(color: ray, location: 0.63), .init(color: dark, location: 0.78),
                .init(color: dark, location: 1)]
    }()

    var body: some View {
        Circle()
            .fill(RadialGradient(colors: [Palette.wellTop, Palette.wellBottom], center: .center, startRadius: 0, endRadius: 96)
                .opacity(0.95))
            // Brushed like a sunburst dial: two faint rays, where the light would lie.
            .overlay(Circle().fill(AngularGradient(stops: Self.rays, center: .center)))
            .overlay(Circle().strokeBorder(Palette.wellRim, lineWidth: 1))
            .shadow(color: .black.opacity(0.8), radius: 6)
    }
}

/// The scale round a dial: fine ticks, lit up to `value` like a comet's tail (blue, ice at the hand), and the hand. An optional
/// second value runs as a thin arc inside it. A full turn starts at 12 o'clock; a shorter sweep opens at 6.
struct TickRing: View, Animatable {
    var value: Double
    var inner: Double?
    var ticks = 48
    /// Every how many ticks a longer one.
    var major = 12
    var sweep = 270.0
    var warn = false
    var dimmed = false

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(value, inner ?? 0) }
        set {
            value = newValue.first
            if inner != nil { inner = newValue.second }
        }
    }

    var body: some View {
        Canvas { context, size in draw(context, size) }
            .opacity(dimmed ? 0.55 : 1)
            .accessibilityHidden(true)
    }

    private func draw(_ context: GraphicsContext, _ size: CGSize) {
        let centre = CGPoint(x: size.width / 2, y: size.height / 2)
        let radius = Double(min(size.width, size.height)) / 2 - 5
        let whole = sweep >= 360
        let start = whole ? -90.0 : 90 + (360 - sweep) / 2
        let filled = min(max(value, 0), 1)
        func point(_ t: Double, _ r: Double) -> CGPoint {
            let a = (start + sweep * t) * .pi / 180
            return CGPoint(x: Double(centre.x) + cos(a) * r, y: Double(centre.y) + sin(a) * r)
        }
        func line(_ t: Double, _ from: Double, _ to: Double) -> Path {
            Path { $0.move(to: point(t, from)); $0.addLine(to: point(t, to)) }
        }
        var glowing = context
        glowing.addFilter(.shadow(color: (warn ? Palette.warn : Palette.accent).opacity(0.75), radius: 2.5))
        for i in 0..<(whole ? ticks : ticks + 1) {
            let t = Double(i) / Double(ticks), long = i % major == 0
            let path = line(t, radius, radius - (long ? 8 : 6))
            if filled > 0, t <= filled + 0.0005 {
                // Brightest right behind the hand.
                let near = t / max(filled, 0.001)
                glowing.stroke(path, with: .color((warn ? Palette.warn : Palette.heat(near)).opacity(0.65 + 0.35 * near)),
                               style: StrokeStyle(lineWidth: 1.75, lineCap: .round))
            } else {
                context.stroke(path, with: .color(Palette.silver.opacity(long ? 0.34 : 0.17)),
                               style: StrokeStyle(lineWidth: 1.25, lineCap: .round))
            }
        }
        if let inner {
            let r = radius - 13
            func arc(_ to: Double) -> Path {
                Path { $0.addArc(center: centre, radius: r, startAngle: .degrees(start), endAngle: .degrees(start + sweep * to), clockwise: false) }
            }
            context.stroke(arc(1), with: .color(Palette.silver.opacity(0.13)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
            if inner > 0 {
                context.stroke(arc(min(inner, 1)), with: .color(Palette.silver.opacity(0.8)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
            }
        }
        var hand = context
        hand.addFilter(.shadow(color: warn ? Palette.warn : Palette.accent, radius: 4))
        hand.stroke(line(filled, radius + 1.5, radius - 12), with: .color(.white), style: StrokeStyle(lineWidth: 2, lineCap: .round))
    }
}

/// A sub-dial: a well, its scale, and whatever its face says. The hand sweeps up from zero when the dial appears and
/// glides when the value jumps; the small steps of a running clock just happen.
struct Dial<Face: View>: View {
    let value: Double
    var inner: Double?
    let diameter: CGFloat
    var ticks = 48
    var major = 12
    var sweep = 270.0
    var warn = false
    var dimmed = false
    @ViewBuilder var face: Face
    @State private var shown = 0.0
    @State private var shownInner = 0.0
    @Environment(\.reduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Well()
            TickRing(value: shown, inner: inner == nil ? nil : shownInner, ticks: ticks, major: major, sweep: sweep,
                     warn: warn, dimmed: dimmed)
            face
        }
        .frame(width: diameter, height: diameter)
        .onAppear { move(Motion.sweep) }
        .onChange(of: value) { old, new in move(abs(new - old) > 0.02 ? Motion.smooth : nil) }
        .onChange(of: inner) { _, _ in move(Motion.smooth) }
        .accessibilityElement(children: .contain)
        .accessibilityValue("\(Int((value * 100).rounded())) percent")
    }

    private func move(_ animation: Animation?) {
        withAnimation(reduceMotion ? nil : animation) {
            shown = value
            shownInner = inner ?? 0
        }
    }
}

/// A dial at the size of a letter, for the live notch: a ring lit up to the value, and the hand.
struct MiniDial: View {
    let value: Double
    var colour = Palette.accent
    static let diameter: CGFloat = 13

    var body: some View {
        let turn = min(max(value, 0), 1)
        ZStack {
            Circle().inset(by: 1.5).stroke(Palette.silver.opacity(0.26), lineWidth: 2)
            Circle().inset(by: 1.5).trim(from: 0, to: turn)
                .stroke(colour, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Capsule().fill(Palette.ice)
                .frame(width: 1.5, height: 5.5)
                .offset(y: 2.75 - Self.diameter / 2)
                .rotationEffect(.degrees(turn * 360))
        }
        .frame(width: Self.diameter, height: Self.diameter)
        .accessibilityHidden(true)
    }
}

/// The timer's dial: 60 ticks for the phase, filled as it runs. Moves once a second, still while paused.
struct TimerDial<Face: View>: View {
    @ObservedObject var timer: PomodoroTimer
    let diameter: CGFloat
    @ViewBuilder var face: Face

    var body: some View {
        if let end = timer.endDate {
            TimelineView(.periodic(from: end.addingTimeInterval(-100_000), by: 1)) { context in
                dial(1 - timer.fractionLeft(at: context.date))
            }
        } else {
            dial(timer.isActive ? 1 - timer.fractionLeft() : 0)
        }
    }

    private func dial(_ done: Double) -> some View {
        Dial(value: done, diameter: diameter, ticks: 60, major: 5, sweep: 360, dimmed: timer.isPaused) { face }
    }
}

/// The album cover as a dial's face, with the song's progress round it. With `seekable`, dragging along the scale
/// moves through the song; `dragged` is where the finger is meanwhile.
struct CoverDial: View {
    @ObservedObject var bridge: MusicBridge
    let diameter: CGFloat
    var coverSpace: Namespace.ID?
    var seekable = false
    var dragged: Binding<Double?> = .constant(nil)
    @Environment(\.animationsPaused) private var paused

    var body: some View {
        let track = bridge.track, duration = max(track?.duration ?? 0, 1)
        TimelineView(.animation(minimumInterval: 1, paused: paused || !bridge.isPlaying || dragged.wrappedValue != nil)) { context in
            let now = dragged.wrappedValue ?? bridge.currentPosition(at: context.date)
            Dial(value: track == nil ? 0 : min(now / duration, 1), diameter: diameter, ticks: 60, major: 15, sweep: 360,
                 dimmed: track == nil) { cover }
        }
        .contentShape(Circle())
        .gesture(seek(duration), including: seekable && track != nil ? .all : .none)
    }

    private var cover: some View {
        let size = diameter - 34
        return Group {
            if let track = bridge.track {
                CoverArt(image: bridge.artwork, id: track.id, size: size, radius: size / 2)
                    .modifier(MatchedCover(space: coverSpace))
            } else {
                // Nothing playing: the last song's cover, asleep.
                CoverArt(image: bridge.lastPlayed == nil ? nil : bridge.lastArtwork, id: bridge.lastPlayed?.id ?? "", size: size, radius: size / 2)
                    .saturation(0.4)
                    .opacity(0.5)
            }
        }
    }

    /// Only a drag that starts on the scale counts, so a click on the cover never jumps the song.
    private func seek(_ duration: Double) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { drag in
                let half = Double(diameter) / 2
                func from(_ p: CGPoint) -> (x: Double, y: Double) { (Double(p.x) - half, Double(p.y) - half) }
                let began = from(drag.startLocation)
                guard hypot(began.x, began.y) > half - 20 else { return }
                let now = from(drag.location)
                var turn = (atan2(now.y, now.x) + .pi / 2) / (2 * .pi)
                if turn < 0 { turn += 1 }
                dragged.wrappedValue = turn * duration
            }
            .onEnded { _ in
                if let to = dragged.wrappedValue { bridge.seek(to: to) }
                dragged.wrappedValue = nil
            }
    }
}
