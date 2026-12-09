import SwiftUI

/// What sits inside the expanded notch. DynamicNotchKit builds this view once and keeps it, so it never
/// changes identity; it simply shows whichever screen the model asks for.
struct NotchRootView: View {
    @ObservedObject var model: NotchModel

    /// The expanded notch sizes itself to its content, so the width is set here.
    static let width: CGFloat = 440

    var body: some View {
        Group {
            switch model.screen {
            case .input: InputScreen(model: model)
            case .line: LineScreen(model: model)
            case .pull: PullScreen(model: model)
            case .tuner: TunerScreen(model: model)
            case .answer: AnswerScreen(model: model)
            case .chooser: ChooserScreen(model: model)
            case .timer: TimerScreen(model: model)
            case .glance: GlanceScreen(model: model)
            case .jobs: JobsScreen(model: model)
            case .music: MusicScreen(model: model, deck: model.music)
            case .wheel: WheelScreen(model: model, menu: model.wheel)
            }
        }
        .frame(width: model.screen == .music ? MusicScreen.width : model.screen == .wheel ? WheelScreen.width : NotchRootView.width,
               alignment: .leading)
        .padding(.top, 6)
        .padding(.bottom, 4)
        .foregroundStyle(NotchTheme.text)
        .animation(model.theme.spring, value: model.screen)
        .animation(model.theme.spring, value: model.rows)
        .animation(model.theme.spring, value: model.jobFolders)
    }
}

/// Left of the closed notch: a small dot in the glow colour while a timer runs; otherwise, while music plays,
/// the song's cover. A click opens the timer or the music player.
struct CompactLeadingView: View {
    @ObservedObject var model: NotchModel
    @ObservedObject private var local = SpotifyLocal.shared

    var body: some View {
        // His head used to sit here when a job was waiting; it is a menu bar item now (MenuBarHead).
        Group {
            if model.timerText != nil {
                Rectangle()
                    .fill(model.theme.accent)
                    .frame(width: 2, height: 10)
                    .shadow(color: model.theme.accent, radius: 4)
                    .padding(8)
                    .contentShape(Rectangle())
                    .onTapGesture { model.onTimerTap() }
            } else if model.musicBesideNotch {
                // 16 pt, 8 pt clear of the notch (9 Dec 2026: at 20 pt it sat jammed against the notch's edge).
                // Nothing on the outer side: the notch library already adds 8 pt there, and every extra point
                // pushes the black into the menu bar, over app menus on this side and icons on the other.
                Cover(image: local.art, size: 16, radius: 4)
                    .opacity(model.musicLeaving ? 0 : 1)
                    .scaleEffect(model.musicLeaving ? 0.7 : 1)
                    .padding(.vertical, 7)
                    .padding(.trailing, 8)
                    .contentShape(Rectangle())
                    .onTapGesture { model.onMusicTap() }
            }
        }
    }
}

/// Right of the closed notch: the time left on a timer, or small moving bars while music plays.
struct CompactTrailingView: View {
    @ObservedObject var model: NotchModel

    var body: some View {
        if let time = model.timerText {
            Text(time)
                .font(model.theme.mono(12))
                .monospacedDigit()
                .foregroundStyle(NotchTheme.text)
                .padding(.vertical, 6)
                .contentShape(Rectangle())
                .onTapGesture { model.onTimerTap() }
        } else if model.musicBesideNotch {
            // Kept as narrow as it can be (9 Dec 2026: the black was covering the first menu bar icon right of
            // the notch). The library adds 8 pt on the outer side by itself.
            PlayingBars(color: model.theme.accent, leaving: model.musicLeaving)
                .opacity(model.musicLeaving ? 0 : 1)
                .padding(.vertical, 8)
                .padding(.leading, 6)
                .contentShape(Rectangle())
                .onTapGesture { model.onMusicTap() }
        }
    }
}

/// Four little bars, the sign that music is playing. They move with Spotify's sound when SpotifyBeat can hear it
/// (bass on the left, treble on the right); otherwise, or until it can, a made-up wave.
struct PlayingBars: View {
    let color: Color
    /// While the music is going away the bars sink to their lowest as they fade.
    var leaving = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let heard = SpotifyBeat.shared.levels()
            HStack(alignment: .bottom, spacing: 1.5) {
                ForEach(0..<4, id: \.self) { i in
                    let level = leaving ? 0 : heard?[i] ?? (sin(t * 5.5 + Double(i) * 1.7) + 1) / 2
                    Capsule().fill(color).frame(width: 2.5, height: 3 + 11 * level)
                        .animation(.easeOut(duration: leaving ? 0.6 : 0.08), value: level)
                }
            }
            .frame(height: 14, alignment: .bottom)
        }
    }
}
