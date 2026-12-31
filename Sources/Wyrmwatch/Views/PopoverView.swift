import Guilloche
import SwiftUI

struct PopoverView: View {
    @EnvironmentObject var sessions: SessionMonitor
    @EnvironmentObject var usage: UsageTracker
    @EnvironmentObject var limits: PlanLimitClient
    @EnvironmentObject var recent: RecentSessionStore
    @EnvironmentObject var display: DisplayModeController
    /// Shown as the Claude page of the open notch: limits on the left, sessions / recent / usage on the right,
    /// at the panel's fixed size.
    var inNotch = false
    @State private var showSettings = false
    @AppStorage("popoverTab") private var tab = 0 // 0 = now, 1 = recent, 2 = usage
    @State private var range = 0 // 0 = today, 1 = week
    @State private var hoveredBar: Int?
    @State private var refreshTurns = 0.0
    /// Measured height of the current tab's content; the popover shrinks to fit it.
    @State private var contentHeight: CGFloat = 300
    private let maxContentHeight: CGFloat = 470
    /// The menu bar window. It doesn't follow SwiftUI size changes by itself, so `fitWindow` resizes it.
    @State private var window: NSWindow?

    var body: some View {
        let _ = Perf.count("claude page redraw")
        Group {
            if inNotch {
                claudePage
            } else {
                menuBarWindow
            }
        }
        .onAppear {
            usage.refresh()
            Task { await limits.refreshIfStale() }
            if tab == 1 { loadRecent() }
        }
        .onChange(of: tab) { _, t in if t == 1 { loadRecent() } }
        .preferredColorScheme(.dark)
    }

    /// The popover as it appears from the menu bar: a rounded black sheet, its top in dragon hide, that shrinks to fit.
    private var menuBarWindow: some View {
        let sheet = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return content
            .background(GeometryReader { geo in
                Color.clear.preference(key: PopoverHeightKey.self, value: geo.size.height)
            })
            .frame(maxHeight: .infinity, alignment: .top)
            .background(alignment: .top) { HideBackdrop() }
            .background(Palette.bg)
            .background(GlassBackground())
            .overlay { ConfettiView(trigger: sessions.finishCount) }
            .clipShape(sheet)
            .overlay(sheet.strokeBorder(Palette.rim, lineWidth: 1))
            .background(WindowReader { w in
                guard window !== w else { return }
                // Let the glass show through the window itself.
                w.isOpaque = false
                w.backgroundColor = .clear
                window = w
            })
            .onPreferenceChange(PopoverHeightKey.self) { fitWindow(height: $0) }
            .onChange(of: window) { _, _ in fitWindow(height: popoverHeight) }
    }

    /// The Claude page in the open notch: the session limit on the dial with the week as its inner arc; the running
    /// sessions on the left; past sessions or token use on the right.
    private var claudePage: some View {
        let session = limits.windows.first { $0.id == "five_hour" }
        let week = limits.windows.first { $0.id == "seven_day" }
        return DialPage {
            VStack(alignment: .leading, spacing: 6) {
                SectionTitle("Running") {
                    Text(runningLine).cardLabel()
                }
                .padding(.horizontal, 4)
                .onHide()
                ScrollView(.vertical, showsIndicators: false) { sessionRows(compact: true).padding(4) }
                    .frame(maxHeight: .infinity)
                    .background(Recess(active: sessions.busyCount > 0))
                    .clipShape(Radius.shape(Radius.card))
            }
            .probe("claude.running")
        } middle: {
            LimitDial(session: session, week: week, diameter: PageSize.dial, caption: "Session")
                .overlay(alignment: .center) {
                    Text(week.map { "Week \(Int($0.utilization.rounded()))%" } ?? limits.error ?? "")
                        .font(.app(11))
                        .foregroundStyle(week.map { Palette.level($0.utilization, base: Palette.silver) } ?? Palette.text2)
                        .monospacedDigit()
                        .multilineTextAlignment(.center)
                        .lineLimit(week == nil ? 3 : 1)
                        .frame(width: 104)
                        .offset(y: 34)
                }
                .help(limits.error ?? session?.resetsAt.map(formatReset) ?? "")
                .probe("claude.dial")
        } right: {
            VStack(spacing: 6) {
                PillToggle(options: ["Recent", "Usage"], selection: Binding(get: { tab == 2 ? 1 : 0 }, set: { tab = $0 + 1 }), fill: true)
                    .probe("claude.tabs")
                ScrollView(.vertical, showsIndicators: false) {
                    Group {
                        if tab == 2 { tokens(compact: true).padding(8) } else { recentRows(compact: true).padding(4) }
                    }
                    .id(tab == 2)
                    .transition(.opacity)
                }
                .frame(maxHeight: .infinity)
                .background(Recess())
                .clipShape(Radius.shape(Radius.card))
                .probe("claude.list")
            }
        }
        .onAppear { if tab != 2 { loadRecent() } }
    }

