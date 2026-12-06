import AppKit
import SwiftUI

/// The iPod: a black (or white) iPod classic with a real click wheel. It only draws `IPodModel` and reports
/// what the hands do; dragging the body moves the window (`onDragWindow`, handled by IPodWindow).
struct IPodView: View {
    @ObservedObject var model: IPodModel
    /// Dragging the body: called with true on the first movement, false on each later one, nil when let go.
    var onDragWindow: (Bool?) -> Void = { _ in }

    static let size = CGSize(width: 330, height: 560)

    private var white: Bool { model.skin == "white" }
    @State private var dragging = false

    var body: some View {
        VStack(spacing: 0) {
            IPodScreen(model: model)
                .frame(width: 286, height: 214)
                .padding(3)
                .background(RoundedRectangle(cornerRadius: 7).fill(Color.black))
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(white ? Color.gray.opacity(0.5) : Color.white.opacity(0.08), lineWidth: 1))
                .padding(.top, 22)
            Spacer(minLength: 0)
            ClickWheel(model: model, white: white)
                .frame(width: 214, height: 214)
                .padding(.bottom, 40)
        }
        .frame(width: IPodView.size.width, height: IPodView.size.height)
        .background(
            RoundedRectangle(cornerRadius: 36, style: .continuous)
                .fill(LinearGradient(colors: white ? [Color(white: 1), Color(white: 0.91), Color(white: 0.8)]
                                                   : [Color(white: 0.24), Color(white: 0.09), Color(white: 0.05)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(RoundedRectangle(cornerRadius: 36, style: .continuous)
                    .stroke(LinearGradient(colors: [Color.white.opacity(white ? 0.9 : 0.25), .clear], startPoint: .top, endPoint: .bottom), lineWidth: 1))
                .shadow(color: .black.opacity(0.55), radius: 18, y: 12)
        )
        // Anywhere on the body that is not the wheel moves the window, like picking up the iPod.
        .gesture(DragGesture(minimumDistance: 2, coordinateSpace: .global)
            .onChanged { _ in onDragWindow(!dragging); dragging = true }
            .onEnded { _ in dragging = false; onDragWindow(nil) })
        .padding(24) // room for the shadow inside the transparent window
    }
}

// MARK: - The screen

private struct IPodScreen: View {
    @ObservedObject var model: IPodModel

    static let rowHeight: CGFloat = 22
    static let blue = LinearGradient(colors: [Color(red: 0.37, green: 0.66, blue: 1), Color(red: 0.11, green: 0.44, blue: 0.88)],
                                     startPoint: .top, endPoint: .bottom)

    var body: some View {
        VStack(spacing: 0) {
            header
            ZStack(alignment: .bottom) {
                if model.current.screen == .nowPlaying {
                    NowPlayingScreen(model: model)
                } else {
                    list
                }
                if let message = model.message {
                    Text(message)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .frame(maxWidth: .infinity)
                        .background(Color.black.opacity(0.75))
                }
            }
            .frame(maxHeight: .infinity)
        }
        .background(LinearGradient(colors: [Color(white: 0.985), Color(red: 0.91, green: 0.925, blue: 0.94)], startPoint: .top, endPoint: .bottom))
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .foregroundStyle(Color(white: 0.07))
    }

    private var header: some View {
        HStack(spacing: 4) {
            Image(systemName: model.local.now.playing ? "play.fill" : "pause.fill").font(.system(size: 9))
                .frame(width: 22, alignment: .leading)
            Text(model.title(model.current.screen)).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                .frame(maxWidth: .infinity)
            Image(systemName: model.local.now.shuffling ? "shuffle" : "battery.75").font(.system(size: 10))
                .frame(width: 22, alignment: .trailing)
        }
        .padding(.horizontal, 6)
        .frame(height: 21)
        .background(LinearGradient(colors: [Color(white: 0.97), Color(red: 0.81, green: 0.83, blue: 0.85)], startPoint: .top, endPoint: .bottom))
        .overlay(Rectangle().fill(Color(white: 0.6)).frame(height: 1), alignment: .bottom)
    }

    /// Lists of playlists, artists and the main menu show the highlighted thing's cover on the right half,
    /// like the iPod classic's split screen. Lists of songs use the whole width for the names.
    private var showsCover: Bool {
        switch model.current.screen {
        case .main, .playlists, .artists, .recent: return true
        default: return false
        }
    }

    private var list: some View {
        let level = model.current
        let rows = model.rows
        let visible = rows.dropFirst(level.top).prefix(IPodModel.visibleRows)
        let highlighted = rows.indices.contains(level.selection) ? rows[level.selection] : nil
        let cover = model.current.screen == .main ? model.local.now.artURL : highlighted?.image
        return HStack(spacing: 0) {
            VStack(spacing: 0) {
                ForEach(Array(visible)) { row in
                    let on = row.id == level.selection
                    HStack(spacing: 4) {
                        Text(row.label).lineLimit(1)
                        Spacer(minLength: 2)
                        if let detail = row.detail, !showsCover {
                            Text(detail).lineLimit(1).font(.system(size: 11)).foregroundStyle(on ? Color.white.opacity(0.85) : Color.gray)
                                .frame(maxWidth: 100, alignment: .trailing)
                        }
                        if row.chevron { Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)) }
                    }
                    .font(.system(size: 13, weight: .medium))
                    .padding(.horizontal, 7)
                    .frame(height: IPodScreen.rowHeight)
                    .foregroundStyle(on ? Color.white : Color(white: 0.07))
                    .background(on ? AnyShapeStyle(IPodScreen.blue) : AnyShapeStyle(Color.clear))
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity)
            if showsCover {
                Cover(address: cover, local: model.local, fallback: model.current.screen == .main ? model.local.art : nil)
                    .frame(width: 124)
                    .clipped()
            }
        }
    }
}

/// A cover picture filling its box, gently drifting like the iPod's slow zoom. Grey until it has loaded.
private struct Cover: View {
    let address: String?
    let local: SpotifyLocal
    var fallback: NSImage?
    @State private var image: NSImage?
    @State private var drift = false

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(white: 0.8), Color(white: 0.62)], startPoint: .top, endPoint: .bottom)
            if let shown = image ?? fallback {
                Image(nsImage: shown).resizable().aspectRatio(contentMode: .fill)
                    .scaleEffect(drift ? 1.12 : 1.0, anchor: drift ? .topLeading : .bottomTrailing)
                    .animation(.easeInOut(duration: 9).repeatForever(autoreverses: true), value: drift)
                    .transition(.opacity)
            } else {
                Image(systemName: "music.note").font(.system(size: 30)).foregroundStyle(.white.opacity(0.8))
            }
        }
        .overlay(Rectangle().fill(Color.black.opacity(0.15)).frame(width: 1), alignment: .leading)
        .task(id: address) {
            image = await local.image(for: address)
        }
        .onAppear { drift = true }
    }
}

