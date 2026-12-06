import AVFoundation
import CoreAudio
import CoreMedia

/// Listens to one chosen microphone and hands out what it hears, for hold-to-talk and the tuner.
///
/// Why this exists: when Bluetooth headphones (AirPods and the like) are connected, macOS makes *their*
/// microphone the default. Bluetooth cannot carry good stereo sound and a microphone at the same time, so the
/// moment anything opens the headphone microphone, the headphones drop into "headset mode": mono, muffled,
/// like a phone call. Music sounds bad until the microphone is let go.
///
/// The first fix (until 6 December 2026) used AVAudioEngine: it built an engine on the *default* microphone and
/// then switched it to the built-in one. Adi still heard his audio go bad the instant he held the talk key.
/// Building on the default microphone first is enough to touch the headphones, and the check only caught a
/// default that called itself Bluetooth: his default was an "Aggregate Device" from Audio MIDI Setup, which
/// does not, so the switch never happened at all.
///
/// So now it uses AVCaptureSession, the camera-and-microphone API, which is told the exact microphone up front
/// and never opens any other one, not even for a moment. Which one: the default when it is a wired microphone
/// someone plugged in on purpose (USB and the like) or the Mac's own; otherwise (Bluetooth, aggregate, virtual
/// devices like BlackHole) the Mac's built-in microphone.
///
/// Each listen gets its own session, thrown away afterwards, so the microphone is really let go.
final class MicStream: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate, @unchecked Sendable {
    private let session = AVCaptureSession()
    /// Starting and stopping a capture session blocks for a moment, so it happens here, never on the main thread.
    private let queue = DispatchQueue(label: "consigliere.microphone", qos: .userInteractive)
    private let onSound: (CMSampleBuffer) -> Void
    /// The name of the microphone in use, for the log.
    let deviceName: String

    /// `onSound` is called on a background queue with each slice of sound: mono, 32-bit floats, at the
    /// microphone's own sample rate. Nil when there is no microphone or it cannot be opened.
    init?(onSound: @escaping (CMSampleBuffer) -> Void) {
        guard let device = MicStream.deviceToUse(),
              let input = try? AVCaptureDeviceInput(device: device) else { return nil }
        self.onSound = onSound
        self.deviceName = device.localizedName
        super.init()

        let output = AVCaptureAudioDataOutput()
        // One channel of plain floats: what the speech recogniser and the pitch detector both want.
        output.audioSettings = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsNonInterleaved: false,
            AVLinearPCMIsBigEndianKey: false,
            AVNumberOfChannelsKey: 1,
        ]
        output.setSampleBufferDelegate(self, queue: queue)

        session.beginConfiguration()
        guard session.canAddInput(input), session.canAddOutput(output) else {
            session.commitConfiguration()
            return nil
        }
        session.addInput(input)
        session.addOutput(output)
        session.commitConfiguration()
    }

    func start() {
        queue.async { self.session.startRunning() }
    }

    func stop() {
        queue.async { self.session.stopRunning() }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        onSound(sampleBuffer)
    }

    // MARK: - Reading the sound

    /// The samples in a slice of sound, and how many arrive per second.
    static func samples(in buffer: CMSampleBuffer) -> (samples: [Float], sampleRate: Double)? {
        guard let format = CMSampleBufferGetFormatDescription(buffer),
              let description = CMAudioFormatDescriptionGetStreamBasicDescription(format)?.pointee,
              let block = CMSampleBufferGetDataBuffer(buffer) else { return nil }
        let length = CMBlockBufferGetDataLength(block)
        var samples = [Float](repeating: 0, count: length / MemoryLayout<Float>.size)
        let status = samples.withUnsafeMutableBytes { raw in
            CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: length, destination: raw.baseAddress!)
        }
        guard status == kCMBlockBufferNoErr else { return nil }
        return (samples, description.mSampleRate)
    }

    // MARK: - Choosing the microphone

    private static func deviceToUse() -> AVCaptureDevice? {
        let all = microphones()
        let builtIn = all.first { $0.transportType == transport(kAudioDeviceTransportTypeBuiltIn) }
        if let current = AVCaptureDevice.default(for: .audio), isPluggedIn(current) {
            return current
        }
        return builtIn ?? AVCaptureDevice.default(for: .audio)
    }

    private static func microphones() -> [AVCaptureDevice] {
        let types: [AVCaptureDevice.DeviceType]
        if #available(macOS 14.0, *) {
            types = [.microphone, .external]
        } else {
            types = [.builtInMicrophone, .externalUnknown]
        }
        return AVCaptureDevice.DiscoverySession(deviceTypes: types, mediaType: .audio, position: .unspecified).devices
    }

    /// The Mac's own microphone, or one on a cable: safe to open without disturbing anything else.
    private static func isPluggedIn(_ device: AVCaptureDevice) -> Bool {
        let wired: [UInt32] = [kAudioDeviceTransportTypeBuiltIn, kAudioDeviceTransportTypeUSB,
                               kAudioDeviceTransportTypeFireWire, kAudioDeviceTransportTypeThunderbolt,
                               kAudioDeviceTransportTypePCI]
        return wired.map(transport).contains(device.transportType)
    }

    /// Core Audio names transports with four letters packed into a number; AVFoundation reports them signed.
    private static func transport(_ value: UInt32) -> Int32 {
        return Int32(bitPattern: value)
    }
}
