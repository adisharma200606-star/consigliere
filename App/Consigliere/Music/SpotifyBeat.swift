import AppKit
import CoreAudio
import AudioToolbox

/// Listens to Spotify's sound so the bars beside the notch move with the music (Adi, 9 December 2026: "the waves
/// don't even follow the beats"). Spotify stopped giving out a song's beats and tempo in 2024, so the only way to
/// know them is to hear them.
///
/// How: macOS 14.4 lets one app "tap" another app's sound (a Core Audio process tap). We tap only Spotify, never
/// the microphone or other apps, and only while the bars are showing. Each slice of sound is boiled down to four
/// loudness numbers (bass, low mids, high mids, treble) and thrown away: nothing is kept, saved, logged or sent.
/// macOS asks once for "record audio from other apps"; if Adi says no, or the Mac is older, the bars fall back
/// to their old made-up movement.
final class SpotifyBeat {
    static let shared = SpotifyBeat()

    /// The four bar heights, 0 to 1, or nil when we are not hearing anything (not started, refused, older macOS).
    func levels() -> [Double]? {
        lock.lock(); defer { lock.unlock() }
        guard running, Date().timeIntervalSince(lastHeard) < 1 else { return nil }
        return shown
    }

    /// Start listening (when the bars appear). Safe to call again: it rebuilds only if Spotify was restarted.
    func start() {
        guard #available(macOS 14.4, *) else { return }
        queue.async { self.startTap() }
    }

    /// Stop listening (when the bars go away), so nothing is tapped while no music shows.
    func stop() {
        queue.async { self.stopTap() }
    }

    // MARK: - State shared with the drawing

    private let lock = NSLock()
    private var running = false
    private var lastHeard = Date.distantPast
    private var shown: [Double] = [0, 0, 0, 0]

    // MARK: - The tap

    private let queue = DispatchQueue(label: "consigliere.spotify-beat", qos: .userInitiated)
    /// The sound arrives on its own queue, so stopping (on `queue`) never waits on itself.
    private let soundQueue = DispatchQueue(label: "consigliere.spotify-beat.sound", qos: .userInteractive)
    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private var deviceID = AudioObjectID(kAudioObjectUnknown)
    private var procID: AudioDeviceIOProcID?
    private var tappedPID: pid_t = 0

    @available(macOS 14.4, *)
    private func startTap() {
        guard let spotify = NSRunningApplication.runningApplications(withBundleIdentifier: "com.spotify.client").first
        else { stopTap(); return }
        if procID != nil && tappedPID == spotify.processIdentifier { return }
        stopTap()

        // Spotify plays its sound from one of its helper processes, so take every audio process it owns.
        let processes = Self.audioProcesses(bundlePrefix: "com.spotify.client")
        guard !processes.isEmpty else { log("Spotify has no audio process yet"); return }

        let description = CATapDescription(stereoMixdownOfProcesses: processes)
        description.isPrivate = true
        description.muteBehavior = .unmuted   // Adi still hears everything exactly as before.
        var tap = AudioObjectID(kAudioObjectUnknown)
        var status = AudioHardwareCreateProcessTap(description, &tap)
        guard status == noErr else { log("tap refused (\(status))"); return }
        tapID = tap

        // A tap is heard through a private "aggregate device" that contains it, built on the current speakers.
        guard let outputUID = Self.defaultOutputUID() else { log("no output device"); stopTap(); return }
        let aggregate: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Consigliere bars",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceMainSubDeviceKey: outputUID,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: outputUID]],
            kAudioAggregateDeviceTapListKey: [[
                kAudioSubTapDriftCompensationKey: true,
                kAudioSubTapUIDKey: description.uuid.uuidString,
            ]],
        ]
        var device = AudioObjectID(kAudioObjectUnknown)
        status = AudioHardwareCreateAggregateDevice(aggregate as CFDictionary, &device)
        guard status == noErr else { log("aggregate device failed (\(status))"); stopTap(); return }
        deviceID = device

        let rate = Self.sampleRate(of: tap) ?? 48_000
        filters = BandFilters(sampleRate: rate)

        var proc: AudioDeviceIOProcID?
        status = AudioDeviceCreateIOProcIDWithBlock(&proc, device, soundQueue) { [weak self] _, input, _, _, _ in
            self?.hear(input)
        }
        guard status == noErr, let proc else { log("listener failed (\(status))"); stopTap(); return }
        procID = proc
        status = AudioDeviceStart(device, proc)
        guard status == noErr else { log("start failed (\(status))"); stopTap(); return }

