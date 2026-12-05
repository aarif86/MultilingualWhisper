import SwiftUI

struct RecordButton: View {
    let isRecording: Bool
    let level: Float
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var ping = false

    var body: some View {
        Button(action: action) {
            ZStack {
                // One glossy gold mic with a soft halo and glow (terracotta while
                // recording, with a slow ripple), as in the uplifted mockup. The
                // mid stop of the gloss is the old solid fill, so the white glyph
                // keeps its contrast.
                if isRecording && !reduceMotion {
                    Circle()
                        .stroke(Brand.terracotta, lineWidth: 2)
                        .frame(width: Constants.recordButtonSize, height: Constants.recordButtonSize)
                        .scaleEffect(ping ? 1.7 : 1)
                        .opacity(ping ? 0 : 0.7)
                        .animation(.easeOut(duration: 1.5).repeatForever(autoreverses: false), value: ping)
                }

                Circle()
                    .fill(isRecording ? Brand.terracottaGloss : Brand.goldGloss)
                    .frame(width: Constants.recordButtonSize, height: Constants.recordButtonSize)
                    .glossRim()
                    .shadow(color: (isRecording ? Brand.terracotta : Brand.goldSolid).opacity(0.55), radius: 14, y: 8)
                    .overlay(
                        Circle()
                            .strokeBorder((isRecording ? Brand.terracotta : Brand.goldSolid).opacity(0.14), lineWidth: 7)
                            .frame(width: Constants.recordButtonSize + 14, height: Constants.recordButtonSize + 14)
                    )
                    .scaleEffect(isRecording ? 1 + CGFloat(level) * 0.12 : 1)

                Image(systemName: isRecording ? "stop.fill" : "mic.fill")
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .frame(width: Constants.recordButtonSize + 28, height: Constants.recordButtonSize + 28)
        }
        .buttonStyle(.plain)
        .animation(.easeOut(duration: 0.1), value: level)
        .animation(.easeInOut(duration: 0.2), value: isRecording)
        .onChange(of: isRecording) { _, recording in ping = recording }
        .accessibilityLabel(isRecording ? "Stop recording" : "Start recording")
    }
}

#Preview("Idle") {
    RecordButton(isRecording: false, level: 0) {}
}

#Preview("Recording") {
    RecordButton(isRecording: true, level: 0.6) {}
}
