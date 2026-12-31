import SwiftUI

/// How every page of the open notch is laid out: one dial under the camera, a column either side of it, mirrored.
struct DialPage<Left: View, Middle: View, Right: View>: View {
    var height: CGFloat = PageSize.dial
    var column: CGFloat = PageSize.column
    /// Where the columns start: in the middle, or both this far from the top.
    var top: CGFloat?
    @ViewBuilder var left: Left
    @ViewBuilder var middle: Middle
    @ViewBuilder var right: Right

    var body: some View {
        HStack(spacing: 0) {
            left.padding(.top, top ?? 0)
                .frame(width: column, height: height, alignment: top == nil ? .leading : .topLeading).cardAppear(1)
            Spacer(minLength: 0)
            middle.cardAppear(0)
            Spacer(minLength: 0)
            right.padding(.top, top ?? 0)
                .frame(width: column, height: height, alignment: top == nil ? .trailing : .topTrailing).cardAppear(1)
        }
        .frame(height: height)
    }
}

/// The pages with one large dial: its diameter, and the columns beside it.
enum PageSize {
    static let dial: CGFloat = 176
    static let column: CGFloat = 194
}

/// Home, laid out like a chronograph: the timer's dial under the camera, Claude's to its left, the song's to its right,
/// each with its few words on the side facing the middle.
struct HomePage: View {
    @ObservedObject var bridge: MusicBridge
    @ObservedObject var timer: PomodoroTimer
    @ObservedObject var limits: PlanLimitClient
    @ObservedObject var sessions: SessionMonitor
    var coverSpace: Namespace.ID?
    static let height: CGFloat = 132
    static let sideDial: CGFloat = 104

    var body: some View {
        DialPage(height: Self.height, column: 218) {
            ClaudeSide(limits: limits, sessions: sessions).probe("home.claude")
        } middle: {
            FocusFace(timer: timer).probe("home.focus")
        } right: {
            MusicSide(bridge: bridge, coverSpace: coverSpace).probe("home.music")
        }
    }
}

// MARK: - Claude

/// The session limit on the dial (the week as its inner arc) with the time to the reset; beside it what Claude is doing.
private struct ClaudeSide: View {
    @ObservedObject var limits: PlanLimitClient
    @ObservedObject var sessions: SessionMonitor

    var body: some View {
        let session = limits.windows.first { $0.id == "five_hour" }
        let week = limits.windows.first { $0.id == "seven_day" }
        HStack(spacing: 12) {
            LimitDial(session: session, week: week, diameter: HomePage.sideDial)
                .probe("home.claude.dial")
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text("Claude").font(.app(13, .semibold)).foregroundStyle(Palette.text)
                    ClaudeStatusDot(working: sessions.busyCount > 0, waiting: sessions.waitingCount > 0)
                }
                Text(doing)
                    .font(.app(11))
                    .foregroundStyle(Palette.text2)
                    .lineLimit(2)
                    .truncationMode(.tail)
                if let week {
                    HStack(spacing: 4) {
                        Text("Week").foregroundStyle(Palette.text2)
                        Text("\(Int(week.utilization.rounded()))%")
                            .foregroundStyle(Palette.level(week.utilization, base: Palette.ice))
                            .monospacedDigit()
                    }
                    .font(.app(11))
                    .lineLimit(1)
                }
            }
            .onHide()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// "Editing HomePage.swift", or which project waits, or that nothing runs.
    private var doing: String {
        if let waiting = sessions.sessions.first(where: \.isWaiting) { return "\(waiting.displayName) is waiting for you" }
        if let busy = sessions.sessions.first(where: \.isBusy) { return sessions.activity[busy.pid] ?? "Working in \(busy.displayName)" }
        return sessions.sessions.first.map { "\($0.displayName) is idle" } ?? "No session running"
    }
}

/// The session limit as a gauge with the week as its inner arc: the percentage, and how long until it resets.
struct LimitDial: View {
    let session: LimitWindow?
    let week: LimitWindow?
    let diameter: CGFloat
    /// What the number is, where there is room to say so.
    var caption: String?

    var body: some View {
        let percent = session?.utilization ?? 0, large = diameter > 150
        Dial(value: percent / 100, inner: (week?.utilization ?? 0) / 100, diameter: diameter, ticks: large ? 60 : 48,
             major: large ? 15 : 12, warn: percent >= 90, dimmed: session == nil) {
            VStack(spacing: 0) {
                if let caption { Text(caption).cardLabel() }
                HStack(alignment: .firstTextBaseline, spacing: 1) {
                    Text(session.map { "\(Int($0.utilization.rounded()))" } ?? "–")
                        .font(.app(large ? 38 : 28, .semibold))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    if session != nil { Text("%").font(.app(large ? 16 : 11, .semibold)).foregroundStyle(Palette.text2) }
                }
                .foregroundStyle(Palette.level(percent, base: Palette.text))
                .animation(Motion.smooth, value: percent)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            }
            .frame(width: diameter * 0.6)
            // The scale is open at the bottom: the reset sits in the gap.
            HStack(spacing: 2) {
                if !large, !reset.isEmpty { Image(systemName: "arrow.clockwise").font(.system(size: 7, weight: .bold)) }
                Text(large && !reset.isEmpty ? "resets in \(reset)" : reset).font(.app(11)).monospacedDigit()
            }
            .foregroundStyle(Palette.text2)
            .lineLimit(1)
            .fixedSize()
            .offset(y: diameter * 0.36)
            .help(session?.resetsAt.map(formatReset) ?? "")
        }
    }