    private var runningLine: String {
        if sessions.waitingCount > 0 { return "\(sessions.waitingCount) waiting" }
        if sessions.busyCount > 0 { return "\(sessions.busyCount) working" }
        return sessions.sessions.isEmpty ? "" : "\(sessions.sessions.count) idle"
    }

    private var content: some View {
        // Header and tabs pinned on top; the body is exactly as tall as its content (scrolling past a max),
        // so there is no empty space and nothing floats in the middle.
        VStack(spacing: 12) {
            VStack(spacing: 12) {
                header
                if !showSettings {
                    InfoHeaderLine(registry: AppModels.registry)
                    ModuleCardsRow(registry: AppModels.registry)
                    PillToggle(options: ["Now", "Recent", "Usage"], selection: $tab, fill: true)
                }
            }
            .padding([.horizontal, .top], 14)

            ScrollView(.vertical, showsIndicators: false) {
                ZStack(alignment: .top) {
                    if showSettings {
                        SettingsView()
                            .transition(pageTransition)
                    } else {
                        VStack(spacing: 12) {
                            switch tab {
                            case 1: recentCard
                            case 2: tokensCard
                            default:
                                limitsCard
                                sessionsCard
                            }
                        }
                        .id(tab)
                        .transition(pageTransition)
                    }
                }
                .padding([.horizontal, .bottom], 14)
                .padding(.top, 2)
                .frame(maxWidth: .infinity, alignment: .top)
                .background(GeometryReader { geo in
                    Color.clear.preference(key: ContentHeightKey.self, value: geo.size.height)
                })
            }
            .frame(height: min(contentHeight, maxContentHeight))
            .onPreferenceChange(ContentHeightKey.self) { contentHeight = $0 }
        }
        .frame(width: 344)
        .fixedSize(horizontal: false, vertical: true)
    }

    @State private var popoverHeight: CGFloat = 0

    /// How one page of the popover gives way to the next. The old page leaves at once, so the window
    /// resizes a single time, and the new one fades up into place.
    private var pageTransition: AnyTransition {
        .asymmetric(insertion: .opacity.combined(with: .offset(y: 6)), removal: .identity)
    }

    /// Resizes the window to the content, keeping its top edge under the menu bar.
    private func fitWindow(height: CGFloat) {
        popoverHeight = height
        guard let window, height > 0 else { return }
        var frame = window.frame
        let newHeight = window.frameRect(forContentRect: NSRect(x: 0, y: 0, width: frame.width, height: height)).height
        guard abs(newHeight - frame.height) > 0.5 else { return }
        frame.origin.y = frame.maxY - newHeight
        frame.size.height = newHeight
        window.setFrame(frame, display: true, animate: false)
    }

