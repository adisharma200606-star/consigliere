import Foundation

// Everything the user can change lives in one file: ~/.consigliere/config.json
// Every field has a default, so a config that leaves things out (or an older config) still loads.

public struct Hotkeys: Codable, Equatable {
    /// Opens the box in the notch. Config key "open".
    public var openBox: String
    /// Held down to talk, released to run. Config key "talk".
    /// It must include a normal key: macOS cannot register a modifier on its own as a global hotkey.
    public var talk: String
    /// Saves the front browser tab to the stash. No window appears. Config key "save".
    public var saveTab: String
    /// Moves a living bookmark to the page in front. Config key "mark".
    public var markPlace: String
    /// Key gestures, which need nothing typed: double-tap Command opens the box, double-tap Control saves the
    /// page in front, holding right Option talks (see KeyTaps.swift). The hotkeys above keep working beside them.
    public var gestures: Bool

    public init(openBox: String = "opt+space", talk: String = "ctrl+opt+space", saveTab: String = "ctrl+opt+s",
                markPlace: String = "ctrl+opt+m", gestures: Bool = true) {
        self.gestures = gestures
        self.openBox = openBox
        self.talk = talk
        self.saveTab = saveTab
        self.markPlace = markPlace
    }

    private enum CodingKeys: String, CodingKey {
        case openBox = "open"
        case talk
        case saveTab = "save"
        case markPlace = "mark"
        case gestures
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Hotkeys()
        openBox = try c.decodeIfPresent(String.self, forKey: .openBox) ?? d.openBox
        talk = try c.decodeIfPresent(String.self, forKey: .talk) ?? d.talk
        saveTab = try c.decodeIfPresent(String.self, forKey: .saveTab) ?? d.saveTab
        markPlace = try c.decodeIfPresent(String.self, forKey: .markPlace) ?? d.markPlace
        gestures = try c.decodeIfPresent(Bool.self, forKey: .gestures) ?? d.gestures
    }
}

public struct BraveConfig: Codable, Equatable {
    /// The Brave binary. Launched directly, because `open -a` drops its arguments when Brave is already running.
    public var binaryPath: String
    /// Folder names inside Brave's user data directory. Found on day one; see DAY_ONE.md.
    public var personalProfileDir: String
    public var workProfileDir: String

    public init(binaryPath: String = "/Applications/Brave Browser.app/Contents/MacOS/Brave Browser",
                personalProfileDir: String = "Default", workProfileDir: String = "Profile 1") {
        self.binaryPath = binaryPath
        self.personalProfileDir = personalProfileDir
        self.workProfileDir = workProfileDir
    }

    private enum CodingKeys: String, CodingKey { case binaryPath, personalProfileDir, workProfileDir }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = BraveConfig()
        binaryPath = try c.decodeIfPresent(String.self, forKey: .binaryPath) ?? d.binaryPath
        personalProfileDir = try c.decodeIfPresent(String.self, forKey: .personalProfileDir) ?? d.personalProfileDir
        workProfileDir = try c.decodeIfPresent(String.self, forKey: .workProfileDir) ?? d.workProfileDir
    }

    /// The profile directory for a catalog entry's `profile` value.
    public func profileDirectory(for profile: String) -> String {
        return profile == "work" ? workProfileDir : personalProfileDir
    }
}

/// The spring that drives the notch. Same numbers as the phone prototype:
/// SwiftUI `interpolatingSpring(mass: 1, stiffness:, damping:)`.
public struct MotionTheme: Codable, Equatable {
    public var stiffness: Double
    public var damping: Double

    public init(stiffness: Double = 260, damping: Double = 24) {
        self.stiffness = stiffness
        self.damping = damping
    }

    private enum CodingKeys: String, CodingKey { case stiffness, damping }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = MotionTheme()
        stiffness = try c.decodeIfPresent(Double.self, forKey: .stiffness) ?? d.stiffness
        damping = try c.decodeIfPresent(Double.self, forKey: .damping) ?? d.damping
    }
}

