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
                // 16 pt with room on both sides (9 Dec 2026: at 20 pt it sat jammed against the notch's edge).
                Cover(image: local.art, size: 16, radius: 4)
                    .padding(.vertical, 7)
                    .padding(.leading, 8)
                    .padding(.trailing, 12)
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
            PlayingBars(color: model.theme.accent)
                .padding(.vertical, 8)
                .padding(.leading, 12)
                .padding(.trailing, 8)
                .contentShape(Rectangle())
                .onTapGesture { model.onMusicTap() }
        }
    }
}

/// Four little bars going up and down, the sign that music is playing.
struct PlayingBars: View {
    let color: Color

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 12)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(0..<4, id: \.self) { i in
                    let wave = (sin(t * 5.5 + Double(i) * 1.7) + 1) / 2
                    Capsule().fill(color).frame(width: 3, height: 4 + 10 * wave)
                }
            }
            .frame(height: 14, alignment: .bottom)
        }
    }
}
