import SwiftUI

/// Black shape that grows out of the camera notch: small outward flares at the top corners, rounded bottom.
struct NotchShape: Shape {
    var flare: CGFloat
    var radius: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(flare, radius) }
        set { flare = newValue.first; radius = newValue.second }
    }

    static func flare(for state: NotchModel.State, virtual: Bool = false) -> CGFloat {
        // The closed virtual notch is a plain pill.
        if virtual, state == .closed { return 0 }
        return state == .closed || state == .live ? 6 : 10
    }

    static func radius(for state: NotchModel.State) -> CGFloat {
        switch state {
        case .closed, .live: return 10
        case .pop: return 22
        case .expanded: return 26
        }
    }

    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        let f = min(flare, w / 4), r = min(radius, (h - f) / 2, (w - 2 * f) / 2)
        var p = Path()
        p.move(to: CGPoint(x: 0, y: 0))
        p.addQuadCurve(to: CGPoint(x: f, y: f), control: CGPoint(x: f, y: 0))
        p.addLine(to: CGPoint(x: f, y: h - r))
        p.addQuadCurve(to: CGPoint(x: f + r, y: h), control: CGPoint(x: f, y: h))
        p.addLine(to: CGPoint(x: w - f - r, y: h))
        p.addQuadCurve(to: CGPoint(x: w - f, y: h - r), control: CGPoint(x: w - f, y: h))
        p.addLine(to: CGPoint(x: w - f, y: f))
        p.addQuadCurve(to: CGPoint(x: w, y: 0), control: CGPoint(x: w - f, y: 0))
        p.closeSubpath()
        return p
    }
}

struct NotchView: View {
    @ObservedObject var model: NotchModel
    @ObservedObject var screen: NotchScreen
    @EnvironmentObject var limits: PlanLimitClient
    @EnvironmentObject var sessions: SessionMonitor

    private var emberMode: EmberMode {
        if sessions.busyCount > 0 { return .working }
        if sessions.waitingCount > 0 { return .waiting }
        return .off
    }
    @EnvironmentObject var usage: UsageTracker
    @ObservedObject private var motion = MotionPreference.shared
    /// The album cover flies between the live notch and Home.
    @Namespace private var coverSpace
    /// Whether the open panel is built: only around being open.
    @State private var mounted = false

    /// Growing states use the opening curve, shrinking ones the closing curve (a plain fade with Reduce Motion).
    private func morph(to state: NotchModel.State) -> Animation {
        Motion.adapt(state == .closed || state == .live ? Motion.close : Motion.open, motion.reduce)
    }

    var body: some View {
        let _ = Perf.count("notch view redraw")
        let state = model.state(on: screen.display)
        let size = screen.size(for: state, contentHeight: model.contentHeight)
        let flare = NotchShape.flare(for: state, virtual: screen.isVirtual)
        let shape = NotchShape(flare: flare, radius: NotchShape.radius(for: state))

        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                shape.fill(.black)

                ZStack(alignment: .top) {
                    // The hide, its pattern centred on the camera: it stays put while the shape opens over it.
                    if mounted || state == .expanded || state == .pop {
                        Hide(state: state)
                            .offset(y: screen.notch.height / 2 - HideView.rise)
                            .frame(width: 1, height: 1, alignment: .top)
                            .opacity(state == .expanded || state == .pop ? 1 : 0)
                            .animation(Motion.adapt(state == .expanded || state == .pop ? Motion.contentIn : Motion.contentOut, motion.reduce),
                                       value: state)
                    }
                    // The open panel is only built while open: kept hidden, it redrew on every session update
                    // and cost a lot of CPU while closed.
                    if mounted || state == .expanded {
                        ExpandedPanel(notch: screen.notch, coverSpace: coverSpace) { height in
                            if abs(height - model.contentHeight) > 0.5 { model.contentHeight = height }
                        }
                            // Eases in a beat after the shape starts opening, settling down from slightly smaller.
                            .opacity(state == .expanded ? 1 : 0)
                            .scaleEffect(state == .expanded || motion.reduce ? 1 : 0.94, anchor: .top)
                            .offset(y: state == .expanded || motion.reduce ? 0 : -10)
                            .animation(Motion.adapt(state == .expanded ? Motion.contentIn : Motion.contentOut, motion.reduce),
                                       value: state)
                            .allowsHitTesting(state == .expanded)
                            .environment(\.animationsPaused, state != .expanded || motion.reduce)
                    }

                    if state == .live, let live = model.live {
                        LiveRow(modules: model.registry.liveRotation(fallback: live), notch: screen.notch)
                            .environment(\.coverSpace, coverSpace)
                            .transition(.opacity.animation(Motion.liveIn))
                    }
                    if state == .pop, let pop = model.pop {
                        pop.content
                            .padding(.horizontal, 16)
                            .padding(.top, screen.notch.height + 6)
                            .id(pop.id)
                            .transition(.asymmetric(
                                insertion: .opacity.combined(with: .offset(y: -8)).animation(Motion.contentIn),
                                removal: .opacity.animation(Motion.contentOut)))
                    }
                }
                .padding(.horizontal, flare)
                .frame(width: size.width, height: size.height, alignment: .top)
                // Ember Edge: Claude's state along the straight part of the bottom edge. (Open, the hide shows it.)
                .overlay(alignment: .bottom) {
                    let edge = state == .live || state == .pop
                    EmberEdge(mode: emberMode, running: edge && !motion.reduce)
                        .frame(width: max(0, size.width - 2 * flare - 2 * NotchShape.radius(for: state)), height: 1.5)
                        .allowsHitTesting(false)
                        .opacity(edge ? 1 : 0)
                }
                // The case round the dial: a fine edge that catches the light at the bottom.
                .overlay {
                    shape.stroke(LinearGradient(stops: [.init(color: .clear, location: 0.35), .init(color: Palette.silver.opacity(0.30), location: 1)],
                                                startPoint: .top, endPoint: .bottom), lineWidth: 2)
                        .opacity(state == .expanded || state == .pop ? 1 : 0)
                }
                .clipShape(shape)
            }
            .frame(width: size.width, height: size.height)
            .animation(morph(to: state), value: state)
            // While open, the height follows the page with its own spring.
            .animation(state == .expanded ? Motion.adapt(Motion.resize, motion.reduce) : morph(to: state), value: size)
            Spacer(minLength: 0)
        }
        .frame(width: NotchWindowController.windowSize.width, height: NotchWindowController.windowSize.height,
               alignment: .top)
        .preferredColorScheme(.dark)
        .followsReduceMotion()
        .onChange(of: state == .expanded) { _, open in
            if open {
                mounted = true
            } else {
                // Keep it while it fades out and the shape closes, then let it go.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    if model.state(on: screen.display) != .expanded { mounted = false }
                }
            }
            guard open else { return }
            usage.refresh()
            Task { await limits.refreshIfStale() }
        }
        .onChange(of: model.state, initial: true) { _, state in model.registry.setVisible(state != .closed) }
    }
}

