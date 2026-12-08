import AppKit
import SwiftUI

/// The click-wheel player (design "E", 9 December 2026): a small white player that drops out of the notch, with a
/// screen of menus and a wheel. It only draws `WheelMenu` and hands the wheel and buttons back to it.
///
/// The wheel: drag around the ring (each 18 degrees is one click), or scroll on the trackpad anywhere over the
/// player (`NotchController` passes that on). A short press on the ring is a button: MENU at the top, back and
/// forward at the sides, play/pause at the bottom. The keys work too: arrows turn, Return is the centre button.
struct WheelScreen: View {
    @ObservedObject var model: NotchModel
    @ObservedObject var menu: WheelMenu

    static let width: CGFloat = 256

    private let face = Color(red: 0.96, green: 0.96, blue: 0.95)

    var body: some View {
        VStack(spacing: 20) {
            screen
            Wheel(menu: menu, face: face)
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 20)
        .frame(width: WheelScreen.width)
        .background(
            RoundedRectangle(cornerRadius: 24)
                .fill(face)
                .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(Color(white: 0.72), lineWidth: 2))
        )
        .padding(.bottom, 6)
    }

    // MARK: The screen

    private var screen: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                Image(systemName: menu.local.now.playing ? "play.fill" : "pause.fill").font(.system(size: 8))
                Spacer(minLength: 0)
                Text(menu.title(menu.current.screen)).font(.system(size: 11, weight: .bold)).lineLimit(1)
                Spacer(minLength: 0)
                Capsule().strokeBorder(Color.black.opacity(0.6), lineWidth: 1)
                    .overlay(alignment: .leading) { Capsule().fill(Color(red: 0.25, green: 0.64, blue: 0.3)).padding(1.5).frame(width: 12) }
                    .frame(width: 18, height: 8)
            }
            .foregroundStyle(Color.black.opacity(0.85))
            .padding(.horizontal, 6)
            .frame(height: 20)
            .background(LinearGradient(colors: [Color(white: 0.93), Color(white: 0.84)], startPoint: .top, endPoint: .bottom))
            .overlay(alignment: .bottom) { Rectangle().fill(Color(white: 0.7)).frame(height: 1) }

            if menu.current.screen == .nowPlaying {
                nowPlaying
            } else {
                list
            }
        }
        .frame(width: 216, height: 162, alignment: .top)
        .background(Color(red: 0.96, green: 0.97, blue: 0.98))
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 7).fill(Color(white: 0.08)))
        .overlay(alignment: .bottom) {
            if let text = menu.message ?? menu.local.problem {
                Text(text)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6).padding(.vertical, 3)
                    .background(Capsule().fill(Color.black.opacity(0.8)))
                    .padding(8)
            }
        }
    }

    private var list: some View {
        let items = menu.items
        let level = menu.current
        let shown = Array(items.enumerated()).dropFirst(level.top).prefix(WheelMenu.visibleRows)
        return VStack(spacing: 0) {
            ForEach(Array(shown), id: \.offset) { index, item in
                let on = index == level.selection
                HStack(spacing: 5) {
                    if let image = item.image {
                        RemoteCover(address: image, size: 16, radius: 2)
                    }
                    Text(item.title).font(.system(size: 11.5, weight: .semibold)).lineLimit(1)
                    Spacer(minLength: 2)
                    if item.chevron { Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)) }
                }
                .foregroundStyle(on ? Color.white : Color.black.opacity(0.88))
                .padding(.horizontal, 6)
                .frame(height: 23.5)
                .background(on ? AnyView(LinearGradient(colors: [Color(red: 0.36, green: 0.63, blue: 0.93), Color(red: 0.16, green: 0.43, blue: 0.84)],
                                                        startPoint: .top, endPoint: .bottom)) : AnyView(Color.clear))
            }
            Spacer(minLength: 0)
        }
    }

    private var nowPlaying: some View {
        let now = menu.local.now
        return TimelineView(.periodic(from: .now, by: 0.5)) { context in
            let duration = Double(now.durationMs) / 1000
            let position = menu.scrubTo ?? now.positionNow(context.date)
            let showVolume = !menu.scrubbing && (menu.volumeShownAt.map { context.date.timeIntervalSince($0) < 1.5 } ?? false)
            let fraction = showVolume ? Double(now.volume) / 100 : (duration > 0 ? position / duration : 0)
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 8) {
                    Cover(image: menu.local.art, size: 74, radius: 3)
                        .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(now.isEmpty ? "Nothing playing" : now.title).font(.system(size: 11.5, weight: .bold)).lineLimit(2)
                        Text(now.artist).font(.system(size: 10.5)).foregroundStyle(Color.black.opacity(0.6)).lineLimit(1)
                        Text(now.album).font(.system(size: 10)).foregroundStyle(Color.black.opacity(0.5)).lineLimit(1)
                    }
                    .foregroundStyle(Color.black.opacity(0.9))
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 2).fill(Color(white: 0.82))
                        RoundedRectangle(cornerRadius: 2)
                            .fill(menu.scrubbing ? Color.orange : showVolume ? Color(white: 0.5) : Color(red: 0.16, green: 0.43, blue: 0.84))
                            .frame(width: geo.size.width * max(0, min(1, fraction)))
                    }
                }
                .frame(height: 8)
                HStack {
                    Text(showVolume ? "Volume" : MusicTime.text(position))
                    Spacer()
                    Text(showVolume ? "\(now.volume)%" : "-" + MusicTime.text(max(0, duration - position)))
                }
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(Color.black.opacity(0.6))
            }
            .padding(8)
        }
    }
}