// MARK: - Now Playing

private struct NowPlayingScreen: View {
    @ObservedObject var model: IPodModel

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            let now = model.local.now
            let position = model.scrubTo ?? now.positionNow(context.date)
            let duration = max(1, Double(now.durationMs) / 1000)
            VStack(spacing: 0) {
                HStack(alignment: .top, spacing: 10) {
                    VStack(spacing: 0) {
                        art.frame(width: 112, height: 112).clipShape(RoundedRectangle(cornerRadius: 2))
                            .shadow(color: .black.opacity(0.3), radius: 3, y: 2)
                        // The iPod's reflection under the cover.
                        art.frame(width: 112, height: 26).clipped().scaleEffect(x: 1, y: -1).opacity(0.25)
                            .mask(LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom))
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(now.isEmpty ? "Nothing playing" : now.title).font(.system(size: 13, weight: .bold)).lineLimit(2)
                        Text(now.artist).font(.system(size: 12)).foregroundStyle(Color(white: 0.25)).lineLimit(1)
                        Text(now.album).font(.system(size: 12)).foregroundStyle(Color(white: 0.4)).lineLimit(2)
                        if now.shuffling { Label("Shuffle", systemImage: "shuffle").font(.system(size: 10)).foregroundStyle(.gray) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 4)
                }
                .padding(.horizontal, 9).padding(.top, 9)
                Spacer(minLength: 0)
                bottom(position: position, duration: duration, date: context.date)
                    .padding(.horizontal, 9).padding(.bottom, 8)
            }
        }
    }

    @ViewBuilder private var art: some View {
        if let image = model.local.art {
            Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
        } else {
            ZStack {
                LinearGradient(colors: [Color(white: 0.75), Color(white: 0.55)], startPoint: .top, endPoint: .bottom)
                Image(systemName: "music.note").font(.system(size: 34)).foregroundStyle(.white.opacity(0.85))
            }
        }
    }

    @ViewBuilder private func bottom(position: Double, duration: Double, date: Date) -> some View {
        let showVolume = !model.scrubbing && (model.volumeShownAt.map { date.timeIntervalSince($0) < 1.5 } ?? false)
        if showVolume {
            HStack(spacing: 6) {
                Image(systemName: "speaker.fill").font(.system(size: 9))
                bar(Double(model.local.now.volume) / 100, thick: true)
                Image(systemName: "speaker.wave.3.fill").font(.system(size: 9))
            }
            .frame(height: 22)
        } else {
            VStack(spacing: 2) {
                bar(position / duration, thick: model.scrubbing)
                HStack {
                    Text(IPodView.time(position))
                    Spacer()
                    if model.scrubbing { Text("scrub").foregroundStyle(Color(red: 0.11, green: 0.44, blue: 0.88)) }
                    Spacer()
                    Text("-" + IPodView.time(duration - position))
                }
                .font(.system(size: 11).monospacedDigit())
            }
            .frame(height: 22)
        }
    }

    private func bar(_ fraction: Double, thick: Bool) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Rectangle().fill(Color.white)
                Rectangle().fill(IPodScreen.blue).frame(width: geo.size.width * CGFloat(max(0, min(1, fraction))))
            }
            .overlay(Rectangle().stroke(Color(red: 0.42, green: 0.45, blue: 0.5), lineWidth: 1))
        }
        .frame(height: thick ? 10 : 7)
    }
}

