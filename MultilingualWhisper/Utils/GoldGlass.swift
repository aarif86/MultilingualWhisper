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

/// The sound-bar "N" from the Gold Glass identity: seven rounded bars, the
/// outer two full height and the five between stepping down the diagonal.
/// Drawn in the current foreground style, sized by its frame.
struct NMark: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let bar = w * 3 / 28
            // x offsets, top and height as fractions of the 28 x 28 design grid.
            let bars: [(x: CGFloat, y: CGFloat, h: CGFloat)] = [
                (1, 3, 22), (5.7, 5, 8), (10.4, 8.5, 8), (15.1, 11.5, 8), (19.8, 15, 8), (24, 3, 22)
            ]
            ForEach(0..<bars.count, id: \.self) { i in
                Capsule()
                    .frame(width: bar, height: h * bars[i].h / 28)
                    .position(x: w * (bars[i].x + 1.5) / 28, y: h * (bars[i].y + bars[i].h / 2) / 28)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}
