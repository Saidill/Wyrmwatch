import AppKit
import Guilloche
import SwiftUI

/// Drives the real app through mode switches and every notch state, checks that the right window is
/// visible and clickable each time, and saves a picture of each screen.
/// Run: scripts/selftest.sh (every part at once, each in its own copy of the app), or
/// Wyrmwatch.app/Contents/MacOS/Wyrmwatch --selftest <output folder> [--only <part>,<part>] for one after another.
@MainActor
enum SelfTest {
    private static var out = URL(fileURLWithPath: NSTemporaryDirectory())
    private static var report: [String] = []
    private static var failures = 0
    private static let started = Date()

    /// The app was started to run the self-test (no AppleScript to Music, no real Music notifications).
    static let isRequested = CommandLine.arguments.contains("--selftest")

    static func startIfRequested() {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--selftest") else { return }
        if args.count > i + 1 { out = URL(fileURLWithPath: args[i + 1]) }
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        _ = started
        Task { await run() }
    }

    private static func run() async {
        let display = DisplayModeController.shared
        let notch = NotchWindowController.shared
        let original = display.setting
        let originalNotchTab = UserDefaults.standard.object(forKey: NotchTab.storageKey)
        // The test starts and stops many focus sessions; none of that belongs in the real task log.
        let savedTasks = savedSettings(prefix: "focus."), savedTimer = savedSettings(prefix: "timer.")
        notch.holdOpenForTesting = true
        // A real pointer resting on the notch would hold pops open; the timing checks must not depend on it.
        notch.model.registry.popQueue.isHovering = { false }
        await wait(1.5) // let the app finish launching
        // And the hide be drawn: a blink in a release build, a few seconds in a debug one.
        for _ in 0..<60 where HideTexture.shared == nil { await wait(0.5) }
        check(HideTexture.shared != nil, "the hide is drawn at launch")

        var chosen = parts
        if let i = CommandLine.arguments.firstIndex(of: "--only"), CommandLine.arguments.count > i + 1 {
            let names = CommandLine.arguments[i + 1].split(separator: ",").map(String.init)
            chosen = parts.filter { names.contains($0.name) }
            check(chosen.count == names.count, "every part asked for exists (\(names.joined(separator: ", ")))")
        }
        for part in chosen {
            display.setting = .notch
            await wait(0.8)
            await part.run()
        }
        await finish(original, originalNotchTab, savedTasks, savedTimer)
    }

    /// The parts of the test. None depends on another, so they can run at the same time in separate copies of the app.
    private static let parts: [(name: String, run: @MainActor () async -> Void)] = [
        ("modes", { await checkModes() }),
        ("popover", { await checkPopover(); checkCore(); renderSettings() }),
        ("pomodoro", { await checkPomodoro(); await checkInfo() }),
        ("music", { await checkMusic(); await checkOtherPlayers() }),
        ("states", { await checkDesignStates(); await checkHide() }),
        ("design", { await renderDesign() }),
        ("dragon", { await checkDragon(); await checkReduceMotion() }),
        ("virtual", { await checkVirtualNotch() }),
    ]

    /// Menu bar and notch modes, back and forth three times.
    private static func checkModes() async {
        let display = DisplayModeController.shared
        let notch = NotchWindowController.shared
        for round in 1...3 {
            log("— Round \(round)")

            // Menu bar mode: the icon opens the popover.
            display.setting = .menuBar
            await wait(0.8)
            check(notch.window?.isVisible != true, "notch window hidden in menu bar mode")
            check(visibleIcons() == 1, "exactly one menu bar icon")
            await clickStatusItem()
            check(popoverWindow()?.isVisible == true, "popover opens from the menu bar icon")
            if round == 1, let w = popoverWindow() {
                snapshot(w, "1-menubar-popover")
            }

            // Header button inside the popover: switch to the notch while the popover is open.
            display.toggle()
            await wait(1.0)
            check(display.isNotch, "switched to notch mode")
            check(notch.window?.isVisible == true, "notch window visible")
            check(notch.window?.ignoresMouseEvents == true, "closed notch lets clicks through")
            check(popoverWindow()?.isVisible != true, "popover gone after switching to the notch")
            check(visibleIcons() == 0, "menu bar icon hidden in notch mode")

            // Open the notch, as hovering does.
            notch.open()
            await wait(0.9)
            check(notch.model.expanded, "notch opens")
            check(notch.window?.ignoresMouseEvents == false, "open notch takes clicks")
            if round == 1, let w = notch.window {
                snapshot(w, "2-notch-open")
            }

            // Header button inside the notch: back to the menu bar while the notch is open.
            display.toggle()
            await wait(1.0)
            check(!display.isNotch, "switched back to menu bar mode")
            check(notch.window?.isVisible != true, "notch window hidden again")
            check(!notch.model.expanded, "notch state reset")
            check(visibleIcons() == 1, "exactly one menu bar icon after coming back")
            await clickStatusItem()
            check(popoverWindow()?.isVisible == true, "popover still opens after coming back from the notch")
            await clickStatusItem()
            check(popoverWindow()?.isVisible != true, "clicking the icon again closes it")
            await closePopover()

            // And to the notch again from the menu bar: it must open again.
            display.setting = .notch
            await wait(0.8)
            notch.open()
            await wait(0.9)
            check(notch.model.expanded && notch.window?.isVisible == true, "notch opens again after a round trip")
            notch.close()
            await wait(0.6)
            check(!notch.model.expanded && notch.window?.ignoresMouseEvents == true, "notch closes cleanly")
        }
    }

    /// The popover's tabs, the closed notch's hover zone, and a finished pop.
    private static func checkPopover() async {
        let display = DisplayModeController.shared
        let notch = NotchWindowController.shared
        // Pictures of each popover tab.
        display.setting = .menuBar
        await wait(0.6)
        let originalTab = UserDefaults.standard.integer(forKey: "popoverTab")
        for (tab, name) in [(1, "5-menubar-recent"), (2, "6-menubar-usage"), (0, "")] {
            UserDefaults.standard.set(tab, forKey: "popoverTab")
            await clickStatusItem()
            await wait(0.8)
            if !name.isEmpty, let w = popoverWindow() { snapshot(w, name) }
            await closePopover()
        }
        UserDefaults.standard.set(originalTab, forKey: "popoverTab")

        // Pictures of the other notch states.
        display.setting = .notch
        await wait(0.8)
        if let panel = notch.window {
            // The closed hover zone must stay inside the menu bar, so browser tabs under the notch can't open it.
            let zone = notch.activeRect()
            let notchBottom = panel.frame.maxY - (notch.screens.first?.screen.notch.height ?? 0)
            check(zone.minY >= notchBottom - 0.5, "closed notch hover zone stays inside the menu bar")
            check(!zone.contains(NSPoint(x: panel.frame.midX, y: notchBottom - 12)), "pointer on a tab under the notch doesn't count")
        }
        if let w = notch.window { snapshot(w, AppModels.sessions.busyCount > 0 ? "3-notch-live" : "3-notch-closed") }
        AppModels.claude.pop(LiveSession(pid: 1, sessionId: nil, cwd: NSHomeDirectory() + "/ProjectCode/claude-usage-ui",
                                         name: "claude-usage-ui", status: "idle", kind: nil, startedAt: nil,
                                         statusUpdatedAt: nil))
        await wait(1.0)
        check(notch.model.state == .pop, "finished pop shows")
        check(notch.window?.ignoresMouseEvents == false, "pop takes clicks")
        if let w = notch.window { snapshot(w, "4-notch-finished-pop") }
        notch.model.registry.popQueue.clear()
        await wait(0.6)
    }

