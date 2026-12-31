import AppKit
import Combine

/// The Pomodoro clock. It keeps an end date rather than counting down, so it stays right through sleep,
/// and it saves itself to UserDefaults so a restart picks up where it left off.
@MainActor
final class PomodoroTimer: ObservableObject {
    enum Phase: String {
        case focus, shortBreak, longBreak
        var isBreak: Bool { self != .focus }
    }

    enum Event { case focusDone, breakDone, countdownDone }

    /// Pomodoro: focus and breaks in cycles. Countdown: one plain timer, no break.
    enum Mode: String { case pomodoro, countdown }

    /// Ready-made lengths, in minutes.
    struct Preset: Equatable, Identifiable {
        let focus: Int
        let shortBreak: Int
        var id: String { "\(focus)/\(shortBreak)" }
        static let classic = Preset(focus: 25, shortBreak: 5)
        static let long = Preset(focus: 50, shortBreak: 10)
        static let extended = Preset(focus: 90, shortBreak: 15)
    }

    /// Allowed focus lengths and session counts in the setup.
    static let focusRange = 1...180
    static let breakRange = 1...60
    static let longBreakRange = 1...60
    static let sessionsRange = 1...12
    /// The task of the phase that just ended, for its pop and notification.
    @Published private(set) var lastFinishedTask = ""

    @Published private(set) var phase: Phase = .focus
    /// When the running phase ends; nil while stopped or paused.
    @Published private(set) var endDate: Date?
    /// Time left in a paused phase.
    @Published private(set) var pausedRemaining: TimeInterval?
    /// Full length of the phase as it is running now (grows with +5 min).
    @Published private(set) var phaseLength: TimeInterval = 25 * 60
    /// Focus sessions finished in the current cycle (the lit ember dots).
    @Published private(set) var completedInCycle = 0
    @Published private(set) var todaySessions = 0
    @Published private(set) var todayMinutes = 0

    @Published var focusMinutes: Int { didSet { defaults.set(focusMinutes, forKey: Keys.focus) } }
    @Published var shortBreakMinutes: Int { didSet { defaults.set(shortBreakMinutes, forKey: Keys.shortBreak) } }
    @Published var longBreakMinutes: Int { didSet { defaults.set(longBreakMinutes, forKey: Keys.longBreak) } }
    /// Focus sessions per cycle; the cycle ends with a long break.
    @Published var sessionsTarget: Int { didSet { defaults.set(sessionsTarget, forKey: Keys.sessions) } }
    /// What this focus is for (optional), shown while running.
    @Published var task: String { didSet { defaults.set(task, forKey: Keys.task) } }

    /// Fires when a phase runs out (not when it is skipped).
    let events = PassthroughSubject<Event, Never>()
    /// Fires when a phase starts or resumes.
    let starts = PassthroughSubject<Phase, Never>()

    private let defaults: UserDefaults
    private var timer: Timer?
    private var wakeObserver: Any?

