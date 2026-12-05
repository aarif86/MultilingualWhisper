import AVFoundation
import SwiftUI

/// Four screens on first launch, following the Native Redesign mockup: a welcome
/// with the privacy promise, the language models (and the microphone), the four
/// keyboard steps, and why Full Access is asked for. Modelled on the parts of
/// Wispr / Willow / Dragon onboarding the playbook keeps (§3.1, §3.9): explain
/// every permission in one line, warn against dictating secrets (Monologue), and
/// tell new users the first few dictations are an adaptation phase (Dragon).
///
/// Skippable at every step - `hasCompletedOnboarding` is set when the last page is
/// dismissed or "Skip" is tapped, and never shown again. Existing installs with a
/// model already downloaded skip it entirely (see `MultilingualWhisperApp`).
struct OnboardingView: View {
    static let completedKey = "hasCompletedOnboarding"

    @Environment(\.dismiss) private var dismiss
    let modelDownloadService: ModelDownloadService
    let onFinish: () -> Void

    @State private var page = 0
    @State private var microphoneStatus = AVAudioApplication.shared.recordPermission

    private let pageCount = 4

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button("Skip") { finish() }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding()
                    .accessibilityIdentifier("onboarding.skip")
            }

            Group {
                switch page {
                case 0: welcomePage
                case 1: languagesPage
                case 2: keyboardPage
                default: fullAccessPage
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .transition(.opacity)

            VStack(spacing: 10) {
                HStack(spacing: 7) {
                    ForEach(0..<pageCount, id: \.self) { index in
                        Circle()
                            .fill(index == page ? Brand.goldSolid : Color.secondary.opacity(0.3))
                            .frame(width: 7, height: 7)
                    }
                }
                .accessibilityHidden(true)

                Button {
                    advance()
                } label: {
                    Text(primaryTitle)
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .tint(Brand.goldSolid)
                .shadow(color: Brand.goldSolid.opacity(0.45), radius: 12, y: 6)
                .accessibilityIdentifier("onboarding.continue")

                if page == 2 {
                    Button("I've done this") { skipSettingsStep() }
                        .font(.subheadline)
                        .tint(Brand.goldDeep)
                        .accessibilityIdentifier("onboarding.done")
                }
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 24)
        }
        .background(Color(.systemBackground))
    }

    private var primaryTitle: String {
        switch page {
        case 0, 1: return "Continue"
        case 2: return "Open Settings"
        default: return "Start dictating"
        }
    }

    /// For someone who already added the keyboard: move on without leaving the app.
    private func skipSettingsStep() {
        withAnimation(.easeInOut(duration: 0.25)) { page += 1 }
    }

    private func advance() {
        if page == 2 {
            // Opens this app's page in Settings, where Keyboards lives.
            if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
        }
        if page < pageCount - 1 {
            withAnimation(.easeInOut(duration: 0.25)) { page += 1 }
        } else {
            finish()
        }
    }

    private func finish() {
        onFinish()
        dismiss()
    }

    // MARK: - 1. Welcome

    private var welcomePage: some View {
        VStack(alignment: .leading, spacing: 18) {
            RoundedRectangle(cornerRadius: 19, style: .continuous)
                .fill(Brand.goldGradient)
                .frame(width: 76, height: 76)
                .overlay(
                    NMark()
                        .frame(width: 44, height: 44)
                        .foregroundStyle(.white)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 19, style: .continuous)
                        .strokeBorder(
                            LinearGradient(colors: [.white.opacity(0.45), .white.opacity(0)],
                                           startPoint: .top, endPoint: .center),
                            lineWidth: 1
                        )
                )
                .shadow(color: Brand.goldSolid.opacity(0.5), radius: 18, y: 10)
                .accessibilityHidden(true)
                .padding(.top, 12)

            // "you" in the deep gold (text role, 4.5:1 on both themes).
            (Text("Say it how ") + Text("you").foregroundStyle(Brand.goldDeep) + Text(" say it."))
                .font(.brandSerif(38))
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)

            Text("Dictation that understands Singlish, Malay and Arabic, and leaves your lah, leh and lor alone.")
                .font(.body)
                .foregroundStyle(.secondary)

            assurance("Everything runs on this iPhone. Your voice is never sent anywhere.")
                .padding(.top, 4)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 28)
    }

    // MARK: - 2. Languages (and the microphone)

    private var languagesPage: some View {
        VStack(alignment: .leading, spacing: 14) {
            heading("Choose your languages", "One download, then it works with no signal at all. Add the others any time in Settings.")

            VStack(spacing: 0) {
                modelChoice(.singlish, name: "Singapore", detail: "Singlish, English and mixed-in Malay")
                Divider().padding(.leading, 16)
                modelChoice(.malay, name: "Malaysia", detail: "Everyday Bahasa, including Manglish")
                Divider().padding(.leading, 16)
                modelChoice(.arabic, name: "Arabic", detail: "Colloquial Arabic, not just Modern Standard")
            }
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            microphoneRow
                .padding(.top, 6)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 28)
    }

    private func modelChoice(_ model: WhisperModelType, name: String, detail: String) -> some View {
        let state = modelDownloadService.states[model] ?? .notDownloaded
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(name).font(.body.weight(.medium))
                    Text(ByteCountFormatter.string(fromByteCount: model.approxSizeBytes, countStyle: .file))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text(detail).font(.footnote).foregroundStyle(.secondary)
                if case .downloading(let progress) = state {
                    ProgressView(value: progress)
                } else if case .failed(let message) = state {
                    Text(message).font(.caption2).foregroundStyle(.red)
                }
            }
            Spacer(minLength: 0)
            switch state {
            case .downloaded:
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
            case .downloading:
                Button("Pause") { modelDownloadService.pauseDownload(model) }
                    .buttonStyle(.bordered)
                    .tint(Brand.goldDeep)
                    .controlSize(.small)
            case .verifying:
                ProgressView()
            case .paused:
                Button("Resume") { modelDownloadService.startDownload(model) }
                    .buttonStyle(.borderedProminent)
                    .tint(Brand.goldSolid)
                    .controlSize(.small)
            case .notDownloaded, .failed:
                Button("Get") { modelDownloadService.startDownload(model) }
                    .buttonStyle(.borderedProminent)
                    .tint(Brand.goldSolid)
                    .controlSize(.small)
                    .accessibilityIdentifier("onboarding.download.\(model.rawValue)")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    @ViewBuilder
    private var microphoneRow: some View {
        switch microphoneStatus {
        case .granted:
            Label("Microphone allowed", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
                .font(.subheadline)
        case .denied:
            VStack(alignment: .leading, spacing: 6) {
                Label("Microphone access is off", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
                    .font(.subheadline)
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                .buttonStyle(.bordered)
                .tint(Brand.goldDeep)
            }
        default:
            Button {
                Task {
                    _ = await withCheckedContinuation { continuation in
                        AVAudioApplication.requestRecordPermission { continuation.resume(returning: $0) }
                    }
                    microphoneStatus = AVAudioApplication.shared.recordPermission
                }
            } label: {
                Label("Allow the microphone", systemImage: "mic.badge.plus")
            }
            .buttonStyle(.bordered)
            .tint(Brand.goldDeep)
            .accessibilityIdentifier("onboarding.allowMicrophone")
        }
    }

    // MARK: - 3. Add the keyboard

    private var keyboardPage: some View {
        VStack(alignment: .leading, spacing: 14) {
            heading("Add the keyboard", "Four taps in Settings.")

            VStack(alignment: .leading, spacing: 4) {
                step(1, "Open **Settings**", "Tap the button below. It opens this app's page.")
                step(2, "**Keyboards**", "Then Add New Keyboard.")
                step(3, "Choose **Nasar Flow**", nil)
                step(4, "Tap it again, turn on **Allow Full Access**", "The next screen explains why.")
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 28)
    }

    private func step(_ number: Int, _ title: LocalizedStringKey, _ detail: String?) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(number)")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(Brand.goldSolid, in: Circle())
                .padding(.top, 1)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body)
                if let detail {
                    Text(detail).font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }

    // MARK: - 4. Why Full Access

    private var fullAccessPage: some View {
        VStack(alignment: .leading, spacing: 16) {
            heading("Why Full Access?", "iOS only lets a keyboard talk to its app when Full Access is on. That is the only reason we ask.")

            VStack(spacing: 0) {
                switchRow("Nasar Flow")
                Divider().padding(.leading, 16)
                switchRow("Allow Full Access")
            }
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .accessibilityElement(children: .combine)
            .accessibilityLabel("In Settings you will see Nasar Flow and Allow Full Access, both switched on")

            assurance("No network use. No account. Audio and text stay on this iPhone, and Raw output is always kept.")

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 28)
    }

    private func switchRow(_ title: String) -> some View {
        Toggle(title, isOn: .constant(true))
            .tint(Brand.goldSolid)
            .allowsHitTesting(false)
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
    }

    // MARK: - Pieces

    private func heading(_ title: String, _ subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 28, weight: .bold))
                .accessibilityAddTraits(.isHeader)
            Text(subtitle)
                .font(.body)
                .foregroundStyle(.secondary)
        }
        .padding(.top, 8)
    }

    private func assurance(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "lock.fill")
                .foregroundStyle(Brand.goldDeep)
                .padding(.top, 2)
                .accessibilityHidden(true)
            Text(text)
                .font(.subheadline)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.goldDeep.opacity(0.10), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

#Preview {
    OnboardingView(modelDownloadService: ModelDownloadService(), onFinish: {})
}
