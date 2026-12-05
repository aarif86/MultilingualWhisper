import SwiftData
import SwiftUI

struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var transcriptions: [Transcription]
    @State private var viewModel: SettingsViewModel
    @State private var showClearAllConfirmation = false
    @State private var showKeyboardSetup = false
    @State private var showShortcutsGuide = false
    @AppStorage(OnboardingView.completedKey) private var hasCompletedOnboarding = false
    // Toggled after clearing the debug log/audio, and on every appearance of
    // this screen, to force hasDebugLog/latestDebugAudioURL to re-evaluate -
    // SwiftUI has no other reason to know a file written from the Home tab
    // (a different screen entirely) has appeared on disk.
    @State private var debugRefreshTrigger = false

    private var hasDebugLog: Bool {
        _ = debugRefreshTrigger
        return FileManager.default.fileExists(atPath: DebugLogger.shared.fileURL.path)
    }

    private var latestDebugAudioURL: URL? {
        _ = debugRefreshTrigger
        return DebugAudioStore.latestFile()
    }

    private var latencySummary: String? {
        _ = debugRefreshTrigger
        return LatencyLog.shared.summary()
    }

    init(modelDownloadService: ModelDownloadService) {
        _viewModel = State(initialValue: SettingsViewModel(modelDownloadService: modelDownloadService))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(selection: $viewModel.flowIdleMinutes) {
                        Text("5 min").tag(5)
                        Text("10 min").tag(10)
                        Text("30 min").tag(30)
                        Text("1 hour").tag(60)
                    } label: {
                        Label { Text("Turn Flow off after") } icon: { tile("bolt.fill", Brand.goldSolid) }
                    }
                    Toggle(isOn: $viewModel.showLiveActivity) {
                        Label { Text("Show on Lock Screen") } icon: { tile("lock.fill", Color(hex: 0x5F6B7A)) }
                    }
                    .tint(Brand.goldSolid)
                } footer: {
                    Text("While Flow is on, the Lock Screen and Dynamic Island show it with an Off button.")
                }

                Section {
                    Picker("Language", selection: $viewModel.languageMode) {
                        ForEach(LanguageMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    ForEach(WhisperModelType.allCases) { model in
                        modelRow(model)
                    }
                } header: {
                    Text("Languages")
                } footer: {
                    Text("Models are downloaded once and work fully offline afterwards.")
                }

                Section {
                    Picker("Cleanup", selection: $viewModel.cleanupLevel) {
                        ForEach(CleanupLevel.allCases) { level in
                            Text(level.rawValue).tag(level)
                        }
                    }
                    Toggle("Auto-punctuation", isOn: $viewModel.autoPunctuation)
                        .tint(Brand.goldSolid)
                } header: {
                    Text("Output")
                } footer: {
                    Text("\(viewModel.cleanupLevel.detail) The raw transcript is always one tap away under Raw.")
                }

                Section("Keyboard") {
                    Button {
                        showKeyboardSetup = true
                    } label: {
                        navRow("Set up the Nasar Flow keyboard")
                    }
                    Button {
                        showShortcutsGuide = true
                    } label: {
                        navRow("Action Button, Back Tap and Siri")
                    }
                }

                Section {
                    NavigationLink("Advanced") {
                        advancedForm
                    }
                    Button("Show the welcome screens again") {
                        hasCompletedOnboarding = false
                    }
                } footer: {
                    Text("Audio and text never leave this iPhone. No account. Works in airplane mode.")
                }

                Section("About") {
                    LabeledContent("Version", value: Constants.appVersion)
                    Link("Privacy Policy", destination: Constants.privacyPolicyURL)
                    Link("Support", destination: Constants.supportURL)
                }
            }
            .navigationTitle("Settings")
            .onAppear { debugRefreshTrigger.toggle() }
            .sheet(isPresented: $showKeyboardSetup) {
                KeyboardSetupView()
            }
            .sheet(isPresented: $showShortcutsGuide) {
                ShortcutsGuideView()
            }
            .confirmationDialog(
                "Delete all transcriptions? This can't be undone.",
                isPresented: $showClearAllConfirmation,
                titleVisibility: .visible
            ) {
                Button("Delete All", role: .destructive) {
                    transcriptions.forEach(modelContext.delete)
                    try? modelContext.save()
                }
                Button("Cancel", role: .cancel) {}
            }
        }
    }

    // MARK: - Pieces

    private func tile(_ symbol: String, _ color: Color) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 28, height: 28)
            .background(color, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .accessibilityHidden(true)
    }

    /// A tappable row that reads like a system navigation row.
    private func navRow(_ title: String) -> some View {
        HStack {
            Text(title).foregroundStyle(.primary)
            Spacer()
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
    }

    /// One language model: its name, and either "Downloaded" or a quiet "Get".
    @ViewBuilder
    private func modelRow(_ model: WhisperModelType) -> some View {
        let state = viewModel.state(for: model)
        HStack {
            Text(model.displayName.replacingOccurrences(of: " Model", with: ""))
            Spacer()
            switch state {
            case .downloaded:
                Text("Downloaded").foregroundStyle(.secondary)
            case .downloading(let progress):
                ProgressView(value: progress).frame(width: 70)
                Button("Pause") { viewModel.primaryAction(for: model) }
                    .buttonStyle(.borderless)
            case .paused(let progress):
                Text("Paused \(Int(progress * 100))%").foregroundStyle(.secondary)
                Button("Resume") { viewModel.primaryAction(for: model) }
                    .buttonStyle(.borderless)
            case .verifying:
                ProgressView()
            case .notDownloaded, .failed:
                Button("Get \u{00B7} \(viewModel.approxSizeDescription(for: model))") { viewModel.primaryAction(for: model) }
                    .buttonStyle(.borderless)
                    .foregroundStyle(Brand.goldDeep)
            }
        }
        .swipeActions {
            if state == .downloaded {
                Button("Delete", role: .destructive) { viewModel.delete(model) }
            }
        }
    }

    /// Everything that used to fill the main Settings list: recording tuning,
    /// data, debug and latency tools. Kept whole, one tap further away.
    private var advancedForm: some View {
        Form {
                Section {
                    Toggle("Auto-stop when silent", isOn: $viewModel.autoStopOnSilence)

                    VStack(alignment: .leading) {
                        Text("Auto-stop sensitivity")
                        Slider(value: $viewModel.vadSensitivity, in: 0...1)
                    }
                    .disabled(!viewModel.autoStopOnSilence)
                    .foregroundStyle(viewModel.autoStopOnSilence ? .primary : .secondary)

                    Toggle("Auto-punctuation", isOn: $viewModel.autoPunctuation)

                    Toggle("Skip silence before transcribing", isOn: $viewModel.skipSilence)
                    Text("Finds the speech first (Silero VAD) and transcribes only that - faster, and stops the model inventing words for quiet stretches. Turn off if it trims a very soft voice.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)

                    Toggle("Vocabulary hints (experimental)", isOn: $viewModel.vocabularyHints)
                    Text("Shows the model your Custom Dictionary spellings before it listens, so names come out right the first time. Experimental: turn off if dictations start coming back empty.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)

                    Picker("Cleanup", selection: $viewModel.cleanupLevel) {
                        ForEach(CleanupLevel.allCases) { level in
                            Text(level.rawValue).tag(level)
                        }
                    }
                    .pickerStyle(.segmented)
                    Text(viewModel.cleanupLevel.detail)
                        .font(.footnote)
                        .foregroundStyle(.secondary)

                    Stepper(
                        "Chunk length: \(viewModel.maxRecordDurationSeconds)s",
                        value: $viewModel.maxRecordDurationSeconds,
                        in: 10...60,
                        step: 5
                    )
                } header: {
                    Text("Recording Settings")
                } footer: {
                    Text("Auto-stop ends a recording - and a Flow dictation from the keyboard - after \(String(format: "%.1f", Constants.flowSilenceTimeout)) seconds of silence, so the text appears without a second tap. If it keeps cutting you off mid-thought, lower the sensitivity or turn it off and tap to stop instead.")
                }

                Section {
                    Toggle("Keep recent recordings", isOn: $viewModel.keepRecentAudio)
                } footer: {
                    Text("Keeps the audio of your last \(Constants.maxRecentUtterances) dictations on this phone - protected and excluded from backups - so any of them can be re-run with a different model from History, and a failed dictation is never lost. Turn off to keep nothing.")
                }

                Section("Data Management") {
                    LabeledContent("Storage Used", value: viewModel.storageUsedDescription)

                    ShareLink(item: HistoryViewModel.exportText(transcriptions)) {
                        Label("Export All Transcriptions", systemImage: "square.and.arrow.up")
                    }
                    .disabled(transcriptions.isEmpty)

                    Button("Clear All Transcriptions", role: .destructive) {
                        showClearAllConfirmation = true
                    }
                    .disabled(transcriptions.isEmpty)
                }

                Section {
                    ShareLink(item: DebugLogger.shared.fileURL) {
                        Label("Share Debug Log", systemImage: "square.and.arrow.up")
                    }
                    .disabled(!hasDebugLog)

                    Button("Clear Debug Log", role: .destructive) {
                        Task {
                            await DebugLogger.shared.clear()
                            debugRefreshTrigger.toggle()
                        }
                    }
                    .disabled(!hasDebugLog)
                } header: {
                    Text("Debug Log")
                } footer: {
                    Text("A local, on-device log of recording/transcription/keyboard activity - nothing here is ever sent anywhere automatically. Share it if something breaks, so it can be diagnosed from real evidence instead of a description.")
                }

                Section {
                    if let latencySummary {
                        Text(latencySummary)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("No dictations timed yet.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    Button("Clear Latency Stats", role: .destructive) {
                        LatencyLog.shared.clear()
                        debugRefreshTrigger.toggle()
                    }
                    .disabled(latencySummary == nil)
                } header: {
                    Text("Latency")
                } footer: {
                    Text("Median and 95th-percentile time per stage over the last \(LatencyLog.maxEntries) dictations: how long you spoke, the decode, the cleanup pass, and (keyboard dictations) the hand-off to the keyboard. On-device only.")
                }

                Section {
                    Toggle("Save Recordings", isOn: $viewModel.saveDebugAudio)

                    if let audioURL = latestDebugAudioURL {
                        ShareLink(item: audioURL) {
                            Label("Share Latest Recording", systemImage: "waveform")
                        }
                    } else {
                        Label("Share Latest Recording", systemImage: "waveform")
                            .foregroundStyle(.secondary)
                    }

                    Button("Clear Saved Recordings", role: .destructive) {
                        DebugAudioStore.clear()
                        debugRefreshTrigger.toggle()
                    }
                    .disabled(latestDebugAudioURL == nil)
                } header: {
                    Text("Debug Recordings")
                } footer: {
                    Text("Off by default. When on, keeps your last few recordings as audio files on-device (never uploaded) so a transcription problem can be checked against what you actually said, not just described. Turn this off again once you're done debugging.")
                }

        }
        .navigationTitle("Advanced")
        .navigationBarTitleDisplayMode(.inline)
    }
}