/// The look. Version 2 is "Nocturne, liner notes": a black notch, thin Helvetica Neue, small monospaced
/// labels, one steel-blue accent, a rim of light along the notch's bottom edge and a little film grain.
public struct LookTheme: Codable, Equatable {
    /// The name of the palette ("nocturne"). Informational.
    public var palette: String
    /// The one accent colour, "#RRGGBB": the selected row's marker, the line he says.
    public var accent: String
    /// The three colours of the soft light around the open notch: inner, middle, outer.
    public var glowColors: [String]
    /// 0 turns that light off, 1 is full strength.
    public var glowStrength: Double
    /// How visible the film grain on the notch is, 0 to 1. Around 0.06 is barely there.
    public var grain: Double
    /// Base text size in points. The typed text scales from it.
    public var textSize: Double
    /// How long one pulse of the cursor takes, in milliseconds.
    public var caretBlinkMs: Double

    public static let nocturneAccent = "#A9BBD6"
    public static let nocturneGlow = ["#7890C8", "#16233C", "#0B1222"]
    /// Kept so an old config that names these colours still reads them.
    public static let auroraColors = ["#FF375F", "#0A84FF", "#BF5AF2"]

    public init(palette: String = "nocturne", accent: String = LookTheme.nocturneAccent,
                glowColors: [String] = LookTheme.nocturneGlow, glowStrength: Double = 0.35, grain: Double = 0.06,
                textSize: Double = 19, caretBlinkMs: Double = 600) {
        self.palette = palette
        self.accent = accent
        self.glowColors = glowColors
        self.glowStrength = glowStrength
        self.grain = grain
        self.textSize = textSize
        self.caretBlinkMs = caretBlinkMs
    }

    private enum CodingKeys: String, CodingKey { case palette, accent, glowColors, glowStrength, grain, textSize, caretBlinkMs }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = LookTheme()
        textSize = try c.decodeIfPresent(Double.self, forKey: .textSize) ?? d.textSize
        caretBlinkMs = try c.decodeIfPresent(Double.self, forKey: .caretBlinkMs) ?? d.caretBlinkMs
        // A config written before the Nocturne look has no "accent". Its colours were the old Aurora defaults,
        // not a choice, so it moves to the new look instead of keeping them.
        guard c.contains(.accent) else {
            palette = d.palette
            accent = d.accent
            glowColors = d.glowColors
            glowStrength = d.glowStrength
            grain = d.grain
            return
        }
        palette = try c.decodeIfPresent(String.self, forKey: .palette) ?? d.palette
        accent = try c.decodeIfPresent(String.self, forKey: .accent) ?? d.accent
        glowColors = try c.decodeIfPresent([String].self, forKey: .glowColors) ?? d.glowColors
        glowStrength = try c.decodeIfPresent(Double.self, forKey: .glowStrength) ?? d.glowStrength
        grain = try c.decodeIfPresent(Double.self, forKey: .grain) ?? d.grain
    }

    /// The accent as red, green, blue in 0...1, falling back to the Nocturne steel.
    public var accentRGB: (red: Double, green: Double, blue: Double) {
        return LookTheme.rgb(hex: accent) ?? LookTheme.rgb(hex: LookTheme.nocturneAccent) ?? (red: 1, green: 1, blue: 1)
    }

    /// The three glow colours as red, green, blue in 0...1. Always returns exactly three, falling back to
    /// the Nocturne colours for anything missing or unreadable.
    public var glowRGB: [(red: Double, green: Double, blue: Double)] {
        return (0..<3).map { index in
            let fallback = LookTheme.nocturneGlow[index]
            let hex = index < glowColors.count ? glowColors[index] : fallback
            return LookTheme.rgb(hex: hex) ?? LookTheme.rgb(hex: fallback) ?? (red: 1, green: 1, blue: 1)
        }
    }

    /// "#RRGGBB" or "RRGGBB" to red, green, blue in 0...1. Nil when it cannot be read.
    public static func rgb(hex raw: String) -> (red: Double, green: Double, blue: Double)? {
        var hex = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if hex.hasPrefix("#") { hex.removeFirst() }
        guard hex.utf8.count == 6, let value = UInt32(hex, radix: 16) else { return nil }
        return (red: Double((value >> 16) & 0xFF) / 255.0,
                green: Double((value >> 8) & 0xFF) / 255.0,
                blue: Double(value & 0xFF) / 255.0)
    }
}

