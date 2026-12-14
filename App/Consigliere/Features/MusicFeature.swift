import AppKit
import Combine
import ConsigliereCore
import SwiftUI

/// Music: "play beabadoobee", pause, next, volume, the player in the notch (or its click-wheel look), and the
/// small cover and bars beside the closed notch while Spotify plays.
@MainActor
final class MusicFeature {
    private let stage: Stage
    private var model: NotchModel { stage.model }
    private var config: Config { stage.config }

    /// Whenever Spotify starts or stops playing: show or take away the small form beside the closed notch.
    private var musicWatch: AnyCancellable?
    private var leaveWork: DispatchWorkItem?

    init(stage: Stage) {
        self.stage = stage
    }

    /// At launch: listen for what Spotify plays, start it hidden if asked (a few seconds in, so Consigliere itself
    /// starts quickly), ask once for permission to control it, and refresh his library in the background.
    /// Returns false when the player is not Spotify and nothing was started.
    @discardableResult
    func start() -> Bool {
        guard config.music.player == "spotify" else { return false }
        SpotifyLocal.shared.observe()
        watch()
        if config.music.startSpotifyHidden {
            // From now on Spotify is hidden whenever it starts, whoever starts it (see SpotifyLocal.keepOutOfSight).
            SpotifyLocal.shared.keepOutOfSight()
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                SpotifyLocal.shared.startHidden()
                SpotifyLocal.shared.askPermission()
            }
        }
        SpotifyLibrary.shared.start()
        return true
    }

    /// Called whenever the settings change.
    func apply() {
        refreshBesideNotch()
        model.music.lyricsAllowed = config.music.lyrics
    }

    /// "music" alone opens the player; "music slipknot" (or "play slipknot") plays.
    func command(_ argument: String?) {
        if (argument ?? "").trimmingCharacters(in: .whitespaces).isEmpty && config.music.player == "spotify" {
            open()
        } else {
            play(argument)
        }
    }

    /// "play beabadoobee". Spotify's search takes a moment over the internet; the line waits for it.
    private func play(_ argument: String?) {
        let words = argument ?? ""
        let player = config.music.player
        Task { @MainActor [weak self] in
            let outcome = await MusicPlayer.play(words, player: player)
            guard let self = self else { return }
            switch outcome {
            case .playing(let name):
                self.stage.showLine(category: "music_play", target: nil, text: name.isEmpty ? nil : "playing \(name)", hold: 2.4)
            case .searching(let query):
                self.stage.showLine(category: "music_play", target: nil, text: "searching spotify for \(query)", hold: 2.4)
            case .failed(let problem):
                self.stage.refuse(problem, hold: 3)
            }
        }
    }

    // MARK: The music player in the notch

    private func watch() {
        musicWatch = SpotifyLocal.shared.$now
            .map(\.playing)
            .removeDuplicates()
            .sink { [weak self] _ in
                DispatchQueue.main.async { self?.refreshBesideNotch() }
            }
    }

    private func refreshBesideNotch() {
        let wanted = config.music.player == "spotify" && config.music.showBesideNotch && SpotifyLocal.shared.now.playing
        if wanted {
            // Playing again before the fade finished: just bring them back.
            leaveWork?.cancel()
            leaveWork = nil
            if model.musicLeaving { withAnimation(.easeOut(duration: 0.35)) { model.musicLeaving = false } }
        }
        guard wanted != model.musicBesideNotch else { return }
        if wanted {
            model.musicBesideNotch = true
            SpotifyBeat.shared.start()   // The bars listen to Spotify only while they are on screen.
            stage.controller.refreshClosed()
            return
        }
        // Paused: first let the cover and bars fade and sink (0.9 s), then take them away so the black shrinks
        // back to the notch. A quick pause-and-play in between keeps everything where it is.
        guard leaveWork == nil else { return }
        withAnimation(.easeInOut(duration: 0.9)) { model.musicLeaving = true }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.leaveWork = nil
            self.model.musicBesideNotch = false
            self.model.musicLeaving = false
            SpotifyBeat.shared.stop()
            self.stage.controller.refreshClosed()
        }
        leaveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9, execute: work)
    }

    /// Double-tap Shift: the player opens, or closes if it is already showing.
    func toggle() {
        if stage.controller.isOpen && (model.screen == .music || model.screen == .wheel) {
            stage.close()
        } else {
            open()
        }
    }

    /// Opens the player in the look chosen in Settings, or the click-wheel one when `wheel` is true ("ipod").
    func open(wheel: Bool? = nil) {
        stage.cancelAutoClose()
        if config.music.player == "spotify" && !config.music.startSpotifyHidden { SpotifyLocal.shared.askPermission() }
        if wheel ?? (config.music.look == "wheel") {
            model.wheel.onHide = { [weak self] in
                self?.stage.sounds.play(.close)
                self?.stage.close()
            }
            model.wheel.opened()
            model.screen = .wheel
        } else {
            model.music.opened()
            model.screen = .music
        }
        // A test launch (`-openMusic`) shows the player without taking the keyboard from whatever he is typing in.
        stage.controller.open(takeKeyboard: !UserDefaults.standard.bool(forKey: "openMusic"))
    }

    /// Pause, next, louder, quieter, volume 30. No line: the music answering is the feedback.
    func control(_ tool: String, _ argument: String?) {
        let player = config.music.player
        var ok = true
        switch tool {
        case "playpause": ok = MusicPlayer.playPause(player: player)
        case "next": ok = MusicPlayer.next(player: player)
        case "louder": ok = MusicPlayer.nudgeVolume(by: 10)
        case "quieter": ok = MusicPlayer.nudgeVolume(by: -10)
        default: ok = MusicPlayer.setVolume(argument ?? "") != nil
        }
        if ok {
            stage.close()
        } else {
            let problem = tool == "volume" ? "Volume from 0 to 100: volume 30." : "Nothing is playing."
            stage.refuse(problem, hold: 2.4)
        }
    }
}