        tappedPID = spotify.processIdentifier
        lock.lock(); running = true; lock.unlock()
        log("listening to Spotify for the bars")
    }

    private func stopTap() {
        if let procID, deviceID != kAudioObjectUnknown {
            AudioDeviceStop(deviceID, procID)
            AudioDeviceDestroyIOProcID(deviceID, procID)
        }
        procID = nil
        if deviceID != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(deviceID) }
        deviceID = AudioObjectID(kAudioObjectUnknown)
        if #available(macOS 14.4, *), tapID != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tapID) }
        tapID = AudioObjectID(kAudioObjectUnknown)
        tappedPID = 0
        lock.lock(); running = false; shown = [0, 0, 0, 0]; lock.unlock()
    }

    // MARK: - Turning sound into four numbers

    private var filters = BandFilters(sampleRate: 48_000)
    /// Per bar: how loud it is now (follows fast going up, slower coming down) and the loudest it has been lately
    /// (fades slowly), so quiet songs and loud songs both fill the bars.
    private var envelope: [Double] = [0, 0, 0, 0]
    private var peak: [Double] = [0.02, 0.02, 0.02, 0.02]

    /// Runs on `soundQueue` for every slice of sound (about 100 a second). Only sums squares; never stores samples.
    private func hear(_ input: UnsafePointer<AudioBufferList>) {
        var energy: [Double] = [0, 0, 0, 0]
        var count = 0
        for buffer in UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input)) {
            guard let data = buffer.mData else { continue }
            let channels = max(Int(buffer.mNumberChannels), 1)
            let samples = data.assumingMemoryBound(to: Float.self)
            let n = Int(buffer.mDataByteSize) / MemoryLayout<Float>.size
            // Mix the channels down to one by taking every frame's first channel; enough to see the beat.
            var i = 0
            while i < n {
                let bands = filters.split(Double(samples[i]))
                energy[0] += bands.0 * bands.0
                energy[1] += bands.1 * bands.1
                energy[2] += bands.2 * bands.2
                energy[3] += bands.3 * bands.3
                count += 1
                i += channels
            }
            break   // One buffer is the whole stereo mix.
        }
        guard count > 0 else { return }

        var next = [Double](repeating: 0, count: 4)
        for b in 0..<4 {
            let rms = (energy[b] / Double(count)).squareRoot()
            envelope[b] += (rms - envelope[b]) * (rms > envelope[b] ? 0.6 : 0.12)
            peak[b] = max(envelope[b], peak[b] * 0.997, 0.002)
            next[b] = min(1, envelope[b] / peak[b])
        }
        lock.lock()
        shown = next
        lastHeard = Date()
        lock.unlock()
    }

    // MARK: - Core Audio lookups

    /// Every Core Audio process object whose app's bundle ID starts with the prefix (Spotify and its helpers).
    private static func audioProcesses(bundlePrefix: String) -> [AudioObjectID] {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyProcessObjectList,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size) == noErr
        else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &ids) == noErr
        else { return [] }
        return ids.filter { id in
            var bundleAddress = AudioObjectPropertyAddress(mSelector: kAudioProcessPropertyBundleID,
                                                           mScope: kAudioObjectPropertyScopeGlobal,
                                                           mElement: kAudioObjectPropertyElementMain)
            var name: Unmanaged<CFString>?
            var nameSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
            guard AudioObjectGetPropertyData(id, &bundleAddress, 0, nil, &nameSize, &name) == noErr,
                  let bundle = name?.takeRetainedValue() as String? else { return false }
            return bundle.hasPrefix(bundlePrefix)
        }
    }

    private static func defaultOutputUID() -> String? {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var device = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device) == noErr
        else { return nil }
        address.mSelector = kAudioDevicePropertyDeviceUID
        var uid: Unmanaged<CFString>?
        size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &uid) == noErr else { return nil }
        return uid?.takeRetainedValue() as String?
    }

    @available(macOS 14.4, *)
    private static func sampleRate(of tap: AudioObjectID) -> Double? {
        var address = AudioObjectPropertyAddress(mSelector: kAudioTapPropertyFormat,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var format = AudioStreamBasicDescription()
        var size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        guard AudioObjectGetPropertyData(tap, &address, 0, nil, &size, &format) == noErr, format.mSampleRate > 0
        else { return nil }
        return format.mSampleRate
    }

    private func log(_ line: String) {
        // Same log as the rest of the music code; never any sound data, only whether listening worked.
        SpotifyLog.write("beat: \(line)")
    }
}

/// Splits sound into four bands with three simple low-pass filters (150 Hz, 600 Hz, 2.5 kHz): what is under
/// 150 Hz is the kick and bass, and each next band is what the next filter lets through minus the one before.
/// Far cheaper than a Fourier transform and plenty for four little bars.
private struct BandFilters {
    private var a: (Double, Double, Double)
    private var y: (Double, Double, Double) = (0, 0, 0)

    init(sampleRate: Double) {
        func coefficient(_ hz: Double) -> Double { 1 - exp(-2 * .pi * hz / sampleRate) }
        a = (coefficient(150), coefficient(600), coefficient(2500))
    }

    mutating func split(_ x: Double) -> (Double, Double, Double, Double) {
        y.0 += a.0 * (x - y.0)
        y.1 += a.1 * (x - y.1)
        y.2 += a.2 * (x - y.2)
        return (y.0, y.1 - y.0, y.2 - y.1, x - y.2)
    }
}
