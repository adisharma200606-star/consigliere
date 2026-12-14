import ConsigliereCore

// Tools for music.

/// "music" opens the player; "music slipknot" (or "play slipknot") plays.
struct MusicTool: Tool {
    let music: MusicFeature
    let name = "music"
    func subtitle(searching: Bool) -> String { searching ? "music" : "play" }
    func run(_ call: ToolCall) { music.command(call.argument) }
}

/// "ipod": the player in its click-wheel look.
struct IpodTool: Tool {
    let music: MusicFeature
    let name = "ipod"
    func subtitle(searching: Bool) -> String { "your music" }
    func run(_ call: ToolCall) { music.open(wheel: true) }
}

/// "pause", "next", "louder", "quieter", "volume 30": one struct, registered once for each name.
struct MusicControlTool: Tool {
    static let names = ["playpause", "next", "louder", "quieter", "volume"]
    let name: String
    let music: MusicFeature
    func subtitle(searching: Bool) -> String { name == "playpause" || name == "next" ? "music" : "volume" }
    func run(_ call: ToolCall) { music.control(name, call.argument) }
}
