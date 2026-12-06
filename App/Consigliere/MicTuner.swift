import AVFoundation
import ConsigliereCore

/// Feeds the microphone to the pitch detector while the tuner is open.
///
/// Each reading looks at 4096 samples (what the low strings need), and a new reading starts every 2048, so they
/// overlap: about 23 readings a second on a Mac's 48 kHz microphone. More readings make the needle smooth and
/// let the tuner decide on a string sooner after a pluck. Every reading also carries how loud the room is, so the
/// screen can show that the microphone is hearing something even when there is no clear note.
final class MicTuner {
    /// Made fresh each time the tuner opens and thrown away when it closes, so the microphone is really let go.
    private var mic: MicStream?
    private let queue = DispatchQueue(label: "consigliere.tuner", qos: .userInteractive)
    private var window = [Float]()
    private let windowSize = 4096
    private let hop = 2048
    private(set) var isRunning = false

    /// Both are called on the main thread. `onReading` gets nil for "no clear pitch right now", and the loudness
    /// (root mean square of the samples, 0 to about 1). `onProblem` gets a sentence for the screen.
    func start(onReading: @escaping (PitchReading?, Double) -> Void, onProblem: @escaping (String) -> Void) {
        guard !isRunning else { return }

        // Without permission the microphone starts happily and delivers pure silence, which looks like a broken tuner.
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .denied, .restricted:
            onProblem("microphone is off for Consigliere: System Settings › Privacy › Microphone")
            return
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .audio) { [weak self] granted in
                DispatchQueue.main.async {
                    if granted {
                        self?.start(onReading: onReading, onProblem: onProblem)
                    } else {
                        onProblem("microphone is off for Consigliere: System Settings › Privacy › Microphone")
                    }
                }
            }
            return
        default:
            break
        }

        let windowSize = self.windowSize
        let hop = self.hop
        queue.async { self.window.removeAll(keepingCapacity: true) }
        let mic = MicStream { [weak self] buffer in
            guard let self = self, let (samples, sampleRate) = MicStream.samples(in: buffer), sampleRate > 0 else { return }
            self.queue.async {
                self.window.append(contentsOf: samples)
                // Never let a backlog grow if detection falls behind: keep only the newest sound.
                if self.window.count > windowSize * 4 { self.window.removeFirst(self.window.count - windowSize) }
                while self.window.count >= windowSize {
                    let slice = Array(self.window.prefix(windowSize))
                    self.window.removeFirst(hop)
                    var energy: Float = 0
                    for sample in slice { energy += sample * sample }
                    let level = Double((energy / Float(windowSize)).squareRoot())
                    let reading = PitchDetector.detect(samples: slice, sampleRate: sampleRate)
                    DispatchQueue.main.async { onReading(reading, level) }
                }
            }
        }
        guard let mic = mic else {
            onProblem("no microphone found")
            return
        }
        mic.start()
        self.mic = mic
        isRunning = true
    }

    func stop() {
        guard isRunning else { return }
        mic?.stop()
        mic = nil
        isRunning = false
    }
}