    private func loadRecent() {
        recent.load(excluding: Set(sessions.sessions.compactMap(\.sessionId)))
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 8) {
            WyrmSlot(state: WyrmState.current(sessions: sessions, idleFor: ExpandedPanel.userIdleTime), size: 28)
                .frame(height: 40)

            VStack(alignment: .leading, spacing: 1) {
                Text(showSettings ? "Settings" : "Claude")
                    .font(.app(16, .semibold))
                    .foregroundStyle(Palette.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .contentTransition(.opacity)
                Text(statusLine)
                    .font(.app(11))
                    .foregroundStyle(Palette.text2)
                    .lineLimit(1)
                    .contentTransition(.opacity)
                    .animation(Motion.smooth, value: statusLine)
            }
            .onHide()
            Spacer()
            if !showSettings {
                IconButton(systemName: "arrow.clockwise", help: "Refresh", rotation: refreshTurns) {
                    withAnimation(.smooth(duration: 0.8)) { refreshTurns += 360 }
                    usage.refresh()
                    if tab == 1 { loadRecent() }
                    Task { await limits.refresh() }
                }
            }
            if !showSettings {
                IconButton(systemName: display.isNotch ? "menubar.rectangle" : "rectangle.topthird.inset.filled",
                           help: display.isNotch ? "Show in the menu bar" : "Show in the notch") {
                    display.toggle()
                }
            }
            IconButton(systemName: showSettings ? "xmark" : "gearshape.fill", help: "Settings") {
                withAnimation(Motion.smooth) { showSettings.toggle() }
            }
        }
        .padding(.horizontal, 2)
    }


    private var statusLine: String {
        let busy = sessions.busyCount
        let waiting = sessions.waitingCount
        if sessions.sessions.isEmpty { return "No sessions running" }
        if busy > 0 { return busy == 1 ? "1 session working" : "\(busy) sessions working" }
        if waiting > 0 { return waiting == 1 ? "1 waiting for you" : "\(waiting) waiting for you" }
        return "Nothing working"
    }

    // MARK: Limits

