import AppKit
import Guilloche
import SwiftUI

/// Draws the app icon at 1024 × 1024 and quits. Used by scripts/build-app.sh: <exe> --render-icon <out.png>
@MainActor
enum IconRenderer {
    static func renderIfRequested() {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--render-icon"), args.count > i + 1 else { return }
        let renderer = ImageRenderer(content: AppIcon())
        renderer.scale = 1024 / AppIcon.side
        guard let image = renderer.nsImage, let tiff = image.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { exit(1) }
        do { try png.write(to: URL(fileURLWithPath: args[i + 1])) } catch { exit(1) }
        exit(0)
    }
}

/// A wyrm's eye that is a watch: the slit of its pupil stands at twelve inside a minute track, in the app's own hide.
private struct AppIcon: View {
    static let side: CGFloat = 256
    /// The tile inside the icon's margin (824 of 1024, as macOS icons are drawn).
    private static let tile: CGFloat = 206
    private static let eye: CGFloat = 134

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 46, style: .continuous)
        // Fewer, larger scales than in the notch: they still have to read at 64 pixels.
        let hide = HideTexture.draw(area: CGRect(x: -Self.tile / 2, y: -Self.tile / 2, width: Self.tile, height: Self.tile),
                                    pixelsPerPoint: 4, scales: 32)[0]
        ZStack {
            shape.fill(.black)
            Image(decorative: HideTexture.image(hide), scale: 4)
                // Burnt to black towards the corners, a little less at the top.
                .overlay(RadialGradient(stops: [.init(color: .black.opacity(0.21), location: 0), .init(color: .black.opacity(0.42), location: 0.35),
                                                .init(color: .black.opacity(0.94), location: 1)],
                                        center: UnitPoint(x: 0.5, y: 0.44), startRadius: 60, endRadius: 146))
                .clipShape(shape)
            DialEye().frame(width: Self.eye, height: Self.eye)
            shape.strokeBorder(LinearGradient(colors: [Palette.silver.opacity(0.45), Palette.silver.opacity(0.10)],
                                              startPoint: .top, endPoint: .bottom), lineWidth: 1.2)
        }
        .frame(width: Self.tile, height: Self.tile)
        .frame(width: Self.side, height: Self.side)
    }
}

private struct DialEye: View {
    var body: some View {
        ZStack {
            Circle().fill(Palette.wellTop).shadow(color: .black, radius: 10).shadow(color: .black.opacity(0.8), radius: 4)
            Canvas { context, size in
                let middle = Double(size.width) / 2, rim = middle - 5.5
                for minute in 0..<60 {
                    let hour = minute % 5 == 0
                    context.stroke(Self.spoke(minute * 6, middle, rim - (hour ? 8 : 5), rim),
                                   with: .color(hour ? Palette.ice : Palette.accent.opacity(0.6)),
                                   style: StrokeStyle(lineWidth: hour ? 2.2 : 1.2, lineCap: .round))
                }
            }
            Iris().padding(18)
            Circle().strokeBorder(LinearGradient(colors: [.black, Palette.silver.opacity(0.6)], startPoint: .top, endPoint: .bottom), lineWidth: 1.2)
        }
    }

    static func spoke(_ degrees: Int, _ middle: Double, _ from: Double, _ to: Double) -> Path {
        let a = Double(degrees) * .pi / 180
        return Path {
            $0.move(to: CGPoint(x: middle + cos(a) * from, y: middle + sin(a) * from))
            $0.addLine(to: CGPoint(x: middle + cos(a) * to, y: middle + sin(a) * to))
        }
    }
}

/// Ice at the pupil to midnight at the edge, with the fine threads of an iris (or a sunburst dial).
private struct Iris: View {
    var body: some View {
        GeometryReader { geo in
            let d = geo.size.width, pupil = d * 0.157
            ZStack {
                Circle().fill(RadialGradient(stops: [
                    .init(color: Color(hex: 0xC9E6FF), location: 0), .init(color: Color(hex: 0x74B2FF), location: 0.26),
                    .init(color: Color(hex: 0x2A66F0), location: 0.56), .init(color: Color(hex: 0x0C2C92), location: 0.8),
                    .init(color: Color(hex: 0x030A24), location: 1),
                ], center: .center, startRadius: 0, endRadius: d / 2))
                Canvas { context, size in Self.threads(context, Double(size.width) / 2) }
                Circle().strokeBorder(.black.opacity(0.8), lineWidth: 2.5).blur(radius: 1.2)
                // The shadow of the lid.
                Circle().fill(LinearGradient(colors: [.black.opacity(0.78), .clear], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.45)))
                Slit().stroke(Palette.ice.opacity(0.55), lineWidth: 2).frame(width: pupil, height: d - 14).blur(radius: 1.6)
                Slit().fill(.black).frame(width: pupil, height: d - 10)
                Ellipse().fill(.white.opacity(0.85))
                    .frame(width: d * 0.075, height: d * 0.107)
                    .rotationEffect(.degrees(35))
                    .blur(radius: 0.8)
                    .offset(x: -d * 0.185, y: -d * 0.225)
            }
            .clipShape(Circle())
        }
    }

    /// The same threads every time: a small fixed-seed generator.
    private static func threads(_ context: GraphicsContext, _ middle: Double) {
        var seed: UInt64 = 11
        func random() -> Double {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(seed >> 40) / Double(1 << 24)
        }
        for i in 0..<260 {
            let a = (Double(i) + random() * 0.8) / 260 * 2 * .pi
            let from = middle * (0.12 + random() * 0.25), to = middle * (0.7 + random() * 0.24)
            let start = CGPoint(x: middle + cos(a) * from, y: middle + sin(a) * from)
            let end = CGPoint(x: middle + cos(a) * to, y: middle + sin(a) * to)
            let dark = i % 2 == 0
            let colour = Color(hex: dark ? 0x03103F : 0xBFE0FF), strength = dark ? 0.2 + random() * 0.35 : 0.1 + random() * 0.32
            context.stroke(Path { $0.move(to: start); $0.addLine(to: end) },
                           with: .linearGradient(Gradient(stops: [.init(color: colour.opacity(0), location: 0),
                                                                  .init(color: colour.opacity(strength), location: 0.35),
                                                                  .init(color: colour.opacity(0), location: 1)]),
                                                 startPoint: start, endPoint: end),
                           lineWidth: 0.7 + random() * 0.9)
        }
    }
}

/// A cat's, or a dragon's, pupil: two arcs that meet in points.
private struct Slit: Shape {
    func path(in r: CGRect) -> Path {
        Path {
            $0.move(to: CGPoint(x: r.midX, y: r.minY))
            $0.addQuadCurve(to: CGPoint(x: r.midX, y: r.maxY), control: CGPoint(x: r.maxX + r.width / 2, y: r.midY))
            $0.addQuadCurve(to: CGPoint(x: r.midX, y: r.minY), control: CGPoint(x: r.minX - r.width / 2, y: r.midY))
        }
    }
}
