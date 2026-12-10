import AppKit
import ConsigliereCore
import SwiftUI

/// The music player in the notch, narrow and straight under it (9 December 2026). The first page is only what is
/// playing: the cover, the song, the heart, the progress line and the buttons, with a small menu underneath. A
/// menu item turns the same panel into that list (Recent, Playlists, Liked, Albums, Artists, Search), with a way
/// back at the top. It only draws `MusicDeck` and hands every click back to it.
struct MusicScreen: View {
    @ObservedObject var model: NotchModel
    @ObservedObject var deck: MusicDeck
    @FocusState private var searchFocused: Bool

    static let width: CGFloat = 272
    private static let inner: CGFloat = 256

    /// The height there is to fill. The notch window is half the screen tall (DynamicNotchKit), less the notch itself
    /// and a margin; anything taller is cut off at the bottom (it was, on 9 December 2026, on a 14-inch MacBook).
    static var room: CGFloat {
        let screen = NotchController.preferredScreen
        return screen.frame.height / 2 - max(screen.safeAreaInsets.top, 32) - 24
    }
    /// The cover is as big as the room allows, up to the full width: everything under it needs about 212 points.
    private var coverSize: CGFloat { max(150, min(MusicScreen.inner, MusicScreen.room - 212)) }

    var body: some View {
        Group {
            switch deck.page {
            case .now: nowPage.transition(.opacity)
            case .browse: browsePage.transition(.opacity)
            }
        }
        .frame(width: MusicScreen.inner)
        .padding(.horizontal, 2)
        .padding(.top, 4)
        .padding(.bottom, 8)
        .animation(.easeOut(duration: 0.16), value: deck.page)
        .onChange(of: model.focusToken) { _ in if deck.page == .browse { searchFocused = true } }
        .onChange(of: deck.page) { page in searchFocused = page == .browse && deck.tab == .search }
    }

    // MARK: Page one: what is playing, and the menu

