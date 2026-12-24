import SwiftUI

/// Home: three cards side by side, all 118 pt tall, 8 pt apart, widths 1 : 1.25 : 1 — Claude, Music, Focus.
/// One big number (or the song) per card.
struct HomePage: View {
    @ObservedObject var bridge: MusicBridge
    @ObservedObject var timer: PomodoroTimer
    @ObservedObject var limits: PlanLimitClient
    @ObservedObject var sessions: SessionMonitor
    var coverSpace: Namespace.ID?
    static let height: CGFloat = 120
    /// Every card ends the same way, so the three scale bars sit on one line: the bar, a gap, then a footer
    /// (buttons, or the status line) of one height.
    static let footer: CGFloat = 32
    static let barGap: CGFloat = 8

    var body: some View {
        GeometryReader { geo in
            let unit = (geo.size.width - 16) / 3.25
            HStack(spacing: 8) {
                ClaudeCard(limits: limits, sessions: sessions)
                    .frame(width: unit)
                    .probe("home.claude")
                    .cardAppear(0)
                MusicCard(bridge: bridge, coverSpace: coverSpace)
                    .frame(width: unit * 1.25)
                    .probe("home.music")
                    .cardAppear(1)
                FocusCard(timer: timer)
                    .frame(width: unit)
                    .probe("home.focus")
                    .cardAppear(2)
            }
        }
        .frame(height: Self.height)
    }
}

// MARK: - Claude

/// "Claude" (with a red dot and "working" while busy), the session limit as the big number,
/// and one status line: what Claude is doing, and when the limit resets.
private struct ClaudeCard: View {
    @ObservedObject var limits: PlanLimitClient
    @ObservedObject var sessions: SessionMonitor

    var body: some View {
        let percent = limits.fiveHourPercent
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text("Claude").cardLabel()
                Spacer(minLength: 4)
                if sessions.busyCount > 0 || sessions.waitingCount > 0 {
                    HStack(spacing: 4) {
                        ClaudeStatusDot(working: sessions.busyCount > 0, waiting: sessions.waitingCount > 0)
                        Text(sessions.busyCount > 0 ? "working" : "waiting").font(.app(11)).foregroundStyle(Palette.text2)
                    }
                    .fixedSize()
                }
            }
            Spacer(minLength: 2)
            Text(percent.map { "\(Int($0.rounded()))%" } ?? "–")
                .bigNumber()
                .foregroundStyle(Palette.level(percent ?? 0, base: Palette.text))
                .contentTransition(.numericText())
                .animation(Motion.smooth, value: percent)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            ThinBar(fraction: (percent ?? 0) / 100, color: Palette.level(percent ?? 0, base: Palette.accent))
                .probe("home.claude.bar")
            Text(statusLine).cardLabel()
                .frame(height: HomePage.footer, alignment: .leading)
                .padding(.top, HomePage.barGap)
        }
        .notchCard(active: sessions.busyCount > 0)
    }

    /// "Editing HomePage.swift · resets in 3h 20m", or the project name when there's no activity to show.
    private var statusLine: String {
        let active = sessions.sessions.first { $0.isWaiting } ?? sessions.sessions.first { $0.isBusy }
        let what: String? = active.map { session in
            // The dot already says waiting; the line says where.
            session.isWaiting ? session.displayName : (sessions.activity[session.pid] ?? session.displayName)
        } ?? sessions.sessions.first?.displayName
        let reset = limits.windows.first { $0.id == "five_hour" }?.resetsAt.map(formatReset)
        return [what, reset].compactMap { $0 }.joined(separator: " · ").ifEmpty("No session running")
    }
}

// MARK: - Music

/// Cover (46 pt), title and artist; the song's progress; previous, play/pause, next. "Play music" when nothing plays.
private struct MusicCard: View {
    @ObservedObject var bridge: MusicBridge
    var coverSpace: Namespace.ID?
    @Environment(\.animationsPaused) private var paused

