import AppKit
import Combine
import Guilloche
import QuartzCore
import SwiftUI

/// The dragon hide behind the open notch, and what the light does on it: it catches the pointer like a lamp held over
/// it, a wave runs out from the camera when the notch opens and when a session finishes, it breathes slowly while
/// Claude works, and it turns one click round the camera with each tab. Core Animation does all of it (the app itself
/// draws nothing per frame); with `running` off it lies still.
struct HideView: NSViewRepresentable, Equatable {
    /// Follows the pointer.
    var lamp = false
    var running = false
    var breathing = false
    /// Dim behind the few words of a pop; the wave still runs over it at full strength.
    var quiet = false
    /// Which tab is open: a change turns the hide.
    var page = 0
    /// Goes up when a session finishes.
    var finishes = 0

    static let size = HideTexture.area.size
    /// How far above the camera's centre the view starts.
    static let rise = -HideTexture.area.minY

    func makeNSView(context: Context) -> HideHost { HideHost() }
    func updateNSView(_ host: HideHost, context: Context) { host.update(self) }
}

final class HideHost: NSView {
    private static let area = HideTexture.area
    /// The camera, the centre of the pattern, in this view (y up).
    private static let centre = CGPoint(x: -area.minX, y: area.maxY)
    private static let poolRadius: CGFloat = 100
    /// How strong the pointer's light is: enough to bring the scales up, not to drown what is written on them.
    private static let lampStrength: Float = 0.85

    /// The hide itself, turned by the tabs.
    private let bezel = CALayer()
    /// Burns it down towards the sides and the bottom.
    private let shade = CALayer()
    private let wave = LightRing(centre: centre), breath = LightRing(centre: centre)
    /// The pointer's light: the hide lit from the right, left, above and below, each seen only on the far side of the
    /// pointer from where its light comes. Together they light every scale from where the pointer is.
    private let lamp = CALayer()
    private var facets: [(layer: CALayer, mirrored: Bool)] = []
    /// Keeps the header black, whatever shines.
    private let lid = CAGradientLayer()

    private var shown: HideView?
    private var dressed = false
    private var pointer: AnyCancellable?

    /// For the self-test.
    var isDressedForTesting: Bool { dressed }
    var isBreathingForTesting: Bool { breath.isRunning }
    var isTurningForTesting: Bool { bezel.animation(forKey: "click") != nil }
    var lampForTesting: Float { lamp.opacity }

    override init(frame: NSRect) {
        super.init(frame: NSRect(origin: .zero, size: Self.area.size))
        wantsLayer = true
        layer?.masksToBounds = false
        let bounds = CGRect(origin: .zero, size: Self.area.size)
        bezel.bounds = bounds
        bezel.anchorPoint = CGPoint(x: Self.centre.x / bounds.width, y: Self.centre.y / bounds.height)
        bezel.position = Self.centre
        shade.frame = bounds
        for ring in [breath, wave] { ring.layer.frame = bounds }
        lamp.frame = bounds
        lamp.opacity = 0
        for i in 0..<4 {
            let facet = CALayer(), pool = CALayer()
            facet.bounds = CGRect(x: 0, y: 0, width: Self.poolRadius * 2, height: Self.poolRadius * 2)
            pool.frame = facet.bounds
            facet.mask = pool
            // Lit from the right, from the left (the same, mirrored), from above, from below.
            if i == 1 { facet.transform = CATransform3DMakeScale(-1, 1, 1) }
            if i == 2 { pool.transform = CATransform3DMakeRotation(.pi / 2, 0, 0, 1) }
            if i == 3 { pool.transform = CATransform3DMakeRotation(-.pi / 2, 0, 0, 1) }
            lamp.addSublayer(facet)
            facets.append((facet, i == 1))
        }
        // Black from the top down to the camera's lower edge, clear 55 pt below its centre.
        lid.colors = [NSColor.black.cgColor, NSColor.black.cgColor, NSColor.black.withAlphaComponent(0).cgColor]
        lid.frame = CGRect(x: 0, y: Self.centre.y - 56, width: bounds.width, height: bounds.height - Self.centre.y + 56)
        lid.startPoint = CGPoint(x: 0.5, y: 1)
        lid.endPoint = CGPoint(x: 0.5, y: 0)
        lid.locations = [0, NSNumber(value: Double((lid.frame.height - 54) / lid.frame.height)), 1]
        for sublayer in [bezel, shade, breath.layer, wave.layer, lamp, lid] { layer?.addSublayer(sublayer) }
        HideTexture.load { [weak self] in self?.dress($0) }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// The pictures are ready: put them on. (Already lit if they were ready before this view was made.)
    private func dress(_ texture: HideTexture) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        bezel.contents = texture.rest
        shade.contents = texture.shade
        for ring in [breath, wave] { ring.layer.contents = texture.wave }
        for (i, picture) in [texture.right, texture.right, texture.above, texture.below].enumerated() {
            facets[i].layer.contents = picture
            facets[i].layer.mask?.contents = texture.pool(radius: Self.poolRadius)
        }
        CATransaction.commit()
        dressed = true
        if shown?.running == true { wave.run(strength: 0.85) }
    }