    private var limitsCard: some View {
        let session = limits.windows.first { $0.id == "five_hour" }
        let week = limits.windows.first { $0.id == "seven_day" }
        let extras = limits.windows.filter { !["five_hour", "seven_day"].contains($0.id) }

        return VStack(alignment: .leading, spacing: 12) {
            SectionTitle("Plan limits") {
                if let error = limits.error {
                    Image(systemName: "exclamationmark.circle.fill")
                        .foregroundStyle(Palette.text2)
                        .help(error)
                }
            }
            if limits.windows.isEmpty {
                Text(limits.error ?? "Checking your limits…")
                    .font(.app(13))
                    .foregroundStyle(Palette.text2)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    LimitBar(title: "Session", percent: session?.utilization,
                             subtitle: session?.resetsAt.map(formatReset) ?? "")
                    if let forecast = limits.forecast {
                        ForecastLine(forecast: forecast)
                            .transition(.opacity.combined(with: .offset(y: -4)))
                    }
                }
                .animation(Motion.smooth, value: limits.forecast)
                LimitBar(title: "Week", percent: week?.utilization,
                         subtitle: week?.resetsAt.map(formatReset) ?? "")
                ForEach(extras) { w in
                    Chip(label: w.title, value: "\(Int(w.utilization.rounded()))%",
                         color: Palette.level(w.utilization, base: Palette.steel))
                }
            }
        }
        .card()
    }

    // MARK: Sessions

    private var sessionsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle("Sessions") {
                if !sessions.sessions.isEmpty {
                    Text("\(sessions.sessions.count)")
                        .font(.app(11, .semibold))
                        .foregroundStyle(Palette.text)
                        .monospacedDigit()
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .overlay(Capsule(style: .circular).strokeBorder(Palette.hairline, lineWidth: 1))
                        .contentTransition(.numericText())
                }
            }
            sessionRows()
        }
        .card()
    }

    @ViewBuilder private func sessionRows(compact: Bool = false) -> some View {
        if sessions.sessions.isEmpty {
            Text("Start `claude` in a terminal and it shows up here.")
                .font(.app(13))
                .foregroundStyle(Palette.text2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(compact ? 8 : 0)
                .padding(.vertical, compact ? 0 : 4)
        } else {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                VStack(spacing: 2) {
                    ForEach(sessions.sessions) { SessionRow(session: $0, now: context.date, compact: compact) }
                }
            }
        }
    }

    // MARK: Recent

    private var recentCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle("Pick up where you left off")
            recentRows()
        }
        .card()
    }

    @ViewBuilder private func recentRows(compact: Bool = false) -> some View {
        if recent.items.isEmpty {
            Text(recent.loaded ? "No past sessions yet." : "Looking for past sessions…")
                .font(.app(13))
                .foregroundStyle(Palette.text2)
                .padding(compact ? 8 : 0)
                .padding(.vertical, compact ? 0 : 4)
        } else {
            VStack(spacing: 2) {
                ForEach(recent.items) { RecentRow(session: $0, compact: compact) }
            }
        }
    }

    // MARK: Tokens

    private var tokensCard: some View { tokens().card() }

    private func tokens(compact: Bool = false) -> some View {
        let week = range == 1
        let summary = week ? usage.lastSevenDays : usage.today
        let values = week ? usage.weekByDay : usage.todayByHour
        let models = week ? usage.weekByModel : usage.todayByModel
        let hour = Calendar.current.component(.hour, from: Date())

        let bigNumber = hoveredBar.map { values.indices.contains($0) ? values[$0] : 0 } ?? summary.total
        let caption: String = {
            guard let i = hoveredBar else { return week ? "tokens this week" : "tokens today" }
            return week ? "on \(weekdayLabels[i])" : String(format: "at %02d:00", i)
        }()

        return VStack(alignment: .leading, spacing: compact ? 8 : 12) {
            SectionTitle("Tokens") {
                PillToggle(options: ["Today", "Week"], selection: $range)
            }

            let number = Text(formatTokens(bigNumber))
                .font(.app(28, .semibold))
                .monospacedDigit()
                .foregroundStyle(hoveredBar == nil ? Palette.text : Palette.ice)
                .contentTransition(.numericText())
                .animation(Motion.quick, value: bigNumber)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            let what = Text(caption).font(.app(compact ? 11 : 13)).foregroundStyle(Palette.text2)
            if compact {
                VStack(alignment: .leading, spacing: 0) { number; what }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 8) { number; what }
            }

            InteractiveBars(
                values: values,
                labels: week ? weekdayLabels : ["00", "06", "12", "18"],
                current: week ? 6 : hour,
                future: week ? nil : hour + 1,
                height: compact ? 40 : 60,
                hovered: $hoveredBar
            )
            .id(range) // regrow the bars when switching ranges

            // Side by side, or one under the other in the notch's narrow column.
            let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: compact ? 1 : 2)
            LazyVGrid(columns: columns, spacing: compact ? 4 : 6) {
                Group {
                    Chip(label: "Output", value: formatTokens(summary.output), color: Palette.silver)
                    Chip(label: "Input", value: formatTokens(summary.input), color: Palette.silver)
                    Chip(label: "Cache", value: formatTokens(summary.cacheRead + summary.cacheWrite), color: Palette.text3)
                    Chip(label: "Replies", value: summary.messages.formatted(), color: Palette.text)
                }
            }

            if !models.isEmpty {
                Text(modelLine(models))
                    .font(.app(11))
                    .foregroundStyle(Palette.text3)
            }
        }
    }

    private func modelLine(_ models: [ModelUsage]) -> String {
        let total = max(models.reduce(0) { $0 + $1.summary.total }, 1)
        return models.prefix(3).map {
            "\(prettyModelName($0.model)) \(Int((Double($0.summary.total) / Double(total) * 100).rounded()))%"
        }.joined(separator: "  ·  ")
    }

    private var weekdayLabels: [String] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        return (0..<7).map { i in
            cal.date(byAdding: .day, value: i - 6, to: today)!.formatted(.dateTime.weekday(.abbreviated))
        }
    }
}

/// The hide behind the top of the popover, at rest: the pattern starts at the menu bar icon and fades to black.
private struct HideBackdrop: View {
    @State private var texture: HideTexture?

    var body: some View {
        ZStack(alignment: .top) {
            if let texture {
                Image(decorative: texture.restImage, scale: HideTexture.pixelsPerPoint)
                    // The middle of the pattern, where the scales run together, stays out of sight.
                    .offset(y: HideTexture.area.minY - 20)
                    .mask(LinearGradient(colors: [.black.opacity(0.7), .clear], startPoint: .top, endPoint: .bottom))
                    .transition(.opacity)
            }
        }
        .frame(width: 344, height: 210, alignment: .top)
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { HideTexture.load { made in withAnimation(Motion.smooth) { texture = made } } }
    }
}

