import AppKit
import SwiftUI

/// The music player in the notch (design "A", 9 December 2026): the cover, the song and the buttons on the left;
/// Recent, Playlists, Liked and Artists on the right, with a search field over them. It only draws `MusicDeck`
/// and hands every click back to it.
struct MusicScreen: View {
    @ObservedObject var model: NotchModel
    @ObservedObject var deck: MusicDeck
    @FocusState private var searchFocused: Bool

    static let width: CGFloat = 660

    var body: some View {
        HStack(alignment: .top, spacing: 22) {
            nowPlaying.frame(width: 196)
            library
        }
        .padding(.horizontal, 6)
        .padding(.top, 4)
        .padding(.bottom, 6)
        .onAppear { searchFocused = true }
        .onChange(of: model.focusToken) { _ in searchFocused = true }
    }

    // MARK: Left: what is playing

    private var nowPlaying: some View {
        let now = deck.now
        return VStack(alignment: .leading, spacing: 10) {
            Cover(image: deck.local.art, size: 196, radius: 14, placeholder: "music.note")
            HStack(alignment: .top, spacing: 6) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(now.isEmpty ? "Nothing playing" : now.title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(NotchTheme.text)
                        .lineLimit(1)
                    Text(now.isEmpty ? "Pick something on the right" : now.artist)
                        .font(.system(size: 13))
                        .foregroundStyle(NotchTheme.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                if !now.isEmpty {
                    IconButton(symbol: deck.nowIsLiked ? "heart.fill" : "heart", size: 15,
                               color: deck.nowIsLiked ? model.theme.accent : NotchTheme.secondary) { deck.toggleLike() }
                }
            }
            ProgressLine(now: now, accent: model.theme.accent) { deck.seek(toFraction: $0) }
            HStack(spacing: 18) {
                Spacer(minLength: 0)
                IconButton(symbol: "backward.fill", size: 18, color: NotchTheme.text) { deck.previous() }
                Button { deck.playPause() } label: {
                    Image(systemName: now.playing ? "pause.fill" : "play.fill")
                        .font(.system(size: 19, weight: .bold))
                        .foregroundStyle(Color.black)
                        .frame(width: 46, height: 46)
                        .background(Circle().fill(NotchTheme.text))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(now.playing ? "Pause" : "Play")
                IconButton(symbol: "forward.fill", size: 18, color: NotchTheme.text) { deck.next() }
                Spacer(minLength: 0)
            }
        }
    }

    // MARK: Right: the library

    private var library: some View {
        let rows = deck.rows
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                ForEach(MusicDeck.Tab.allCases, id: \.self) { tab in
                    let on = deck.tab == tab && deck.query.isEmpty && deck.path.isEmpty
                    Button { deck.show(tab) } label: {
                        Text(tab.rawValue)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(on ? Color.black : NotchTheme.text.opacity(0.8))
                            .padding(.horizontal, 12)
                            .frame(height: 28)
                            .background(Capsule().fill(on ? NotchTheme.text : Color.white.opacity(0.07)))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").font(.system(size: 12, weight: .semibold)).foregroundStyle(NotchTheme.secondary)
                TextField("Search your library and Spotify", text: $deck.query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .foregroundStyle(NotchTheme.text)
                    .tint(model.theme.accent)
                    .focused($searchFocused)
                    .disableAutocorrection(true)
                if !deck.query.isEmpty {
                    IconButton(symbol: "xmark.circle.fill", size: 12, color: NotchTheme.secondary) { deck.query = "" }
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background(RoundedRectangle(cornerRadius: 9).fill(Color.white.opacity(0.06)))

            if let name = deck.insideName {
                Button { deck.back() } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "chevron.left").font(.system(size: 11, weight: .bold))
                        Text(name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    }
                    .foregroundStyle(model.theme.accent)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            ScrollViewReader { scroller in
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 2) {
                        ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                            MusicRow(row: row, selected: index == deck.selection, accent: model.theme.accent)
                                .id(row.id)
                                .onTapGesture { deck.choose(index) }
                        }
                    }
                }
                .frame(height: deck.insideName == nil ? 292 : 266)
                .onChange(of: deck.selection) { index in
                    guard rows.indices.contains(index) else { return }
                    withAnimation(.easeOut(duration: 0.12)) { scroller.scrollTo(rows[index].id) }
                }
            }

            if let text = deck.message ?? deck.problem {
                Text(text)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(model.theme.accent)
                    .lineLimit(2)
            }
        }
    }
}

// MARK: - Pieces

/// One row: a small cover (round for an artist), the name, the grey line under it, and › for a folder.
private struct MusicRow: View {
    let row: MusicDeck.Row
    let selected: Bool
    let accent: Color
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 11) {
            switch row.shape {
            case .icon(let symbol):
                Image(systemName: symbol)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(NotchTheme.text)
                    .frame(width: 38, height: 38)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.08)))
            case .round:
                RemoteCover(address: row.image, size: 38, radius: 19)
            case .square:
                RemoteCover(address: row.image, size: 38, radius: 7)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(row.title)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(row.isPlaying ? accent : NotchTheme.text)
                    .lineLimit(1)
                if let detail = row.detail, !detail.isEmpty {
                    Text(detail).font(.system(size: 11.5)).foregroundStyle(NotchTheme.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            if row.isPlaying {
                Image(systemName: "speaker.wave.2.fill").font(.system(size: 11)).foregroundStyle(accent)
            } else if row.opens {
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(NotchTheme.faint)
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 9).fill(Color.white.opacity(selected ? 0.10 : hovering ? 0.06 : 0)))
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
    }
}

