import Combine
import AppKit
import Darwin

/// Puts the notch in each state for a while and measures the app's own CPU and memory there.
/// Run: scripts/measure-perf.sh (every group of states at once, each in its own copy of the app), or
/// <app>/Contents/MacOS/<exe> --perf <output file> [--only <group>,<group>] for one after another.
@MainActor
enum Perf {
    static var isRequested: Bool { CommandLine.arguments.contains("--perf") }
    /// How often things changed during a measurement: publishers firing, and the notch view redrawing.
    static var counts: [String: Int] = [:]
    static func count(_ name: String) { if isRequested { counts[name, default: 0] += 1 } }
    private static var watchers: Set<AnyCancellable> = []

    static func startIfRequested() {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--perf") else { return }
        let out = URL(fileURLWithPath: args.count > i + 1 ? args[i + 1] : NSTemporaryDirectory() + "notch-perf.txt")
        Task { await run(out) }
    }

    private static var lines: [String] = []

    /// The states, in groups that don't depend on each other.
    private static let groups: [(name: String, run: @MainActor () async -> Void)] = [
        ("closed", {
            let notch = NotchWindowController.shared, registry = notch.model.registry
            registry.onlyForTesting = []
            await measure("closed")
            registry.onlyForTesting = ["pomodoro"]
            AppModels.pomodoro.timer.runForTesting(phase: .focus, secondsLeft: 20 * 60)
            await measure("live: pomodoro")
            await still { await measure("live: pomodoro, still") }
            AppModels.pomodoro.timer.reset()
            registry.onlyForTesting = []
            notch.open()
            await wait(1.5)
            notch.close()
            await measure("closed again")
        }),
        ("live", {
            let notch = NotchWindowController.shared, registry = notch.model.registry
            registry.onlyForTesting = ["claude"]
            await measure(registry.active == nil ? "live: claude (inactive)" : "live: claude")
            registry.onlyForTesting = ["music"]
            play()
            await measure("live: music")
            registry.onlyForTesting = nil
            notch.open()
            await measure("open: music on")
            AppModels.music.bridge.injectForTesting(track: nil, playing: false)
            await measure("open: idle")
        }),
        // Each page on its own, since each draws different things.
        ("pages", {
            NotchWindowController.shared.open()
            play()
            for tab in NotchTab.allCases {
                UserDefaults.standard.set(tab.rawValue, forKey: NotchTab.storageKey)
                await measure("open: \(tab.rawValue) page")
            }
        }),
        ("motion", {
            let notch = NotchWindowController.shared
            notch.open()
            await still { await measure("open, still") }
            // The pointer going round over the open notch, sixty times a second: its light follows.
            let centre = notch.window.map { NSPoint(x: $0.frame.midX, y: $0.frame.maxY - 100) } ?? .zero
            var turn = 0.0
            let hand = Timer.scheduledTimer(withTimeInterval: 1 / 60, repeats: true) { _ in
                MainActor.assumeIsolated {
                    turn += 0.05
                    notch.pointer.send(NSPoint(x: centre.x + cos(turn) * 220, y: centre.y + sin(turn * 1.3) * 60))
                }
            }
            await measure("open, pointer moving")
            hand.invalidate()
        }),
    ]

    private static func wait(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }

    /// With Reduce Motion on, as the app's own setting has it.
    private static func still(_ work: () async -> Void) async {
        UserDefaults.standard.set(true, forKey: MotionPreference.forceKey)
        await work()
        UserDefaults.standard.removeObject(forKey: MotionPreference.forceKey)
    }

    private static func play() {
        AppModels.music.bridge.injectForTesting(
            track: NowPlaying(id: "PERF", title: "Song", artist: "Artist", album: "", duration: 240), playing: true)
    }

    private static func measure(_ name: String) async {
        await wait(2)
        counts = [:]
        let (cpu0, t0, moves0) = (cpuSeconds(), Date(), mouseMoves())
        await wait(10)
        let cpu = (cpuSeconds() - cpu0) / Date().timeIntervalSince(t0) * 100
        lines.append(String(format: "%@ %6.2f %10.1f", name.padding(toLength: 28, withPad: " ", startingAt: 0), cpu, memoryMB()))
        // Someone using the mouse meanwhile costs the app about 1% in every state.
        counts["mouse moves"] = Int(mouseMoves() &- moves0)
        lines.append("    changes: " + counts.filter { $0.value > 0 }.sorted { $0.value > $1.value }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))
    }

    private static func run(_ out: URL) async {
        let notch = NotchWindowController.shared
        let registry = notch.model.registry
        let display = DisplayModeController.shared
        let original = display.setting
        let before = UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "") ?? [:]
        notch.holdOpenForTesting = true
        if display.notchScreen != nil { display.setting = .notch }
        // Let the launch finish first: the dragon's pictures, the hide. (Usage and limits are made up here.)
        await wait(5)

        let sources: [(String, ObservableObjectPublisher)] = [
            ("sessions", AppModels.sessions.objectWillChange), ("usage", AppModels.usage.objectWillChange),
            ("limits", AppModels.limits.objectWillChange), ("pomodoro", AppModels.pomodoro.timer.objectWillChange),
            ("music", AppModels.music.bridge.objectWillChange), ("registry", registry.objectWillChange),
            ("model", notch.model.objectWillChange)]
        for (name, publisher) in sources {
            publisher.sink { _ in MainActor.assumeIsolated { count(name) } }.store(in: &watchers)
        }

        let args = CommandLine.arguments
        let only = args.firstIndex(of: "--only").flatMap { args.count > $0 + 1 ? args[$0 + 1].split(separator: ",").map(String.init) : nil }
        for group in groups where only?.contains(group.name) ?? true { await group.run() }

        // Everything as it was, for a run on the real app's settings.
        let after = UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "") ?? [:]
        for key in after.keys where before[key] == nil { UserDefaults.standard.removeObject(forKey: key) }
        for (key, value) in before { UserDefaults.standard.set(value, forKey: key) }
        display.setting = original
        try? (lines.joined(separator: "\n") + "\n").write(to: out, atomically: true, encoding: .utf8)
        NSApp.terminate(nil)
    }

    /// How often the mouse has moved: a counter the system keeps.
    private static func mouseMoves() -> UInt32 {
        CGEventSource.counterForEventType(.hidSystemState, eventType: .mouseMoved)
    }

    /// User + system CPU time used by this process so far.
    private static func cpuSeconds() -> Double {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        func s(_ t: timeval) -> Double { Double(t.tv_sec) + Double(t.tv_usec) / 1_000_000 }
        return s(usage.ru_utime) + s(usage.ru_stime)
    }

    /// Memory footprint, as Activity Monitor's "Memory" column shows it.
    private static func memoryMB() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return result == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : 0
    }
}
