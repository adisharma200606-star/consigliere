import AVFoundation
import Speech
import ConsigliereCore
import CoreMedia

/// Hold-to-talk. Starts listening when the talk key goes down, and hands back the words when it comes up.
///
/// Recognition happens on the Mac when the chosen language supports it. When it does not, macOS sends the
/// audio to Apple to be recognised; `isOnDevice` says which is in use, and the settings window shows it.
@MainActor
final class Ears {
    private var recognizer: SFSpeechRecognizer?
    /// Made fresh for each listen and thrown away after, so the microphone is really let go (see `MicStream`).
    private var mic: MicStream?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var latest = ""
    private var finish: ((String) -> Void)?
    private(set) var isListening = false
    /// The sound of the current listen, kept only when asked (for Gnani) and only until the next one.
    private var tape: SoundTape?

    var isOnDevice: Bool { recognizer?.supportsOnDeviceRecognition ?? false }

    func setLocale(_ identifier: String) {
        recognizer = SFSpeechRecognizer(locale: Locale(identifier: identifier)) ?? SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    }

    /// Asks for the two permissions. Not at launch any more (Adi, 15 December 2026: a wall of prompts before any
    /// window felt like spam): the setup's permissions page asks when its button is pressed, and if that was
    /// skipped, the first hold-to-talk asks here instead, because that is the moment it is obviously needed.
    func requestPermissions() {
        SFSpeechRecognizer.requestAuthorization { _ in
            AVCaptureDevice.requestAccess(for: .audio) { _ in }
        }
    }

    /// `hints` are the names of his things, so "yt" and "consigliere" are heard as words and not as noise.
    /// `keepSound` also keeps the raw sound in memory, so it can be sent to Gnani when the key comes up.
    func start(hints: [String], keepSound: Bool = false, onPartial: @escaping (String) -> Void) {
        // Never asked yet: ask now. This hold hears nothing; the next one works once it is allowed.
        if SFSpeechRecognizer.authorizationStatus() == .notDetermined || AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
            requestPermissions()
            return
        }
        guard !isListening, let recognizer = recognizer, recognizer.isAvailable,
              SFSpeechRecognizer.authorizationStatus() == .authorized else { return }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.contextualStrings = hints
        request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition
        self.request = request
        latest = ""
        let tape = keepSound ? SoundTape() : nil
        self.tape = tape

        guard let mic = MicStream(onSound: { buffer in
            request.appendAudioSampleBuffer(buffer)
            tape?.add(buffer)
        }) else {
            NSLog("Consigliere: no microphone could be opened")
            return
        }
        mic.start()
        self.mic = mic
        isListening = true

        task = recognizer.recognitionTask(with: request) { [weak self] result, error in
            let text = result?.bestTranscription.formattedString
            let isFinal = result?.isFinal ?? false
            let failed = error != nil
            Task { @MainActor in
                guard let self = self else { return }
                if let text = text {
                    self.latest = text
                    onPartial(text)
                }
                if isFinal || failed { self.deliver() }
            }
        }
    }

    /// Stops listening. `completion` gets the words, once, within about half a second.
    func stop(completion: @escaping (String) -> Void) {
        guard isListening else {
            completion("")
            return
        }
        isListening = false
        finish = completion
        mic?.stop()
        mic = nil
        request?.endAudio()

        // The recogniser usually sends a final result almost at once. If it does not, use what we have.
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 450_000_000)
            self.deliver()
        }
    }

    private func deliver() {
        guard let finish = finish else { return }
        self.finish = nil
        task?.cancel()
        task = nil
        request = nil
        finish(latest)
    }
}

extension Ears {
    /// Hands over the sound kept during the last listen (empty when none was kept) and forgets it.
    func takeSound() -> (samples: [Float], rate: Double) {
        defer { tape = nil }
        return tape?.contents() ?? ([], 0)
    }
}

/// The sound of one listen, collected from the microphone's background queue. In memory only, and capped at
/// Gnani's 30 seconds, so holding the key for a long time cannot fill the memory.
final class SoundTape: @unchecked Sendable {
    private let lock = NSLock()
    private var samples: [Float] = []
    private var rate: Double = 0

    func add(_ buffer: CMSampleBuffer) {
        guard let slice = MicStream.samples(in: buffer) else { return }
        lock.lock(); defer { lock.unlock() }
        if rate == 0 { rate = slice.sampleRate }
        guard slice.sampleRate == rate, Double(samples.count) < Gnani.maxSeconds * rate else { return }
        samples.append(contentsOf: slice.samples)
    }

    func contents() -> (samples: [Float], rate: Double) {
        lock.lock(); defer { lock.unlock() }
        return (samples, rate)
    }
}