public struct VoiceTheme: Codable, Equatable {
    /// The name of the system voice to use. Empty means "the best Italian voice installed".
    public var voiceName: String
    /// 1.0 is the voice's normal speed.
    public var rate: Double
    public var pitch: Double
    /// Chance, 0 to 1, that a line is spoken as well as shown.
    public var frequency: Double

    public init(voiceName: String = "", rate: Double = 0.95, pitch: Double = 0.9, frequency: Double = 0.6) {
        self.voiceName = voiceName
        self.rate = rate
        self.pitch = pitch
        self.frequency = frequency
    }

    private enum CodingKeys: String, CodingKey { case voiceName, rate, pitch, frequency }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = VoiceTheme()
        voiceName = try c.decodeIfPresent(String.self, forKey: .voiceName) ?? d.voiceName
        rate = try c.decodeIfPresent(Double.self, forKey: .rate) ?? d.rate
        pitch = try c.decodeIfPresent(Double.self, forKey: .pitch) ?? d.pitch
        frequency = try c.decodeIfPresent(Double.self, forKey: .frequency) ?? d.frequency
    }
}

/// The block the phone prototype exports. Paste it over "theme" in config.json.
public struct Theme: Codable, Equatable {
    public var motion: MotionTheme
    public var look: LookTheme
    public var voice: VoiceTheme

    public init(motion: MotionTheme = MotionTheme(), look: LookTheme = LookTheme(), voice: VoiceTheme = VoiceTheme()) {
        self.motion = motion
        self.look = look
        self.voice = voice
    }

    private enum CodingKeys: String, CodingKey { case motion, look, voice }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        motion = try c.decodeIfPresent(MotionTheme.self, forKey: .motion) ?? MotionTheme()
        look = try c.decodeIfPresent(LookTheme.self, forKey: .look) ?? LookTheme()
        voice = try c.decodeIfPresent(VoiceTheme.self, forKey: .voice) ?? VoiceTheme()
    }
}

/// Settings for "Ask". The key itself is never stored here: it lives in the Mac's Keychain.
public struct AskConfig: Codable, Equatable, Sendable {
    /// Who answers: "ollama" (Ollama's cloud, since 24 November 2026) or "anthropic" (since 15 December 2026).
    /// Kept as text so a config with a name this version does not know still loads; `askProvider` reads it.
    public var provider: String
    /// Which model answers. For Ollama, a name `curl https://ollama.com/api/tags` lists, without the ":cloud"
    /// ending the Ollama app uses (Gemma 4 31b is the one Ollama's own examples use). For Anthropic, a model id
    /// such as "claude-opus-5-5". Empty, or a model from the other company, means the provider's default
    /// (`resolvedModel`), so switching provider in Settings just works.
    public var model: String
    /// The longest reply allowed, in tokens. Three sentences fit comfortably. (Anthropic gets a higher floor:
    /// see `AskProvider.prepare`.)
    public var maxTokens: Int
    /// A spending ceiling per calendar month, in US dollars. When it is reached he says so and stops asking.
    /// 0 means no ceiling.
    public var monthlyBudgetUSD: Double
    /// What the chosen model costs, in US dollars per million tokens. Only used to keep count against the
    /// budget. Zero means: Anthropic's list price for the model if it is known (`AskProvider.listPrice`),
    /// nothing for Ollama, whose plans are paid by the month, not by the token.
    public var inputUSDPerMillionTokens: Double
    public var outputUSDPerMillionTokens: Double
    /// How hard a thinking model thinks first ("low", "medium", "high"). Empty leaves it out, which suits
    /// Gemma and leaves Claude at its own default; a name a model does not know falls back to its default.
    public var effort: String

    public static let ollamaModel = "gemma4:31b"

    public init(provider: String = AskProvider.ollama.rawValue, model: String = AskConfig.ollamaModel, maxTokens: Int = 1024,
                monthlyBudgetUSD: Double = 2, inputUSDPerMillionTokens: Double = 0, outputUSDPerMillionTokens: Double = 0,
                effort: String = "") {
        self.provider = provider
        self.model = model
        self.maxTokens = maxTokens
        self.monthlyBudgetUSD = monthlyBudgetUSD
        self.inputUSDPerMillionTokens = inputUSDPerMillionTokens
        self.outputUSDPerMillionTokens = outputUSDPerMillionTokens
        self.effort = effort
    }

