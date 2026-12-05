import Foundation

/// The wire format between the Apple Watch companion and the iPhone app, shared
/// by both targets (Foundation only, so it compiles on watchOS too).
///
/// The Watch records a short clip and sends the audio file to the iPhone with
/// WatchConnectivity. The iPhone transcribes it on-device with the same whisper
/// models as everything else and sends the text back. Audio never goes anywhere
/// but between the user's own two devices.
enum WatchTransfer {
    // Keys used in file metadata and in message / user-info payloads.
    static let idKey = "id"
    static let durationKey = "duration"
    static let textKey = "text"
    static let errorKey = "error"

    /// Longest clip the Watch records. Keeps the file small and the wait short.
    static let maxSeconds: TimeInterval = 60
    /// The format whisper.cpp wants, so the iPhone can decode without resampling.
    static let sampleRate = 16_000

    /// Decodes a 16 kHz mono 16-bit PCM WAV (what the Watch records) into Float
    /// samples in -1...1. Returns nil for anything else rather than guessing.
    static func floatSamples(fromWAV data: Data) -> [Float]? {
        let bytes = [UInt8](data)
        guard bytes.count >= 12, ascii(bytes, 0, 4) == "RIFF", ascii(bytes, 8, 4) == "WAVE" else { return nil }

        var offset = 12
        var formatOK = false
        var pcm: ArraySlice<UInt8>?
        while offset + 8 <= bytes.count {
            let chunkID = ascii(bytes, offset, 4)
            let size = Int(le32(bytes, offset + 4))
            let body = offset + 8
            if chunkID == "fmt " {
                guard size >= 16, body + 16 <= bytes.count else { return nil }
                let format = le16(bytes, body)
                let channels = le16(bytes, body + 2)
                let rate = le32(bytes, body + 4)
                let bits = le16(bytes, body + 14)
                formatOK = format == 1 && channels == 1 && Int(rate) == sampleRate && bits == 16
            } else if chunkID == "data" {
                // A recorder that was cut short can leave an oversized length; trust the file.
                pcm = bytes[body..<min(bytes.count, body + size)]
                break
            }
            offset = body + size + (size & 1)
        }
        guard formatOK, let pcm, !pcm.isEmpty else { return nil }

        var samples: [Float] = []
        samples.reserveCapacity(pcm.count / 2)
        var i = pcm.startIndex
        while i + 1 < pcm.endIndex {
            let value = Int16(bitPattern: UInt16(pcm[i]) | (UInt16(pcm[i + 1]) << 8))
            samples.append(Float(value) / 32768)
            i += 2
        }
        return samples
    }

    private static func ascii(_ b: [UInt8], _ at: Int, _ n: Int) -> String {
        String(decoding: b[at..<at + n], as: UTF8.self)
    }
    private static func le16(_ b: [UInt8], _ at: Int) -> UInt16 {
        UInt16(b[at]) | (UInt16(b[at + 1]) << 8)
    }
    private static func le32(_ b: [UInt8], _ at: Int) -> UInt32 {
        UInt32(b[at]) | (UInt32(b[at + 1]) << 8) | (UInt32(b[at + 2]) << 16) | (UInt32(b[at + 3]) << 24)
    }
}
