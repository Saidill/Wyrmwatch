import AppKit
import Combine
import SwiftUI

/// Pomodoro "Ember": every focus session is an ember the dragon keeps alight. Wins the live notch while running.
@MainActor
final class PomodoroModule: NotchModule {
    let id = "pomodoro"
    let timer: PomodoroTimer
    let pops: AsyncStream<NotchPop>
    private let popSink: AsyncStream<NotchPop>.Continuation
    private var subscriptions: Set<AnyCancellable> = []

    init(timer: PomodoroTimer) {
        self.timer = timer
        (pops, popSink) = AsyncStream.makeStream(of: NotchPop.self)
        timer.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }.store(in: &subscriptions)
        timer.events.sink { [weak self] event in self?.phaseEnded(event) }.store(in: &subscriptions)
    }

    var livePriority: Int? { timer.isActive ? 1 : nil }

    func liveLeading() -> AnyView { AnyView(PomodoroLiveDragon(timer: timer)) }
    func liveTrailing() -> AnyView { AnyView(PomodoroLiveTime(timer: timer)) }
    /// The menu bar popover's Focus card: the compact row, opening the full setup only when asked.
    func expandedCard() -> AnyView? { AnyView(FocusCard(timer: timer)) }
    func setVisible(_ visible: Bool) {}

    /// Sends the pop for a finished phase. Also used by the self-test.
    func pop(_ event: PomodoroTimer.Event) {
        switch event {
        case .focusDone:
            popSink.yield(NotchPop(kind: .pomodoro, duration: 8) { FocusDonePop(timer: self.timer) })
        case .breakDone:
            popSink.yield(NotchPop(kind: .pomodoro, duration: 8) { BreakDonePop(timer: self.timer) })
        case .countdownDone:
            let label = timer.lastFinishedTask
            popSink.yield(NotchPop(kind: .pomodoro, duration: 8) { TimesUpPop(label: label) })
        }
    }

    /// "Focus done · Revise chapter 3", or just "Focus done" without a task.
    static func titled(_ head: String, _ task: String) -> String {
        let name = task.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? head : "\(head) · \(name)"
    }

    private func phaseEnded(_ event: PomodoroTimer.Event) {
        let defaults = UserDefaults.standard
        if defaults.bool(forKey: PomodoroTimer.Keys.haptic) {
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        }
        // A short alarm, so the end of a phase is noticed even when looking elsewhere.
        if defaults.bool(forKey: PomodoroTimer.Keys.sound) { Notifier.shared.playAlarm() }
        if DisplayModeController.shared.isNotch {
            pop(event)
        } else {
            switch event {
            case .focusDone: Notifier.shared.notify(title: Self.titled("Focus done", timer.lastFinishedTask), body: "Your break has started.")
            case .breakDone: Notifier.shared.notify(title: "Break over", body: "Ready to focus again?")
            case .countdownDone: Notifier.shared.notify(title: Self.titled("Time's up", timer.lastFinishedTask), body: "Your timer has finished.")
            }
        }
    }
}

// MARK: - Live

/// Left of the camera: the dragon keeping watch while focusing, coiled asleep while resting.
private struct PomodoroLiveDragon: View {
    @ObservedObject var timer: PomodoroTimer
    @ObservedObject var sessions = AppModels.sessions

    var body: some View {
        WyrmSlot(state: WyrmState.current(sessions: sessions, idleFor: 0), size: 24)
            .opacity(timer.isPaused ? 0.6 : 1)
    }
}

/// Right of the camera: time left, taking turns every 4 s with the task name when there is one.
/// One timeline (once a second, on the second) drives the ring, the digits and the turns; nesting a second
/// timeline for the turns cost about 1% CPU.
private struct PomodoroLiveTime: View {
    @ObservedObject var timer: PomodoroTimer

    var body: some View {
        Group {
            if let end = timer.endDate {
                TimelineView(.periodic(from: end.addingTimeInterval(-100_000), by: 1)) { context in
                    content(at: context.date)
                }
            } else {
                content(at: Date())
            }
        }
        .opacity(timer.isPaused ? 0.6 : 1)
    }

    private var task: String { timer.task.trimmingCharacters(in: .whitespacesAndNewlines) }

    @ViewBuilder private func content(at date: Date) -> some View {
        let showName = timer.isRunning && timer.phase == .focus && !task.isEmpty
            && Int(date.timeIntervalSinceReferenceDate.rounded()) / 4 % 2 == 1
        ZStack {
            if showName {
                Text(task)
                    .font(.app(11))
                    .foregroundStyle(Palette.silverBright)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(spacing: 4) {
                    MiniDial(value: 1 - timer.fractionLeft(at: date))
                    Text(PomodoroDigits.format(Int(timer.remaining(at: date).rounded(.up))))
                        .font(.app(11))
                        .monospacedDigit()
                        .foregroundStyle(Palette.silverBright)
                        .fixedSize()
                }
            }
        }
    }
}

