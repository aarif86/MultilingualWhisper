import SwiftUI

/// One screen: a big mic button, the live state, and the result with a way to
/// send it on. Colours follow brand/BRAND.md: gold is used as a fill here (dark
/// glyph on gold), never as text.
struct WatchContentView: View {
    let dictation: WatchDictation

    private let gold = Color(red: 0xB8 / 255, green: 0x93 / 255, blue: 0x2A / 255)

    var body: some View {
        switch dictation.phase {
        case .idle:
            micButton(systemImage: "mic.fill", label: "Dictate") { Task { await dictation.start() } }
        case .recording:
            VStack(spacing: 8) {
                micButton(systemImage: "stop.fill", label: "Tap to stop") { dictation.stop() }
                if let started = dictation.recordingStarted {
                    Text(started, style: .timer).monospacedDigit().font(.footnote).foregroundStyle(.secondary)
                }
            }
        case .waiting:
            VStack(spacing: 8) {
                ProgressView()
                Text("Transcribing on your iPhone").font(.footnote).multilineTextAlignment(.center)
                Text("Keep Nasar Flow open on your iPhone for the fastest result.")
                    .font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
                Button("Cancel") { dictation.reset() }.font(.footnote)
            }
        case .done(let text):
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text(text).font(.body)
                    ShareLink(item: text) { Label("Send", systemImage: "square.and.arrow.up") }
                    Button { dictation.reset() } label: { Label("New", systemImage: "mic") }
                }
            }
        case .failed(let message):
            VStack(spacing: 8) {
                Text(message).font(.footnote).multilineTextAlignment(.center)
                Button("OK") { dictation.reset() }
            }
        }
    }

    private func micButton(systemImage: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: systemImage).font(.system(size: 34, weight: .semibold)).foregroundStyle(.black)
                Text(label).font(.footnote.weight(.semibold)).foregroundStyle(.black)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .tint(gold)
        .accessibilityLabel(label)
    }
}