    enum Keys {
        static let focus = "pomodoro.focusMinutes"
        static let shortBreak = "pomodoro.shortBreakMinutes"
        static let longBreak = "pomodoro.longBreakMinutes"
        static let sessions = "pomodoro.sessions"
        static let task = "pomodoro.task"
        static let phaseLength = "pomodoro.phaseLength"
        static let sound = "pomodoro.sound"
        static let haptic = "pomodoro.haptic"
        static let musicSync = "pomodoro.musicSync"
        static let mode = "pomodoro.mode"
        static let phase = "pomodoro.phase"
        static let endDate = "pomodoro.endDate"
        static let paused = "pomodoro.pausedRemaining"
        static let cycle = "pomodoro.completedInCycle"
        static let statsDay = "pomodoro.statsDay"
        static let statsSessions = "pomodoro.statsSessions"
        static let statsMinutes = "pomodoro.statsMinutes"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [Keys.focus: 25, Keys.shortBreak: 5, Keys.longBreak: 15, Keys.sessions: 4,
                                     Keys.sound: true, Keys.haptic: true, Keys.musicSync: false])
        focusMinutes = defaults.integer(forKey: Keys.focus)
        shortBreakMinutes = defaults.integer(forKey: Keys.shortBreak)
        longBreakMinutes = defaults.integer(forKey: Keys.longBreak)
        sessionsTarget = min(max(defaults.integer(forKey: Keys.sessions), Self.sessionsRange.lowerBound), Self.sessionsRange.upperBound)
        task = defaults.string(forKey: Keys.task) ?? ""
        restore()
        // A timer can't fire while the Mac sleeps; check the end date as soon as it wakes.
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
    }

    // MARK: State

    var isRunning: Bool { endDate != nil }
    var isPaused: Bool { pausedRemaining != nil }
    /// Running or paused: the Pomodoro owns the live notch.
    var isActive: Bool { isRunning || isPaused }

    /// The two buttons beside a stopped clock: the lengths set now (what the clock shows), and the usual ones that aren't.
    var quickStarts: (now: Preset, other: Preset) {
        let now = Preset(focus: focusMinutes, shortBreak: shortBreakMinutes)
        return (now, now == .classic ? .long : .classic)
    }

    var preset: Preset? {
        [Preset.classic, .long].first { $0.focus == focusMinutes && $0.shortBreak == shortBreakMinutes }
    }

    func duration(of phase: Phase) -> TimeInterval {
        let minutes = switch phase {
        case .focus: focusMinutes
        case .shortBreak: shortBreakMinutes
        case .longBreak: longBreakMinutes
        }
        return TimeInterval(max(minutes, 1) * 60)
    }

    /// Seconds left in the current phase at `date`.
    func remaining(at date: Date = Date()) -> TimeInterval {
        if let endDate { return max(0, endDate.timeIntervalSince(date)) }
        return pausedRemaining ?? duration(of: phase)
    }

    /// How much of the phase is left, 1 → 0.
    func fractionLeft(at date: Date = Date()) -> Double {
        let length = isActive ? phaseLength : duration(of: phase)
        return min(max(remaining(at: date) / max(length, 1), 0), 1)
    }

    /// The focus session being worked on, 1-based ("Focus 2/4").
    var sessionNumber: Int { min(completedInCycle + 1, sessionsTarget) }

    // MARK: Controls

    /// Starts the current phase, or resumes it when paused.
    func start() {
        if pausedRemaining == nil {
            phaseLength = duration(of: phase)
            if phase == .focus { TaskLog.shared.use(task) }
        }
        let left = pausedRemaining ?? duration(of: phase)
        pausedRemaining = nil
        endDate = Date().addingTimeInterval(left)
        save()
        schedule()
        starts.send(phase)
    }

    func pause() {
        guard let endDate else { return }
        pausedRemaining = max(1, endDate.timeIntervalSinceNow)
        self.endDate = nil
        timer?.invalidate()
        save()
    }

    func toggle() { isRunning ? pause() : start() }

    /// Stops and rewinds the current phase.
    func reset() {
        halt()
        save()
    }

    /// Five more minutes on the running (or paused) phase.
    func addFiveMinutes() { addMinutes(5) }

    /// `minutes` more on the running (or paused) phase.
    func addMinutes(_ minutes: Int) {
        guard isActive else { return }
        let extra = TimeInterval(minutes * 60)
        phaseLength += extra
        if let endDate {
            self.endDate = endDate.addingTimeInterval(extra)
            schedule()
        } else if let pausedRemaining {
            self.pausedRemaining = pausedRemaining + extra
        }
        save()
    }

    /// Counts the part of a focus or timer that ran before it was stopped or skipped.
    private func logElapsed() {
        guard isActive, mode == .countdown || phase == .focus else { return }
        TaskLog.shared.add(minutes: max(0, phaseLength - remaining()) / 60, task: task)
    }

    /// Ends the cycle and goes back to the setup: focus first, no sessions done.
    func stopToSetup() {
        logElapsed()
        halt()
        mode = .pomodoro
        phase = .focus
        completedInCycle = 0
        save()
    }

    /// Moves straight on to the next phase without counting this one, and leaves it ready to start.
    func skip() {
        logElapsed()
        halt()
        phase = phase.isBreak ? .focus : (completedInCycle + 1 >= sessionsTarget ? .longBreak : .shortBreak)
        if phase == .focus, completedInCycle >= sessionsTarget { completedInCycle = 0 }
        save()
    }

    func apply(_ preset: Preset) {
        focusMinutes = preset.focus
        shortBreakMinutes = preset.shortBreak
        if !isActive { save() }
    }

    /// The running (or last) mode.
    @Published private(set) var mode: Mode = .pomodoro

    /// Starts a Pomodoro cycle with `preset` from its first focus.
    func startPomodoro(_ preset: Preset) {
        stopToSetup()
        mode = .pomodoro
        apply(preset)
        start()
    }

    /// Starts a plain countdown of `minutes` (no break afterwards).
    func startCountdown(minutes: Int) { startCountdown(seconds: minutes * 60) }

    /// Starts a plain countdown of `seconds` (no break afterwards).
    func startCountdown(seconds: Int) {
        halt()
        mode = .countdown
        phase = .focus
        TaskLog.shared.use(task)
        phaseLength = TimeInterval(max(seconds, 1))
        endDate = Date().addingTimeInterval(phaseLength)
        save()
        schedule()
    }

    /// Self-test only: puts the clock a few seconds from the end of the phase.
    func runForTesting(phase: Phase, secondsLeft: TimeInterval, paused: Bool = false) {
        halt()
        self.phase = phase
        phaseLength = max(duration(of: phase), secondsLeft)
        if paused { pausedRemaining = secondsLeft } else { endDate = Date().addingTimeInterval(secondsLeft); schedule() }
        save()
    }

    // MARK: Ending a phase

    private func halt() {
        timer?.invalidate()
        timer = nil
        endDate = nil
        pausedRemaining = nil
    }

    private func schedule() {
        timer?.invalidate()
        guard let endDate else { return }
        // One timer at the end, not one a second: the digits redraw themselves on their own schedule.
        let timer = Timer(fire: endDate, interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
        timer.tolerance = 0.05
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// Finishes the phase if its end date has passed.
    private func check() {
        guard let endDate, endDate <= Date() else {
            schedule()
            return
        }
        finish(endedAt: endDate)
    }

    /// Ends the phase that ran out at `endedAt`. A finished focus goes straight into its break, counted from that
    /// moment (so a Mac that slept through the change still shows the right time); if that break is already
    /// over too, it ends as well and the next focus waits to be started.
    private func finish(endedAt: Date) {
        if mode == .countdown {
            // A countdown just ends: no break, no Pomodoro stats, but its time counts for its task.
            TaskLog.shared.add(minutes: phaseLength / 60, task: task)
            lastFinishedTask = task
            halt()
            mode = .pomodoro
            phase = .focus
            save()
            events.send(.countdownDone)
            return
        }
        let finished = phase
        let length = phaseLength
        halt()
        rollDay()
        if finished == .focus {
            TaskLog.shared.add(minutes: length / 60, task: task)
            lastFinishedTask = task
            todaySessions += 1
            todayMinutes += Int((length / 60).rounded())
            completedInCycle = min(completedInCycle + 1, sessionsTarget)
            phase = completedInCycle >= sessionsTarget ? .longBreak : .shortBreak
            let breakEnd = endedAt.addingTimeInterval(duration(of: phase))
            save()
            events.send(.focusDone)
            if breakEnd > Date() {
                phaseLength = duration(of: phase)
                endDate = breakEnd
                save()
                schedule()
                starts.send(phase)
            } else {
                finish(endedAt: breakEnd)
            }
        } else {
            if finished == .longBreak { completedInCycle = 0 }
            phase = .focus
            save()
            events.send(.breakDone)
        }
    }

    /// Starts today's stats afresh on a new day.
    private func rollDay() {
        let today = Self.dayKey(Date())
        if defaults.string(forKey: Keys.statsDay) != today {
            defaults.set(today, forKey: Keys.statsDay)
            todaySessions = 0
            todayMinutes = 0
        }
    }

    private static func dayKey(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    // MARK: Saving

    private func save() {
        defaults.set(mode.rawValue, forKey: Keys.mode)
        defaults.set(phase.rawValue, forKey: Keys.phase)
        defaults.set(endDate?.timeIntervalSince1970, forKey: Keys.endDate)
        defaults.set(pausedRemaining, forKey: Keys.paused)
        defaults.set(completedInCycle, forKey: Keys.cycle)
        defaults.set(phaseLength, forKey: Keys.phaseLength)
        defaults.set(todaySessions, forKey: Keys.statsSessions)
        defaults.set(todayMinutes, forKey: Keys.statsMinutes)
        if defaults.string(forKey: Keys.statsDay) == nil { defaults.set(Self.dayKey(Date()), forKey: Keys.statsDay) }
    }

    /// Picks up the saved clock. A phase that ended while the app was closed is finished now.
    func restore() {
        timer?.invalidate()
        phase = defaults.string(forKey: Keys.phase).flatMap(Phase.init) ?? .focus
        mode = defaults.string(forKey: Keys.mode).flatMap(Mode.init) ?? .pomodoro
        completedInCycle = defaults.integer(forKey: Keys.cycle)
        let end = defaults.object(forKey: Keys.endDate) as? Double
        endDate = end.map(Date.init(timeIntervalSince1970:))
        pausedRemaining = defaults.object(forKey: Keys.paused) as? Double
        phaseLength = defaults.object(forKey: Keys.phaseLength) as? Double ?? duration(of: phase)
        if defaults.string(forKey: Keys.statsDay) == Self.dayKey(Date()) {
            todaySessions = defaults.integer(forKey: Keys.statsSessions)
            todayMinutes = defaults.integer(forKey: Keys.statsMinutes)
        } else {
            todaySessions = 0
            todayMinutes = 0
        }
        if endDate != nil { check() }
    }
}
