import SwiftUI

// The cartoon "sticker" look from Figma: a dark outline and a hard, unblurred shadow
// sitting just below the shape.

extension View {
    /// Fills, clips and outlines the view with `shape`, with a hard shadow below it.
    func sticker<S: InsettableShape>(
        _ shape: S,
        fill: Color? = nil,
        outlineWidth: CGFloat = DesignTokens.Sticker.outlineWidth,
        shadowOffset: CGFloat = DesignTokens.Sticker.shadowOffset
    ) -> some View {
        self
            .background { if let fill { shape.fill(fill) } }
            .clipShape(shape)
            .overlay { shape.strokeBorder(DesignTokens.Color.outline, lineWidth: outlineWidth) }
            .background {
                if shadowOffset > 0 {
                    shape.fill(DesignTokens.Color.shadowHard).offset(y: shadowOffset)
                }
            }
    }

    func sticker(cornerRadius: CGFloat, fill: Color? = nil, shadowOffset: CGFloat = DesignTokens.Sticker.shadowOffset) -> some View {
        sticker(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous), fill: fill, shadowOffset: shadowOffset)
    }
}

/// Capsule button: tomato red (primary) or soft red (secondary). Pressing pushes it
/// down onto its shadow.
struct StickerButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary }
    var kind: Kind = .primary

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        let offset = DesignTokens.Sticker.shadowOffset
        configuration.label
            .tokenFont(.headline)
            .foregroundStyle(kind == .primary ? DesignTokens.Color.textOnAccent : DesignTokens.Color.accentPrimary)
            .padding(.horizontal, DesignTokens.Spacing.xl)
            .frame(minHeight: 50)
            .sticker(Capsule(), fill: kind == .primary ? DesignTokens.Color.accentPrimary : DesignTokens.Color.accentSoft,
                     outlineWidth: 2.5, shadowOffset: pressed ? 1 : offset)
            .offset(y: pressed ? offset - 1 : 0)
            .animation(.snappy(duration: 0.12), value: pressed)
    }
}

/// Round icon button, like the + in the Library header.
struct StickerCircleButtonStyle: ButtonStyle {
    var size: CGFloat = 40

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        let offset = DesignTokens.Sticker.shadowOffset
        configuration.label
            .font(.system(size: size * 0.45, weight: .bold))
            .foregroundStyle(DesignTokens.Color.textOnAccent)
            .frame(width: size, height: size)
            .sticker(Circle(), fill: DesignTokens.Color.accentPrimary, shadowOffset: pressed ? 1 : offset)
            .offset(y: pressed ? offset - 1 : 0)
            .animation(.snappy(duration: 0.12), value: pressed)
            .contentShape(Circle())
    }
}

extension DishTint {
    var softColor: Color {
        switch self {
        case .one: DesignTokens.Color.dish1Soft
        case .two: DesignTokens.Color.dish2Soft
        case .three: DesignTokens.Color.dish3Soft
        case .four: DesignTokens.Color.dish4Soft
        }
    }
}
