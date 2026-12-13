import Foundation
import XCTest
@testable import ConsigliereCore

/// Talking through Gnani: the WAV that is sent, the form around it, reading the answer, and which words win.
/// (Swift only, with no JavaScript twin: this is a file format and a web API, not a behaviour of the brain.)
final class GnaniTests: XCTestCase {

    private func u32(_ data: Data, _ at: Int) -> UInt32 {
        return data.subdata(in: at..<at + 4).withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }.littleEndian
    }
    private func u16(_ data: Data, _ at: Int) -> UInt16 {
        return data.subdata(in: at..<at + 2).withUnsafeBytes { $0.loadUnaligned(as: UInt16.self) }.littleEndian
    }

    func testWavHeaderSaysMono16kHz16Bit() {
        let wav = Gnani.wav(samples: [Float](repeating: 0.5, count: 16_000), rate: 16_000)
        XCTAssertEqual(String(data: wav.prefix(4), encoding: .ascii), "RIFF")
        XCTAssertEqual(String(data: wav.subdata(in: 8..<12), encoding: .ascii), "WAVE")
        XCTAssertEqual(u16(wav, 20), 1, "plain PCM")
        XCTAssertEqual(u16(wav, 22), 1, "one channel")
        XCTAssertEqual(u32(wav, 24), 16_000, "16 kHz")
        XCTAssertEqual(u16(wav, 34), 16, "16 bits")
        XCTAssertEqual(u32(wav, 40), 32_000, "one second of 2-byte samples")
        XCTAssertEqual(wav.count, 44 + 32_000)
        XCTAssertEqual(u32(wav, 4), UInt32(wav.count - 8), "RIFF size is the file minus its first 8 bytes")
    }

    func testWavSamplesAreScaledAndClamped() {
        let wav = Gnani.wav(samples: [0, 1, -1, 2, -2], rate: 16_000)
        let body = wav.subdata(in: 44..<wav.count)
        let values = body.withUnsafeBytes { raw in (0..<5).map { Int16(littleEndian: raw.loadUnaligned(fromByteOffset: $0 * 2, as: Int16.self)) } }
        XCTAssertEqual(values, [0, 32767, -32767, 32767, -32767])
    }

    func testResamplingFrom48kHzKeepsTheDurationAndTheShape() {
        // One second of a slow ramp at 48 kHz becomes one second at 16 kHz, still a ramp.
        let source = (0..<48_000).map { Float($0) / 48_000 }
        let out = Gnani.resample(source, from: 48_000, to: 16_000)
        XCTAssertEqual(out.count, 16_000)
        XCTAssertEqual(out[0], 0, accuracy: 0.0001)
        XCTAssertEqual(out[8_000], 0.5, accuracy: 0.001)
        XCTAssertEqual(out[15_999], 47_997.0 / 48_000, accuracy: 0.001)
        XCTAssertEqual(Gnani.resample(source, from: 16_000, to: 16_000), source, "same rate: untouched")
        XCTAssertEqual(Gnani.resample([], from: 48_000, to: 16_000), [])
    }

    func testResamplingFrom44_1kHz() {
        let out = Gnani.resample([Float](repeating: 0.25, count: 44_100), from: 44_100, to: 16_000)
        XCTAssertEqual(out.count, 16_000)
        XCTAssertTrue(out.allSatisfy { abs($0 - 0.25) < 0.0001 })
    }

    func testKeytermsDropDuplicatesAndSingleLettersAndStopAt200() {
        XCTAssertEqual(Gnani.keyterms(["youtube", "yt", "YouTube", "g", " spotify ", ""]), ["youtube", "yt", "spotify"])
        let many = (0..<500).map { "thing \($0)" }
        XCTAssertEqual(Gnani.keyterms(many).count, 200)
        XCTAssertEqual(Gnani.keyterms(many).first, "thing 0")
    }

    func testFieldsSendKeytermsOnlyToV3() {
        let v3 = Gnani.fields(config: GnaniConfig(), hints: ["youtube", "yt"], systemLocale: "en_IN")
        XCTAssertEqual(v3.map { $0.name }, ["language_code", "model", "keyterms"])
        XCTAssertEqual(v3[0].value, "en-IN")
        XCTAssertEqual(v3[1].value, "prisma-v3.0")
        XCTAssertEqual(v3[2].value, "[\"youtube\",\"yt\"]")

        let v25 = Gnani.fields(config: GnaniConfig(model: "prisma-v2.5"), hints: ["youtube"])
        XCTAssertEqual(v25.map { $0.name }, ["language_code", "model"])
        XCTAssertEqual(Gnani.fields(config: GnaniConfig(), hints: []).map { $0.name }, ["language_code", "model"])
    }

    func testMultipartBodyHasTheFieldsThenTheAudio() {
        let body = Gnani.multipartBody(wav: Data("WAVDATA".utf8), fields: [("language_code", "en-IN")], boundary: "XYZ")
        let text = String(decoding: body, as: UTF8.self)
        XCTAssertEqual(text, """
        --XYZ\r
        Content-Disposition: form-data; name="language_code"\r
        \r
        en-IN\r
        --XYZ\r
        Content-Disposition: form-data; name="audio_file"; filename="talk.wav"\r
        Content-Type: audio/wav\r
        \r
        WAVDATA\r
        --XYZ--\r

        """)
    }

    func testParseSuccess() {
        let body = Data(#"{"success": true, "request_id": "r1", "transcript": " open youtube ", "model": "prisma-v3.0", "detected_language_code": "en-IN"}"#.utf8)
        XCTAssertEqual(Gnani.parse(status: 200, body: body), .words("open youtube"))
        let silent = Data(#"{"success": true, "transcript": ""}"#.utf8)
        XCTAssertEqual(Gnani.parse(status: 200, body: silent), .words(""))
    }

    func testParseEveryErrorShape() {
        let envelope = Data(#"{"success": false, "error": {"type": "EMPTY_AUDIO", "message": "no audio"}}"#.utf8)
        XCTAssertEqual(Gnani.parse(status: 400, body: envelope), .failed("400 EMPTY_AUDIO: no audio"))
        let auth = Data(#"{"detail": {"error_code": "INVALID_API_KEY", "message": "bad key", "status_code": 401}}"#.utf8)
        XCTAssertEqual(Gnani.parse(status: 401, body: auth), .failed("401 INVALID_API_KEY: bad key"))
        let validation = Data(#"{"detail": [{"type": "missing", "loc": ["body", "language_code"], "msg": "Field required"}]}"#.utf8)
        XCTAssertEqual(Gnani.parse(status: 422, body: validation), .failed("422 invalid request: Field required"))
        let gateway = Data(#"{"error": "Gateway Timeout", "code": "UPSTREAM_TIMEOUT", "message": "slow"}"#.utf8)
        XCTAssertEqual(Gnani.parse(status: 504, body: gateway), .failed("504 UPSTREAM_TIMEOUT"))
        XCTAssertEqual(Gnani.parse(status: 502, body: Data("<html>".utf8)), .failed("502 unreadable answer"))
    }

    func testChooseGnaniWhenItHeardSomethingElseApple() {
        XCTAssertEqual(Gnani.choose(gnani: .words("open youtube"), apple: "open you tube"), "open youtube")
        XCTAssertEqual(Gnani.choose(gnani: .words(""), apple: "open you tube"), "open you tube")
        XCTAssertEqual(Gnani.choose(gnani: .failed("401"), apple: "open you tube"), "open you tube")
        XCTAssertEqual(Gnani.choose(gnani: nil, apple: "open you tube"), "open you tube")
    }

    func testConfigIsOffByDefaultAndOldConfigsStillLoad() throws {
        XCTAssertFalse(Config().gnani.on)
        let old = try JSONDecoder().decode(Config.self, from: Data(#"{"speak": true}"#.utf8))
        XCTAssertEqual(old.gnani, GnaniConfig())
        XCTAssertEqual(GnaniConfig().language, "", "empty: the Mac's own language")
        XCTAssertEqual(GnaniConfig().resolvedLanguage(systemLocale: "en_US@rg=gbzzzz"), "en-US")
        XCTAssertEqual(GnaniConfig(language: "hi-IN,en-IN").resolvedLanguage(systemLocale: "en_US"), "hi-IN,en-IN")
        XCTAssertEqual(Gnani.fields(config: GnaniConfig(language: "en-IN"), hints: [], systemLocale: "fr_FR")[0].value, "en-IN")
        let partial = try JSONDecoder().decode(Config.self, from: Data(#"{"gnani": {"on": true, "language": "hi-IN,en-IN"}}"#.utf8))
        XCTAssertTrue(partial.gnani.on)
        XCTAssertEqual(partial.gnani.language, "hi-IN,en-IN")
        XCTAssertEqual(partial.gnani.model, "prisma-v3.0")
    }
}
