import Foundation

/// Hold-to-talk through Gnani's speech-to-text (Vachana, api.vachana.ai), added 13 December 2026.
///
/// Why: Apple's recogniser is fine for American English and weak for Indian English, Hindi and the two mixed,
/// which is how Adi (and most people he will show this to) actually talk. Gnani is built for exactly that.
///
/// How it fits in, without slowing anything down or making voice fragile:
/// - Apple's recogniser still runs while the key is held, so the words appear in the box as he speaks.
/// - At the same time the raw sound is kept (in memory only, at most 30 seconds: Gnani's limit for one clip).
/// - When the key comes up, the sound goes to Gnani once, as a small WAV file. If Gnani answers within a few
///   seconds, its words are used; if it fails, is slow, or there is no key, Apple's words are used. Voice
///   never gets worse than it was before Gnani existed.
///
/// Everything here is plain logic (no network, no microphone), so it is tested without a Mac's hardware.
/// The sending lives in the app (`GnaniClient`); the key lives in the Keychain, never in config.json.
public enum Gnani {
    /// The upload endpoint for clips up to 30 seconds (docs.gnani.ai, "STT REST").
    public static let endpoint = URL(string: "https://api.vachana.ai/stt/v3")!
    /// The header the key goes in.
    public static let keyHeader = "X-API-Key-ID"
    /// The sample rate Gnani works at. Anything else is converted to this before sending.
    public static let sampleRate = 16_000
    /// Gnani refuses longer clips (MAX_AUDIO_DURATION_EXCEEDED). Sound past this is dropped, not sent.
    public static let maxSeconds = 30.0
    /// Gnani takes at most 200 key terms; fewer is kinder to its biasing.
    public static let maxKeyterms = 200

    // MARK: - Sound to WAV

    /// Converts the microphone's samples (floats from -1 to 1, at `rate` per second) to a 16 kHz, mono,
    /// 16-bit WAV file, the format every speech service accepts without guessing.
    ///
    /// The conversion is straight-line interpolation between neighbouring samples. For speech, which has
    /// almost nothing above 8 kHz worth keeping, that is good enough and needs no audio framework.
    public static func wav(samples: [Float], rate: Double) -> Data {
        let pcm = resample(samples, from: rate, to: Double(sampleRate))
        var data = Data()
        let bytesPerSample = 2
        let dataSize = pcm.count * bytesPerSample

        func append(_ text: String) { data.append(contentsOf: Array(text.utf8)) }
        func append32(_ value: UInt32) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        func append16(_ value: UInt16) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }

        // The 44-byte header every WAV file starts with: "this is PCM, one channel, 16 kHz, 16 bits".
        append("RIFF")
        append32(UInt32(36 + dataSize))
        append("WAVE")
        append("fmt ")
        append32(16)                                       // size of the format block
        append16(1)                                        // 1 = plain PCM
        append16(1)                                        // one channel
        append32(UInt32(sampleRate))
        append32(UInt32(sampleRate * bytesPerSample))      // bytes per second
        append16(UInt16(bytesPerSample))                   // bytes per frame
        append16(16)                                       // bits per sample
        append("data")
        append32(UInt32(dataSize))