    private static func finish(_ original: DisplayMode, _ originalNotchTab: Any?, _ savedTasks: [String: Any],
                               _ savedTimer: [String: Any]) async {
        let display = DisplayModeController.shared
        display.setting = original
        UserDefaults.standard.set(originalNotchTab, forKey: NotchTab.storageKey)
        restoreSettings(savedTasks, prefix: "focus.")
        restoreSettings(savedTimer, prefix: "timer.")
        TaskLog.shared.reloadForTesting()
        log("took \(Int(Date().timeIntervalSince(started))) s")
        log(failures == 0 ? "ALL PASSED" : "\(failures) FAILED")
        try? report.joined(separator: "\n").write(to: out.appendingPathComponent("report.txt"), atomically: true, encoding: .utf8)
        NSApp.terminate(nil)
    }

    /// A notch drawn by the app on a screen without one: pill when closed, same states as the real one,
    /// one panel per screen, and only one of them open at a time.
    private static func checkVirtualNotch() async {
        let display = DisplayModeController.shared
        let notch = NotchWindowController.shared
        log("— Virtual notch")
        // A made-up session at work all along, so nothing here depends on what Claude is really doing.
        AppModels.sessions.injectForTesting([LiveSession(pid: 1, sessionId: nil, cwd: nil, name: "virtual", status: "busy", kind: nil,
                                                         startedAt: nil, statusUpdatedAt: nil)])
        display.forceVirtualForTesting = true
        display.setting = .allScreens
        await wait(1.0)
        let screens = notch.screens
        check(screens.count == NSScreen.screens.count, "one notch panel per screen (\(screens.count))")
        check(screens.allSatisfy { $0.screen.isVirtual }, "every panel is virtual when forced")
        check(screens.allSatisfy { $0.window.isVisible && $0.window.ignoresMouseEvents }, "closed virtual notches let clicks through")
        check(screens.allSatisfy { $0.window.frame.size == NotchWindowController.windowSize }, "virtual panels keep the fixed window size")
        if let first = screens.first {
            let menuBar = NSScreen.screens.first { $0.displayID == first.screen.display }.map { $0.frame.maxY - $0.visibleFrame.maxY } ?? 0
            check(first.screen.notch.width == 185 && abs(first.screen.notch.height - (menuBar >= 20 ? menuBar : 24)) < 0.5,
                  "virtual notch is 185 × menu bar height (\(first.screen.notch))")
            notch.model.registry.mutedForTesting = true
            await wait(0.6)
            check(notch.model.state(on: first.screen.display) == .closed, "virtual notch closes with no module active")
            check(first.screen.size(for: .closed, contentHeight: 300) == NotchScreen.pill, "closed virtual notch is a 120 × 6 pill")
            let zone = notch.activeRect()
            check(zone.minY >= first.window.frame.maxY - 6.5, "pill hover zone stays at the very top")
            snapshot(first.window, "7-virtual-closed")
            notch.model.registry.mutedForTesting = false
            await wait(0.6)
            check(notch.model.state(on: first.screen.display) == .live, "virtual notch goes live with an active module")
            snapshot(first.window, "7-virtual-live")

            notch.open(on: first.screen.display)
            await wait(0.9)
            check(notch.model.state(on: first.screen.display) == .expanded, "virtual notch opens")
            check(first.window.ignoresMouseEvents == false, "open virtual notch takes clicks")
            check(screens.dropFirst().allSatisfy { notch.model.state(on: $0.screen.display) != .expanded },
                  "only one screen's notch is open")
            snapshot(first.window, "8-virtual-open")
            notch.close()
            await wait(0.6)
            // Every tab again, on the virtual notch, with a song on.
            AppModels.music.bridge.injectForTesting(
                track: NowPlaying(id: "VIRT", title: "Wait for You", artist: "Elliott Yamin", album: "Wait for You", duration: 261),
                playing: true, position: 40, artwork: testCover(hue: 0.02),
                playlist: (1...30).map { PlaylistTrack(index: $0, title: "Song \($0)", artist: "", duration: 200) }, currentIndex: 4)
            await checkTabs("virtual")
            AppModels.music.bridge.injectForTesting(track: nil, playing: false)

            AppModels.claude.pop(LiveSession(pid: 1, sessionId: nil, cwd: nil, name: "virtual", status: "idle", kind: nil,
                                             startedAt: nil, statusUpdatedAt: nil))
            await wait(1.0)
            check(notch.model.state(on: first.screen.display) == .pop, "virtual notch shows pops")
            snapshot(first.window, "9-virtual-pop")
            notch.model.registry.popQueue.clear()
            await wait(0.6)
        }

        // Switching back to one notch closes and releases the extra panels, never leaving a duplicate.
        display.forceVirtualForTesting = false
        display.setting = .notch
        await wait(0.8)
        check(notch.screens.count == (display.notchScreen == nil ? 0 : 1), "back to a single notch panel")
        check(notch.screens.allSatisfy { !$0.screen.isVirtual }, "notch mode uses only the real notch")
        display.setting = .auto
        await wait(0.8)
        check(notch.screens.count == 1, "auto puts one notch on the menu bar screen")
        AppModels.sessions.injectForTesting(nil)
    }

