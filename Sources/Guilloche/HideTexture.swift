import AppKit
import CoreVideo
import IOSurface

/// Dragon hide, engraved like the guilloché of a watch dial: rows of keeled scales radiating from the camera, small
/// next to it and larger further out. Worked out once in code (no image files) and kept as a handful of pictures
/// that `HideView` lights with Core Animation. They are IOSurfaces, which the window server shows from the very memory
/// they were drawn in; of a CGImage it keeps a copy, and these are 15 MB together.
///
/// The pattern lives in log-polar space, where rows that grow with the distance from the centre become a plain
/// grid. It repeats every 360° / `scales`, so turning it by whole scales looks like not turning it at all.
public final class HideTexture: @unchecked Sendable {
    /// Scales in one full turn. Even, so the left half mirrors the right.
    public static let scales = 84
    /// What the pictures cover, in points, with the centre of the pattern at (0, 0) and y downwards.
    public static let area = CGRect(x: -330, y: -44, width: 660, height: 284)
    public static let pixelsPerPoint: CGFloat = 2

    /// The hide under a soft light from above its centre: the same all the way round.
    public let rest: IOSurface
    /// Lit low from the centre outwards, see-through where it is dark: what a wave of light shows.
    public let wave: IOSurface
    /// Lit from the right, from above and from below, see-through where it is dark. (From the left is `right` mirrored.)
    public let right, above, below: IOSurface
    /// Black, thicker towards the sides and the bottom: laid over `rest`.
    public let shade: IOSurface
    @MainActor private var pool: IOSurface?
    /// `rest` for SwiftUI (the popover), made when it is first asked for.
    @MainActor public private(set) lazy var restImage = Self.image(rest)

    /// The pictures, once they are ready. Asking for them the first time starts the work.
    @MainActor public private(set) static var shared: HideTexture?
    @MainActor private static var waiting: [(HideTexture) -> Void] = []
    @MainActor private static var started = false