extension IPodView {
    static func time(_ seconds: Double) -> String {
        let s = max(0, Int(seconds.rounded()))
        return "\(s / 60):" + String(format: "%02d", s % 60)
    }
}

// MARK: - The click wheel

/// Drag around the ring to scroll: one step every 20 degrees, clockwise is down. A short press on the ring is a
/// button: MENU at the top, play/pause at the bottom, previous on the left, next on the right.
private struct ClickWheel: View {
    @ObservedObject var model: IPodModel
    let white: Bool

    @State private var lastAngle: Double?
    @State private var turned = 0.0
    @State private var travelled = 0.0

    private var label: Color { white ? Color(white: 0.62) : Color(white: 0.86) }

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let centre = CGPoint(x: size / 2, y: size / 2)
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: white ? [Color(white: 0.99), Color(white: 0.88)] : [Color(white: 0.17), Color(white: 0.08)],
                                         center: UnitPoint(x: 0.5, y: 0.35), startRadius: 4, endRadius: size * 0.6))
                    .overlay(Circle().stroke(Color.white.opacity(white ? 0.9 : 0.12), lineWidth: 1))
                Text("MENU").font(.system(size: 12, weight: .semibold)).foregroundStyle(label).offset(y: -size * 0.39)
                Image(systemName: "playpause.fill").font(.system(size: 12)).foregroundStyle(label).offset(y: size * 0.39)
                Image(systemName: "backward.end.alt.fill").font(.system(size: 12)).foregroundStyle(label).offset(x: -size * 0.39)
                Image(systemName: "forward.end.alt.fill").font(.system(size: 12)).foregroundStyle(label).offset(x: size * 0.39)
            }
            .contentShape(Circle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { value in
                    let angle = atan2(value.location.y - centre.y, value.location.x - centre.x) * 180 / .pi
                    if let last = lastAngle {
                        var delta = angle - last
                        if delta > 180 { delta -= 360 }
                        if delta < -180 { delta += 360 }
                        turned += delta
                        travelled += abs(delta)
                        while turned >= 20 { model.turn(1); turned -= 20 }
                        while turned <= -20 { model.turn(-1); turned += 20 }
                    }
                    lastAngle = angle
                }
                .onEnded { value in
                    defer { lastAngle = nil; turned = 0; travelled = 0 }
                    guard travelled < 8 else { return }
                    let x = value.location.x - centre.x, y = value.location.y - centre.y
                    if abs(y) > abs(x) {
                        if y < 0 { model.menu() } else { model.playPause() }
                    } else {
                        if x < 0 { model.previous() } else { model.next() }
                    }
                })

            // The centre button, on top so its press never counts as the ring.
            Circle()
                .fill(LinearGradient(colors: white ? [Color(white: 1), Color(white: 0.92)] : [Color(white: 0.14), Color(white: 0.06)],
                                     startPoint: .top, endPoint: .bottom))
                .overlay(Circle().stroke(white ? Color(white: 0.75) : Color.black, lineWidth: 1))
                .frame(width: size * 0.37, height: size * 0.37)
                .position(centre)
                .contentShape(Circle())
                .onTapGesture { model.centre() }
        }
    }
}
