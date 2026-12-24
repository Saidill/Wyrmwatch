import SwiftUI

// The Midnight design: tiles of deep navy glass on pure black, lit from above by a 1 pt rim; filled controls that
// brighten when they are on; numbers and titles in SF Rounded; one electric blue for what is running. After
// Apple's Dynamic Island and Live Activities, and the dark surfaces of Raycast and Linear.

/// The outline of every control and of the few filled plates left (pops, covers): a continuous rounded
/// rectangle, or a plain capsule once the radius reaches half the height.
struct Plate: InsettableShape {
    var radius: CGFloat
    var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: inset, dy: inset)
        // A continuous shape draws stray ticks at its ends when stroked as a pill.
        if radius >= min(rect.width, rect.height) / 2 { return Capsule(style: .circular).path(in: r) }
        return RoundedRectangle(cornerRadius: max(radius - inset, 0), style: .continuous).path(in: r)
    }

    func inset(by amount: CGFloat) -> Plate { Plate(radius: radius, inset: inset + amount) }
}

/// A tile: navy glass with a rim lit from above. The rim of an `active` tile (Claude working, a timer running) turns
/// blue and a soft blue light falls from its top edge.
struct CardSurface: ViewModifier {
    var padding: CGFloat = 12
    var active = false
    /// Stretch to the height on offer (tiles side by side); off for blocks that size themselves.
    var fillHeight = true

    func body(content: Content) -> some View {
        content.padding(.horizontal, padding).padding(.vertical, padding - 2)
            .frame(maxWidth: .infinity, maxHeight: fillHeight ? .infinity : nil, alignment: .topLeading)
            .background(TileBackground(active: active))
    }
}

/// The glass of a tile, on its own (for the few places that lay out their own content).
struct TileBackground: View {
    var active = false
    var radius: CGFloat = Radius.card

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        shape.fill(LinearGradient(colors: [Palette.surfaceTop, Palette.surfaceBottom], startPoint: .top, endPoint: .bottom))
            .overlay {
                if active {
                    shape.fill(RadialGradient(colors: [Palette.accent.opacity(0.22), .clear], center: .top,
                                              startRadius: 0, endRadius: 150))
                }
            }
            .overlay(shape.strokeBorder(LinearGradient(
                colors: active ? [Palette.accent.opacity(0.7), Palette.accent.opacity(0.12)] : [Palette.rimTop, Palette.rimBottom],
                startPoint: .top, endPoint: .bottom), lineWidth: 1))
            .animation(Motion.smooth, value: active)
    }
}

/// What sits behind a button, tab, preset or field: a faint fill that brightens when `on` (selected, hovered, or
/// a block's main action), with a hairline rim.
struct ControlPlate: View {
    var radius: CGFloat = Radius.button
    var on = false

    var body: some View {
        let shape = Radius.shape(radius)
        shape.fill(on ? Palette.buttonHi : Palette.button)
            .overlay(shape.strokeBorder(Color(hex: 0xA9C1FF).opacity(on ? 0.14 : 0.05), lineWidth: 1))
    }
}