/// The wheel itself: drag around it to turn, press the ring for its four buttons, press the middle to choose.
private struct Wheel: View {
    @ObservedObject var menu: WheelMenu
    let face: Color

    private let size: CGFloat = 184
    @State private var lastAngle: Double?
    @State private var travelled = 0.0

    var body: some View {
        ZStack {
            Circle()
                .fill(Color.white)
                .shadow(color: .black.opacity(0.12), radius: 1, y: 1)
                .overlay(Circle().strokeBorder(Color(white: 0.85), lineWidth: 1))
            labels
            Button { menu.centre() } label: {
                Circle()
                    .fill(face)
                    .overlay(Circle().strokeBorder(Color(white: 0.82), lineWidth: 1))
                    .frame(width: 70, height: 70)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
        }
        .frame(width: size, height: size)
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    let angle = angleOf(value.location)
                    if let last = lastAngle {
                        var change = angle - last
                        if change > 180 { change -= 360 }
                        if change < -180 { change += 360 }
                        travelled += abs(change)
                        menu.rotate(change)
                    }
                    lastAngle = angle
                }
                .onEnded { value in
                    // Hardly turned at all: it was a press on one of the ring's buttons.
                    if travelled < 6 { press(at: value.location) }
                    lastAngle = nil
                    travelled = 0
                }
        )
    }

    private var labels: some View {
        let ink = Color(white: 0.62)
        return ZStack {
            Text("MENU").font(.system(size: 11, weight: .bold)).kerning(1).offset(y: -size / 2 + 20)
            Image(systemName: "backward.end.alt.fill").font(.system(size: 12)).offset(x: -size / 2 + 20)
            Image(systemName: "forward.end.alt.fill").font(.system(size: 12)).offset(x: size / 2 - 20)
            Image(systemName: "playpause.fill").font(.system(size: 12)).offset(y: size / 2 - 20)
        }
        .foregroundStyle(ink)
    }

    private func angleOf(_ point: CGPoint) -> Double {
        atan2(point.y - size / 2, point.x - size / 2) * 180 / .pi
    }

    private func press(at point: CGPoint) {
        let dx = point.x - size / 2, dy = point.y - size / 2
        guard dx * dx + dy * dy > 38 * 38 else { return }   // the middle is the centre button's
        if abs(dy) > abs(dx) {
            if dy < 0 { menu.menu() } else { menu.playPause() }
        } else {
            if dx < 0 { menu.previous() } else { menu.next() }
        }
    }
}
