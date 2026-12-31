import AppKit
import SwiftUI

/// The Focus page: the timer's dial, with its controls on its face. Left: the task (its field and recent names, or the
/// running one's name) and today's tasks. Right: Pomodoro | Timer and the lengths to start.
struct FocusPage: View {
    @ObservedObject var timer: PomodoroTimer
    @ObservedObject var log = TaskLog.shared
    /// The mode shown in the setup, kept between openings.
    @AppStorage("focus.pageMode") private var mode: PomodoroTimer.Mode = .pomodoro
    @State private var custom = false
    /// The Timer's chosen length, kept between launches.
    @AppStorage("timer.seconds") private var timerSeconds = 600

    var body: some View {
        DialPage(top: 12) {
            VStack(alignment: .leading, spacing: 8) {
                if timer.isActive {
                    RunningTask(timer: timer).probe("focus.task")
                } else {
                    TaskField(task: $timer.task, recent: log.recent, onSubmit: startChosen).probe("focus.task")
                }
                TodayCard(log: log).probe("focus.today")
            }
        } middle: {
            dial.probe("focus.dial")
        } right: {
            VStack(spacing: 8) {
                ModeSwitch(selection: $mode).probe("focus.mode")
                if mode == .pomodoro { pomodoroPresets } else { timerPresets }
            }
        }
        .onAppear { mode = timer.isActive ? timer.mode : mode }
        .onChange(of: timer.mode) { _, next in if timer.isActive { mode = next } }
    }

    // MARK: Dial

    private var dial: some View {
        TimerDial(timer: timer, diameter: PageSize.dial) {
            VStack(spacing: 2) {
                Text(timer.isActive ? timer.caption + (timer.isPaused ? " · paused" : "") : mode == .pomodoro ? "Focus" : "Timer")
                    .cardLabel()
                Group {
                    if !timer.isActive, mode == .countdown {
                        // Not started yet: the length chosen for the Timer, not the Pomodoro's.
                        Text(PomodoroDigits.format(timerSeconds))
                            .font(.app(38, .semibold))
                            .monospacedDigit()
                            .foregroundStyle(Palette.text)
                            .contentTransition(.numericText())
                            .animation(Motion.quick, value: timerSeconds)
                    } else {
                        PomodoroDigits(timer: timer, size: 38, weight: .semibold, color: Palette.text)
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(width: 132)
                if mode == .pomodoro {
                    EmberDots(lit: timer.completedInCycle, total: timer.sessionsTarget, size: 5)
                        .frame(height: 6)
                }
                HStack(spacing: 8) {
                    if timer.isActive {
                        RoundButton(systemName: timer.isPaused ? "play.fill" : "pause.fill", diameter: 32, main: true,
                                    help: timer.isPaused ? "Resume" : "Pause") { timer.toggle() }
                        RoundButton(systemName: "stop.fill", diameter: 32, help: "Stop") { timer.stopToSetup() }
                    } else {
                        CardButton(systemName: "play.fill", title: "Start", active: true) { startChosen() }.frame(width: 80)
                    }
                }
                .padding(.top, 8)
            }
            .offset(y: 4)
        }
    }

    private func startChosen() {
        if mode == .countdown { timer.startCountdown(seconds: timerSeconds) } else { timer.start() }
    }

    // MARK: Pomodoro

    private var pomodoroPresets: some View {
        VStack(spacing: 8) {
            Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                GridRow {
                    PresetButton(title: "25/5", selected: running(.classic)) { timer.startPomodoro(.classic) }
                    PresetButton(title: "50/10", selected: running(.long)) { timer.startPomodoro(.long) }
                }
                GridRow {
                    PresetButton(title: "90/15", selected: running(.extended)) { timer.startPomodoro(.extended) }
                    PresetButton(title: "Custom", selected: custom) { withAnimation(Motion.quick) { custom.toggle() } }
                }
            }
            .probe("focus.presets")
            if timer.isActive, !custom {
                more
            } else if custom {
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow {
                        MinuteStepper(label: "Focus", value: $timer.focusMinutes, range: PomodoroTimer.focusRange, step: 5)
                        MinuteStepper(label: "Break", value: $timer.shortBreakMinutes, range: PomodoroTimer.breakRange, step: 1)
                    }
                    GridRow {
                        MinuteStepper(label: "Long", value: $timer.longBreakMinutes, range: PomodoroTimer.longBreakRange, step: 5)
                        MinuteStepper(label: "Rounds", value: $timer.sessionsTarget, range: PomodoroTimer.sessionsRange, step: 1)
                    }
                }
                .transition(.opacity.combined(with: .offset(y: -4)))
                .probe("focus.custom")
            }
        }
    }

