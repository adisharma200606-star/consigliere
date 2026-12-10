import Foundation

/// One line of timed lyrics: when it starts (milliseconds into the song) and its words. Empty words mark a pause.
public struct LyricLine: Codable, Equatable {
    public let t: Int
    public let text: String

    public init(t: Int, text: String) {
        self.t = t
        self.text = text
    }
}

/// The words of one song, as well as they could be found.
public enum Lyrics: Equatable {
    /// Each line with its time: the player lights them up as they are sung.
    case synced([LyricLine])
    /// Only the words, with no times: shown as a page to scroll.
    case plain([String])
    /// The song has no words.
    case instrumental
    /// Nothing found.
    case none
}

/// Saved the way the JavaScript reference writes it, so the fixtures decode as they are and the copy kept on
/// disk (`~/.consigliere/lyrics/`) reads back the same.
extension Lyrics: Codable {
    private enum CodingKeys: String, CodingKey { case kind, lines, text }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        switch try c.decode(String.self, forKey: .kind) {
        case "synced": self = .synced(try c.decode([LyricLine].self, forKey: .lines))
        case "plain": self = .plain(try c.decode([String].self, forKey: .text))
        case "instrumental": self = .instrumental
        default: self = .none
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .synced(let lines): try c.encode("synced", forKey: .kind); try c.encode(lines, forKey: .lines)
        case .plain(let text): try c.encode("plain", forKey: .kind); try c.encode(text, forKey: .text)
        case .instrumental: try c.encode("instrumental", forKey: .kind)
        case .none: try c.encode("none", forKey: .kind)
        }
    }
}

/// One answer from LRCLIB (lrclib.net), the open lyrics database. Only the fields used here.
public struct LyricsRecord: Codable, Equatable {
    public var duration: Double?
    public var syncedLyrics: String?
    public var plainLyrics: String?
    public var instrumental: Bool?

    public init(duration: Double? = nil, syncedLyrics: String? = nil, plainLyrics: String? = nil, instrumental: Bool? = nil) {
        self.duration = duration
        self.syncedLyrics = syncedLyrics
        self.plainLyrics = plainLyrics
        self.instrumental = instrumental
    }
}

/// The thinking part of lyrics, with no internet. A port of reference-js/lyrics.js; must match
/// fixtures/lyrics.json exactly. Times are whole milliseconds so both languages agree to the digit.
public enum LyricsLogic {
    /// An answer whose length is further than this from the song's is another recording (a live one, say).
    public static let lengthSlackMs = 3000

    // MARK: Reading timed lyrics ("LRC")