    /// Pomodoro: wins the live notch, pauses, pops when focus ends, and survives a restart.
    /// Its saved state is put back afterwards so the test leaves no trace in the real stats.
    private static func checkPomodoro() async {
        let notch = NotchWindowController.shared
        let timer = AppModels.pomodoro.timer
        log("— Pomodoro")
        let saved = savedSettings(prefix: "pomodoro.")
        let display = notch.screens.first?.screen.display ?? 0

        timer.runForTesting(phase: .focus, secondsLeft: 8 * 60 + 12)
        await wait(0.8)
        check(notch.model.live?.id == "pomodoro", "running Pomodoro owns the live notch (over Claude)")
        check(notch.model.state(on: display) == .live, "notch is live while focusing")
        if let w = notch.window { snapshot(w, "10-pomodoro-live") }

        timer.pause()
        await wait(0.6)
        check(timer.isPaused && notch.model.live?.id == "pomodoro", "paused Pomodoro stays live")
        check(abs(timer.remaining() - timer.remaining(at: Date().addingTimeInterval(60))) < 0.01, "paused clock doesn't move")
        if let w = notch.window { snapshot(w, "11-pomodoro-paused") }

        timer.runForTesting(phase: .focus, secondsLeft: 9)
        await wait(0.5)
        if let w = notch.window { snapshot(w, "12-pomodoro-last-seconds") }

        let before = (timer.todaySessions, timer.completedInCycle)
        notch.model.registry.popQueue.clear()
        timer.runForTesting(phase: .focus, secondsLeft: 1.2)
        await wait(2.2)
        check(timer.phase == .shortBreak || timer.phase == .longBreak, "focus ending moves on to a break")
        check(timer.isRunning && abs(timer.remaining() - timer.duration(of: timer.phase)) < 3,
              "the break starts counting down by itself (\(Int(timer.remaining())) s left)")
        check(timer.todaySessions == before.0 + 1, "finished focus counts in today's stats")
        check(timer.completedInCycle == min(before.1 + 1, timer.sessionsTarget), "one more ember lit")
        check(pomodoroPopped(), "focus done pops")
        if let w = notch.window { snapshot(w, "13-pomodoro-focus-done") }
        notch.dismissPop()
        await wait(0.6)
        check(notch.model.live?.id == "pomodoro", "the break counts down in the live notch")

        timer.runForTesting(phase: .shortBreak, secondsLeft: 3 * 60)
        await wait(0.8)
        if let w = notch.window { snapshot(w, "14-pomodoro-break") }
        notch.model.registry.popQueue.clear()
        timer.runForTesting(phase: .shortBreak, secondsLeft: 1.2)
        await wait(2.2)
        check(timer.phase == .focus, "break ending goes back to focus")
        check(pomodoroPopped(), "break ending pops")
        if let w = notch.window { snapshot(w, "15-pomodoro-break-done") }
        notch.dismissPop()

        // Restart: a fresh clock reads the same end date back.
        timer.runForTesting(phase: .focus, secondsLeft: 600)
        let end = timer.endDate
        let reloaded = PomodoroTimer()
        check(reloaded.isRunning && reloaded.endDate.map { abs($0.timeIntervalSince(end!)) < 0.01 } == true,
              "Pomodoro picks up after a restart")
        // A phase that ran out while the app was closed is finished on launch.
        // Focus ran out 30 s before launch: the break has been running since then.
        UserDefaults.standard.set(PomodoroTimer.Phase.focus.rawValue, forKey: PomodoroTimer.Keys.phase)
        UserDefaults.standard.set(Date().addingTimeInterval(-30).timeIntervalSince1970, forKey: PomodoroTimer.Keys.endDate)
        let late = PomodoroTimer()
        check(late.isRunning && late.phase.isBreak && abs(late.remaining() - (late.duration(of: late.phase) - 30)) < 3,
              "a focus that ended while closed is in its break, counted from when it ended")
        // Ran out two hours ago: the break is long over too, so the next focus waits.
        UserDefaults.standard.set(PomodoroTimer.Phase.focus.rawValue, forKey: PomodoroTimer.Keys.phase)
        UserDefaults.standard.set(Date().addingTimeInterval(-7200).timeIntervalSince1970, forKey: PomodoroTimer.Keys.endDate)
        let later = PomodoroTimer()
        check(!later.isRunning && later.phase == .focus, "focus and break both over while closed: back to the setup")

        // The Focus page: setup while stopped, digits, dial and controls while running.
        timer.stopToSetup()
        timer.task = "Write the PRD"
        timer.sessionsTarget = 4
        await snapshotExpanded(tab: .focus, "16-focus-setup")
        timer.runForTesting(phase: .focus, secondsLeft: 17 * 60 + 40)
        await snapshotExpanded(tab: .focus, "16-focus-running")
        let left = timer.remaining()
        timer.addFiveMinutes()
        check(abs(timer.remaining() - left - 300) < 1, "+5 min adds five minutes")
        check(timer.fractionLeft() <= 1, "the dial never starts below zero after +5 min")
        timer.stopToSetup()
        check(!timer.isActive && timer.phase == .focus && timer.completedInCycle == 0, "Stop goes back to the setup")
        check(PomodoroTimer().task == "Write the PRD", "the setup (task, lengths) is kept for next time")

        // The session count decides when the long break comes.
        timer.sessionsTarget = 2
        timer.runForTesting(phase: .focus, secondsLeft: 0.6)
        await wait(1.4)
        check(timer.phase == .shortBreak, "after focus 1 of 2: a short break")
        notch.dismissPop()
        timer.runForTesting(phase: .focus, secondsLeft: 0.6)
        await wait(1.4)
        check(timer.phase == .longBreak, "after focus 2 of 2: the long break")
        notch.dismissPop()
        timer.stopToSetup()

        await checkTasksAndTimer()

        timer.reset()
        restoreSettings(saved, prefix: "pomodoro.")
        timer.restore()
        await wait(0.4)
    }

    /// Task names, today's log and the Timer mode (free h:m:s, +1/+5, a labelled pop when it ends).
    private static func checkTasksAndTimer() async {
        let notch = NotchWindowController.shared
        let timer = AppModels.pomodoro.timer
        let tasks = TaskLog.shared
        log("— Tasks and Timer")

        // The log on its own, in a throwaway domain.
        let scratch = UserDefaults(suiteName: "wyrmwatch.selftest.tasks")!
        scratch.removePersistentDomain(forName: "wyrmwatch.selftest.tasks")
        let book = TaskLog(defaults: scratch)
        book.add(minutes: 25, task: "Revise chapter 3")
        book.add(minutes: 10, task: " Revise chapter 3 ")
        book.add(minutes: 0.2, task: "Too short")
        book.add(minutes: 5, task: "")
        check(book.today.map(\.task) == ["Revise chapter 3", TaskLog.untitled] && book.today.first?.minutes == 35,
              "today adds minutes per task, longest first, and skips blips")
        for name in ["a", "b", "c", "d", "e", "f", "B"] { book.use(name) }
        check(book.recent == ["B", "f", "e", "d", "c"], "the last five task names, newest first, no repeats")
        check(TaskLog(defaults: scratch).today.first?.minutes == 35, "the log is kept on disk")
        scratch.removePersistentDomain(forName: "wyrmwatch.selftest.tasks")

        check(PomodoroDigits.format(3725) == "1:02:05" && PomodoroDigits.format(65) == "1:05", "times from an hour up show h:mm:ss")
        check(PomodoroModule.titled("Focus done", "Revise chapter 3") == "Focus done · Revise chapter 3"
              && PomodoroModule.titled("Time's up", " ") == "Time's up", "done titles carry the task name")

        // Stopping a focus counts the part that ran.
        timer.stopToSetup()
        timer.task = "Self-test focus"
        let before = tasks.today.first { $0.task == "Self-test focus" }?.minutes ?? 0
        timer.runForTesting(phase: .focus, secondsLeft: timer.duration(of: .focus) - 180)
        timer.stopToSetup()
        let after = tasks.today.first { $0.task == "Self-test focus" }?.minutes ?? 0
        check(after - before == 3, "stopping a focus logs its elapsed minutes (\(after - before))")

        // The setup with recent names and today's tasks, in both modes (a tidy log, not the test's leftovers).
        UserDefaults.standard.removeObject(forKey: "focus.log")
        UserDefaults.standard.removeObject(forKey: "focus.recentTasks")
        tasks.reloadForTesting()
        tasks.add(minutes: 75, task: "Revise chapter 3")
        tasks.add(minutes: 30, task: "Reply to reviewers")
        tasks.add(minutes: 10, task: "")
        for name in ["Reply to reviewers", "Meeting", "Revise chapter 3"] { tasks.use(name) }
        timer.task = "Revise chapter 3"
        tasks.use("Revise chapter 3")
        UserDefaults.standard.set("pomodoro", forKey: "focus.pageMode")
        await snapshotExpanded(tab: .focus, "16-focus-tasks")
        UserDefaults.standard.set("countdown", forKey: "focus.pageMode")
        UserDefaults.standard.set(5400, forKey: "timer.seconds")
        await snapshotExpanded(tab: .focus, "16-timer-setup")

        // A timer: any length to the second, +1 / +5 while it runs.
        timer.task = "Meeting"
        timer.startCountdown(seconds: 90)
        check(timer.mode == .countdown && abs(timer.remaining() - 90) < 1, "the timer runs for the exact length")
        check(tasks.recent.first == "Meeting", "starting remembers the task name")
        timer.addMinutes(1)
        check(abs(timer.remaining() - 150) < 1, "+1 min adds a minute")
        timer.addMinutes(5)
        check(abs(timer.remaining() - 450) < 1, "+5 min adds five minutes")
        await snapshotExpanded(tab: .focus, "16-timer-running")

        notch.model.registry.popQueue.clear()
        timer.startCountdown(seconds: 1)
        await wait(1.8)
        check(!timer.isActive && timer.lastFinishedTask == "Meeting", "a finished timer stops, keeping its label for the pop")
        check(pomodoroPopped(), "a finished timer pops")
        if let w = notch.window { snapshot(w, "16-timer-done") }
        notch.dismissPop()
        await wait(0.6)

    }