    var body: some View {
        Group {
            if let track = bridge.track {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 8) {
                        CoverArt(image: bridge.artwork, id: track.id, size: 46, radius: Radius.preset)
                            .modifier(MatchedCover(space: coverSpace))
                            .probe("home.cover")
                        VStack(alignment: .leading, spacing: 2) {
                            Text(track.title).songTitle()
                            Text(track.artist).cardLabel()
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .probe("home.title")
                    }
                    Spacer(minLength: 6)
                    TimelineView(.animation(minimumInterval: 1, paused: paused || !bridge.isPlaying)) { context in
                        ThinBar(fraction: bridge.currentPosition(at: context.date) / max(track.duration, 1), color: Palette.text)
                    }
                    .frame(height: 8)
                    .probe("home.progress")
                    GeometryReader { geo in
                        let unit = (geo.size.width - 12) / 3.3
                        HStack(spacing: 8) {
                            CardButton(systemName: "backward.fill", height: HomePage.footer, help: "Previous") { bridge.previous() }
                                .frame(width: unit)
                            CardButton(systemName: bridge.isPlaying ? "pause.fill" : "play.fill", active: true, height: HomePage.footer,
                                       help: bridge.isPlaying ? "Pause" : "Play") { bridge.playPause() }
                                .frame(width: unit * 1.3)
                            CardButton(systemName: "forward.fill", height: HomePage.footer, help: "Next") { bridge.next() }
                                .frame(width: unit)
                        }
                    }
                    .frame(height: HomePage.footer)
                    .padding(.top, HomePage.barGap)
                    .probe("home.controls")
                }
            } else {
                // Nothing playing: the last song, dimmed, and one button to pick it up again.
                VStack(alignment: .leading, spacing: 0) {
                    if let last = bridge.lastPlayed {
                        HStack(spacing: 8) {
                            CoverArt(image: bridge.lastArtwork, id: last.id, size: 46, radius: Radius.preset)
                                .opacity(0.6)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(last.title).font(.app(13, .semibold)).foregroundStyle(Palette.text2).lineLimit(1)
                                Text(last.artist.isEmpty ? "Last played" : "\(last.artist) · last played").cardLabel()
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .probe("home.lastSong")
                    } else {
                        Text("Music").cardLabel()
                        Spacer(minLength: 2)
                        Text("Nothing played yet").font(.app(13)).foregroundStyle(Palette.text3)
                    }
                    Spacer(minLength: 8)
                    CardButton(systemName: "play.fill", title: "Play music", active: true, height: 32) { bridge.startMusic() }
                        .probe("home.startMusic")
                }
            }
        }
        .notchCard()
    }
}

// MARK: - Focus

/// "Focus n/N" or "Break", the time left as the big number, then pause/resume and Stop.
/// When stopped: "Focus" and the 25/5 and 50/10 presets.
private struct FocusCard: View {
    @ObservedObject var timer: PomodoroTimer

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if timer.isActive {
                Text(label).cardLabel()
                Spacer(minLength: 2)
                PomodoroDigits(timer: timer, size: 38, weight: .semibold, color: Palette.text)
                    .tracking(-1)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .opacity(timer.isPaused ? 0.6 : 1)
                    .probe("home.focus.time")
                PhaseBar(timer: timer)
                    .probe("home.focus.bar")
                HStack(spacing: 8) {
                    CardButton(systemName: timer.isPaused ? "play.fill" : "pause.fill", active: true, height: HomePage.footer,
                               help: timer.isPaused ? "Resume" : "Pause") { timer.toggle() }
                    CardButton(systemName: "stop.fill", height: HomePage.footer, help: "Stop") { timer.stopToSetup() }
                }
                .padding(.top, HomePage.barGap)
                .probe("home.focus.buttons")
            } else {
                // Stopped: the last task, how much was done today, and the presets to start it again.
                let today = TaskLog.shared.today.reduce(0) { $0 + $1.minutes }
                HStack(spacing: 8) {
                    Text("Focus").cardLabel()
                    Spacer(minLength: 4)
                    if today > 0 {
                        Text("\(today >= 60 ? "\(today / 60)h \(today % 60)m" : "\(today)m") today").cardLabel().fixedSize()
                    }
                }
                Spacer(minLength: 4)
                Text(lastTask ?? "No task yet")
                    .font(.app(16, .semibold))
                    .foregroundStyle(lastTask == nil ? Palette.text3 : Palette.text)
                    .lineLimit(2)
                    .truncationMode(.tail)
                    .probe("home.focus.task")
                Spacer(minLength: 8)
                HStack(spacing: 8) {
                    PresetButton(title: "25/5") { timer.startPomodoro(.classic) }
                    PresetButton(title: "50/10") { timer.startPomodoro(.long) }
                }
                .probe("home.focus.presets")
            }
        }
        .notchCard(active: timer.isActive)
    }

    /// The task a preset would carry on with: the one in the field, else the newest in the log.
    private var lastTask: String? {
        let name = timer.task.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? TaskLog.shared.recent.first : name
    }

    private var label: String {
        if timer.mode == .countdown { return "Timer" }
        switch timer.phase {
        case .focus: return "Focus \(timer.sessionNumber)/\(timer.sessionsTarget)"
        case .shortBreak: return "Break"
        case .longBreak: return "Long break"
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

extension String {
    func ifEmpty(_ fallback: String) -> String { isEmpty ? fallback : self }
}

/// The running phase's elapsed time as a scale bar; moves once a second, still while paused.
struct PhaseBar: View {
    @ObservedObject var timer: PomodoroTimer

    var body: some View {
        if let end = timer.endDate {
            TimelineView(.periodic(from: end.addingTimeInterval(-100_000), by: 1)) { context in
                // A running timer's bar takes the accent.
                ThinBar(fraction: 1 - timer.fractionLeft(at: context.date),
                        color: timer.isRunning ? Palette.accent : Palette.silver)
            }
            .frame(height: 8)
        } else {
            ThinBar(fraction: 1 - timer.fractionLeft())
        }
    }
}