    private enum CodingKeys: String, CodingKey {
        case provider, model, maxTokens, monthlyBudgetUSD, inputUSDPerMillionTokens, outputUSDPerMillionTokens, effort
    }

    /// The provider, with anything unknown read as Ollama.
    public var askProvider: AskProvider { AskProvider(rawValue: provider.lowercased()) ?? .ollama }

    /// The model actually sent: the one in the config if it belongs to the chosen provider, else its default.
    public var resolvedModel: String {
        let name = model.trimmingCharacters(in: .whitespaces)
        return !name.isEmpty && askProvider.owns(model: name) ? name : askProvider.defaultModel
    }

    /// Whether this month's spending has reached the ceiling. A ceiling of 0 (or less) is no ceiling.
    public func isOverBudget(spent: Double) -> Bool {
        return monthlyBudgetUSD > 0 && spent >= monthlyBudgetUSD
    }

    /// What one reply cost, from the token counts the API reports.
    public func cost(inputTokens: Int, outputTokens: Int) -> Double {
        var input = inputUSDPerMillionTokens
        var output = outputUSDPerMillionTokens
        if input == 0 && output == 0, askProvider == .anthropic, let list = AskProvider.listPrice(for: resolvedModel) {
            input = list.input
            output = list.output
        }
        return Double(inputTokens) / 1_000_000 * input + Double(outputTokens) / 1_000_000 * output
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AskConfig()
        let savedProvider = try c.decodeIfPresent(String.self, forKey: .provider)
        provider = savedProvider ?? d.provider
        model = try c.decodeIfPresent(String.self, forKey: .model) ?? d.model
        maxTokens = try c.decodeIfPresent(Int.self, forKey: .maxTokens) ?? d.maxTokens
        monthlyBudgetUSD = try c.decodeIfPresent(Double.self, forKey: .monthlyBudgetUSD) ?? d.monthlyBudgetUSD
        inputUSDPerMillionTokens = try c.decodeIfPresent(Double.self, forKey: .inputUSDPerMillionTokens) ?? d.inputUSDPerMillionTokens
        outputUSDPerMillionTokens = try c.decodeIfPresent(Double.self, forKey: .outputUSDPerMillionTokens) ?? d.outputUSDPerMillionTokens
        effort = try c.decodeIfPresent(String.self, forKey: .effort) ?? d.effort

        // Asking moved from Claude to Ollama on 24 November 2026 (Adi: free, and something new to learn). A config
        // from before then (no provider written, a Claude model named) moves to the Ollama defaults, prices and
        // effort included. The budget and the reply length are his and stay. A config that chose Anthropic
        // since 15 December 2026 says so in `provider` and is left alone.
        if savedProvider == nil && model.hasPrefix("claude") {
            model = d.model
            inputUSDPerMillionTokens = d.inputUSDPerMillionTokens
            outputUSDPerMillionTokens = d.outputUSDPerMillionTokens
            effort = d.effort
        }
    }
}

/// When he comes out of the notch about jobs. Times are "HH:MM" on the wall clock.
public struct JobsConfig: Codable, Equatable {
    /// He does not come out before this.
    public var dayStart: String
    /// After this the only job left is sleep. Times before 04:00 mean after midnight.
    public var bedtime: String
    /// Least minutes between two appearances about jobs with no time set.
    public var cooldownMinutes: Int
    /// What "later" puts a job off by.
    public var laterMinutes: Int
    /// How bold he gets when ignored, 0 to 3. 0 means he only ever bobs just under the notch.
    public var maxLevel: Int
    /// Minutes he roams before giving up and flying home.
    public var roamMinutes: Double
    /// The list opens by itself once a day, the first time you are at the Mac after this. Empty: never.
    /// Empty by default since configVersion 1 (14 December 2026): opening a window unasked is something to
    /// switch on, not something a stranger finds on day one. Older configs keep "10:00" (ConfigMigration).
    public var openListAt: String
    /// Words he has learned start a particular thing: "read" to "books". Filled in when you pick one.
    public var bindings: [String: String]
    /// The folders on the list, in order. Type "work: email the landlord" to put a job in one, or let the
    /// model on Ollama sort it. Empty: no folders, one plain list (the default since configVersion 1; older
    /// configs keep "work" and "general").
    public var groups: [String]
    /// Ask the model on Ollama's cloud (since 24 November 2026; Claude before) what opens a job and which folder
    /// it goes in, when the plain rules cannot tell. Needs the Ollama key (settings, Ask); uses the same monthly
    /// budget as Ask. Off by default since configVersion 1, because it sends job titles off the Mac; older
    /// configs keep it on.
    public var smart: Bool
    /// Keeping the jobs in Reminders, a calendar and Notes (15 December 2026). All off by default.
    public var sync: JobsSyncConfig