    /// Music, fed a made-up song and playlist (the self-test never scripts the real Music app).
    private static func checkMusic() async {
        let notch = NotchWindowController.shared
        let bridge = AppModels.music.bridge
        let registry = notch.model.registry
        log("— Music")
        let display = notch.screens.first?.screen.display ?? 0
        let defaults = UserDefaults.standard
        let savedPomodoro = savedSettings(prefix: "pomodoro.")
        registry.onlyForTesting = ["music", "pomodoro"]

        let list = (1...120).map { PlaylistTrack(index: $0, title: "Song number \($0)", artist: "Artist \($0 % 7)", duration: 200) }
        let a = NowPlaying(id: "AAAA", title: "Wait for You", artist: "Elliott Yamin", album: "Wait for You", duration: 261)
        bridge.injectForTesting(track: a, playing: true, position: 74, artwork: testCover(hue: 0.08), playlist: list, currentIndex: 42)
        await wait(0.8)
        check(notch.model.live?.id == "music", "playing music owns the live notch when nothing more important is on")
        check(AppModels.music.livePriority == 4, "music live priority is 4")
        if let w = notch.window { snapshot(w, "17-music-live") }

        let b = NowPlaying(id: "BBBB", title: "A Much Longer Song Title Than Usual", artist: "Someone Else", album: "", duration: 200)
        bridge.injectForTesting(track: b, playing: true, position: 0, artwork: testCover(hue: 0.6), playlist: list, currentIndex: 43)
        await wait(0.7)
        check(notch.model.pop?.kind == .music, "song change pops")
        check(notch.model.state(on: display) == .pop, "notch shows the song pop")
        if let w = notch.window { snapshot(w, "18-music-pop") }
        await wait(2.6)
        check(notch.model.pop == nil, "song pop goes away after 2.5 s")

        bridge.injectForTesting(track: b, playing: false, position: 30, playlist: list, currentIndex: 43)
        await wait(0.4)
        check(notch.model.live == nil, "paused music leaves the live notch")
        check(abs(bridge.currentPosition() - bridge.currentPosition(at: Date().addingTimeInterval(20))) < 0.01,
              "paused position stands still")
        bridge.injectForTesting(track: b, playing: true, position: 30, playlist: list, currentIndex: 43)
        check(bridge.currentPosition(at: Date().addingTimeInterval(10)) > 39, "playing position is worked out locally")

        await snapshotExpanded(tab: .music, "19-music-page")
        bridge.injectForTesting(track: b, playing: true, position: 30, playlist: [], currentIndex: nil)
        await snapshotExpanded(tab: .music, "21-music-playlist-unavailable")

        // An Apple Music stream: the notification has no persistent ID, but the song must still show at once.
        bridge.injectForTesting(track: a, playing: true, position: 10)
        let stream: [AnyHashable: Any] = ["Name": "Out of the Blue", "Artist": "Michael Learns to Rock",
                                          "Album": "Strange Foreign Beauty", "Total Time": 244_466, "Player State": "Playing"]
        bridge.handleForTesting(stream)
        check(bridge.track?.title == "Out of the Blue" && bridge.isPlaying && abs((bridge.track?.duration ?? 0) - 244.5) < 1,
              "a streamed song (no persistent ID) shows up straight from the notification")
        let streamID = bridge.track?.id
        var paused = stream
        paused["Player State"] = "Paused"
        bridge.handleForTesting(paused)
        check(!bridge.isPlaying && bridge.track?.id == streamID, "pausing the stream is a pause, not a new song")
        notch.model.registry.popQueue.clear()
        bridge.injectForTesting(track: b, playing: true, position: 30, playlist: list, currentIndex: 43)

        // Pomodoro and music both on: the live notch takes turns between them.
        AppModels.pomodoro.timer.runForTesting(phase: .focus, secondsLeft: 600)
        await wait(0.4)
        let turns = registry.liveRotation(fallback: AppModels.music).map(\.id)
        check(turns == ["pomodoro", "music"], "live notch alternates Pomodoro and music (\(turns))")
        if let w = notch.window { snapshot(w, "17-live-alternating") }
        AppModels.pomodoro.timer.stopToSetup()

        bridge.injectForTesting(track: b, playing: true, position: 74, artwork: testCover(hue: 0.6), playlist: list, currentIndex: 43)
        await checkTabs("real", variants: true)

        // Pomodoro sync: focus plays, a break pauses.
        defaults.set(true, forKey: PomodoroTimer.Keys.musicSync)
        let timer = AppModels.pomodoro.timer
        bridge.injectForTesting(track: b, playing: false, position: 30)
        timer.reset()
        timer.runForTesting(phase: .focus, secondsLeft: 60, paused: true)
        timer.start()
        check(bridge.isPlaying, "focus starting plays music when synced")
        timer.skip()
        timer.start()
        check(!bridge.isPlaying, "a break starting pauses music when synced")
        timer.reset()

        restoreSettings(savedPomodoro, prefix: "pomodoro.")
        timer.restore()
        bridge.injectForTesting(track: nil, playing: false)
        registry.onlyForTesting = nil
        await wait(0.6)
    }

    /// Another app than Music playing, as mediaremote-adapter reports it (fed made-up payloads, no real process).
    private static func checkOtherPlayers() async {
        let bridge = AppModels.music.bridge
        let registry = NotchWindowController.shared.model.registry
        log("— Other players")
        registry.onlyForTesting = ["music"]
        bridge.injectForTesting(track: nil, playing: false)
        let spotify: [String: Any] = [
            "bundleIdentifier": "com.spotify.client", "title": "Holocene", "artist": "Bon Iver", "album": "Bon Iver",
            "duration": 337.0, "elapsedTime": 40.0, "playing": true, "uniqueIdentifier": 42,
            "timestamp": ISO8601DateFormatter().string(from: Date()),
        ]
        check(NowPlayingAdapter.item(from: ["title": "", "bundleIdentifier": "x"]) == nil, "media without a title is ignored")
        bridge.adapterForTesting(spotify)
        check(bridge.source == "com.spotify.client" && !bridge.isMusicApp, "another app playing becomes the source")
        check(bridge.track?.title == "Holocene" && bridge.isPlaying && abs(bridge.currentPosition() - 40) < 2,
              "its song, play state and position come from the adapter")
        check(bridge.playlist?.isEmpty == true, "another app has no playlist to show")
        bridge.handleForTesting(["Player State": "Stopped"])
        check(bridge.track?.title == "Holocene", "Music stopping doesn't clear another app's song")
        await snapshotExpanded(tab: .music, "18-music-other-app")
        var paused = spotify
        paused["playing"] = false
        bridge.adapterForTesting(paused)
        check(!bridge.isPlaying, "pausing in the other app shows as paused")
        // Only Spotify and YouTube Music besides Apple Music; a browser only with an album (YouTube Music, not YouTube).
        var youtube = spotify
        youtube["bundleIdentifier"] = "com.google.Chrome"
        youtube["title"] = "How to cook rice"
        youtube["album"] = ""
        bridge.adapterForTesting(youtube)
        check(bridge.track == nil, "a YouTube video in a browser is not shown")
        var ytMusic = youtube
        ytMusic["title"] = "Holocene"
        ytMusic["album"] = "Bon Iver"
        bridge.adapterForTesting(ytMusic)
        check(bridge.track?.title == "Holocene", "a YouTube Music song in a browser is shown")
        var podcast = spotify
        podcast["bundleIdentifier"] = "com.apple.podcasts"
        bridge.adapterForTesting(podcast)
        check(bridge.track == nil, "other players (Podcasts) are not shown")
        bridge.adapterForTesting(["bundleIdentifier": MusicBridge.bundleID, "title": "Song", "playing": true])
        check(bridge.isMusicApp, "Music playing again takes back over (and is read the richer way)")
        bridge.adapterForTesting(spotify)
        bridge.adapterForTesting(nil)
        check(bridge.track == nil && bridge.isMusicApp, "nothing playing anywhere clears the song")
        bridge.injectForTesting(track: nil, playing: false)
        registry.onlyForTesting = nil
        await wait(0.4)
    }

