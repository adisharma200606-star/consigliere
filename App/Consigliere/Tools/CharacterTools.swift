import ConsigliereCore

// Tools for the dragon.

/// "pet": he comes out of the notch to be played with.
struct PetTool: Tool {
    let character: CharacterFeature
    let name = "pet"
    func subtitle(searching: Bool) -> String { "your dragon" }
    func run(_ call: ToolCall) { character.pet() }
}

/// "go home", "scram": back into the notch.
struct HomeTool: Tool {
    let character: CharacterFeature
    let name = "home"
    func subtitle(searching: Bool) -> String { "back in the notch" }
    func run(_ call: ToolCall) { character.sendHome() }
}