    public init(dayStart: String = "09:00", bedtime: String = "00:30", cooldownMinutes: Int = 45, laterMinutes: Int = 30,
                maxLevel: Int = 3, roamMinutes: Double = 3, openListAt: String = "", bindings: [String: String] = [:],
                groups: [String] = [], smart: Bool = false, sync: JobsSyncConfig = JobsSyncConfig()) {
        self.dayStart = dayStart
        self.bedtime = bedtime
        self.cooldownMinutes = cooldownMinutes
        self.laterMinutes = laterMinutes
        self.maxLevel = maxLevel
        self.roamMinutes = roamMinutes
        self.openListAt = openListAt
        self.bindings = bindings
        self.groups = groups
        self.smart = smart
        self.sync = sync
    }

    private enum CodingKeys: String, CodingKey { case dayStart, bedtime, cooldownMinutes, laterMinutes, maxLevel, roamMinutes, openListAt, bindings, groups, smart, sync }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = JobsConfig()
        dayStart = try c.decodeIfPresent(String.self, forKey: .dayStart) ?? d.dayStart
        bedtime = try c.decodeIfPresent(String.self, forKey: .bedtime) ?? d.bedtime
        cooldownMinutes = try c.decodeIfPresent(Int.self, forKey: .cooldownMinutes) ?? d.cooldownMinutes
        laterMinutes = try c.decodeIfPresent(Int.self, forKey: .laterMinutes) ?? d.laterMinutes
        maxLevel = try c.decodeIfPresent(Int.self, forKey: .maxLevel) ?? d.maxLevel
        roamMinutes = try c.decodeIfPresent(Double.self, forKey: .roamMinutes) ?? d.roamMinutes
        openListAt = try c.decodeIfPresent(String.self, forKey: .openListAt) ?? d.openListAt
        bindings = try c.decodeIfPresent([String: String].self, forKey: .bindings) ?? d.bindings
        groups = JobsConfig.cleanGroups(try c.decodeIfPresent([String].self, forKey: .groups) ?? d.groups)
        smart = try c.decodeIfPresent(Bool.self, forKey: .smart) ?? d.smart
        sync = try c.decodeIfPresent(JobsSyncConfig.self, forKey: .sync) ?? d.sync
    }

    /// Folder names trimmed, blanks dropped, each name once (ignoring case). "Work, , work , gym" is work, gym.
    public static func cleanGroups(_ names: [String]) -> [String] {
        var seen = Set<String>()
        var out = [String]()
        for name in names {
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            let key = TextTools.normalize(trimmed)
            if key.isEmpty || seen.contains(key) { continue }
            seen.insert(key)
            out.append(trimmed)
        }
        return out
    }

    /// The numbers the brain works with. A time it cannot read falls back to the default.
    public var settings: JobSettings {
        let d = JobSettings()
        return JobSettings(dayStartMin: Jobs.clockMinutes(dayStart) ?? d.dayStartMin,
                           bedtimeMin: Jobs.clockMinutes(bedtime) ?? d.bedtimeMin,
                           cooldownMin: max(1, cooldownMinutes), laterMin: max(1, laterMinutes),
                           maxLevel: min(3, max(0, maxLevel)),
                           openAtMin: Jobs.clockMinutes(openListAt) ?? d.openAtMin)
    }
}