    /// The next calendar event (fed a made-up one); Info never takes the live notch and never pops.
    private static func checkInfo() async {
        let info = AppModels.info
        log("— Info")
        check(info.livePriority == nil, "info never takes the live notch")
        info.calendar.injectForTesting(.init(title: "Design review with the team", start: Date().addingTimeInterval(25 * 60),
                                             end: Date().addingTimeInterval(55 * 60)))
        check(NextEventLabel.when(info.calendar.next!, now: Date()).hasPrefix("in 2"), "next event shows how soon it starts")
        check(NextEventLabel.when(.init(title: "x", start: Date().addingTimeInterval(-60), end: Date().addingTimeInterval(600)),
                                  now: Date()) == "now", "an event under way shows as now")
        await snapshotExpanded(tab: .focus, "22-info-header")
        info.calendar.injectForTesting(nil)
    }

    /// Pictures of every Claude state for the design review, and the signature motion (Ember Edge, wyrm)
    /// stopping once the notch is closed.
    private static func checkDesignStates() async {
        let notch = NotchWindowController.shared
        let sessions = AppModels.sessions
        let registry = notch.model.registry
        log("— Design states")
        func session(_ status: String) -> LiveSession {
            LiveSession(pid: 1, sessionId: "test", cwd: NSHomeDirectory() + "/Projects/thesis", name: nil, status: status,
                        kind: nil, startedAt: Date().timeIntervalSince1970 * 1000 - 600_000,
                        statusUpdatedAt: Date().timeIntervalSince1970 * 1000 - 90_000)
        }
        for (status, name) in [(nil, "idle"), ("busy", "working"), ("waiting", "waiting")] as [(String?, String)] {
            sessions.injectForTesting(status.map { [session($0)] } ?? [])
            await snapshotExpanded(tab: .home, "design-home-claude-\(name)")
            await snapshotExpanded(tab: .claude, "design-claude-\(name)")
        }

        // Working: the hide breathes while open; closed, nothing moves (no live module, so the notch really closes).
        sessions.injectForTesting([session("busy")])
        notch.open()
        await wait(1.0)
        if let w = notch.window { check(await animationsRunning(in: w), "something moves while Claude works") }
        registry.onlyForTesting = []
        notch.close()
        await wait(1.0)
        check(notch.model.state(on: notch.screens.first?.screen.display ?? 0) == .closed, "the notch is closed")
        if let w = notch.window { check(!(await animationsRunning(in: w)), "closed: everything stops") }
        registry.onlyForTesting = nil
        sessions.injectForTesting(nil)
        await wait(0.6)
    }

    /// The hide: drawn and there when the notch opens, breathing only while Claude works, turning a click with the tab,
    /// catching the pointer's light; all of it gone once the notch is closed.
    private static func checkHide() async {
        let notch = NotchWindowController.shared
        let sessions = AppModels.sessions
        log("— Hide")
        func hide() -> HideHost? { find(HideHost.self, in: notch.window?.contentView) }
        sessions.injectForTesting([])
        notch.model.registry.onlyForTesting = []
        UserDefaults.standard.set(NotchTab.home.rawValue, forKey: NotchTab.storageKey)
        notch.open()
        await wait(1.0)
        check(hide()?.isDressedForTesting == true, "the hide is drawn when the notch opens")
        check(hide()?.isBreathingForTesting == false, "it lies still while nothing works")
        check(hide()?.lampForTesting == 0, "no light without the pointer")
        hide()?.shineForTesting(at: CGPoint(x: 200, y: 150))
        check((hide()?.lampForTesting ?? 0) > 0, "the pointer lights it")
        UserDefaults.standard.set(NotchTab.focus.rawValue, forKey: NotchTab.storageKey)
        await wait(0.15)
        check(hide()?.isTurningForTesting == true, "it turns with the tab")
        sessions.injectForTesting([LiveSession(pid: 1, sessionId: "test", cwd: nil, name: "thesis", status: "busy", kind: nil,
                                               startedAt: nil, statusUpdatedAt: nil)])
        await wait(0.5)
        check(hide()?.isBreathingForTesting == true, "it breathes while Claude works")
        notch.close()
        await wait(1.0)
        check(hide() == nil, "closed: no hide at all")
        notch.model.registry.onlyForTesting = nil
        sessions.injectForTesting(nil)
        await wait(0.3)
    }