    private var reset: String {
        guard let at = session?.resetsAt else { return "" }
        let left = max(Int(at.timeIntervalSinceNow), 0), h = left / 3600, m = left % 3600 / 60
        return h > 0 ? "\(h)h \(m)m" : "\(m)m"
    }
}

// MARK: - Focus

/// The timer's dial. Running: "Focus n/N" (or Break), the time left, pause and stop. Stopped: the task to carry on with,
/// the length set, a button that starts it and one for another usual length.
private struct FocusFace: View {
    @ObservedObject var timer: PomodoroTimer

    var body: some View {
        let start = timer.quickStarts
        TimerDial(timer: timer, diameter: HomePage.height) {
            VStack(spacing: 0) {
                Text(timer.isActive ? timer.caption : lastTask ?? "Focus")
                    .cardLabel()
                    .frame(maxWidth: 76)
                    .help(timer.isActive ? timer.task : lastTask ?? "")
                PomodoroDigits(timer: timer, size: 28, weight: .semibold, color: Palette.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: 96)
                    .probe("home.focus.time")
                Group {
                    if timer.isActive {
                        HStack(spacing: 6) {
                            RoundButton(systemName: timer.isPaused ? "play.fill" : "pause.fill", diameter: 24, main: true,
                                        help: timer.isPaused ? "Resume" : "Pause") { timer.toggle() }
                            RoundButton(systemName: "stop.fill", diameter: 24, help: "Stop") { timer.stopToSetup() }
                        }
                        .probe("home.focus.buttons")
                    } else {
                        HStack(spacing: 4) {
                            PresetButton(title: start.now.id, main: true, size: 11, height: 20) { timer.startPomodoro(start.now) }.frame(width: 42)
                            PresetButton(title: start.other.id, size: 11, height: 20) { timer.startPomodoro(start.other) }.frame(width: 42)
                        }
                        .probe("home.focus.presets")
                    }
                }
                .frame(height: 26)
                .padding(.top, 2)
            }
            .offset(y: 3)
        }
        .probe("home.focus.dial")
    }

    /// The task a preset would carry on with: the one in the field, else the newest in the log.
    private var lastTask: String? {
        let name = timer.task.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? TaskLog.shared.recent.first : name
    }
}

extension PomodoroTimer {
    /// What is running: "Focus 1/4", "Break", "Long break" or "Timer".
    var caption: String {
        if mode == .countdown { return "Timer" }
        switch phase {
        case .focus: return "Focus \(sessionNumber)/\(sessionsTarget)"
        case .shortBreak: return "Break"
        case .longBreak: return "Long break"
        }
    }
}

// MARK: - Music

/// The cover as a dial with the song's progress round it; beside it title, artist and the controls. When nothing plays:
/// the last song, asleep, and a button to pick it up again.
private struct MusicSide: View {
    @ObservedObject var bridge: MusicBridge
    var coverSpace: Namespace.ID?

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .trailing, spacing: 3) {
                VStack(alignment: .trailing, spacing: 3) {
                    if let track = bridge.track {
                        Text(track.title).songTitle()
                        Text(track.artist).cardLabel()
                    } else if let last = bridge.lastPlayed {
                        Text(last.title).songTitle()
                        Text(last.artist.isEmpty ? "Last played" : last.artist).cardLabel()
                    } else {
                        Text("Music").songTitle()
                        Text("Nothing played yet").cardLabel()
                    }
                }
                .onHide()
                .probe("home.title")
                Group {
                    if bridge.track != nil {
                        HStack(spacing: 6) {
                            RoundButton(systemName: "backward.fill", diameter: 26, help: "Previous") { bridge.previous() }
                            RoundButton(systemName: bridge.isPlaying ? "pause.fill" : "play.fill", diameter: 32, main: true,
                                        help: bridge.isPlaying ? "Pause" : "Play") { bridge.playPause() }
                            RoundButton(systemName: "forward.fill", diameter: 26, help: "Next") { bridge.next() }
                        }
                        .probe("home.controls")
                    } else {
                        CardButton(systemName: "play.fill", title: "Play", active: true, help: "Play music") { bridge.startMusic() }
                            .frame(width: 76)
                            .probe("home.startMusic")
                    }
                }
                .frame(height: 32)
                .padding(.top, 5)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            CoverDial(bridge: bridge, diameter: HomePage.sideDial, coverSpace: coverSpace)
                .probe("home.cover")
        }
    }
}

/// `matchedGeometryEffect` for the album cover, when a namespace is given.
struct MatchedCover: ViewModifier {
    let space: Namespace.ID?

    func body(content: Content) -> some View {
        if let space {
            content.matchedGeometryEffect(id: "cover", in: space)
        } else {
            content
        }
    }
}