/// Where else the jobs live (15 December 2026). Everything stays between this Mac and Apple's own apps;
/// iCloud carries it on to the iPhone. Off by default for everyone, old configs included, so no migration.
public struct JobsSyncConfig: Codable, Equatable {
    /// Two ways with a list in Apple Reminders: jobs become reminders, and reminders ticked, renamed, deleted or
    /// added there (due today or undated) change the jobs.
    public var reminders: Bool
    /// The Reminders list, made in the default account if it is missing. Blank means "Consigliere".
    public var remindersList: String
    /// One way: a job with a time gets an event at that time in the calendar with this title. Empty: off.
    /// A Google calendar added in System Settings, Internet Accounts, shows up here too.
    public var calendar: String
    /// One way: the day's jobs as a checklist in a note in Apple Notes, rewritten on every change.
    public var notes: Bool

    public static let defaultList = "Consigliere"

    public init(reminders: Bool = false, remindersList: String = JobsSyncConfig.defaultList, calendar: String = "", notes: Bool = false) {
        self.reminders = reminders
        self.remindersList = remindersList
        self.calendar = calendar
        self.notes = notes
    }

    private enum CodingKeys: String, CodingKey { case reminders, remindersList, calendar, notes }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = JobsSyncConfig()
        reminders = try c.decodeIfPresent(Bool.self, forKey: .reminders) ?? d.reminders
        remindersList = try c.decodeIfPresent(String.self, forKey: .remindersList) ?? d.remindersList
        calendar = try c.decodeIfPresent(String.self, forKey: .calendar) ?? d.calendar
        notes = try c.decodeIfPresent(Bool.self, forKey: .notes) ?? d.notes
    }

    /// The list's name as used: trimmed, and the default when left blank.
    public var listName: String {
        let trimmed = remindersList.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? JobsSyncConfig.defaultList : trimmed
    }

    /// The calendar's title as used, or nil when off.
    public var calendarName: String? {
        let trimmed = calendar.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

/// The character who lives in the notch.
public struct CharacterConfig: Codable, Equatable {
    /// A folder of PNG frames: idle_0.png, idle_1.png… and fly_0.png, fly_1.png…, facing right.
    /// Empty or missing means the little dragon that ships with the app.
    public var folder: String
    /// How big he is on screen, in points, before he gets bolder.
    public var size: Double
    /// Off: he never leaves the notch; a due job only shows as his head beside it.
    public var roam: Bool
    /// True when the pictures in the folder face left (most game sprites face you, slightly left).
    public var facesLeft: Bool

    public init(folder: String = "~/.consigliere/character", size: Double = 64, roam: Bool = false, facesLeft: Bool = false) {
        self.folder = folder
        self.size = size
        self.roam = roam
        self.facesLeft = facesLeft
    }

    private enum CodingKeys: String, CodingKey { case folder, size, roam, facesLeft }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = CharacterConfig()
        folder = try c.decodeIfPresent(String.self, forKey: .folder) ?? d.folder
        size = try c.decodeIfPresent(Double.self, forKey: .size) ?? d.size
        roam = try c.decodeIfPresent(Bool.self, forKey: .roam) ?? d.roam
        facesLeft = try c.decodeIfPresent(Bool.self, forKey: .facesLeft) ?? d.facesLeft
    }
}

/// "play beabadoobee". The Spotify keys, when there are any, live in the Keychain, not here.
public struct MusicConfig: Codable, Equatable {
    /// "spotify" or "music" (Apple Music).
    public var player: String
    /// Start Spotify hidden when Consigliere starts, so playing never waits for it to launch (6 Dec 2026: a cold
    /// launch was why "play slipknot" timed out). It costs some memory; Adi chose that for speed.
    public var startSpotifyHidden: Bool
    /// While music plays, a tiny cover left of the closed notch and moving bars right of it; a click opens the
    /// player (9 Dec 2026, design A). Off if they ever crowd the menu bar.
    public var showBesideNotch: Bool
    /// Which look "music" and double-tap Shift open: "panel" (cover and library side by side) or "wheel"
    /// (the click-wheel player). "ipod" always opens the wheel.
    public var look: String
    /// The lyrics button in the player (11 Dec 2026). While the lyrics show, the song's title, artist, album and
    /// length are sent to LRCLIB (lrclib.net) to find the words; nothing else. Off removes the button and sends nothing.
    public var lyrics: Bool