        var body = [Int16](repeating: 0, count: pcm.count)
        for (index, sample) in pcm.enumerated() {
            let clamped = max(-1, min(1, sample))
            body[index] = Int16((clamped * Float(Int16.max)).rounded()).littleEndian
        }
        body.withUnsafeBytes { data.append(contentsOf: $0) }
        return data
    }

    /// Straight-line resampling. Returns the input unchanged when the rates already match.
    public static func resample(_ samples: [Float], from source: Double, to target: Double) -> [Float] {
        guard !samples.isEmpty, source > 0, target > 0 else { return [] }
        if source == target { return samples }
        let ratio = source / target
        let count = Int((Double(samples.count) / ratio).rounded(.down))
        guard count > 0 else { return [] }
        var out = [Float](repeating: 0, count: count)
        for index in 0..<count {
            let position = Double(index) * ratio
            let left = Int(position)
            let right = min(left + 1, samples.count - 1)
            let fraction = Float(position - Double(left))
            out[index] = samples[left] * (1 - fraction) + samples[right] * fraction
        }
        return out
    }

    // MARK: - What to send

    /// The names of his things, as key terms, so "yt", "spotify" and "consigliere" are heard as the words he
    /// means. Duplicates (ignoring case) and single letters are dropped; at most `maxKeyterms`, first ones first.
    public static func keyterms(_ hints: [String]) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for hint in hints {
            let term = hint.trimmingCharacters(in: .whitespacesAndNewlines)
            guard term.count >= 2, seen.insert(term.lowercased()).inserted else { continue }
            out.append(term)
            if out.count == maxKeyterms { break }
        }
        return out
    }

    /// The form fields Gnani wants beside the audio. Key terms only go with prisma-v3.0, which is the only
    /// model that reads them; v2.5 would reject or ignore them.
    /// `systemLocale` is only used when `config.language` is empty.
    public static func fields(config: GnaniConfig, hints: [String],
                              systemLocale: String = Locale.current.identifier) -> [(name: String, value: String)] {
        var fields: [(name: String, value: String)] = [
            ("language_code", config.resolvedLanguage(systemLocale: systemLocale)),
            ("model", config.model)
        ]
        if config.model == "prisma-v3.0" {
            let terms = keyterms(hints)
            if !terms.isEmpty,
               let json = try? JSONSerialization.data(withJSONObject: terms),
               let text = String(data: json, encoding: .utf8) {
                fields.append(("keyterms", text))
            }
        }
        return fields
    }

    /// A multipart/form-data body: the fields, then the audio as `audio_file`. Hand-built because Foundation
    /// has no helper for it, and it is short enough to read.
    public static func multipartBody(wav: Data, fields: [(name: String, value: String)], boundary: String) -> Data {
        var body = Data()
        func append(_ text: String) { body.append(contentsOf: Array(text.utf8)) }
        for field in fields {
            append("--\(boundary)\r\n")
            append("Content-Disposition: form-data; name=\"\(field.name)\"\r\n\r\n")
            append("\(field.value)\r\n")
        }
        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"audio_file\"; filename=\"talk.wav\"\r\n")
        append("Content-Type: audio/wav\r\n\r\n")
        body.append(wav)
        append("\r\n--\(boundary)--\r\n")
        return body
    }

    // MARK: - What comes back

    public enum Reply: Equatable {
        /// What he said. Can be empty: Gnani returns an empty transcript for silence.
        case words(String)
        /// Something went wrong; the sentence is for the log, never shown as if he had said it.
        case failed(String)
    }

    /// Reads Gnani's answer. A success looks like {"success": true, "transcript": "...", ...}; failures come in
    /// three shapes (see docs.gnani.ai, "Errors"), and all of them become `.failed` with the most useful message.
    public static func parse(status: Int, body: Data) -> Reply {
        let json = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any]
        if status == 200, json?["success"] as? Bool == true {
            let transcript = json?["transcript"] as? String ?? ""
            return .words(transcript.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        // {"success": false, "error": {"type": ..., "message": ...}}
        if let error = json?["error"] as? [String: Any] {
            let type = error["type"] as? String ?? "error"
            let message = error["message"] as? String ?? ""
            return .failed("\(status) \(type): \(message)")
        }
        // 401, 403, 429: {"detail": {"error_code": ..., "message": ...}}
        if let detail = json?["detail"] as? [String: Any] {
            let code = detail["error_code"] as? String ?? "error"
            let message = detail["message"] as? String ?? ""
            return .failed("\(status) \(code): \(message)")
        }
        // 422: {"detail": [{"loc": [...], "msg": ...}]}
        if let details = json?["detail"] as? [[String: Any]], let first = details.first {
            return .failed("\(status) invalid request: \(first["msg"] as? String ?? "")")
        }
        // 504: {"error": "Gateway Timeout", "code": "UPSTREAM_TIMEOUT", ...}
        if let code = json?["code"] as? String {
            return .failed("\(status) \(code)")
        }
        return .failed("\(status) unreadable answer")
    }

    /// Which words to act on: Gnani's when it heard something, otherwise Apple's. An empty answer from Gnani
    /// with words from Apple means Gnani missed them (or the clip was cut), so Apple's are not thrown away.
    public static func choose(gnani: Reply?, apple: String) -> String {
        if case .words(let text)? = gnani, !text.isEmpty { return text }
        return apple
    }
}

/// Settings for talking through Gnani. Off until he turns it on in Settings and gives it a key.
public struct GnaniConfig: Codable, Equatable, Sendable {
    public var on: Bool
    /// "prisma-v3.0" (the newer model, reads key terms, can be given several languages) or "prisma-v2.5".
    public var model: String
    /// "en-IN" hears English, and English mixed with Hindi, and writes it in English letters, which is what the
    /// box matches. "hi-IN,en-IN" (v3.0 only) is a hint that both are spoken; Hindi then comes back in Devanagari.
    /// Empty (the default since configVersion 1) means the Mac's own language and region; older configs keep
    /// "en-IN" (ConfigMigration).
    public var language: String
    /// How long to wait for Gnani after the key comes up, before using Apple's words instead.
    public var timeoutSeconds: Double

    public init(on: Bool = false, model: String = "prisma-v3.0", language: String = "", timeoutSeconds: Double = 3) {
        self.on = on
        self.model = model
        self.language = language
        self.timeoutSeconds = timeoutSeconds
    }

    private enum CodingKeys: String, CodingKey { case on, model, language, timeoutSeconds }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = GnaniConfig()
        on = try c.decodeIfPresent(Bool.self, forKey: .on) ?? d.on
        model = try c.decodeIfPresent(String.self, forKey: .model) ?? d.model
        language = try c.decodeIfPresent(String.self, forKey: .language) ?? d.language
        timeoutSeconds = try c.decodeIfPresent(Double.self, forKey: .timeoutSeconds) ?? d.timeoutSeconds
    }

    /// The language code to send: `language`, or the Mac's own as a tag ("en_IN" becomes "en-IN") when empty.
    public func resolvedLanguage(systemLocale: String = Locale.current.identifier) -> String {
        let chosen = language.trimmingCharacters(in: .whitespaces)
        return chosen.isEmpty ? Config.languageTag(systemLocale) : chosen
    }
}
