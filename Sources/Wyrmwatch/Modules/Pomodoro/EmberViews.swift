import SwiftUI

/// Colour of the Pomodoro's fire: the dragon's blue flame while focusing, a paler cyan while resting.
func emberColor(_ phase: PomodoroTimer.Phase) -> Color {
    phase.isBreak ? Palette.silverBright : Palette.silver
}

/// Time left as "24:59". Changes once a second, rolling digits; in the last 10 seconds it turns bright
/// and swells a touch on each tick. Nothing redraws while paused.
struct PomodoroDigits: View {
    /// "4:05", or "1:04:05" from an hour up.
    static func format(_ seconds: Int) -> String {
        seconds >= 3600
            ? String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
            : String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    @ObservedObject var timer: PomodoroTimer
    var size: CGFloat = 11
    var weight: Font.Weight = .regular
    var color: Color = Palette.text2
    /// Roll the digits on each tick (off in the live notch, where it's too small to see and costs a redraw).
    var rolling = true
    @Environment(\.reduceMotion) private var reduceMotion

    var body: some View {
        if let end = timer.endDate {
            // Ticks line up with the end date, so the digits change exactly on each second.
            TimelineView(.periodic(from: end.addingTimeInterval(-100_000), by: 1)) { context in
                label(timer.remaining(at: context.date))
            }
        } else {
            label(timer.remaining())
        }
    }

    private func label(_ remaining: TimeInterval) -> some View {
        let seconds = Int(remaining.rounded(.up))
        let final = timer.isRunning && seconds <= 10
        return Text(Self.format(seconds))
            .font(.app(size, weight))
            .monospacedDigit()
            .foregroundStyle(final ? Palette.text : color)
            .contentTransition(rolling ? .numericText(countsDown: true) : .identity)
            .animation(rolling ? Motion.smooth : nil, value: seconds)
            .keyframeAnimator(initialValue: 1.0, trigger: final && rolling && !reduceMotion ? seconds : 0) { view, scale in
                view.scaleEffect(scale)
            } keyframes: { _ in
                CubicKeyframe(1.06, duration: 0.15)
                CubicKeyframe(1.0, duration: 0.3)
            }
    }
}

/// One ember dot per focus session of the cycle; lit ones are done. The newest one pops in when lit.
struct EmberDots: View {
    let lit: Int
    var total: Int = 4
    var size: CGFloat = 6

    var body: some View {
        HStack(spacing: size * 0.9) {
            ForEach(0..<max(total, 1), id: \.self) { i in
                Circle()
                    .fill(i < lit ? Palette.ice : Palette.unlit)
                    .shadow(color: i < lit ? Palette.accent : .clear, radius: 3)
                    .frame(width: size, height: size)
                    .scaleEffect(i < lit ? 1 : 0.8)
                    .animation(Motion.popIn, value: lit)
            }
        }
    }
}
