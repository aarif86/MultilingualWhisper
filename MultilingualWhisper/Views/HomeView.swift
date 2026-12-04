import SwiftData
import SwiftUI

/// Home now does what Willow/Wispr Flow's own home screens do: a Flow
/// on/off switch you can reach without digging into Settings, plus your
/// transcripts right below it - not a separate "History" tab. The manual
/// record button (this app's own original recording flow, predating Flow
/// sessions) stays above the transcript feed rather than being dropped,
/// since it's still the only way to dictate for someone not using the
/// keyboard.
struct HomeView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Transcription.date, order: .reverse) private var transcriptions: [Transcription]
    @State private var viewModel: TranscriptionViewModel
    @State private var historyViewModel = HistoryViewModel()
    @State private var showCopiedConfirmation = false
    @State private var showFlowRecordConflict = false
    @State private var showDeleteAllConfirmation = false
    @State private var showKeyboardSetup = false
    // Survives relaunches on purpose - once dismissed (or once Flow's been
    // turned on for real), there's no reason to keep asking.
    @AppStorage("hasSeenKeyboardSetupNudge") private var hasSeenKeyboardSetupNudge = false
    let flowSession: FlowSessionEngine
    private let whisperService: WhisperService
    // Stateless - see HistoryView's identical property for why this is
    // recomputed from saved text at display time instead of persisted.
    private let classifier = RuleBasedLanguageClassifier()

    init(audioService: AudioService, whisperService: WhisperService, flowSession: FlowSessionEngine) {
        _viewModel = State(initialValue: TranscriptionViewModel(audioService: audioService, whisperService: whisperService))
        self.flowSession = flowSession
        self.whisperService = whisperService
    }

    /// Re-decodes a saved dictation's audio (UtteranceAudioStore) with the chosen
    /// model, or with auto-routing when nil, and replaces the entry's text. The
    /// "never lose a dictation" escape hatch: a failed decode, or a wrong-model
    /// guess, is fixed from History instead of re-recording.
    private func retry(_ transcription: Transcription, with model: WhisperModelType?) {
        guard let fileName = transcription.audioFileName,
              let samples = UtteranceAudioStore.load(named: fileName) else { return }
        Task {
            do {
                let chunkSeconds = TimeInterval(AppSettings.shared.maxRecordDurationSeconds)
                let result: WhisperService.TranscriptionResult
                if let model {
                    result = try await whisperService.transcribe(samples: samples, using: model, chunkDurationSeconds: chunkSeconds)
                } else {
                    result = try await whisperService.transcribeWithAutoRouting(samples: samples, chunkDurationSeconds: chunkSeconds)
                }
                guard !result.text.isEmpty else { return }
                transcription.text = result.text
                transcription.modelUsed = result.modelUsed
                transcription.languageUsed = result.languageTag
                transcription.confidence = result.confidence
                try? modelContext.save()
            } catch {
                DebugLogger.shared.log("History retry failed: \(error)", category: "history")
            }
        }
    }

    /// Turning it on is async (mic permission + starting the continuous
    /// engine), but Toggle needs a plain Binding<Bool> - fire the async work
    /// and let flowSession.isActive (an @Observable property) drive the
    /// toggle's actual displayed state once it resolves, rather than
    /// assuming success immediately.
    private var flowToggleBinding: Binding<Bool> {
        Binding(
            get: { flowSession.isActive },
            set: { newValue in
                if newValue {
                    Task { await flowSession.activate() }
                } else {
                    flowSession.end()
                }
            }
        )
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                header

                List {
                Section {
                    topContent
                }
                .listRowInsets(EdgeInsets())
                .listRowSeparator(.hidden)

                let filtered = historyViewModel.filtered(transcriptions)
                ForEach(historyViewModel.grouped(filtered), id: \.label) { section in
                    Section(section.label) {
                        ForEach(section.items) { transcription in
                            row(for: transcription)
                        }
                    }
                }

                if transcriptions.isEmpty {
                    ContentUnavailableView(
                        "No transcriptions yet",
                        systemImage: "waveform",
                        description: Text("Recordings you transcribe will show up here.")
                    )
                    .listRowSeparator(.hidden)
                } else if filtered.isEmpty {
                    ContentUnavailableView.search(text: historyViewModel.searchText)
                        .listRowSeparator(.hidden)
                }
            }
            .searchable(text: $historyViewModel.searchText, prompt: "Search transcriptions")
            .scrollContentBackground(.hidden)
            .background(Brand.paper)
            }
            .background(Brand.paper)
            .navigationTitle(Constants.appName)
            .toolbar(.hidden, for: .navigationBar)
            .alert("Something went wrong", isPresented: errorBinding, presenting: errorMessage) { _ in
                if viewModel.microphonePermissionDenied {
                    Button("Open Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                        viewModel.dismissError()
                    }
                }
                Button("OK", role: .cancel) { viewModel.dismissError() }
            } message: { message in
                Text(message)
            }
            .alert("Flow is on", isPresented: $showFlowRecordConflict) {
                Button("Turn Flow off and record") {
                    flowSession.end()
                    // The session releases the microphone synchronously, but the
                    // audio session needs a moment before a new recording can take it.
                    Task {
                        try? await Task.sleep(for: .milliseconds(400))
                        viewModel.toggleRecording(modelContext: modelContext)
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Flow keeps the microphone ready for the Nasar Flow keyboard, so this button can't record at the same time. Turn Flow off to record here, or dictate from the keyboard in any app.")
            }
            .alert("Copied to clipboard", isPresented: $showCopiedConfirmation) {
                Button("OK", role: .cancel) {}
            }
            .sheet(isPresented: $showKeyboardSetup) {
                KeyboardSetupView()
            }
            .confirmationDialog(
                "Delete all transcriptions? This can't be undone.",
                isPresented: $showDeleteAllConfirmation,
                titleVisibility: .visible
            ) {
                Button("Delete All", role: .destructive) {
                    historyViewModel.deleteAll(transcriptions, context: modelContext)
                }
                Button("Cancel", role: .cancel) {}
            }
            .onChange(of: flowSession.isActive) { _, isActive in
                if isActive { hasSeenKeyboardSetupNudge = true }
            }
        }
    }

    // A fully custom header, not the system navigation bar - see how Willow
    // and Wispr Flow do this: their wordmark/toggle row is drawn as normal
    // content, not native toolbar chrome, which is what let the earlier
    // toolbar-based Toggle get clipped by iOS's own trailing-item grouping.
    // Fixed above the List (not scrolling with it) so Flow stays reachable
    // without scrolling, matching both reference apps.
    private var header: some View {
        HStack(spacing: 14) {
            toolbarMenu
                .font(.title3)
                .foregroundStyle(Brand.inkSoft)

            Spacer()

            Text(Constants.appName)
                .font(.brandSerif(20))
                .foregroundStyle(Brand.ink)

            Spacer()

            Toggle("Flow", isOn: flowToggleBinding)
                .labelsHidden()
                .toggleStyle(.switch)
                .tint(Brand.goldSolid)
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 12)
    }

    // MARK: - Top section (record controls + Flow status)

    @ViewBuilder
    private var topContent: some View {
        VStack(spacing: Constants.standardPadding) {
            if !hasSeenKeyboardSetupNudge {
                keyboardSetupNudge
            }

            statsChip

            if flowSession.isRecording {
                Label("Flow is listening\u{2026}", systemImage: "waveform")
                    .font(.caption)
                    .foregroundStyle(.green)
            }

            if let error = flowSession.lastError {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            modeBanner
            transcriptCard
            actionButtons

            RecordButton(isRecording: viewModel.isRecording, level: viewModel.recordingLevel) {
                if flowSession.isActive && !viewModel.isRecording {
                    showFlowRecordConflict = true
                } else {
                    viewModel.toggleRecording(modelContext: modelContext)
                }
            }
            .frame(maxWidth: .infinity)

            if viewModel.isRecording {
                Text(elapsedLabel)
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
            }

            Button {
                viewModel.cycleLanguageMode()
            } label: {
                Label(viewModel.languageModeLabel, systemImage: "globe")
                    .font(.footnote)
            }
            .buttonStyle(.bordered)
            .tint(Brand.goldDeep)
            .disabled(viewModel.isRecording || viewModel.phase == .transcribing)
            .frame(maxWidth: .infinity)
        }
        .padding()
    }

    private var keyboardSetupNudge: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Turn on dictation everywhere")
                    .font(.headline)
                Spacer()
                Button {
                    hasSeenKeyboardSetupNudge = true
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            Text("Set up the Nasar Flow keyboard once, then dictate straight into Messages, Notes, or any app - no need to open Nasar Flow first.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Button("Set Up Keyboard") {
                showKeyboardSetup = true
            }
            .buttonStyle(.borderedProminent)
            .tint(Brand.goldSolid)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .brandCard()
    }

    private var statsChip: some View {
        HStack(spacing: 0) {
            statTile(value: "\(historyViewModel.wordsToday(transcriptions))", label: "words today")
            Divider().frame(height: 28)
            statTile(value: "\(historyViewModel.streak(transcriptions))d", label: "streak")
        }
        .frame(maxWidth: .infinity)
        .brandCard(padding: 10)
    }

    private func statTile(value: String, label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(.title3, design: .monospaced).weight(.semibold))
                .foregroundStyle(Brand.ink)
            Text(label)
                .font(.caption2)
                .foregroundStyle(Brand.inkSoft)
        }
        .frame(maxWidth: .infinity)
    }

    private var modeBanner: some View {
        HStack {
            Image(systemName: modeIcon)
            Text(bannerText)
                .font(.subheadline)
            Spacer()
        }
        .foregroundStyle(.secondary)
    }

    private var bannerText: String {
        switch viewModel.phase {
        case .recording: return "Listening…"
        case .transcribing: return "Transcribing…"
        case .idle, .error: return "Model: \(viewModel.languageModeLabel)"
        }
    }

    private var modeIcon: String {
        switch viewModel.phase {
        case .recording: return "waveform"
        case .transcribing: return "gearshape.2"
        case .idle, .error: return "globe"
        }
    }

    private var transcriptCard: some View {
        // No inner ScrollView here (the pre-Home version of this card had
        // one) - this row now lives inside Home's own List/ScrollView, and a
        // scrollable view nested inside another fights it for vertical drag
        // gestures. Letting the row grow to fit the text instead, capped at
        // a generous line limit, avoids that entirely.
        VStack(alignment: .leading, spacing: 8) {
            Text(viewModel.transcript.isEmpty ? "Tap the record button and start speaking." : viewModel.transcript)
                .font(.body)
                .foregroundStyle(viewModel.transcript.isEmpty ? .secondary : .primary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .lineLimit(10)
                .textSelection(.enabled)

            HStack {
                if let tag = viewModel.lastLanguageTag {
                    LanguageBadge(language: tag, components: viewModel.lastLanguageComponents)
                }
                Text("\(viewModel.wordCount) words · \(Int(viewModel.lastDuration))s")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .brandCard()
    }

    private var actionButtons: some View {
        HStack(spacing: Constants.standardPadding) {
            Button {
                UIPasteboard.general.string = viewModel.transcript
                showCopiedConfirmation = true
            } label: {
                Label("Copy", systemImage: "doc.on.doc")
            }
            .disabled(viewModel.transcript.isEmpty)

            ShareLink(item: viewModel.transcript) {
                Label("Share", systemImage: "square.and.arrow.up")
            }
            .disabled(viewModel.transcript.isEmpty)

            Button(role: .destructive) {
                viewModel.clearTranscript()
            } label: {
                Label("Clear", systemImage: "trash")
            }
            .disabled(viewModel.transcript.isEmpty)
        }
        .buttonStyle(.bordered)
        .tint(Brand.goldDeep)
        .labelStyle(.iconOnly)
        .font(.title3)
        .frame(maxWidth: .infinity)
    }

    private var elapsedLabel: String {
        let seconds = Int(viewModel.recordingElapsed)
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }

    private var errorBinding: Binding<Bool> {
        Binding(
            get: {
                if case .error = viewModel.phase { return true }
                return false
            },
            set: { isPresented in if !isPresented { viewModel.dismissError() } }
        )
    }

    private var errorMessage: String? {
        if case .error(let message) = viewModel.phase { return message }
        return nil
    }

    // MARK: - Transcript feed (formerly the standalone History tab)

    private var toolbarMenu: some View {
        Menu {
            Picker("Language", selection: $historyViewModel.languageFilter) {
                Text("All Languages").tag(LanguageType?.none)
                ForEach(LanguageType.allCases) { language in
                    Text(language.rawValue).tag(Optional(language))
                }
            }

            ShareLink(item: HistoryViewModel.exportText(transcriptions)) {
                Label("Export All", systemImage: "square.and.arrow.up")
            }
            .disabled(transcriptions.isEmpty)

            Button(role: .destructive) {
                showDeleteAllConfirmation = true
            } label: {
                Label("Delete All", systemImage: "trash")
            }
            .disabled(transcriptions.isEmpty)
        } label: {
            Image(systemName: "ellipsis.circle")
        }
    }

    private func languageComponents(for transcription: Transcription) -> [LanguageType] {
        classifier.classify(text: transcription.text).components
    }

    private func row(for transcription: Transcription) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if transcription.isFailedWithAudio {
                Label(
                    transcription.canRetry
                        ? "Couldn't transcribe - audio kept. Hold to retry with another model."
                        : "Couldn't transcribe, and the audio has since been cleared.",
                    systemImage: "exclamationmark.triangle"
                )
                .font(.subheadline)
                .foregroundStyle(.secondary)
            } else {
                Text(transcription.text)
                    .lineLimit(3)
            }

            HStack(spacing: 6) {
                Text(transcription.date, format: .dateTime.hour().minute())
                Text("· \(Int(transcription.duration))s ·")
                LanguageBadge(language: transcription.languageUsed, components: languageComponents(for: transcription))
                if transcription.isLowConfidence {
                    Label("Unsure", systemImage: "questionmark.circle")
                        .foregroundStyle(.orange)
                        .accessibilityLabel("Low confidence - worth checking before sending")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .swipeActions {
            Button("Delete", role: .destructive) {
                historyViewModel.delete(transcription, context: modelContext)
            }
        }
        .contextMenu {
            Button {
                UIPasteboard.general.string = transcription.text
            } label: {
                Label("Copy", systemImage: "doc.on.doc")
            }
            ShareLink(item: transcription.text) {
                Label("Share", systemImage: "square.and.arrow.up")
            }
            if transcription.canRetry {
                Menu {
                    Button {
                        retry(transcription, with: nil)
                    } label: {
                        Label("Auto-detect", systemImage: "wand.and.stars")
                    }
                    ForEach(WhisperModelType.allCases, id: \.self) { model in
                        Button {
                            retry(transcription, with: model)
                        } label: {
                            Label(model.displayName, systemImage: model == transcription.modelUsed ? "checkmark" : "waveform")
                        }
                        .disabled(!whisperService.isModelAvailable(model))
                    }
                } label: {
                    Label("Re-run with\u{2026}", systemImage: "arrow.clockwise")
                }
            }
            Button(role: .destructive) {
                UtteranceAudioStore.delete(named: transcription.audioFileName)
                historyViewModel.delete(transcription, context: modelContext)
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }
}