    private var nowPage: some View {
        let now = deck.now
        return VStack(alignment: .leading, spacing: 9) {
            Group {
                if deck.showsLyrics {
                    LyricsPanel(now: now, finder: deck.lyrics, art: deck.local.art, size: coverSize, accent: model.theme.accent) {
                        deck.seek(toSeconds: $0)
                    }
                    .transition(.opacity)
                } else {
                    Cover(image: deck.local.art, size: coverSize, radius: 16, placeholder: "music.note")
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity)
            .animation(.easeOut(duration: 0.2), value: deck.showsLyrics)
            HStack(alignment: .center, spacing: 6) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(now.isEmpty ? "Nothing playing" : now.title)
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(NotchTheme.text)
                        .lineLimit(1)
                    Text(now.isEmpty ? "Pick something below" : now.artist)
                        .font(.system(size: 14))
                        .foregroundStyle(NotchTheme.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                if !now.isEmpty && deck.lyricsAllowed {
                    IconButton(symbol: deck.lyricsOn ? "quote.bubble.fill" : "quote.bubble", size: 17,
                               color: deck.lyricsOn ? model.theme.accent : NotchTheme.secondary) { deck.toggleLyrics() }
                        .help(deck.lyricsOn ? "Show the cover (L)" : "Show the lyrics (L)")
                }
                if !now.isEmpty {
                    IconButton(symbol: deck.nowIsLiked ? "heart.fill" : "heart", size: 18,
                               color: deck.nowIsLiked ? model.theme.accent : NotchTheme.secondary) { deck.toggleLike() }
                }
            }
            ProgressLine(now: now, accent: model.theme.accent) { deck.seek(toFraction: $0) }
            HStack(spacing: 26) {
                Spacer(minLength: 0)
                IconButton(symbol: "backward.fill", size: 20, color: NotchTheme.text) { deck.previous() }
                Button { deck.playPause() } label: {
                    Image(systemName: now.playing ? "pause.fill" : "play.fill")
                        .font(.system(size: 21, weight: .bold))
                        .foregroundStyle(Color.black)
                        .frame(width: 50, height: 50)
                        .background(Circle().fill(NotchTheme.text))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(now.playing ? "Pause" : "Play")
                IconButton(symbol: "forward.fill", size: 20, color: NotchTheme.text) { deck.next() }
                Spacer(minLength: 0)
            }
            menu
            note
        }
    }

    /// Six ways in, in one row: an icon with its name under it.
    private var menu: some View {
        HStack(spacing: 4) {
            ForEach(MusicDeck.Tab.allCases, id: \.self) { tab in
                Button { deck.show(tab) } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tab.symbol).font(.system(size: 13, weight: .semibold))
                        Text(tab.rawValue).font(.system(size: 9, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(NotchTheme.text.opacity(0.88))
                    .frame(maxWidth: .infinity)
                    .frame(height: 40)
                    .background(RoundedRectangle(cornerRadius: 9).fill(Color.white.opacity(0.07)))
                    .contentShape(RoundedRectangle(cornerRadius: 9))
                }
                .buttonStyle(.plain)
                .help(tab.rawValue)
            }
        }
    }

    // MARK: Page two: one list

    private var browsePage: some View {
        let rows = deck.rows
        return VStack(alignment: .leading, spacing: 10) {
            // Back: out of a playlist or artist, or to what is playing. The little cover says where "back" goes.
            Button { deck.back() } label: {
                HStack(spacing: 8) {
                    Image(systemName: "chevron.left").font(.system(size: 12, weight: .bold)).foregroundStyle(model.theme.accent)
                    if let name = deck.insideName {
                        Text(name).font(.system(size: 14, weight: .semibold)).foregroundStyle(NotchTheme.text).lineLimit(1)
                    } else {
                        Cover(image: deck.local.art, size: 26, radius: 5)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(deck.now.isEmpty ? "Now playing" : deck.now.title)
                                .font(.system(size: 13, weight: .semibold)).foregroundStyle(NotchTheme.text).lineLimit(1)
                            Text(deck.tab.rawValue).font(.system(size: 11)).foregroundStyle(NotchTheme.secondary)
                        }
                    }
                    Spacer(minLength: 0)
                    if !deck.now.isEmpty {
                        Image(systemName: deck.now.playing ? "pause.fill" : "play.fill")
                            .font(.system(size: 12, weight: .bold)).foregroundStyle(NotchTheme.text)
                            .frame(width: 28, height: 28)
                            .background(Circle().fill(Color.white.opacity(0.08)))
                            .contentShape(Circle())
                            .onTapGesture { deck.playPause() }
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            // The lists, as small icons, to hop between them without going back.
            HStack(spacing: 4) {
                ForEach(MusicDeck.Tab.allCases, id: \.self) { tab in
                    let on = deck.tab == tab && deck.path.isEmpty
                    Button { deck.show(tab) } label: {
                        Image(systemName: tab.symbol)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(on ? Color.black : NotchTheme.text.opacity(0.75))
                            .frame(maxWidth: .infinity)
                            .frame(height: 26)
                            .background(Capsule().fill(on ? NotchTheme.text : Color.white.opacity(0.06)))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .help(tab.rawValue)
                }
            }

            if deck.tab == .search || !deck.query.isEmpty {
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
                .onAppear { searchFocused = true }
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
                // What is left under the back row (34), the icons (26) and the search field (42, when shown).
                .frame(height: max(160, MusicScreen.room - 84 - (deck.tab == .search || !deck.query.isEmpty ? 42 : 0)))
                .onChange(of: deck.selection) { index in
                    guard rows.indices.contains(index) else { return }
                    withAnimation(.easeOut(duration: 0.12)) { scroller.scrollTo(rows[index].id) }
                }
            }
            note
        }
    }

    @ViewBuilder private var note: some View {
        if let text = deck.message ?? deck.problem {
            Text(text)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(model.theme.accent)
                .lineLimit(2)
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

/// The words of the song in the cover's place, the same size, over a dark blur of the cover. Timed lyrics scroll
/// by themselves and light up the line being sung; clicking a line jumps there. Words with no times are a page
/// to scroll. `LyricsFinder` fetches them the first time this shows for a song, and only then.
private struct LyricsPanel: View {
    let now: SpotifyLocal.NowPlaying
    @ObservedObject var finder: LyricsFinder
    let art: NSImage?
    let size: CGFloat
    let accent: Color
    let seek: (Double) -> Void

    /// Light each line up a little before its time: by the time the eye gets there, it is being sung.
    private static let lead = 0.25

    var body: some View {
        ZStack {
            backdrop
            content.padding(.horizontal, 14)
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .task(id: now.uri) { finder.find(now) }
    }

    private var backdrop: some View {
        ZStack {
            Color.white.opacity(0.06)
            if let art = art {
                Image(nsImage: art).resizable().aspectRatio(contentMode: .fill).blur(radius: 28).opacity(0.55)
            }
            Color.black.opacity(0.45)
        }
    }

    @ViewBuilder private var content: some View {
        switch finder.state(for: now.uri) {
        case .found(.synced(let lines)):
            synced(lines)
        case .found(.plain(let text)):
            plain(text)
        case .found(.instrumental):
            note("Instrumental", symbol: "music.note")
        case .found(.none):
            note("No lyrics for this one", symbol: "text.badge.xmark")
        case .unreachable:
            Button { finder.find(now, force: true) } label: {
                note("Couldn't reach the lyrics. Click to try again.", symbol: "wifi.exclamationmark")
            }
            .buttonStyle(.plain)
        case .looking, nil:
            VStack(spacing: 10) {
                ProgressView().controlSize(.small)
                Text("Finding the words…").font(.system(size: 13, weight: .medium)).foregroundStyle(NotchTheme.secondary)
            }
        }
    }

    private func synced(_ lines: [LyricLine]) -> some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { context in
            let ms = Int(((now.positionNow(context.date) + LyricsPanel.lead) * 1000).rounded())
            let current = LyricsLogic.lineAt(lines, ms)
            ScrollViewReader { scroller in
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                            Text(line.text.isEmpty ? "♪" : line.text)
                                .font(.system(size: 17, weight: .bold))
                                .foregroundStyle(index == current ? NotchTheme.text : NotchTheme.text.opacity(index < current ? 0.32 : 0.5))
                                .scaleEffect(index == current ? 1.0 : 0.97, anchor: .leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .fixedSize(horizontal: false, vertical: true)
                                .contentShape(Rectangle())
                                .onTapGesture { seek(Double(line.t) / 1000) }
                                .id(index)
                        }
                    }
                    // Room above the first line and below the last, so either can sit in the middle.
                    .padding(.vertical, size / 2 - 14)
                    .animation(.easeOut(duration: 0.25), value: current)
                }
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.18),
                                             .init(color: .black, location: 0.82), .init(color: .clear, location: 1)],
                                     startPoint: .top, endPoint: .bottom))
                .onAppear { scroller.scrollTo(max(0, current), anchor: .center) }
                .onChange(of: current) { index in
                    withAnimation(.easeInOut(duration: 0.4)) { scroller.scrollTo(max(0, index), anchor: .center) }
                }
            }
        }
    }

    private func plain(_ text: [String]) -> some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Not timed for this song").font(.system(size: 11, weight: .semibold)).foregroundStyle(accent)
                    .padding(.bottom, 6)
                ForEach(Array(text.enumerated()), id: \.offset) { _, line in
                    Text(line.isEmpty ? " " : line)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(NotchTheme.text.opacity(0.85))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.vertical, 14)
        }
    }

    private func note(_ text: String, symbol: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: symbol).font(.system(size: 22)).foregroundStyle(NotchTheme.faint)
            Text(text).font(.system(size: 13, weight: .medium)).foregroundStyle(NotchTheme.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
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
                .font(.system(size: 12, design: .monospaced))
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