    /// Pictures for the design review, with made-up but fixed data (Reduce Motion on, so nothing is caught
    /// mid-animation): Home and Focus busy and idle, the Timer's setup, Music and Claude. Also checks that the
    /// dragon is clear of the camera.
    private static func renderDesign() async {
        let notch = NotchWindowController.shared
        let sessions = AppModels.sessions, bridge = AppModels.music.bridge, timer = AppModels.pomodoro.timer
        let tasks = TaskLog.shared
        let defaults = UserDefaults.standard
        log("— Design review pictures")
        let savedPomodoro = savedSettings(prefix: "pomodoro.")
        let savedMotion = savedSettings(prefix: "motion.")
        defaults.removeObject(forKey: "focus.log")
        defaults.removeObject(forKey: "focus.recentTasks")
        tasks.reloadForTesting()
        tasks.add(minutes: 75, task: "Revise chapter 3")
        tasks.add(minutes: 30, task: "Reply to reviewers")
        tasks.add(minutes: 10, task: "")
        for name in ["Reply to reviewers", "Meeting", "Revise chapter 3"] { tasks.use(name) }
        let song = NowPlaying(id: "AAAA", title: "Wait for You", artist: "Elliott Yamin", album: "Wait for You", duration: 261)
        let list = (1...40).map { PlaylistTrack(index: $0, title: "Song number \($0)", artist: "Artist \($0 % 7)", duration: 200) }
        func session(_ pid: Int32, _ status: String, _ folder: String) -> LiveSession {
            LiveSession(pid: pid, sessionId: "test\(pid)", cwd: NSHomeDirectory() + "/Projects/" + folder, name: nil, status: status,
                        kind: nil, startedAt: Date().timeIntervalSince1970 * 1000 - 600_000,
                        statusUpdatedAt: Date().timeIntervalSince1970 * 1000 - 90_000)
        }
        let camera = notch.screens.first?.screen.notch.width ?? 185
        let hidden = CGRect(x: (ExpandedPanel.width - camera) / 2, y: -100, width: camera, height: 200)
        defaults.set(true, forKey: MotionPreference.forceKey)

        // Busy: Claude working, a song playing, focus stopped.
        timer.stopToSetup()
        timer.task = "Revise chapter 3"
        WyrmState.forTesting = .working
        sessions.injectForTesting([session(1, "busy", "thesis"), session(2, "waiting", "wyrmwatch")])
        bridge.injectForTesting(track: song, playing: true, position: 74, artwork: testCover(hue: 0.08), playlist: list, currentIndex: 12)
        defaults.set("pomodoro", forKey: "focus.pageMode")
        await snapshotExpanded(tab: .home, "review-home", keepOpen: true)
        if let dragon = LayoutProbe.frames["header.dragon"] {
            check(!dragon.intersects(hidden), "the dragon is clear of the camera (\(Int(dragon.minX))–\(Int(dragon.maxX)))")
        }
        // The pointer's light over Claude's words and over the song's; then a wave on its way out.
        if let w = notch.window, let hide = find(HideHost.self, in: w.contentView) {
            hide.shineForTesting(at: CGPoint(x: 190, y: 160))
            snapshot(w, "review-home-lamp-left")
            hide.shineForTesting(at: CGPoint(x: 480, y: 140))
            snapshot(w, "review-home-lamp-right")
            hide.freezeWaveForTesting()
            snapshot(w, "review-home-wave")
        }
        notch.close()
        await wait(0.6)
        // The live notch and a pop, with Claude working.
        await wait(0.6)
        if let w = notch.window { snapshot(w, "review-live-claude") }
        AppModels.claude.pop(session(3, "idle", "thesis"))
        await wait(1.0)
        if let w = notch.window { snapshot(w, "review-pop-claude") }
        notch.model.registry.popQueue.clear()
        await wait(0.6)
        await snapshotExpanded(tab: .music, "review-music")
        defaults.set(0, forKey: "popoverTab")
        await snapshotExpanded(tab: .claude, "review-claude")
        defaults.set(2, forKey: "popoverTab")
        await snapshotExpanded(tab: .claude, "review-claude-usage")
        defaults.removeObject(forKey: "popoverTab")
        timer.runForTesting(phase: .focus, secondsLeft: 24 * 60 + 59)
        await snapshotExpanded(tab: .focus, "review-focus")
        await snapshotExpanded(tab: .home, "review-home-focus", keepOpen: true)
        // Laid out round the camera: the three dials on one line, the timer's in the middle, the others mirrored.
        let dials = ["home.claude.dial", "home.focus.dial", "home.cover"].compactMap { LayoutProbe.frames[$0] }
        check(dials.count == 3 && dials.allSatisfy { abs($0.midY - dials[0].midY) < 0.6 }, "Home: the three dials line up")
        if dials.count == 3 {
            let middle = ExpandedPanel.width / 2
            check(abs(dials[1].midX - middle) < 0.6, "Home: the timer's dial is right under the camera (\(dials[1].midX))")
            check(abs((dials[0].midX + dials[2].midX) / 2 - middle) < 0.6, "Home: the outer dials mirror each other")
        }
        notch.close()
        await wait(0.6)
        await wait(0.4)
        if let w = notch.window { snapshot(w, "review-live-focus") }
        // Idle.
        timer.stopToSetup()
        WyrmState.forTesting = .peek
        sessions.injectForTesting([])
        bridge.injectForTesting(track: nil, playing: false)
        await snapshotExpanded(tab: .home, "review-home-idle")
        defaults.set("countdown", forKey: "focus.pageMode")
        defaults.set(5400, forKey: "timer.seconds")
        await snapshotExpanded(tab: .focus, "review-focus-timer")
        await snapshotExpanded(tab: .claude, "review-claude-idle")
        // Nearly out, the one warm colour.
        AppModels.limits.injectForTesting([LimitWindow(id: "five_hour", utilization: 100, resetsAt: Date().addingTimeInterval(12 * 60)),
                                           LimitWindow(id: "seven_day", utilization: 93, resetsAt: Date().addingTimeInterval(86400))])
        await snapshotExpanded(tab: .home, "review-home-warn")

        WyrmState.forTesting = nil
        AppModels.limits.injectForTesting(nil)
        restoreSettings(savedMotion, prefix: "motion.")
        timer.reset()
        restoreSettings(savedPomodoro, prefix: "pomodoro.")
        timer.restore()
        sessions.injectForTesting(nil)
        await wait(0.4)
    }

    /// The sprite dragon: every state plays its own sheet, "done" plays once and goes back to idle, lying down
    /// ends on the sleeping frame, waking plays before the next loop, and nothing plays once the notch is closed.
    private static func checkDragon() async {
        let notch = NotchWindowController.shared
        let sessions = AppModels.sessions
        log("— Dragon")
        check(DragonAtlas.shared != nil, "the dragon's sprite sheets are in the app")
        if let atlas = DragonAtlas.shared {
            for name in ["idle", "working", "alert", "done", "flourish", "sleep"] {
                check(atlas.image(name) != nil && (atlas.animations[name]?.fps ?? 99) <= 30, "sheet \(name) loads, at most 30 fps")
            }
        }
        func show(_ state: WyrmState) async {
            WyrmState.forTesting = state
            sessions.objectWillChange.send()
            await wait(0.5)
        }
        func host() -> DragonSpriteHost? { find(DragonSpriteHost.self, in: notch.window?.contentView) }
        await show(.peek)
        UserDefaults.standard.set(NotchTab.home.rawValue, forKey: NotchTab.storageKey)
        notch.open()
        await wait(1.0)
        for (state, sheet) in [(WyrmState.peek, "idle"), (.working, "working"), (.alert, "alert")] {
            await show(state)
            check(host()?.sheetForTesting == sheet && host()?.isAnimatingForTesting == true, "\(state.rawValue) plays the \(sheet) sheet")
            if let w = notch.window { snapshot(w, "dragon-\(state.rawValue)") }
        }
        await show(.done)
        check(host()?.sheetForTesting == "done", "done plays its sheet")
        await wait(1.1) // the flame is out
        if let w = notch.window { snapshot(w, "dragon-done") }
        // 2.7 s of animation; allow for a restart (the header being rebuilt mid-way) rather than a fixed wait.
        var waited = 0.0
        while waited < 9, host()?.sheetForTesting != "idle" {
            await wait(0.3)
            waited += 0.3
        }
        check(host()?.sheetForTesting == "idle" && host()?.isAnimatingForTesting == true,
              "done plays once, then back to idle (after \(String(format: "%.1f", waited + 0.5)) s)")
        await show(.peek)
        host()?.flourishForTesting()
        check(host()?.sheetForTesting == "flourish", "watching, it can rear up")
        waited = 0
        while waited < 9, host()?.sheetForTesting != "idle" {
            await wait(0.3)
            waited += 0.3
        }
        check(host()?.sheetForTesting == "idle", "and goes back to watching")
        await show(.sleep)
        check(host()?.sheetForTesting == "sleep", "sleep lies down")
        await wait(3.2)
        check(host()?.isAnimatingForTesting == true, "asleep, it breathes")
        if let w = notch.window { snapshot(w, "dragon-sleep") }
        await show(.working)
        check(host()?.sheetForTesting == "sleep", "waking gets up first")
        await wait(2.4)
        check(host()?.sheetForTesting == "working", "then it works")
        notch.model.registry.onlyForTesting = []
        notch.close()
        await wait(1.0)
        check(host().map { !$0.isAnimatingForTesting } ?? true, "closed: the dragon holds still")
        notch.model.registry.onlyForTesting = nil
        WyrmState.forTesting = nil
        sessions.objectWillChange.send()
        await wait(0.4)
    }