/// The progress line: where the song is, counted on every half second, and a click on it jumps there.
private struct ProgressLine: View {
    let now: SpotifyLocal.NowPlaying
    let accent: Color
    let seek: (Double) -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            let duration = Double(now.durationMs) / 1000
            let position = now.positionNow(context.date)
            let fraction = duration > 0 ? position / duration : 0
            VStack(spacing: 5) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.12))
                        Capsule().fill(accent).frame(width: max(0, geo.size.width * fraction))
                    }
                    .frame(height: 4)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0).onEnded { value in
                        seek(max(0, min(1, value.location.x / geo.size.width)))
                    })
                }
                .frame(height: 12)
                HStack {
                    Text(MusicTime.text(position))
                    Spacer()
                    Text(MusicTime.text(duration))
                }
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(NotchTheme.secondary)
            }
        }
    }
}

enum MusicTime {
    static func text(_ seconds: Double) -> String {
        let s = max(0, Int(seconds))
        return "\(s / 60):" + String(format: "%02d", s % 60)
    }
}

private struct IconButton: View {
    let symbol: String
    let size: CGFloat
    let color: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: size + 18, height: size + 18)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// A picture already in memory (the cover of what is playing), or a placeholder.
struct Cover: View {
    let image: NSImage?
    let size: CGFloat
    let radius: CGFloat
    var placeholder = "music.note"

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: radius).fill(Color.white.opacity(0.07))
            if let image = image {
                Image(nsImage: image).resizable().interpolation(.high).aspectRatio(contentMode: .fill)
            } else {
                Image(systemName: placeholder).font(.system(size: size * 0.3)).foregroundStyle(NotchTheme.faint)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius))
    }
}

/// A cover fetched from its address once, then kept in `SpotifyLocal`'s cache for every later row.
struct RemoteCover: View {
    let address: String?
    let size: CGFloat
    let radius: CGFloat
    @State private var image: NSImage?
    @State private var loaded: String?

    var body: some View {
        Cover(image: loaded == address ? image : nil, size: size, radius: radius)
            .task(id: address) {
                guard let address = address else { image = nil; loaded = nil; return }
                let picture = await SpotifyLocal.shared.image(for: address)
                image = picture
                loaded = address
            }
    }
}
