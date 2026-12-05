import SwiftUI

struct RecordButton: View {
    let isRecording: Bool
    let level: Float
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                // One solid gold mic with a soft halo (terracotta while recording),
                // as in the mockup. Solid fill so the white glyph keeps its contrast.
                Circle()
                    .fill(isRecording ? Brand.terracotta : Brand.goldSolid)
                    .frame(width: Constants.recordButtonSize, height: Constants.recordButtonSize)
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
        .accessibilityLabel(isRecording ? "Stop recording" : "Start recording")
    }
}

#Preview("Idle") {
    RecordButton(isRecording: false, level: 0) {}
}

#Preview("Recording") {
    RecordButton(isRecording: true, level: 0.6) {}
}