// MARK: - Session row

/// Date, time and next event under the header, unless Info is switched off.
struct InfoHeaderLine: View {
    @ObservedObject var registry: ModuleRegistry

    var body: some View {
        if registry.isEnabled("info") {
            InfoStrip(calendar: AppModels.info.calendar)
        }
    }
}

/// The modules' own cards side by side (Pomodoro, Now Playing), between the header and the Claude tabs.
struct ModuleCardsRow: View {
    @ObservedObject var registry: ModuleRegistry

    var body: some View {
        let cards = registry.enabledModules.compactMap { module in module.expandedCard().map { (module.id, $0) } }
        if !cards.isEmpty {
            VStack(spacing: 8) {
                ForEach(cards, id: \.0) { $0.1 }
            }
        }
    }
}

struct SessionRow: View {
    let session: LiveSession
    let now: Date
    /// Smaller, for the notch's narrow column.
    var compact = false
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 8) {
            ZStack {
                Circle()
                    .strokeBorder(session.isBusy ? Palette.accent : session.isWaiting ? Palette.ice : Palette.unlit, lineWidth: 1)
                    .frame(width: compact ? 26 : 32, height: compact ? 26 : 32)
                if session.isBusy {
                    WorkingBadge(hovering: hovering)
                        .transition(.scale.combined(with: .opacity))
                } else {
                    Image(systemName: session.isWaiting ? "questionmark" : "checkmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(session.isWaiting ? Palette.text : Palette.silver)
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                }
            }

            VStack(alignment: .leading, spacing: 1) {
                Text(session.displayName)
                    .font(.app(13, .semibold))
                    .foregroundStyle(Palette.text)
                    .lineLimit(1)
                Text(detail)
                    .font(.app(11))
                    .foregroundStyle(session.isBusy || session.isWaiting ? Palette.silver : Palette.text3)
                    .monospacedDigit()
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            Image(systemName: "arrow.up.forward.app")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Palette.text3)
                .opacity(hovering ? 1 : 0)
                .offset(x: hovering ? 0 : -6)
        }
        .padding(.horizontal, compact ? 6 : 8)
        .padding(.vertical, compact ? 5 : 8)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(hovering ? Palette.hover : .clear)
        )
        .padding(.horizontal, compact ? 0 : -8)
        .contentShape(Rectangle())
        .onHover { h in withAnimation(Motion.quick) { hovering = h } }
        .onTapGesture { TerminalLauncher.focus(session) }
        .contextMenu {
            Button("Jump to session") { TerminalLauncher.focus(session) }
            Button("Show in Finder") { TerminalLauncher.revealInFinder(session) }
        }
        .animation(Motion.smooth, value: session.isBusy)
        .help("Jump to this session · \(session.folder)")
    }

    private var detail: String {
        let elapsed = session.statusSince.map { formatClock(now.timeIntervalSince($0)) } ?? ""
        if session.isBusy { return "Working · \(elapsed)" }
        if session.isWaiting { return "\(compact ? "Waiting" : "Waiting for you") · \(elapsed)" }
        return "Done · \(session.shortFolder)"
    }
}

private struct PopoverHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// Hands back the NSWindow a SwiftUI view lives in.
private struct WindowReader: NSViewRepresentable {
    let onWindow: (NSWindow) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async { if let window = view.window { onWindow(window) } }
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        DispatchQueue.main.async { if let window = view.window { onWindow(window) } }
    }
}

private struct ContentHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

// MARK: - Recent row