    /// With Reduce Motion forced on, nothing repeats: the dragon in the open notch holds still.
    private static func checkReduceMotion() async {
        let notch = NotchWindowController.shared
        log("— Reduce Motion")
        let saved = savedSettings(prefix: "motion.")
        UserDefaults.standard.set(true, forKey: MotionPreference.forceKey)
        await wait(0.3)
        check(MotionPreference.shared.reduce, "forcing Reduce Motion turns it on")
        notch.open()
        await wait(1.0)
        if let w = notch.window { check(!(await animationsRunning(in: w)), "no repeating animation with Reduce Motion") }
        notch.close()
        await wait(0.6)
        restoreSettings(saved, prefix: "motion.")
        await wait(0.3)
        check(MotionPreference.shared.reduce == NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
              "Reduce Motion back to the system setting")
    }

    /// Each Settings tab, drawn on black (system switches and pickers may show as placeholders).
    private static func renderSettings() {
        let original = UserDefaults.standard.object(forKey: "settingsTab")
        for tab in 0..<6 {
            UserDefaults.standard.set(tab, forKey: "settingsTab")
            let view = SettingsView()
                .environmentObject(DisplayModeController.shared)
                .frame(width: 344)
                .padding(14)
                .background(Color.black)
                .preferredColorScheme(.dark)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            guard let image = renderer.nsImage, let tiff = image.tiffRepresentation,
                  let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { continue }
            try? png.write(to: out.appendingPathComponent("24-settings-\(tab).png"))
        }
        UserDefaults.standard.set(original, forKey: "settingsTab")
        log("saved 24-settings-*.png")
    }

