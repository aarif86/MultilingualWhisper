import Foundation
import SwiftData
import WatchConnectivity

/// iPhone side of the Apple Watch companion. Receives a short recording from the
/// Watch, transcribes it on-device with the same pipeline Flow uses, saves it to
/// History and sends the text back to the Watch.
///
/// Nothing here records: the Watch owns its own microphone, so this never
/// competes with the Flow session or the in-app recorder. It also deliberately
/// does NOT publish to `DictationHandoff` or the clipboard - a Watch dictation
/// should not surprise the keyboard with text the user did not ask for there.
///
/// Unverified without a real Watch: whether iOS gives the app enough background
/// time (and GPU, which iOS blocks in the background) to finish a decode when
/// the app is not in the foreground and no Flow session is running. Clips are
/// queued by WatchConnectivity and processed in order; if the app is suspended
/// they wait until it next runs.
@MainActor
final class WatchBridge: NSObject {
    private let whisperService: WhisperService
    private let settings: AppSettings
    private let modelContext: ModelContext
    private var chain: Task<Void, Never>?

    init(whisperService: WhisperService, modelContainer: ModelContainer, settings: AppSettings = .shared) {
        self.whisperService = whisperService
        self.modelContext = ModelContext(modelContainer)
        self.settings = settings
        super.init()
    }

    /// Call once at launch so the session is active before the Watch sends anything.
    func start() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        session.delegate = self
        session.activate()
    }

    // MARK: - Processing (one clip at a time, in arrival order)

    private func enqueue(id: String, fileURL: URL, duration: TimeInterval) {
        let previous = chain
        chain = Task { [weak self] in
            await previous?.value
            await self?.process(id: id, fileURL: fileURL, duration: duration)
        }
    }

    private func process(id: String, fileURL: URL, duration: TimeInterval) async {
        defer { try? FileManager.default.removeItem(at: fileURL) }
        guard let data = try? Data(contentsOf: fileURL),
              let samples = WatchTransfer.floatSamples(fromWAV: data) else {
            DebugLogger.shared.log("Watch clip unreadable", category: "watch")
            reply(id: id, text: nil, error: "Couldn't read that recording.")
            return
        }
        let seconds = duration > 0 ? duration : Double(samples.count) / Double(WatchTransfer.sampleRate)
        do {
            whisperService.activeStyle = .standard
            let chunkSeconds = TimeInterval(settings.maxRecordDurationSeconds)
            let result: WhisperService.TranscriptionResult
            if let forced = settings.languageMode.pinnedModel {
                result = try await whisperService.transcribe(samples: samples, using: forced, chunkDurationSeconds: chunkSeconds)
            } else {
                result = try await whisperService.transcribeWithAutoRouting(samples: samples, chunkDurationSeconds: chunkSeconds)
            }
            guard !result.text.isEmpty else {
                reply(id: id, text: nil, error: "Didn't catch anything. Try again.")
                return
            }
            let record = Transcription(text: result.text, duration: seconds, languageUsed: result.languageTag, modelUsed: result.modelUsed, audioFileName: nil, confidence: result.confidence)
            modelContext.insert(record)
            try? modelContext.save()
            DebugLogger.shared.log("Watch clip transcribed: \(result.text.count) chars", category: "watch")
            reply(id: id, text: result.text, error: nil)
        } catch {
            DebugLogger.shared.log("Watch clip failed: \(error)", category: "watch")
            reply(id: id, text: nil, error: error.localizedDescription)
        }
    }

    /// Live message when the Watch app is in front of the user, otherwise a
    /// queued user-info that the Watch picks up whenever it next runs.
    private func reply(id: String, text: String?, error: String?) {
        let session = WCSession.default
        guard session.activationState == .activated else { return }
        var payload: [String: Any] = [WatchTransfer.idKey: id]
        if let text { payload[WatchTransfer.textKey] = text }
        if let error { payload[WatchTransfer.errorKey] = error }
        if session.isReachable {
            session.sendMessage(payload, replyHandler: nil) { _ in
                WCSession.default.transferUserInfo(payload)
            }
        } else {
            session.transferUserInfo(payload)
        }
    }
}

extension WatchBridge: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {}
    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}
    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        // A new Watch was paired: the session must be re-activated to keep receiving.
        session.activate()
    }

    nonisolated func session(_ session: WCSession, didReceive file: WCSessionFile) {
        // The system deletes the received file when this returns, so move it first.
        let kept = FileManager.default.temporaryDirectory.appendingPathComponent("watch-\(UUID().uuidString).wav")
        do { try FileManager.default.copyItem(at: file.fileURL, to: kept) } catch { return }
        let id = file.metadata?[WatchTransfer.idKey] as? String ?? UUID().uuidString
        let duration = file.metadata?[WatchTransfer.durationKey] as? TimeInterval ?? 0
        Task { @MainActor in self.enqueue(id: id, fileURL: kept, duration: duration) }
    }
}