    public init(player: String = "spotify", startSpotifyHidden: Bool = true, showBesideNotch: Bool = true, look: String = "panel",
                lyrics: Bool = true) {
        self.player = player
        self.startSpotifyHidden = startSpotifyHidden
        self.showBesideNotch = showBesideNotch
        self.look = look
        self.lyrics = lyrics
    }

    private enum CodingKeys: String, CodingKey { case player, startSpotifyHidden, showBesideNotch, look, lyrics }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        player = try c.decodeIfPresent(String.self, forKey: .player) ?? MusicConfig().player
        startSpotifyHidden = try c.decodeIfPresent(Bool.self, forKey: .startSpotifyHidden) ?? MusicConfig().startSpotifyHidden
        showBesideNotch = try c.decodeIfPresent(Bool.self, forKey: .showBesideNotch) ?? MusicConfig().showBesideNotch
        look = try c.decodeIfPresent(String.self, forKey: .look) ?? MusicConfig().look
        lyrics = try c.decodeIfPresent(Bool.self, forKey: .lyrics) ?? MusicConfig().lyrics
    }
}

public struct Config: Codable, Equatable {
    /// Which defaults this file was written against. A file without it, or with an older number, is brought
    /// up to date by `ConfigMigration` before it is decoded, so its missing keys keep their OLD defaults.
    /// Decoded straight from JSON without one, it is 0.
    public var configVersion: Int
    public var hotkeys: Hotkeys
    /// The browser web pages open in, by bundle identifier. Empty (the default since configVersion 1) means
    /// the Mac's default browser. Older configs keep Search (`Config.searchBrowser`), Adi's browser since
    /// 24 November 2026. Set it to `Config.braveBrowser` and sites open in Brave, each in its profile.
    public var browser: String
    /// Only used while `browser` is Brave: Search has no way to be told which profile to open a link in.
    public var brave: BraveConfig
    /// Master switch for the voice. The text line shows either way.
    public var speak: Bool
    /// The accent the Mac should expect when you talk to it. "en-IN" is English as spoken in India. Empty (the
    /// default since configVersion 1) means the Mac's own language and region; see `resolvedSpeechLocale`.
    public var speechLocale: String
    /// Talking through Gnani instead of only Apple's recogniser (see Gnani.swift). Off by default.
    public var gnani: GnaniConfig
    public var theme: Theme
    public var ask: AskConfig
    public var feedback: FeedbackConfig
    /// When on, every app installed on this Mac can be opened by typing its name, with no entry needed.
    public var includeInstalledApps: Bool
    public var jobs: JobsConfig
    public var character: CharacterConfig
    public var music: MusicConfig
    /// A small icon in the menu bar with Settings, Mute and Quit: the menu that is always there to click,
    /// unlike a right-click on the notch, which the notch's own window can swallow.
    public var menuBarIcon: Bool
    public var catalog: [CatalogEntry]

    /// Search, the WebKit browser from Office Commun. Asked for by this identifier, never by name: "Search"
    /// is a common word, and an older copy (Search.app.old) sits in /Applications beside the real one.
    public static let searchBrowser = "com.officecommun.search"
    public static let braveBrowser = "com.brave.Browser"

    /// Whether links go to Brave, which is started in a different way (see `Opener.openInBrave`).
    public var usesBrave: Bool { browser == Config.braveBrowser }

    /// Whether links go to whatever the Mac's default browser is (`browser` left empty).
    public var usesDefaultBrowser: Bool { browser.trimmingCharacters(in: .whitespaces).isEmpty }

    /// The locale to listen in: `speechLocale`, or the Mac's own when that is empty.
    public func resolvedSpeechLocale(systemLocale: String = Locale.current.identifier) -> String {
        let chosen = speechLocale.trimmingCharacters(in: .whitespaces)
        return chosen.isEmpty ? Config.languageTag(systemLocale) : chosen
    }