    /// Calls back with the pictures: right away if they are ready, else when they are (about a tenth of a second).
    @MainActor public static func load(_ ready: @escaping (HideTexture) -> Void) {
        if let shared { return ready(shared) }
        waiting.append(ready)
        guard !started else { return }
        started = true
        DispatchQueue.global(qos: .userInitiated).async {
            let made = HideTexture()
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    shared = made
                    waiting.forEach { $0(made) }
                    waiting = []
                }
            }
        }
    }

    private init() {
        let pictures = Self.draw(area: Self.area, pixelsPerPoint: Self.pixelsPerPoint)
        rest = pictures[0]; wave = pictures[1]; right = pictures[2]; above = pictures[3]; below = pictures[4]
        shade = Self.drawShade()
    }

    // MARK: Drawing

    /// One light: where it comes from (a point for the soft one, a direction for the others) and how strong it is.
    private struct Light {
        var direction: SIMD3<Float> = [0, 0, 1]
        var power: Float = 1
    }

    /// Draws the five pictures over `area` (points around the centre, y down; as wide to the left as to the right).
    /// Only the left half is worked out; the right mirrors it. The first one is the hide at rest.
    public static func draw(area: CGRect, pixelsPerPoint: CGFloat, scales: Int = HideTexture.scales) -> [IOSurface] {
        let width = Int(area.width * pixelsPerPoint), height = Int(area.height * pixelsPerPoint)
        // (`rest` is opaque; the others are premultiplied.)
        let pictures = (0..<5).map { _ in Self.surface(width: width, height: height) }
        pictures.forEach { $0.lock(options: [], seed: nil) }
        defer { pictures.forEach { $0.unlock(options: [], seed: nil) } }
        nonisolated(unsafe) let out = pictures.map { $0.baseAddress.assumingMemoryBound(to: UInt8.self) }
        let stride = pictures[0].bytesPerRow
        let half = width / 2
        let samples = 2
        let step = 1 / Float(pixelsPerPoint)
        let originX = Float(area.minX), originY = Float(area.minY)

        DispatchQueue.concurrentPerform(iterations: height) { row in
            for column in 0..<half {
                var sums = (SIMD4<Float>.zero, SIMD4<Float>.zero, SIMD4<Float>.zero, SIMD4<Float>.zero, SIMD4<Float>.zero)
                for sy in 0..<samples {
                    for sx in 0..<samples {
                        let x = originX + (Float(column) + (Float(sx) + 0.5) / Float(samples)) * step
                        let y = originY + (Float(row) + (Float(sy) + 0.5) / Float(samples)) * step
                        let s = Self.scale(under: x, y, of: scales)
                        let distance = max((x * x + y * y).squareRoot(), 1)
                        let outward = SIMD2<Float>(x, y) / distance
                        // A lamp 120 pt above the centre: grazes the scales more the further out they are.
                        let soft = normalized(SIMD3(-outward.x * distance, -outward.y * distance, 120))
                        sums.0 += colour(s.lit(soft, sharpness: 26) * 1.12 / (1 + powf(distance / 270, 2.4)), opaque: true)
                        let low = normalized(SIMD3(-outward.x, -outward.y, 0.62))
                        sums.1 += colour(s.lit(low, sharpness: 18) * 1.3, opaque: false)
                        sums.2 += colour(s.lit(Self.fromRight, sharpness: 22) * 1.15, opaque: false)
                        sums.3 += colour(s.lit(Self.fromAbove, sharpness: 22) * 1.15, opaque: false)
                        sums.4 += colour(s.lit(Self.fromBelow, sharpness: 22) * 1.15, opaque: false)
                    }
                }
                let count = Float(samples * samples)
                let mirror = width - 1 - column
                for (kind, sum) in [sums.0, sums.1, sums.2, sums.3, sums.4].enumerated() {
                    put(sum / count, out[kind], row * stride + column * 4)
                    // Mirrored, light from the right becomes light from the left: worked out below instead.
                    if kind != 2 { put(sum / count, out[kind], row * stride + mirror * 4) }
                }
            }
            // Light from the right, on the right half.
            for column in half..<width {
                var sum = SIMD4<Float>.zero
                for sy in 0..<samples {
                    for sx in 0..<samples {
                        let x = originX + (Float(column) + (Float(sx) + 0.5) / Float(samples)) * step
                        let y = originY + (Float(row) + (Float(sy) + 0.5) / Float(samples)) * step
                        sum += colour(Self.scale(under: x, y, of: scales).lit(Self.fromRight, sharpness: 22) * 1.15, opaque: false)
                    }
                }
                put(sum / Float(samples * samples), out[2], row * stride + column * 4)
            }
        }
        return pictures
    }

    private static let fromRight = normalized(SIMD3(1, 0, 0.72))
    private static let fromAbove = normalized(SIMD3(0, -1, 0.72))
    private static let fromBelow = normalized(SIMD3(0, 1, 0.72))

    /// Red, green, blue, alpha, into a picture that keeps them as blue, green, red, alpha.
    private static func put(_ c: SIMD4<Float>, _ out: UnsafeMutablePointer<UInt8>, _ i: Int) {
        out[i] = UInt8(min(c.z, 255)); out[i + 1] = UInt8(min(c.y, 255))
        out[i + 2] = UInt8(min(c.x, 255)); out[i + 3] = UInt8(min(c.w, 255))
    }

    /// The scale under a point: which way its surface faces, how close its edge is, how much its neighbour shades it.
    private struct Scale {
        var normal: SIMD3<Float>
        var edge: Float
        var shade: Float

        /// How bright it is under a light from `direction`: a soft sheen, a glint, and the lit rim of its tip.
        func lit(_ direction: SIMD3<Float>, sharpness: Float) -> Float {
            let facing = max(0, (normal * direction).sum())
            let half = HideTexture.normalized(direction + SIMD3(0, 0, 1))
            let glint = powf(max(0, (normal * half).sum()), sharpness)
            return (0.42 * facing * facing + 0.60 * glint + 0.30 * edge * facing) * shade
        }
    }

    private static func normalized(_ v: SIMD3<Float>) -> SIMD3<Float> { v / (v * v).sum().squareRoot() }

    /// How pointed a scale is (0 round, 0.5 a sharp arch), and how far apart the rows are.
    private static let point: Float = 0.28, rows: Float = 0.46

    private static func scale(under x: Float, _ y: Float, of scales: Int) -> Scale {
        let distance = max((x * x + y * y).squareRoot(), 1), angle = atan2f(y, x)
        let perRadian = Float(scales) / (2 * .pi)
        let u = perRadian * logf(distance), v = perRadian * angle
        let arch = 0.5 + point
        /// How far out a scale reaches at `side` from its keel.
        func reach(_ side: Float) -> Float {
            let a = abs(side) + point
            return max(arch * arch - a * a, 0).squareRoot()
        }
        /// Rows are laid like bricks: every other one is half a scale over.
        func side(_ odd: Int) -> Float {
            let s = v - Float(odd) * 0.5
            return s - s.rounded()
        }
        // The scale on top is the one nearest the centre that still reaches this far.
        var row = Int.max, across: Float = 0
        for odd in 0...1 {
            let s = side(odd)
            var r = Int(((u - reach(s)) / rows).rounded(.up))
            if abs(r % 2) != odd { r += 1 }
            if r < row { row = r; across = s }
        }
        let along = u - Float(row) * rows
        let unit = distance / perRadian // points per scale here
        let toEdge = (along >= 0 ? arch - ((abs(across) + point) * (abs(across) + point) + along * along).squareRoot()
                                 : 0.5 - abs(across)) * unit
        // The row above lies on this one and shades it just past its tips.
        let pastNeighbour = (u - Float(row - 1) * rows - reach(side(abs((row - 1) % 2)))) * unit
        // Rises towards its tip, and falls away from the keel down its middle: two facets that catch light in turn.
        let rise = max(along, 0) / 0.78
        let lift = -(0.34 - 0.175 * rise * rise)
        let slope = (across >= 0 ? 1 : -1) * 0.42 * (0.55 + 0.9 * abs(across))
        let c = x / distance, s = y / distance
        return Scale(normal: normalized(SIMD3(lift * c - slope * s, lift * s + slope * c, 1)),
                     edge: max(0, 1 - toEdge / 0.8),
                     shade: 1 - 0.75 * expf(-max(pastNeighbour, 0) / max(unit * 0.14, 0.6)))
    }

    /// Black lacquer, midnight, electric blue, ice: what each brightness looks like (0–255).
    private static let ramp: [(Float, SIMD3<Float>)] = [
        (0, [0, 0, 0]), (0.18, [5, 12, 30]), (0.42, [14, 38, 98]), (0.68, [48, 104, 232]), (0.88, [140, 188, 255]), (1.15, [232, 242, 255]),
    ]

    /// The same for the light that moves over it. It is mostly seen dimmed, where ice would look grey: this stays blue
    /// until the very glint.
    private static let glow: [(Float, SIMD3<Float>)] = [
        (0, [0, 0, 0]), (0.22, [3, 12, 40]), (0.5, [14, 52, 158]), (0.85, [44, 112, 255]), (1.15, [150, 198, 255]),
    ]

    private static func colour(_ brightness: Float, opaque: Bool) -> SIMD4<Float> {
        let ramp = opaque ? Self.ramp : glow
        let b = min(max(brightness, 0), 1.15)
        var rgb = ramp[ramp.count - 1].1
        for i in 1..<ramp.count where b <= ramp[i].0 {
            let (from, to) = (ramp[i - 1], ramp[i])
            rgb = from.1 + (to.1 - from.1) * ((b - from.0) / (to.0 - from.0))
            break
        }
        // See-through as far as it is dark, so light only ever adds to what is under it.
        return SIMD4(rgb, opaque ? 255 : min(255, rgb.max() * 1.12))
    }

    /// An empty picture: sRGB, 4 bytes a pixel.
    private static func surface(width: Int, height: Int) -> IOSurface {
        let picture = IOSurface(properties: [.width: width, .height: height, .bytesPerElement: 4,
                                             .pixelFormat: kCVPixelFormatType_32BGRA])!
        if let space = CGColorSpace(name: CGColorSpace.sRGB)?.copyPropertyList() {
            picture.setAttachment(space, forKey: kIOSurfaceColorSpace as String)
        }
        return picture
    }

    /// A picture as an image, for SwiftUI and the icon. This one is a copy.
    public static func image(_ picture: IOSurface) -> CGImage {
        picture.lock(options: .readOnly, seed: nil)
        defer { picture.unlock(options: .readOnly, seed: nil) }
        let data = CFDataCreate(nil, picture.baseAddress.assumingMemoryBound(to: UInt8.self), picture.bytesPerRow * picture.height)!
        return CGImage(width: picture.width, height: picture.height, bitsPerComponent: 8, bitsPerPixel: 32,
                       bytesPerRow: picture.bytesPerRow, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: [.byteOrder32Little, CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue)],
                       provider: CGDataProvider(data: data)!, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
    }

    // MARK: Masks

    /// The black that burns the hide down towards the sides and the bottom (the fumé of a dial), over all of `area`.
    private static func drawShade() -> IOSurface {
        func step(_ from: CGFloat, _ to: CGFloat, _ v: CGFloat) -> CGFloat {
            let t = min(max((v - from) / (to - from), 0), 1)
            return t * t * (3 - 2 * t)
        }
        return mask(width: Int(area.width), height: Int(area.height)) { px, py in
            let x = CGFloat(px) + 0.5 + area.minX, y = CGFloat(py) + 0.5 + area.minY
            return 1 - (1 - step(150, 322, abs(x)) * 0.92) * (1 - step(112, 206, y) * 0.8)
        }
    }

    /// Where light coming from the right falls around the pointer: the left side of its pool, softly. Turned for the
    /// other directions; the four add up to one round pool.
    @MainActor public func pool(radius: CGFloat) -> IOSurface {
        if let pool, pool.width == Int(radius * 2) { return pool }
        let drawn = Self.mask(width: Int(radius * 2), height: Int(radius * 2)) { px, py in
            let x = CGFloat(px) + 0.5 - radius, y = CGFloat(py) + 0.5 - radius
            let d = max(hypot(x, y), 0.001)
            let near = max(0, 1 - d / radius)
            let side = max(0, -x / d)
            // Right under the pointer the light comes from everywhere at once.
            let spread = min(1, d / 26)
            return near * near * (3 - 2 * near) * (side * side * spread + 0.25 * (1 - spread))
        }
        pool = drawn
        return drawn
    }

    /// Black, as thick as `alpha` says at each pixel.
    private static func mask(width: Int, height: Int, _ alpha: (Int, Int) -> CGFloat) -> IOSurface {
        let picture = surface(width: width, height: height)
        picture.lock(options: [], seed: nil)
        defer { picture.unlock(options: [], seed: nil) }
        let pixels = picture.baseAddress.assumingMemoryBound(to: UInt8.self)
        for y in 0..<height {
            for x in 0..<width { pixels[y * picture.bytesPerRow + x * 4 + 3] = UInt8(max(0, min(1, alpha(x, y))) * 255) }
        }
        return picture
    }
}