    /// A stand-in album cover: a soft two-colour gradient.
    /// A made-up album cover: a low sun behind three rows of hills, in shades of one hue.
    private static func testCover(hue: Double) -> NSImage {
        let side = 240.0
        return NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            func shade(_ saturation: Double, _ brightness: Double, turned: Double = 0) -> NSColor {
                NSColor(hue: (hue + turned + 1).truncatingRemainder(dividingBy: 1), saturation: saturation, brightness: brightness, alpha: 1)
            }
            NSGradient(starting: shade(0.8, 0.28, turned: -0.12), ending: shade(0.5, 0.98))?.draw(in: rect, angle: -90)
            shade(0.18, 1).setFill()
            NSBezierPath(ovalIn: NSRect(x: 76, y: 78, width: 88, height: 88)).fill()
            for (row, base) in [94.0, 64, 34].enumerated() {
                let swing = (row % 2 == 0 ? 1.0 : -1) * 34
                shade(0.75, 0.52 - Double(row) * 0.16, turned: -0.05 * Double(row)).setFill()
                let hill = NSBezierPath()
                hill.move(to: .zero)
                hill.line(to: NSPoint(x: 0, y: base))
                hill.curve(to: NSPoint(x: side, y: base + 8), controlPoint1: NSPoint(x: side / 3, y: base + swing),
                           controlPoint2: NSPoint(x: side * 2 / 3, y: base - swing))
                hill.line(to: NSPoint(x: side, y: 0))
                hill.close()
                hill.fill()
            }
            return true
        }
    }

    /// The module plumbing on its own: who wins the live notch, and in what order pops show.
    private static func checkCore() {
        let a = FakeModule(id: "a", priority: 4), b = FakeModule(id: "b", priority: 1), c = FakeModule(id: "c", priority: nil)
        check(PriorityResolver.resolve([a, b, c])?.id == "b", "resolver picks the smallest priority")
        check(PriorityResolver.resolve([c]) == nil, "resolver: nothing active means closed")
        check(PriorityResolver.resolve([FakeModule(id: "x", priority: 2), FakeModule(id: "y", priority: 2)])?.id == "x",
              "resolver: ties go to the first registered")
        check(PriorityResolver.resolve([a, b], order: ["a", "b"])?.id == "a", "a custom order beats the built-in priorities")
        check(PriorityResolver.resolve([a, b], order: ["b", "a"])?.id == "b", "custom order is followed both ways")

        let registry = AppModels.registry
        let savedModules = savedSettings(prefix: "modules.")
        let savedPomodoro = savedSettings(prefix: "pomodoro.")
        registry.onlyForTesting = ["pomodoro"]
        AppModels.pomodoro.timer.runForTesting(phase: .focus, secondsLeft: 300, paused: true)
        registry.resolve()
        check(registry.active?.id == "pomodoro", "enabled module takes the live notch")
        registry.setEnabled("pomodoro", false)
        check(registry.active == nil, "a switched-off module never takes the live notch")
        check(!registry.enabledModules.contains { $0.id == "pomodoro" }, "a switched-off module shows no card")
        registry.setEnabled("pomodoro", true)
        AppModels.pomodoro.timer.reset()
        restoreSettings(savedPomodoro, prefix: "pomodoro.")
        AppModels.pomodoro.timer.restore()
        registry.onlyForTesting = nil
        restoreSettings(savedModules, prefix: "modules.")
        registry.setOrder(UserDefaults.standard.stringArray(forKey: "modules.order"))

        let queue = PopQueue()
        queue.enqueue(NotchPop(kind: .music) { EmptyView() })
        queue.enqueue(NotchPop(kind: .music) { EmptyView() })
        queue.enqueue(NotchPop(kind: .claude) { EmptyView() })
        queue.enqueue(NotchPop(kind: .pomodoro) { EmptyView() })
        check(queue.current?.kind == .music && queue.pending.map(\.kind) == [.pomodoro, .claude, .music],
              "pop queue keeps the showing pop and orders the rest Pomodoro, Claude, music")
        queue.dismiss()
        check(queue.current?.kind == .pomodoro, "pop queue moves on to the next pop")
        queue.clear()
        queue.canShow = { false }
        queue.enqueue(NotchPop(kind: .claude) { EmptyView() })
        check(queue.current == nil, "no pops while expanded")
    }

    @MainActor
    private final class FakeModule: NotchModule {
        let id: String
        let livePriority: Int?
        let pops = AsyncStream<NotchPop> { $0.finish() }
        init(id: String, priority: Int?) { self.id = id; livePriority = priority }
        func liveLeading() -> AnyView { AnyView(EmptyView()) }
        func liveTrailing() -> AnyView { AnyView(EmptyView()) }
        func expandedCard() -> AnyView? { nil }
        func setVisible(_ visible: Bool) {}
    }

    // MARK: Helpers

    /// A Pomodoro pop is showing or next in line (a real Claude pop may have arrived during the test).
    private static func pomodoroPopped() -> Bool {
        let queue = NotchWindowController.shared.model.registry.popQueue
        return queue.current?.kind == .pomodoro || queue.pending.contains { $0.kind == .pomodoro }
    }

    /// The app's own saved settings starting with `prefix` (not the registered defaults).
    private static func savedSettings(prefix: String) -> [String: Any] {
        let domain = UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "") ?? [:]
        return domain.filter { $0.key.hasPrefix(prefix) }
    }

    /// Puts settings starting with `prefix` back exactly as they were, removing any the test added.
    private static func restoreSettings(_ saved: [String: Any], prefix: String) {
        let defaults = UserDefaults.standard
        for key in savedSettings(prefix: prefix).keys where saved[key] == nil { defaults.removeObject(forKey: key) }
        for (key, value) in saved { defaults.set(value, forKey: key) }
    }

    private static func wait(_ seconds: Double) async {
        try? await Task.sleep(for: .seconds(seconds))
    }

    private static func check(_ ok: Bool, _ what: String) {
        if !ok { failures += 1 }
        log("\(ok ? "PASS" : "FAIL")  \(what)")
    }

    private static func log(_ line: String) {
        report.append(line)
        print(line)
    }

    private static func clickStatusItem() async {
        StatusItemController.shared.statusButton?.performClick(nil)
        await wait(0.8)
    }

    private static func closePopover() async {
        StatusItemController.shared.close()
        await wait(0.4)
    }

    private static func popoverWindow() -> NSWindow? { StatusItemController.shared.panel }

    /// How many working menu bar icons this app has: status windows holding a button, placed in the menu bar.
    private static func visibleIcons() -> Int {
        let bars = NSApp.windows.filter { String(describing: type(of: $0)).contains("StatusBar") }
        log("   status windows: " + bars.map {
            "vis=\($0.isVisible) button=\(find(NSStatusBarButton.self, in: $0.contentView) != nil) frame=\(NSStringFromRect($0.frame))"
        }.joined(separator: ", "))
        return bars.filter { $0.isVisible && find(NSStatusBarButton.self, in: $0.contentView) != nil }.count
    }

    private static func find<T: NSView>(_ type: T.Type, in view: NSView?) -> T? {
        guard let view else { return nil }
        if let match = view as? T { return match }
        for sub in view.subviews { if let match = find(type, in: sub) { return match } }
        return nil
    }

    /// Whether anything in the window repeats: a Core Animation layer (status dot, working dots, visualizer)
    /// carrying an animation.
    private static func animationsRunning(in window: NSWindow) async -> Bool {
        await wait(0.3)
        func layers(_ layer: CALayer) -> [CALayer] { [layer] + (layer.sublayers ?? []).flatMap(layers) }
        guard let root = window.contentView?.layer else { return false }
        let animating = layers(root).filter { !($0.animationKeys() ?? []).isEmpty }
        log("   \(animating.count) animating layers"
            + animating.prefix(4).map { " \(type(of: $0)) \($0.animationKeys() ?? [])" }.joined())
        return !animating.isEmpty
    }

    /// Every tab of the open notch: 600 wide, the height following the page, nothing overlapping or spilling out,
    /// and a picture. With `variants`, Home is also checked with the Pomodoro running and with no music.
    private static func checkTabs(_ label: String, variants: Bool = false) async {
        let notch = NotchWindowController.shared
        guard let screen = notch.screens.first?.screen else { return }
        func verify(_ what: String, _ name: String) {
            let overlaps = LayoutProbe.overlaps(prefix: "")
            check(overlaps.isEmpty, "\(label): nothing overlaps on \(what)"
                  + (overlaps.isEmpty ? "" : " — " + overlaps.map { "\($0.0)×\($0.1)" }.joined(separator: ", ")))
            let outside = LayoutProbe.frames.filter { $0.value.minX < -0.5 || $0.value.maxX > ExpandedPanel.width + 0.5 }
            check(outside.isEmpty, "\(label): \(what) stays inside the panel" + (outside.isEmpty ? "" : " — \(outside.keys.sorted())"))
            check(!LayoutProbe.frames.isEmpty, "\(label): \(what) was measured")
            if let w = notch.window { snapshot(w, name) }
        }
        var heights: [NotchTab: CGFloat] = [:]
        for tab in NotchTab.allCases {
            UserDefaults.standard.set(tab.rawValue, forKey: NotchTab.storageKey)
            if !notch.model.expanded { notch.open(on: screen.display) }
            await wait(0.2)
            await waitForPage(tab)
            heights[tab] = notch.model.contentHeight
            let size = screen.size(for: .expanded, contentHeight: notch.model.contentHeight)
            check(abs(size.width - (ExpandedPanel.width + 20)) < 0.5 && notch.window?.frame.size == NotchWindowController.windowSize,
                  "\(label): \(tab.title) is 600 wide and the window never resizes")
            verify(tab.title, "tab-\(tab.rawValue)-\(label)")
        }
        check(abs((heights[.home] ?? 0) - HomePage.height) < 1, "\(label): Home cards are \(Int(HomePage.height)) pt tall (\(Int(heights[.home] ?? 0)))")
        check((heights[.music] ?? 0) > (heights[.home] ?? 0) + 10,
              "\(label): the notch height follows the page (home \(Int(heights[.home] ?? 0)), music \(Int(heights[.music] ?? 0)))")
        if variants {
            let timer = AppModels.pomodoro.timer
            UserDefaults.standard.set(NotchTab.home.rawValue, forKey: NotchTab.storageKey)
            timer.task = "A long task name that has to be cut off with an ellipsis somewhere"
            timer.runForTesting(phase: .focus, secondsLeft: 24 * 60 + 59)
            await wait(0.8)
            verify("Home with the Pomodoro running", "tab-home-focus-\(label)")
            UserDefaults.standard.set(NotchTab.focus.rawValue, forKey: NotchTab.storageKey)
            await waitForPage(.focus)
            verify("Focus while running", "tab-focus-running-\(label)")
            timer.stopToSetup()
            AppModels.music.bridge.injectForTesting(track: nil, playing: false)
            UserDefaults.standard.set(NotchTab.home.rawValue, forKey: NotchTab.storageKey)
            await waitForPage(.home)
            check(LayoutProbe.frames["home.startMusic"] != nil, "\(label): Home offers Play music when nothing plays")
            verify("Home with no music", "tab-home-nomusic-\(label)")
        }
        notch.close()
        await wait(0.6)
    }

    /// Waits (up to 2 s) until only `tab`'s page is left: the one switched away from has faded out with its probes.
    private static func waitForPage(_ tab: NotchTab) async {
        await wait(0.8)
        let others = NotchTab.allCases.filter { $0 != tab }.map { $0.rawValue + "." }
        for _ in 0..<12 where LayoutProbe.frames.keys.contains(where: { key in others.contains { key.hasPrefix($0) } }) {
            await wait(0.1)
        }
    }

    /// Opens the notch on one page, saves a picture of it, and closes it again.
    private static func snapshotExpanded(tab: NotchTab, _ name: String, keepOpen: Bool = false) async {
        let notch = NotchWindowController.shared
        UserDefaults.standard.set(tab.rawValue, forKey: NotchTab.storageKey)
        if !notch.model.expanded { notch.open() }
        await wait(1.0)
        if let w = notch.window { snapshot(w, name) }
        if !keepOpen {
            notch.close()
            await wait(0.6)
        }
    }

    private static func snapshot(_ window: NSWindow, _ name: String) {
        guard let view = window.contentView, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        // Composite on a desktop-like grey so the glass and black edges are visible in the picture.
        let size = view.bounds.size
        let image = NSImage(size: size)
        image.lockFocus()
        NSColor(srgbRed: 0.32, green: 0.34, blue: 0.38, alpha: 1).setFill()
        NSRect(origin: .zero, size: size).fill()
        rep.draw(in: NSRect(origin: .zero, size: size))
        image.unlockFocus()
        guard let tiff = image.tiffRepresentation, let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:])
        else { return }
        try? png.write(to: out.appendingPathComponent("\(name).png"))
        log("saved \(name).png")
    }
}
