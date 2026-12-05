import XCTest
@testable import MultilingualWhisper

final class WatchTransferTests: XCTestCase {

    /// Builds a minimal WAV: RIFF header, optional extra chunk, fmt chunk, data chunk.
    private func wav(samples: [Int16], rate: UInt32 = 16_000, channels: UInt16 = 1, bits: UInt16 = 16, format: UInt16 = 1, extraChunk: Bool = false) -> Data {
        func le16(_ v: UInt16) -> [UInt8] { [UInt8(v & 0xFF), UInt8(v >> 8)] }
        func le32(_ v: UInt32) -> [UInt8] { [UInt8(v & 0xFF), UInt8((v >> 8) & 0xFF), UInt8((v >> 16) & 0xFF), UInt8(v >> 24)] }
        var body: [UInt8] = Array("WAVE".utf8)
        if extraChunk { body += Array("LIST".utf8) + le32(3) + [1, 2, 3, 0] } // odd size + pad byte
        body += Array("fmt ".utf8) + le32(16) + le16(format) + le16(channels) + le32(rate)
            + le32(rate * UInt32(channels) * UInt32(bits / 8)) + le16(channels * (bits / 8)) + le16(bits)
        let pcm = samples.flatMap { le16(UInt16(bitPattern: $0)) }
        body += Array("data".utf8) + le32(UInt32(pcm.count)) + pcm
        return Data(Array("RIFF".utf8) + le32(UInt32(body.count)) + body)
    }

    func testDecodesPCM16IntoUnitRange() throws {
        let out = try XCTUnwrap(WatchTransfer.floatSamples(fromWAV: wav(samples: [0, 16384, -16384, -32768])))
        XCTAssertEqual(out, [0, 0.5, -0.5, -1])
    }

    func testSkipsUnknownChunksIncludingPadding() throws {
        let out = try XCTUnwrap(WatchTransfer.floatSamples(fromWAV: wav(samples: [32767], extraChunk: true)))
        XCTAssertEqual(out.count, 1)
        XCTAssertEqual(out[0], 32767.0 / 32768.0, accuracy: 1e-6)
    }

    func testRejectsWrongRateChannelsOrBitDepth() {
        XCTAssertNil(WatchTransfer.floatSamples(fromWAV: wav(samples: [1, 2], rate: 44_100)))
        XCTAssertNil(WatchTransfer.floatSamples(fromWAV: wav(samples: [1, 2], channels: 2)))
        XCTAssertNil(WatchTransfer.floatSamples(fromWAV: wav(samples: [1, 2], bits: 8)))
        XCTAssertNil(WatchTransfer.floatSamples(fromWAV: wav(samples: [1, 2], format: 3)))
    }

    func testRejectsGarbageAndEmpty() {
        XCTAssertNil(WatchTransfer.floatSamples(fromWAV: Data()))
        XCTAssertNil(WatchTransfer.floatSamples(fromWAV: Data("not a wav file at all".utf8)))
        XCTAssertNil(WatchTransfer.floatSamples(fromWAV: wav(samples: [])))
    }

    func testTruncatedDataChunkStillDecodesWhatIsThere() throws {
        var data = wav(samples: [100, 200, 300])
        data.removeLast(1) // cut mid-sample: header still claims 6 bytes
        let out = try XCTUnwrap(WatchTransfer.floatSamples(fromWAV: data))
        XCTAssertEqual(out.count, 2)
    }
}