    /// A Mac locale identifier ("en_IN", "en_US@rg=gbzzzz") as a language tag ("en-IN", "en-US"), the form
    /// speech services expect. Nothing usable: "en-US".
    public static func languageTag(_ identifier: String) -> String {
        let base = identifier.split(separator: "@", maxSplits: 1).first.map(String.init) ?? ""
        let tag = base.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "_", with: "-")
        return tag.isEmpty ? "en-US" : tag
    }

    /// A short name for where links open, for the grey text beside a site in the box.
    public var browserName: String {
        switch browser {
        case Config.searchBrowser: return "Search"
        case Config.braveBrowser: return "Brave"
        case "com.apple.Safari": return "Safari"
        default: return "browser"
        }
    }

    public init(configVersion: Int = ConfigMigration.currentVersion, hotkeys: Hotkeys = Hotkeys(), browser: String = "", brave: BraveConfig = BraveConfig(), speak: Bool = true, speechLocale: String = "", gnani: GnaniConfig = GnaniConfig(),
                theme: Theme = Theme(), ask: AskConfig = AskConfig(),
                feedback: FeedbackConfig = FeedbackConfig(), includeInstalledApps: Bool = true,
                jobs: JobsConfig = JobsConfig(), character: CharacterConfig = CharacterConfig(), music: MusicConfig = MusicConfig(),
                menuBarIcon: Bool = true,
                catalog: [CatalogEntry] = DefaultCatalog.entries) {
        self.configVersion = configVersion
        self.hotkeys = hotkeys
        self.browser = browser
        self.brave = brave
        self.speak = speak
        self.speechLocale = speechLocale
        self.gnani = gnani
        self.theme = theme
        self.ask = ask
        self.feedback = feedback
        self.includeInstalledApps = includeInstalledApps
        self.jobs = jobs
        self.character = character
        self.music = music
        self.menuBarIcon = menuBarIcon
        self.catalog = catalog
    }

    private enum CodingKeys: String, CodingKey { case configVersion, hotkeys, browser, brave, speak, speechLocale, gnani, theme, ask, feedback, includeInstalledApps, jobs, character, music, menuBarIcon, catalog }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        // Missing (or not a whole number): written before configVersion existed. ConfigStore.load migrates
        // first, so by the time a file gets here it normally has the current number.
        configVersion = (try? c.decodeIfPresent(Int.self, forKey: .configVersion)) ?? 0
        hotkeys = try c.decodeIfPresent(Hotkeys.self, forKey: .hotkeys) ?? Hotkeys()
        // The defaults below are the neutral ones. An old config that left these out had them pinned to the
        // old values by ConfigMigration before it got here (Search, "en-IN", and so on).
        browser = try c.decodeIfPresent(String.self, forKey: .browser) ?? ""
        brave = try c.decodeIfPresent(BraveConfig.self, forKey: .brave) ?? BraveConfig()
        speak = try c.decodeIfPresent(Bool.self, forKey: .speak) ?? true
        speechLocale = try c.decodeIfPresent(String.self, forKey: .speechLocale) ?? ""
        gnani = try c.decodeIfPresent(GnaniConfig.self, forKey: .gnani) ?? GnaniConfig()
        theme = try c.decodeIfPresent(Theme.self, forKey: .theme) ?? Theme()
        ask = try c.decodeIfPresent(AskConfig.self, forKey: .ask) ?? AskConfig()
        feedback = try c.decodeIfPresent(FeedbackConfig.self, forKey: .feedback) ?? FeedbackConfig()
        includeInstalledApps = try c.decodeIfPresent(Bool.self, forKey: .includeInstalledApps) ?? true
        jobs = try c.decodeIfPresent(JobsConfig.self, forKey: .jobs) ?? JobsConfig()
        character = try c.decodeIfPresent(CharacterConfig.self, forKey: .character) ?? CharacterConfig()
        music = try c.decodeIfPresent(MusicConfig.self, forKey: .music) ?? MusicConfig()
        menuBarIcon = try c.decodeIfPresent(Bool.self, forKey: .menuBarIcon) ?? true
        catalog = try c.decodeIfPresent([CatalogEntry].self, forKey: .catalog) ?? DefaultCatalog.entries
    }
}