    func update(_ next: HideView) {
        guard next != shown else { return }
        let before = shown
        shown = next
        if next.quiet != before?.quiet { dim(next.quiet) }
        guard next.running else {
            pointer = nil
            breath.stop()
            wave.stop()
            bezel.removeAnimation(forKey: "click")
            light(0)
            return
        }
        if dressed, before?.running != true || next.finishes != before?.finishes { wave.run(strength: 0.85) }
        if next.breathing != breath.isRunning {
            if next.breathing { breath.run(strength: 0.55, forever: true) } else { breath.stop() }
        }
        if let before, before.running, before.page != next.page {
            bezel.add(Motion.click(from: CGFloat(next.page - before.page) * 2 * .pi / CGFloat(HideTexture.scales)), forKey: "click")
        }
        if next.lamp, pointer == nil {
            pointer = NotchWindowController.shared.pointer.removeDuplicates().sink { [weak self] in self?.shine(at: $0) }
        } else if !next.lamp {
            pointer = nil
            light(0)
        }
    }

    /// Holds the lamp over a point on the screen, or puts it out when that is off the hide.
    private func shine(at screen: NSPoint) {
        guard let window else { return }
        let p = convert(window.convertPoint(fromScreen: screen), from: nil)
        guard bounds.contains(p) else { return light(0) }
        shineForTesting(at: p)
    }

    func shineForTesting(at p: CGPoint) {
        let size = bounds.size, reach = Self.poolRadius
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for facet in facets {
            facet.layer.position = p
            let x = facet.mirrored ? size.width - p.x : p.x
            facet.layer.contentsRect = CGRect(x: (x - reach) / size.width, y: (p.y - reach) / size.height,
                                              width: reach * 2 / size.width, height: reach * 2 / size.height)
        }
        CATransaction.commit()
        light(Self.lampStrength)
    }

    /// A wave half-way out, held still for a picture.
    func freezeWaveForTesting() {
        light(0)
        wave.freeze()
    }

    private func dim(_ quiet: Bool) {
        CATransaction.begin()
        CATransaction.setAnimationDuration(Motion.lamp)
        CATransaction.setAnimationTimingFunction(Motion.light)
        bezel.opacity = quiet ? 0.42 : 1
        CATransaction.commit()
    }

    private func light(_ strength: Float) {
        guard lamp.opacity != strength else { return }
        CATransaction.begin()
        CATransaction.setAnimationDuration(Motion.lamp)
        CATransaction.setAnimationTimingFunction(Motion.light)
        lamp.opacity = strength
        CATransaction.commit()
    }
}

/// Light running outwards over the hide: the hide lit up, seen through a ring that grows from the camera. The ring gets
/// wider as it goes, like the scales do.
private final class LightRing {
    let layer = CALayer()
    private let ring = CAGradientLayer()
    private(set) var isRunning = false
    private static let reach: CGFloat = 400

    init(centre: CGPoint) {
        ring.type = .radial
        ring.bounds = CGRect(x: 0, y: 0, width: Self.reach * 2, height: Self.reach * 2)
        ring.position = centre
        ring.startPoint = CGPoint(x: 0.5, y: 0.5)
        ring.endPoint = CGPoint(x: 1, y: 1)
        ring.colors = [NSColor.white.withAlphaComponent(0).cgColor, NSColor.white.cgColor, NSColor.white.withAlphaComponent(0).cgColor]
        ring.locations = [0.45, 0.84, 1]
        layer.mask = ring
        layer.opacity = 0
    }

    func run(strength: Double, forever: Bool = false) {
        let length = forever ? Motion.breath : Motion.wave
        let grow = CABasicAnimation(keyPath: "transform.scale")
        grow.fromValue = 0.06
        grow.toValue = 1.25
        let glow = CAKeyframeAnimation(keyPath: "opacity")
        glow.values = [0, strength, strength * 0.7, 0]
        glow.keyTimes = [0, 0.18, 0.6, 1]
        for (target, animation) in [(ring, grow), (layer, glow)] as [(CALayer, CAPropertyAnimation)] {
            animation.duration = length
            animation.timingFunction = Motion.light
            let turn = CAAnimationGroup()
            turn.animations = [animation]
            turn.duration = forever ? length + Motion.breathRest : length
            turn.repeatCount = forever ? .infinity : 1
            if forever { turn.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30) }
            target.add(turn, forKey: "light")
        }
        isRunning = forever
    }

    func freeze() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        ring.setAffineTransform(CGAffineTransform(scaleX: 0.55, y: 0.55))
        layer.opacity = 0.85
        CATransaction.commit()
    }

    func stop() {
        ring.removeAllAnimations()
        layer.removeAllAnimations()
        isRunning = false
    }
}