    /// While something runs: a bit more time.
    private var more: some View {
        HStack(spacing: 6) {
            PresetButton(title: "+1 min", size: 11, height: 26) { timer.addMinutes(1) }
            PresetButton(title: "+5 min", size: 11, height: 26) { timer.addMinutes(5) }
        }
        .probe("focus.more")
    }

    private func running(_ preset: PomodoroTimer.Preset) -> Bool {
        timer.isActive && timer.mode == .pomodoro && timer.preset == preset
    }

    // MARK: Timer

    private var timerPresets: some View {
        VStack(spacing: 8) {
            Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                ForEach([[5, 10], [15, 30]], id: \.self) { row in
                    GridRow {
                        ForEach(row, id: \.self) { minutes in
                            PresetButton(title: "\(minutes) min", selected: runningTimer(minutes * 60)) {
                                timerSeconds = minutes * 60
                                timer.startCountdown(seconds: timerSeconds)
                            }
                        }
                    }
                }
            }
            .probe("focus.presets")
            if timer.isActive {
                more
            } else {
                HStack(spacing: 8) {
                    Text("Length").cardLabel()
                    Spacer(minLength: 4)
                    DurationField(seconds: $timerSeconds).probe("focus.duration")
                }
                .padding(.leading, 12)
                .padding(.trailing, 4)
                .frame(height: 30)
                .background(Recess(radius: 15))
                .probe("focus.length")
            }
        }
    }

    private func runningTimer(_ seconds: Int) -> Bool {
        timer.isActive && timer.mode == .countdown && Int(timer.phaseLength.rounded()) == seconds
    }
}

// MARK: - Task name

/// "What are you working on?" with the last names as chips underneath.
private struct TaskField: View {
    @Binding var task: String
    let recent: [String]
    let onSubmit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextField("What are you working on?", text: $task)
                .textFieldStyle(.plain)
                .font(.app(13))
                .foregroundStyle(Palette.text)
                .padding(.horizontal, 12)
                .frame(height: 28)
                .background(Recess(radius: 14))
                .onSubmit(onSubmit)
            // The one in the field already shows there.
            let others = recent.filter { $0 != task }.prefix(2)
            if !others.isEmpty {
                HStack(spacing: 4) {
                    ForEach(others, id: \.self) { name in TaskChip(name: name) { task = name } }
                }
                .probe("focus.recent")
            }
        }
    }
}

/// The running task: its name (click to rename it), or a break's.
private struct RunningTask: View {
    @ObservedObject var timer: PomodoroTimer

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(timer.phase.isBreak ? "Resting" : "Working on").cardLabel()
            if timer.phase.isBreak {
                Text(timer.lastFinishedTask.isEmpty ? "Back in a moment" : timer.lastFinishedTask)
                    .font(.app(16, .semibold))
                    .foregroundStyle(Palette.text)
                    .lineLimit(2)
            } else {
                InlineTaskName(task: $timer.task)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
        .onHide()
    }
}

