import ActivityKit
import SwiftUI
import WidgetKit

/// "Flow is on" while the background microphone session runs - see
/// `FlowActivityAttributes`. The Dynamic Island shows a waveform the whole time
/// (red while an utterance is being captured), the expanded view and the Lock
/// Screen banner carry a live timer and the one-tap **Off** button.
struct FlowLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FlowActivityAttributes.self) { context in
            // Lock Screen and banner.
            HStack(spacing: 12) {
                micTile(context.state, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(context.state.isRecording ? "Listening\u{2026}" : "Flow is on")
                        .font(.headline)
                    if context.state.isRecording {
                        Text("Say it, then pause")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        HStack(spacing: 4) {
                            Text("Ready \u{00B7} on for")
                            Text(context.state.since, style: .timer)
                                .monospacedDigit()
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
                offButton
            }
            .padding(16)
            .activityBackgroundTint(Color.black.opacity(0.55))
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 8) {
                        micTile(context.state, size: 30)
                        Text(context.state.isRecording ? "Listening" : "Flow on")
                            .font(.headline)
                    }
                    .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    offButton
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        Text(context.state.isRecording
                             ? "Say it, then pause - it types itself."
                             : "Mic is open for the Nasar Flow keyboard.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(context.state.since, style: .timer)
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: 52)
                    }
                }
            } compactLeading: {
                statusIcon(context.state)
            } compactTrailing: {
                Text(context.state.since, style: .timer)
                    .font(.caption2.monospacedDigit())
                    .frame(maxWidth: 40)
            } minimal: {
                statusIcon(context.state)
            }
        }
    }

    /// A compact mic glyph for the Dynamic Island: gold while ready, terracotta
    /// while listening. Gold stays one fixed colour, as in the app.
    private func statusIcon(_ state: FlowActivityAttributes.ContentState) -> some View {
        Image(systemName: state.isRecording ? "waveform" : "mic.fill")
            .foregroundStyle(state.isRecording ? Self.recording : Self.goldLight)
            .symbolEffect(.variableColor, isActive: state.isRecording)
    }

    /// The round mic tile on the Lock Screen banner and the expanded island.
    private func micTile(_ state: FlowActivityAttributes.ContentState, size: CGFloat) -> some View {
        Circle()
            .fill(state.isRecording ? Self.recording : Self.gold)
            .frame(width: size, height: size)
            .overlay(
                Image(systemName: state.isRecording ? "waveform" : "mic.fill")
                    .font(.system(size: size * 0.45, weight: .semibold))
                    .foregroundStyle(.white)
                    .symbolEffect(.variableColor, isActive: state.isRecording)
            )
            .accessibilityHidden(true)
    }

    private static let gold = Color(red: 0x8E / 255, green: 0x6E / 255, blue: 0x1A / 255)
    private static let goldLight = Color(red: 0xE0 / 255, green: 0xB5 / 255, blue: 0x65 / 255)
    private static let recording = Color(red: 0xC6 / 255, green: 0x5A / 255, blue: 0x48 / 255)

    private var offButton: some View {
        Button(intent: StopFlowLiveActivityIntent()) {
            Text("Off")
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 16)
                .padding(.vertical, 7)
        }
        .buttonStyle(.plain)
        .background(Color.white.opacity(0.16), in: Capsule())
        .foregroundStyle(.white)
    }
}