    private static let offsetPattern = try! NSRegularExpression(pattern: #"^\s*\[offset:\s*([+-]?\d+)\s*\]\s*$"#, options: [.caseInsensitive])

    /// "[01:23.45] some words" lines into a list sorted by time. A line with several stamps (a chorus written once)
    /// appears once per stamp. Empty lines keep their place as pauses, except at the very start. Tags like
    /// [ar: …] are skipped; [offset: ±ms] moves every line (positive means earlier).
    public static func parse(_ lrc: String) -> [LyricLine] {
        var found: [(t: Int, text: String, order: Int)] = []
        var offset = 0
        var order = 0
        // Swift treats "\r\n" as one character, so make every line end the same way before splitting.
        let text = lrc.replacingOccurrences(of: "\r\n", with: "\n")
        for line in text.components(separatedBy: "\n") {
            let raw = String(line.drop(while: { $0.isWhitespace }))
            let whole = NSRange(raw.startIndex..., in: raw)
            if let m = offsetPattern.firstMatch(in: raw, range: whole), let r = Range(m.range(at: 1), in: raw) {
                offset = Int(raw[r]) ?? 0
                continue
            }
            let scalars = Array(raw.unicodeScalars)
            var stamps: [Int] = []
            var end = 0
            while let (ms, next) = stamp(in: scalars, at: end) {
                stamps.append(ms)
                end = next
                while end + 1 < scalars.count && scalars[end] == " " && scalars[end + 1] == "[" { end += 1 }
            }
            if stamps.isEmpty { continue }
            var rest = String.UnicodeScalarView()
            rest.append(contentsOf: scalars[end...])
            let words = String(rest).trimmingCharacters(in: .whitespacesAndNewlines)
            for t in stamps {
                found.append((t, words, order))
                order += 1
            }
        }
        var lines = found.map { (t: max(0, $0.t - offset), text: $0.text, order: $0.order) }
        lines.sort { $0.t != $1.t ? $0.t < $1.t : $0.order < $1.order }
        while let first = lines.first, first.text.isEmpty { lines.removeFirst() }
        return lines.map { LyricLine(t: $0.t, text: $0.text) }
    }

    /// One time stamp exactly at `start`: "[", 1–3 digits, ":", 1–2 digits, then optionally "." or ":" and
    /// 1–3 digits, then "]". Returns its milliseconds and where the stamp ends.
    private static func stamp(in s: [Unicode.Scalar], at start: Int) -> (Int, Int)? {
        var i = start
        func digits(max: Int) -> String? {
            var out = ""
            while i < s.count, ("0"..."9").contains(s[i]) {
                out.unicodeScalars.append(s[i])
                i += 1
            }
            return out.isEmpty || out.count > max ? nil : out
        }
        guard i < s.count, s[i] == "[" else { return nil }
        i += 1
        guard let minutes = digits(max: 3), i < s.count, s[i] == ":" else { return nil }
        i += 1
        guard let seconds = digits(max: 2), i < s.count else { return nil }
        var fraction: String?
        if s[i] == "." || s[i] == ":" {
            i += 1
            guard let f = digits(max: 3) else { return nil }
            fraction = f
        }
        guard i < s.count, s[i] == "]" else { return nil }
        i += 1
        var ms = (Int(minutes) ?? 0) * 60_000 + (Int(seconds) ?? 0) * 1000
        if let f = fraction {
            // ".5" is half a second, ".05" a twentieth, ".005" five milliseconds.
            var scale = 1
            for _ in 0..<(3 - f.count) { scale *= 10 }
            ms += (Int(f) ?? 0) * scale
        }
        return (ms, i)
    }

    /// The line being sung at `ms`: the last one that has started. -1 before the first.
    public static func lineAt(_ lines: [LyricLine], _ ms: Int) -> Int {
        var lo = 0, hi = lines.count - 1, found = -1
        while lo <= hi {
            let mid = (lo + hi) / 2
            if lines[mid].t <= ms { found = mid; lo = mid + 1 } else { hi = mid - 1 }
        }
        return found
    }

    // MARK: Titles

    private static let dashExtra = try! NSRegularExpression(
        pattern: #"\s+-\s+.*\b(remaster(ed)?|version|edit|mix|mono|stereo|live|demo|bonus|acoustic|single|deluxe|anniversary|recorded)\b.*$"#,
        options: [.caseInsensitive])
    private static let bracketExtra = try! NSRegularExpression(
        pattern: #"\s*[\(\[][^\)\]]*\b(feat\.?|ft\.?|featuring|with|remaster(ed)?|version|edit|mono|stereo|bonus)\b[^\)\]]*[\)\]]"#,
        options: [.caseInsensitive])
    private static let spaces = try! NSRegularExpression(pattern: #"\s+"#)

    /// "Song - Remastered 2011" or "Song (feat. Someone)" -> "Song", for the second, looser search. Never empty.
    public static func cleanTitle(_ title: String) -> String {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        func replace(_ re: NSRegularExpression, in s: String, with: String) -> String {
            re.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: with)
        }
        let cleaned = replace(spaces, in: replace(bracketExtra, in: replace(dashExtra, in: t, with: ""), with: ""), with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? t : cleaned
    }

    // MARK: Choosing an answer

    /// One LRCLIB answer into lyrics: timed if it can, plain words if not, or a note that it has none.
    public static func toLyrics(_ record: LyricsRecord?) -> Lyrics {
        guard let record = record else { return .none }
        if let synced = record.syncedLyrics, !synced.isEmpty {
            let lines = parse(synced)
            if !lines.isEmpty { return .synced(lines) }
        }
        if let plain = record.plainLyrics, !plain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            var text = plain.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            while text.last == "" { text.removeLast() }
            while text.first == "" { text.removeFirst() }
            return .plain(text)
        }
        if record.instrumental == true { return .instrumental }
        return .none
    }

    private static func rank(_ lyrics: Lyrics) -> Int {
        switch lyrics {
        case .synced: return 0
        case .plain: return 1
        case .instrumental: return 2
        case .none: return 3
        }
    }

    /// LRCLIB's answers -> the best lyrics for a song `durationMs` long. Only answers within `lengthSlackMs` of
    /// that length count (any, when the length is unknown, 0). Timed beats plain beats "instrumental"; then the
    /// closest length; then the first.
    public static func pick(_ records: [LyricsRecord?], durationMs: Int) -> Lyrics {
        var best: (rank: Int, gap: Int, lyrics: Lyrics)?
        for record in records {
            guard let record = record else { continue }
            var gap = 0
            if durationMs > 0, let seconds = record.duration {
                gap = abs(Int((seconds * 1000).rounded()) - durationMs)
                if gap > lengthSlackMs { continue }
            }
            let lyrics = toLyrics(record)
            if case .none = lyrics { continue }
            let r = rank(lyrics)
            // Strictly better only, so a tie keeps the earlier answer.
            if best == nil || r < best!.rank || (r == best!.rank && gap < best!.gap) {
                best = (r, gap, lyrics)
            }
        }
        return best?.lyrics ?? .none
    }
}