// MARK: - Pops

private struct PopButton: View {
    let title: String
    var primary = true
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.app(11, .semibold))
                .foregroundStyle(primary ? Palette.onIce : Palette.text)
                .lineLimit(1)
                .padding(.horizontal, 12)
                .frame(height: 28)
                .background { if primary { PolishedPlate(radius: 14, hovering: hovering) } else { ControlPlate(radius: 14, on: hovering) } }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(Motion.quick) { hovering = h } }
    }
}

/// Focus is over and the break is already counting down: the dragon breathes fire, one more session dot lights up.
private struct FocusDonePop: View {
    @ObservedObject var timer: PomodoroTimer
    @State private var lit = 0

    var body: some View {
        HStack(spacing: 4) {
            PopIcon(systemName: "checkmark")
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("Focus done").songTitle().fixedSize()
                    Text(timer.lastFinishedTask).cardLabel()
                }
                HStack(spacing: 4) {
                    Text(timer.phase == .longBreak ? "Long break" : "Break").cardLabel()
                    PomodoroDigits(timer: timer, size: 11, color: Palette.silverBright)
                        .fixedSize()
                    EmberDots(lit: lit, total: timer.sessionsTarget, size: 5)
                        .padding(.leading, 6)
                }
            }
            .onHide()
            Spacer(minLength: 6)
            PopButton(title: "Skip break", primary: false) {
                timer.skip()
                NotchWindowController.shared.dismissPop()
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { NotchWindowController.shared.expand() }
        .onAppear {
            // The dots appear as they were, then the new one lights up.
            lit = max(timer.completedInCycle - 1, 0)
            withAnimation(Motion.popIn.delay(0.35)) { lit = timer.completedInCycle }
        }
    }
}

/// The break is over: the dragon wakes up and asks to go again.
private struct BreakDonePop: View {
    @ObservedObject var timer: PomodoroTimer
    @State private var awake = false

    var body: some View {
        HStack(spacing: 4) {
            PopIcon(systemName: "timer")
            PopText(title: "Break over", context: "Next: focus \(timer.sessionNumber)/\(timer.sessionsTarget)")
            Spacer(minLength: 6)
            PopButton(title: "Focus") {
                timer.start()
                NotchWindowController.shared.dismissPop()
            }
            PopButton(title: "Later", primary: false) { NotchWindowController.shared.dismissPop() }
        }
        .contentShape(Rectangle())
        .onTapGesture { NotchWindowController.shared.expand() }
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { withAnimation(Motion.smooth) { awake = true } }
        }
    }
}


/// Focus in the menu bar popover: one compact row, so the popover never outgrows the screen.
private struct FocusCard: View {
    @ObservedObject var timer: PomodoroTimer

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(timer.isActive ? (timer.phase.isBreak ? "Break" : "Focus \(timer.sessionNumber)/\(timer.sessionsTarget)") : "Focus")
                    .cardLabel()
                PomodoroDigits(timer: timer, size: 28, weight: .semibold, color: Palette.text)
                    .tracking(-1)
                    .opacity(timer.isPaused ? 0.6 : 1)
            }
            Spacer(minLength: 6)
            if timer.isActive {
                CardButton(systemName: timer.isPaused ? "play.fill" : "pause.fill", active: true) { timer.toggle() }
                    .frame(width: 44)
                CardButton(systemName: "stop.fill") { timer.stopToSetup() }
                    .frame(width: 44)
            } else {
                let start = timer.quickStarts
                PresetButton(title: start.now.id, main: true) { timer.startPomodoro(start.now) }.frame(width: 64)
                PresetButton(title: start.other.id) { timer.startPomodoro(start.other) }.frame(width: 64)
            }
        }
        .card()
    }
}

/// What a pop says: a title, and what it was about (nothing when empty).
private struct PopText: View {
    let title: String
    let context: String

    var body: some View {
        let context = context.trimmingCharacters(in: .whitespacesAndNewlines)
        VStack(alignment: .leading, spacing: 2) {
            Text(title).songTitle()
            if !context.isEmpty { Text(context).cardLabel() }
        }
        .onHide()
    }
}

/// The icon at the start of a pop: a symbol on a small dial.
struct PopIcon: View {
    let systemName: String

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(Palette.ice)
            .frame(width: 40, height: 40)
            .background(Well())
            .padding(.trailing, 8)
    }
}

/// A timer has finished.
private struct TimesUpPop: View {
    let label: String

    var body: some View {
        HStack(spacing: 4) {
            PopIcon(systemName: "timer")
            PopText(title: "Time's up", context: label)
            Spacer(minLength: 6)
            PopButton(title: "OK", primary: false) { NotchWindowController.shared.dismissPop() }
        }
        .contentShape(Rectangle())
        .onTapGesture { NotchWindowController.shared.expand() }
    }
}