/// The hide, told what goes on: which tab is open, whether Claude works, when a session finishes.
private struct Hide: View {
    let state: NotchModel.State
    @EnvironmentObject var sessions: SessionMonitor
    @AppStorage(NotchTab.storageKey) private var tab: NotchTab = .home
    @Environment(\.reduceMotion) private var reduceMotion

    var body: some View {
        let open = state == .expanded
        HideView(lamp: open, running: (open || state == .pop) && !reduceMotion, breathing: open && sessions.busyCount > 0, quiet: state == .pop,
                 page: NotchTab.allCases.firstIndex(of: tab) ?? 0, finishes: sessions.finishCount)
            .equatable()
            .frame(width: HideView.size.width, height: HideView.size.height)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// The active module either side of the camera: its visual on the left, its number on the right.
/// With the Pomodoro and music both on, they take turns every 6 seconds. Switching swaps the content in place
/// (old one up and out, new one up from below); the width stays.
private struct LiveRow: View {
    let modules: [any NotchModule]
    let notch: CGSize

    var body: some View {
        if modules.count > 1 {
            TimelineView(.periodic(from: .now, by: 6)) { context in
                let turn = Int(context.date.timeIntervalSinceReferenceDate / 6) % modules.count
                row(modules[turn])
            }
        } else if let module = modules.first {
            row(module)
        }
    }

    private func row(_ module: any NotchModule) -> some View {
        ZStack {
            HStack(spacing: 0) {
                module.liveLeading()
                    .frame(width: NotchScreen.liveWing)
                Spacer(minLength: notch.width)
                module.liveTrailing()
                    .frame(width: NotchScreen.liveWing)
            }
            .overlay(alignment: .bottom) {
                // Inside the rounded bottom corners.
                module.liveAccent()?
                    .frame(width: notch.width + 2 * NotchScreen.liveWing - 24, height: 6)
            }
            .id(module.id)
            .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 6)),
                                    removal: .opacity.combined(with: .offset(y: -6))))
        }
        .animation(Motion.smooth, value: module.id)
        // Exactly as wide as the live shape, so the two sides sit just either side of the notch.
        .frame(width: notch.width + 2 * NotchScreen.liveWing, height: notch.height)
        .clipped()
    }
}

private struct CoverSpaceKey: EnvironmentKey {
    static let defaultValue: Namespace.ID? = nil
}

extension EnvironmentValues {
    /// Where the album cover's matched geometry lives (the notch view's namespace).
    var coverSpace: Namespace.ID? {
        get { self[CoverSpaceKey.self] }
        set { self[CoverSpaceKey.self] = newValue }
    }
}

