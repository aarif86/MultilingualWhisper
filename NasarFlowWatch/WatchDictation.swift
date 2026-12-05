import AVFoundation
import Observation
import WatchConnectivity

/// Records a clip on the Watch, sends it to the iPhone app to be transcribed
/// on-device, and holds whatever text comes back. See `WatchTransfer` for the
/// wire format and `WatchBridge` (iPhone) for the other half.
@MainActor
@Observable
final class WatchDictation: NSObject {
    enum Phase: Equatable {
        case idle
        case recording
        case waiting
        case done(String)
        case failed(String)
    }

    private(set) var phase: Phase = .idle
    private(set) var recordingStarted: Date?

    private var recorder: AVAudioRecorder?
    private var fileURL: URL?
    private var currentID: String?
    private var autoStop: Task<Void, Never>?

    override init() {
        super.init()
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    // MARK: - Recording

    func start() async {
        guard phase != .recording else { return }
        let granted = await withCheckedContinuation { continuation in
            AVAudioApplication.requestRecordPermission { continuation.resume(returning: $0) }
        }
        guard granted else {
            phase = .failed("Microphone is off for Nasar Flow. Turn it on in Watch settings on your iPhone.")
            return
        }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .default)
            try session.setActive(true)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("watch-\(UUID().uuidString).wav")
            // 16 kHz mono 16-bit PCM: exactly what whisper.cpp wants, so the iPhone
            // decodes it without resampling (see WatchTransfer.floatSamples).
            let settings: [String: Any] = [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: Double(WatchTransfer.sampleRate),
                AVNumberOfChannelsKey: 1,
                AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false,
                AVLinearPCMIsBigEndianKey: false,
            ]
            let recorder = try AVAudioRecorder(url: url, settings: settings)
            guard recorder.record() else {
                phase = .failed("Couldn't start recording.")
                return
            }
            self.recorder = recorder
            fileURL = url
            recordingStarted = Date()
            phase = .recording
            autoStop = Task { [weak self] in
                try? await Task.sleep(for: .seconds(WatchTransfer.maxSeconds))
                guard !Task.isCancelled else { return }
                self?.stop()
            }
        } catch {
            phase = .failed("Couldn't start recording.")
        }
    }

    func stop() {
        guard phase == .recording, let recorder, let url = fileURL else { return }
        autoStop?.cancel()
        let duration = recorder.currentTime
        recorder.stop()
        self.recorder = nil
        try? AVAudioSession.sharedInstance().setActive(false)

        guard duration >= 0.4 else {
            try? FileManager.default.removeItem(at: url)
            phase = .idle
            return
        }
        let session = WCSession.default
        guard session.activationState == .activated, session.isCompanionAppInstalled else {
            try? FileManager.default.removeItem(at: url)
            phase = .failed("Install Nasar Flow on your iPhone first.")
            return
        }
        let id = UUID().uuidString
        currentID = id
        // Queued by the system: it is delivered even if the iPhone is out of reach
        // right now, and the text comes back when the iPhone has transcribed it.
        session.transferFile(url, metadata: [WatchTransfer.idKey: id, WatchTransfer.durationKey: duration])
        phase = .waiting
    }

    func reset() {
        phase = .idle
        currentID = nil
    }

    // MARK: - Results

    fileprivate func receive(_ payload: [String: Any]) {
        // Ignore a recording in progress; anything else shows the newest result.
        guard phase != .recording else { return }
        if let text = payload[WatchTransfer.textKey] as? String, !text.isEmpty {
            phase = .done(text)
        } else if let error = payload[WatchTransfer.errorKey] as? String {
            phase = .failed(error)
        }
        currentID = nil
    }
}

extension WatchDictation: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {}

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        nonisolated(unsafe) let payload = message
        Task { @MainActor in self.receive(payload) }
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any]) {
        nonisolated(unsafe) let payload = userInfo
        Task { @MainActor in self.receive(payload) }
    }
}