private struct TaskChip: View {
    let name: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Text(name)
                .font(.app(11))
                .foregroundStyle(hovering ? Palette.text : Palette.text2)
                .lineLimit(1)
                .truncationMode(.tail)
                .padding(.horizontal, 8)
                .frame(height: 20)
                .background(ControlPlate(radius: 10, on: hovering))
                .contentShape(Capsule())
        }
        .buttonStyle(.pressable)
        .onHover { h in withAnimation(Motion.quick) { hovering = h } }
    }
}

/// The running task's name; click it to rename it in place.
private struct InlineTaskName: View {
    @Binding var task: String
    @State private var editing = false
    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        if editing {
            TextField("Task", text: $draft)
                .textFieldStyle(.plain)
                .font(.app(16, .semibold))
                .foregroundStyle(Palette.text)
                .focused($focused)
                .onSubmit(commit)
                .onChange(of: focused) { _, now in if !now { commit() } }
                .onAppear { focused = true }
        } else {
            Text(task.isEmpty ? "Name this task" : task)
                .font(.app(16, .semibold))
                .foregroundStyle(task.isEmpty ? Palette.text3 : Palette.text)
                .lineLimit(2)
                .truncationMode(.tail)
                .contentShape(Rectangle())
                .onTapGesture {
                    draft = task
                    editing = true
                }
                .help("Rename this task")
        }
    }

    private func commit() {
        guard editing else { return }
        task = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        TaskLog.shared.use(task)
        editing = false
    }
}

// MARK: - Today

/// What was worked on today: each task with its minutes, longest first.
private struct TodayCard: View {
    @ObservedObject var log: TaskLog

    var body: some View {
        let rows = log.today
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Today").cardLabel()
                Spacer(minLength: 4)
                Text(Self.minutes(rows.reduce(0) { $0 + $1.minutes }))
                    .font(.app(11, .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Palette.ice)
            }
            if rows.isEmpty {
                Text("Nothing yet")
                    .font(.app(13))
                    .foregroundStyle(Palette.text3)
            } else {
                ForEach(rows.prefix(3), id: \.task) { row in
                    HStack(spacing: 8) {
                        Text(row.task)
                            .font(.app(13))
                            .foregroundStyle(row.task == TaskLog.untitled ? Palette.text2 : Palette.text)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer(minLength: 4)
                        Text(Self.minutes(row.minutes))
                            .font(.app(13))
                            .monospacedDigit()
                            .foregroundStyle(Palette.text2)
                    }
                }
            }
        }
        .card()
    }

    static func minutes(_ total: Int) -> String {
        total >= 60 ? "\(total / 60)h \(total % 60)m" : "\(total)m"
    }
}

// MARK: - Controls

/// Pomodoro | Timer.
private struct ModeSwitch: View {
    @Binding var selection: PomodoroTimer.Mode
    @Namespace private var glide

