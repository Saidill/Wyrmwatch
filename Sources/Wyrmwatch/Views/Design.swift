import SwiftUI

// The Calibre design: the open notch is the dial of a watch cut from dragon hide (`HideView`), with the camera at
// its centre. What it measures sits in sub-dials sunk into the hide (`Dial`), lists sit in recesses, and the light
// comes from the pointer. After the scale guilloché of Voutilainen's dials, fumé dials that burn to black at the edge,
// and chronographs.

/// The outline of every control and block: a continuous rounded rectangle, or a plain capsule once the radius reaches
/// half the height.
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

/// A block sunk into the hide: near-black, its lower edge catching the light. The edge turns blue while `active`
/// (Claude working, a timer running).
struct Recess: View {
    var active = false
    var radius: CGFloat = Radius.card

    var body: some View {
        let shape = Radius.shape(radius)
        shape.fill(LinearGradient(colors: [Palette.wellTop, Palette.wellBottom], startPoint: .top, endPoint: .bottom).opacity(0.9))
            .overlay(shape.strokeBorder(Palette.wellRim.opacity(0.75), lineWidth: 1))
            .overlay {
                if active {
                    shape.strokeBorder(LinearGradient(colors: [Palette.accent.opacity(0.1), Palette.accent.opacity(0.8)],
                                                      startPoint: .top, endPoint: .bottom), lineWidth: 1)
                }
            }
            .animation(Motion.smooth, value: active)
    }
}

/// A recess with its content inside: 12 pt at the sides, 10 above and below.
struct CardSurface: ViewModifier {
    var active = false
    /// Stretch to the height on offer (blocks side by side).
    var fillHeight = false

    func body(content: Content) -> some View {
        content.padding(.horizontal, 12).padding(.vertical, 10)
            .frame(maxWidth: .infinity, maxHeight: fillHeight ? .infinity : nil, alignment: .topLeading)
            .background(Recess(active: active))
    }
}

/// What sits behind a button, preset or field: dark, with a fine rim; it lights up when `on` (selected or hovered).
struct ControlPlate: View {
    var radius: CGFloat = Radius.button
    var on = false

    var body: some View {
        let shape = Radius.shape(radius)
        shape.fill(Color.black.opacity(0.5))
            .overlay(shape.fill(on ? Palette.buttonHi : Palette.button))
            .overlay(shape.strokeBorder(Palette.silver.opacity(on ? 0.36 : 0.16), lineWidth: 1))
    }
}

/// The fill of a page's main action: polished ice, with a blue glow under it.
struct PolishedPlate: View {
    var radius: CGFloat = Radius.button
    var hovering = false

    var body: some View {
        Radius.shape(radius)
            .fill(Palette.polished)
            .shadow(color: Palette.accent.opacity(hovering ? 0.9 : 0.6), radius: hovering ? 9 : 6)
    }
}