struct RecentRow: View {
    let session: RecentSession
    /// Smaller, for the notch's narrow column.
    var compact = false
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: hovering ? "play.fill" : "bubble.left")
                .font(.system(size: 11, weight: hovering ? .semibold : .regular))
                .foregroundStyle(hovering ? Palette.onSilver : Palette.silver)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: compact ? 26 : 32, height: compact ? 26 : 32)
                .background(Circle().fill(hovering ? Palette.silver : .clear))
                .overlay(Circle().strokeBorder(Palette.unlit, lineWidth: hovering ? 0 : 1))

            VStack(alignment: .leading, spacing: 1) {
                Text(session.title)
                    .font(.app(13, .semibold))
                    .foregroundStyle(Palette.text)
                    .lineLimit(1)
                Text("\(session.shortFolder) · \(session.lastActive.formatted(.relative(presentation: .named)))")
                    .font(.app(11))
                    .foregroundStyle(Palette.text3)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            if hovering {
                Text("Resume")
                    .font(.app(11))
                    .foregroundStyle(Palette.silver)
                    .transition(.opacity.combined(with: .move(edge: .trailing)))
            }
        }
        .padding(.horizontal, compact ? 6 : 8)
        .padding(.vertical, compact ? 5 : 8)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(hovering ? Palette.hover : .clear)
        )
        .padding(.horizontal, compact ? 0 : -8)
        .contentShape(Rectangle())
        .onHover { h in withAnimation(Motion.quick) { hovering = h } }
        .onTapGesture { TerminalLauncher.resume(sessionId: session.id, cwd: session.cwd) }
        .contextMenu {
            Button("Resume in Terminal") { TerminalLauncher.resume(sessionId: session.id, cwd: session.cwd) }
            if let cwd = session.cwd {
                Button("Show in Finder") { NSWorkspace.shared.open(URL(fileURLWithPath: cwd)) }
                Button("Copy resume command") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString("cd '\(cwd)' && claude --resume \(session.id)", forType: .string)
                }
            }
        }
        .help("Resume in a new Terminal window")
    }
}

// MARK: - Forecast

/// One line under the session bar saying where the limit is heading at the current pace.
struct ForecastLine: View {
    let forecast: LimitForecast

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .regular))
                .contentTransition(.symbolEffect(.replace))
            Text(text)
                .contentTransition(.opacity)
        }
        .font(.app(11))
        .foregroundStyle(color)
        .frame(maxWidth: .infinity, alignment: .leading)
        .help("Based on how fast your session limit has filled over the last 30 minutes.")
    }

    private var minutesLeft: Double? {
        if case .hitsLimit(let at) = forecast { return at.timeIntervalSinceNow / 60 }
        return nil
    }

    private var symbol: String {
        switch forecast {
        case .idle: return "pause.circle"
        case .makesIt: return "checkmark.circle"
        case .hitsLimit: return "hourglass"
        }
    }

    private var text: String {
        switch forecast {
        case .idle: return "Steady, no usage in the last few minutes"
        case .makesIt: return "On pace to last until the reset"
        case .hitsLimit(let at): return "At this pace, full at \(at.formatted(date: .omitted, time: .shortened))"
        }
    }

    private var color: Color {
        guard let minutesLeft else { return forecast == .idle ? Palette.text3 : Palette.steel }
        return minutesLeft < 30 ? Palette.warn : Palette.text2
    }
}

// MARK: - Formatting

func formatTokens(_ n: Int) -> String {
    let d = Double(n)
    switch d {
    case 1_000_000_000...: return String(format: "%.2fB", d / 1_000_000_000)
    case 1_000_000...: return String(format: "%.1fM", d / 1_000_000)
    case 1_000...: return String(format: "%.1fK", d / 1_000)
    default: return "\(n)"
    }
}

/// 2:54, 15:03, 1:02:10
func formatClock(_ t: TimeInterval) -> String {
    let s = max(0, Int(t))
    if s >= 3600 { return String(format: "%d:%02d:%02d", s / 3600, s % 3600 / 60, s % 60) }
    return String(format: "%d:%02d", s / 60, s % 60)
}

func formatReset(_ date: Date) -> String {
    let s = date.timeIntervalSinceNow
    if s <= 0 { return "resetting now" }
    if s < 24 * 3600 {
        let h = Int(s) / 3600, m = Int(s) % 3600 / 60
        return h > 0 ? "resets in \(h)h \(m)m" : "resets in \(m)m"
    }
    return "resets " + date.formatted(.dateTime.weekday(.abbreviated).hour().minute())
}
