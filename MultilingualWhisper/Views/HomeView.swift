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
    @State private var showDeleteAllConfirmation = false
    @State private var showRaw = false
    let flowSession: FlowSessionEngine
    private let whisperService: WhisperService
    // Stateless - see HistoryView's identical property for why this is
    // recomputed from saved text at display time instead of persisted.
    private let classifier = RuleBasedLanguageClassifier()

    init(audioService: AudioService, whisperService: WhisperService, flowSession: FlowSessionEngine) {
        let transcription = TranscriptionViewModel(audioService: audioService, whisperService: whisperService)
        transcription.micHandOff = .init(
            suspend: { _ = flowSession.suspendForAppRecording() },
            resume: { flowSession.resumeAfterAppRecording() }
        )
        _viewModel = State(initialValue: transcription)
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
            // A plain inset-grouped List with a large system title: the native
            // Apple look (Notes, Voice Memos), not a custom header. Gold is only
            // a tint here (the switch, the one mic); terracotta means recording.
            List {
                Section {
                    flowRow
                } footer: {
                    if let error = flowSession.lastError {
                        Text(error).foregroundStyle(.red)
                    } else {
                        Text(flowFooter)
                    }
                }

                Section {
                    recorder
                } footer: {
                    Text("\(historyViewModel.wordsToday(transcriptions)) words today \u{00B7} \(historyViewModel.streak(transcriptions)) day streak")
                }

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
                    .listRowBackground(Color.clear)
                } else if filtered.isEmpty {
                    ContentUnavailableView.search(text: historyViewModel.searchText)
                        .listRowBackground(Color.clear)
                }
            }
            .listStyle(.insetGrouped)
            .searchable(text: $historyViewModel.searchText, prompt: "Search transcriptions")
            .navigationTitle(Constants.appName)
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { toolbarMenu }
            }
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
            .alert("Copied to clipboard", isPresented: $showCopiedConfirmation) {
                Button("OK", role: .cancel) {}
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
        }
    }

    // MARK: - Flow switch

    private var flowRow: some View {
        Toggle(isOn: flowToggleBinding) {
            HStack(spacing: 12) {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 30, height: 30)
                    .background(Brand.goldSolid, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Flow")
                    Text("Dictate in any app from the keyboard")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .tint(Brand.goldSolid)
    }

    private var flowFooter: String {
        if flowSession.isRecording { return "Flow is listening\u{2026}" }
        if flowSession.isActive { return "Flow is on. Tap the gold mic on the keyboard, or here." }
        return "Turn Flow on to dictate from the keyboard in any app."
    }

    // MARK: - Recorder (one gold mic, the result, Clean / Raw)

    /// Raw only differs from Clean once the dictionary or cleanup changed something.
    private var hasRawVersion: Bool {
        guard let raw = viewModel.lastRawText, !raw.isEmpty else { return false }
        return raw != viewModel.transcript
    }

    private var shownTranscript: String {
        showRaw && hasRawVersion ? (viewModel.lastRawText ?? viewModel.transcript) : viewModel.transcript
    }

    private var recorder: some View {
        VStack(spacing: 10) {
            RecordButton(isRecording: viewModel.isRecording, level: viewModel.recordingLevel) {
                viewModel.toggleRecording(modelContext: modelContext)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 6)

            if viewModel.isRecording {
                LevelWaveform(level: viewModel.recordingLevel)
                    .transition(.opacity)
            }

            Text(statusLine)
                .font(.footnote)
                .monospacedDigit()
                .foregroundStyle(.secondary)

            if !viewModel.transcript.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        if let tag = viewModel.lastLanguageTag {
                            LanguageBadge(language: tag, components: viewModel.lastLanguageComponents)
                        }
                        Text("Just now \u{00B7} \(Int(viewModel.lastDuration)) s")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Text(shownTranscript)
                        .font(.body)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)

                    if hasRawVersion {
                        Picker("Version", selection: $showRaw) {
                            Text("Clean").tag(false)
                            Text("Raw").tag(true)
                        }
                        .pickerStyle(.segmented)
                    }
                    actionButtons
                }
                .padding(.top, 6)
            }
        }
        .padding(.vertical, 8)
        .animation(.easeInOut(duration: 0.2), value: viewModel.isRecording)
    }

    private var statusLine: String {
        switch viewModel.phase {
        case .recording: return elapsedLabel
        case .transcribing: return "Transcribing\u{2026}"
        case .idle, .error: return "Tap to dictate \u{00B7} Singlish, Malay, Arabic"
        }
    }

    private var actionButtons: some View {
        HStack(spacing: 24) {
            Button {
                UIPasteboard.general.string = shownTranscript
                showCopiedConfirmation = true
            } label: {
                Label("Copy", systemImage: "doc.on.doc")
            }

            ShareLink(item: shownTranscript) {
                Label("Share", systemImage: "square.and.arrow.up")
            }

            Button(role: .destructive) {
                viewModel.clearTranscript()
                showRaw = false
            } label: {
                Label("Clear", systemImage: "trash")
            }
        }
        .buttonStyle(.borderless)
        .tint(Brand.goldDeep)
        .labelStyle(.iconOnly)
        .font(.title3)
        .frame(maxWidth: .infinity)
        .padding(.top, 2)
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
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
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
                        .lineLimit(2)
                }

                HStack(spacing: 6) {
                    Text(transcription.date, format: .dateTime.hour().minute())
                    Text("\u{00B7} On device")
                    if transcription.isLowConfidence {
                        Label("Unsure", systemImage: "questionmark.circle")
                            .foregroundStyle(.orange)
                            .accessibilityLabel("Low confidence - worth checking before sending")
                    }
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            LanguageBadge(language: transcription.languageUsed, components: languageComponents(for: transcription))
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
            if let raw = transcription.rawText, !raw.isEmpty, raw != transcription.text {
                Button {
                    UIPasteboard.general.string = raw
                } label: {
                    Label("Copy Raw", systemImage: "text.quote")
                }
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
