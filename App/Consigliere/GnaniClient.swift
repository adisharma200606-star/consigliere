import Foundation
import ConsigliereCore

/// Sends one held-to-talk clip to Gnani and hands back what it heard. The deciding parts (the WAV, the form,
/// reading the answer) are in `Gnani` in ConsigliereCore; this file only does the sending.
///
/// The key is read from the Keychain each time and never written anywhere else. The log
/// (`~/.consigliere/gnani.log`) records how long each request took and whether it worked: never the sound,
/// never the words, never the key.
enum GnaniClient {
    /// The Keychain entry for the key (same Keychain service as the Ollama and Spotify keys).
    static let keyAccount = "gnani-api-key"

    static var hasKey: Bool { !(AskClient.Keychain.read(account: keyAccount) ?? "").isEmpty }

    /// Nil when there is nothing to send or no key; otherwise Gnani's reply, or `.failed` after `timeout`.
    static func transcribe(samples: [Float], rate: Double, hints: [String], config: GnaniConfig) async -> Gnani.Reply? {
        guard let key = AskClient.Keychain.read(account: keyAccount), !key.isEmpty else { return nil }
        // Under a tenth of a second is a tap of the key, not speech: Gnani would answer with nothing anyway.
        guard rate > 0, Double(samples.count) / rate >= 0.15 else { return nil }

        let maxSamples = Int(Gnani.maxSeconds * rate)
        let clip = samples.count > maxSamples ? Array(samples.prefix(maxSamples)) : samples
        let boundary = "consigliere-\(UUID().uuidString)"
        let wav = Gnani.wav(samples: clip, rate: rate)

        var request = URLRequest(url: Gnani.endpoint, timeoutInterval: max(1, config.timeoutSeconds))
        request.httpMethod = "POST"
        request.setValue(key, forHTTPHeaderField: Gnani.keyHeader)
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = Gnani.multipartBody(wav: wav, fields: Gnani.fields(config: config, hints: hints), boundary: boundary)

        let started = Date()
        let reply: Gnani.Reply
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            reply = Gnani.parse(status: status, body: data)
        } catch {
            reply = .failed("network: \(error.localizedDescription)")
        }
        let ms = Int(Date().timeIntervalSince(started) * 1000)
        switch reply {
        case .words(let text): log("ok in \(ms) ms, \(String(format: "%.1f", Double(clip.count) / rate)) s of sound, \(text.count) characters back")
        case .failed(let why): log("failed in \(ms) ms: \(why)")
        }
        return reply
    }

    /// Keeps the last 100 lines.
    private static func log(_ line: String) {
        let url = ConsiglierePaths.configDirectory.appendingPathComponent("gnani.log")
        let stamp = ISO8601DateFormatter().string(from: Date())
        let old = (try? String(contentsOf: url, encoding: .utf8))?.split(separator: "\n").suffix(99).map(String.init) ?? []
        try? ((old + ["\(stamp) \(line)"]).joined(separator: "\n") + "\n").write(to: url, atomically: true, encoding: .utf8)
    }
}