    var body: some View {
        HStack(spacing: 0) {
            ForEach([PomodoroTimer.Mode.pomodoro, .countdown], id: \.self) { mode in
                Button { withAnimation(Motion.quick) { selection = mode } } label: {
                    Text(mode == .pomodoro ? "Pomodoro" : "Timer")
                        .font(.app(13, selection == mode ? .semibold : .regular))
                        .foregroundStyle(selection == mode ? Palette.ice : Palette.text2)
                        .frame(maxWidth: .infinity, minHeight: 24)
                        .background {
                            if selection == mode {
                                ControlPlate(radius: 12, on: true).matchedGeometryEffect(id: "mode", in: glide)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.pressable)
            }
        }
        .padding(2)
        .background(Recess(radius: 14))
    }
}

/// A free length as h : m : s. Type in a field, or scroll over it to change it.
private struct DurationField: View {
    @Binding var seconds: Int

    var body: some View {
        HStack(spacing: 0) {
            DurationPart(value: part(3600, 24), range: 0...23) { set(hours: $0) }
            colon
            DurationPart(value: part(60, 60), range: 0...59) { set(minutes: $0) }
            colon
            DurationPart(value: part(1, 60), range: 0...59) { set(seconds: $0) }
        }
        .padding(.horizontal, 4)
        .frame(height: 28)
        .help("Type a length, or scroll over a number")
    }

    private var colon: some View {
        Text(":").font(.app(13, .semibold)).foregroundStyle(Palette.silver).fixedSize()
    }

    private func part(_ unit: Int, _ modulo: Int) -> Int { seconds / unit % modulo }

    private func set(hours: Int? = nil, minutes: Int? = nil, seconds s: Int? = nil) {
        let h = hours ?? part(3600, 24), m = minutes ?? part(60, 60), sec = s ?? part(1, 60)
        seconds = max(1, h * 3600 + m * 60 + sec)
    }
}

/// One number of the duration: shows "05"; scrolling steps it, clicking types it.
private struct DurationPart: View {
    let value: Int
    let range: ClosedRange<Int>
    let onChange: (Int) -> Void
    @State private var editing = false
    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        ZStack {
            if editing {
                TextField("", text: $draft)
                    .textFieldStyle(.plain)
                    .multilineTextAlignment(.center)
                    .focused($focused)
                    .onSubmit(commit)
                    .onChange(of: focused) { _, now in if !now { commit() } }
                    .onAppear { focused = true }
            } else {
                Text(String(format: "%02d", value))
                    .contentTransition(.numericText())
                    .animation(Motion.quick, value: value)
                    .overlay(ScrollCatcher(onStep: step, onClick: begin))
            }
        }
        .font(.app(13, .semibold))
        .monospacedDigit()
        .foregroundStyle(Palette.text)
        .frame(width: 28)
    }

    private func step(_ delta: Int) {
        onChange(min(range.upperBound, max(range.lowerBound, value + delta)))
    }

    private func begin() {
        draft = String(value)
        editing = true
    }

    private func commit() {
        guard editing else { return }
        if let typed = Int(draft.filter(\.isNumber)) { onChange(min(range.upperBound, max(range.lowerBound, typed))) }
        editing = false
    }
}

/// Turns scroll-wheel movement over a view into ±1 steps (scrolling up adds), and a click into `onClick`.
private struct ScrollCatcher: NSViewRepresentable {
    let onStep: (Int) -> Void
    let onClick: () -> Void

    func makeNSView(context: Context) -> CatcherView { CatcherView() }

    func updateNSView(_ view: CatcherView, context: Context) {
        view.onStep = onStep
        view.onClick = onClick
    }

    final class CatcherView: NSView {
        var onStep: (Int) -> Void = { _ in }
        var onClick: () -> Void = {}
        private var pending: CGFloat = 0

        override func scrollWheel(with event: NSEvent) {
            // Trackpads send many small deltas; a step every 6 points feels like one notch of a wheel.
            pending += event.hasPreciseScrollingDeltas ? event.scrollingDeltaY / 6 : event.scrollingDeltaY
            let steps = Int(pending)
            guard steps != 0 else { return }
            pending -= CGFloat(steps)
            onStep(event.isDirectionInvertedFromDevice ? -steps : steps)
        }

        override func mouseDown(with event: NSEvent) { onClick() }
    }
}

/// "Focus" over [−] 25 [+].
struct MinuteStepper: View {
    let label: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    let step: Int

    var body: some View {
        HStack(spacing: 0) {
            button("minus", enabled: value > range.lowerBound) { value = max(range.lowerBound, value - step) }
            HStack(spacing: 3) {
                Text(label).foregroundStyle(Palette.text2)
                Text("\(value)").foregroundStyle(Palette.text).monospacedDigit().contentTransition(.numericText())
            }
            .font(.app(11))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity)
            button("plus", enabled: value < range.upperBound) { value = min(range.upperBound, value + step) }
        }
        .frame(height: 24)
        .background(Recess(radius: 12))
        .animation(Motion.quick, value: value)
    }

    private func button(_ symbol: String, enabled: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(enabled ? Palette.silver : Palette.text3)
                .frame(width: 20, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .disabled(!enabled)
    }
}
