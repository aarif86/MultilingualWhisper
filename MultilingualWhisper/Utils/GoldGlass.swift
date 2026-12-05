import SwiftUI

/// Shared "Gold Glass" finishing touches from the uplifted mockup: a glossy
/// gold (and terracotta, while recording) fill for the one hero control per
/// screen, and a soft glow. Fixed colors on purpose, like `Brand.goldSolid`:
/// white content sits on top, so these do not adapt to dark mode.
extension Brand {
    /// Glossy gold with a highlight at the top left. White glyphs on it keep
    /// the same contrast as `goldSolid` (the mid stop is `goldSolid`).
    static let goldGloss = RadialGradient(
        colors: [Color(hex: 0xC79C3A), Color(hex: 0x8E6E1A), Color(hex: 0x6F5412)],
        center: UnitPoint(x: 0.32, y: 0.24),
        startRadius: 0,
        endRadius: 70
    )

    /// Recording state of `goldGloss`: same shape of light, terracotta.
    static let terracottaGloss = RadialGradient(
        colors: [Color(hex: 0xD4705D), Color(hex: 0xA23B2E), Color(hex: 0x7E2E23)],
        center: UnitPoint(x: 0.32, y: 0.24),
        startRadius: 0,
        endRadius: 70
    )
}

/// A thin rim of light along the top edge, the "glass" edge on a gold control.
struct GlossRim: ViewModifier {
    func body(content: Content) -> some View {
        content.overlay(
            Circle()
                .strokeBorder(
                    LinearGradient(colors: [.white.opacity(0.35), .white.opacity(0)],
                                   startPoint: .top, endPoint: .center),
                    lineWidth: 1
                )
        )
    }
}

extension View {
    func glossRim() -> some View { modifier(GlossRim()) }
}

/// Live level meter used while listening. Bar heights come from the mic level
/// and a fixed per-bar pattern, so it moves with the voice and stays calm in
/// silence. Decorative only: the elapsed time carries the state for VoiceOver.
struct LevelWaveform: View {
    let level: Float
    var barCount = 22

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<barCount, id: \.self) { i in
                Capsule()
                    .fill(Brand.terracotta)
                    .frame(width: 3.5, height: height(for: i))
            }
        }
        .frame(height: 44)
        .animation(.easeOut(duration: 0.12), value: level)
        .accessibilityHidden(true)
    }

    private func height(for index: Int) -> CGFloat {
        let pattern = abs(sin(Double(index) * 1.7))
        let l = CGFloat(min(max(level, 0), 1))
        return 6 + CGFloat(pattern) * 38 * l
    }
}
