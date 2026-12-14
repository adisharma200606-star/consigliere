import Foundation

/// How one uploaded picture becomes a character: the frames to draw and where they go.
///
/// Why (Adi, 15 Dec 2026): "the user should be allowed to basically just choose whatever avatar... it can be a
/// photo of their dog, it can be a sticker they like". Drawn sprites need several frames; a person has one
/// picture. So the frames are made from it: the same picture, moved a little in each one. Idle is a gentle bob
/// with a squash at the bottom (like breathing); flying tilts it side to side and bobs higher.
///
/// This file is only the recipe (numbers and names), so it can be tested without a Mac's screen. The drawing
/// itself is `CharacterMaker` in the app.
public enum CharacterRecipe {

    /// One frame: how the picture is moved, as fractions of the picture's own height (so the recipe is the same
    /// at any size), plus a tilt in degrees.
    public struct Pose: Equatable, Sendable {
        /// Up is positive.
        public let lift: Double
        /// Wider than 1 squashes, narrower stretches. `scaleY` is its opposite, so the picture keeps its area.
        public let scaleX: Double
        public var scaleY: Double { 1 / scaleX }
        /// Clockwise is positive.
        public let tilt: Double
    }

    /// Four frames, played at the usual idle speed (0.55 s each): rest, rise, top, rise.
    public static let idle: [Pose] = [
        Pose(lift: 0, scaleX: 1.04, tilt: 0),
        Pose(lift: 0.03, scaleX: 1.0, tilt: 0),
        Pose(lift: 0.05, scaleX: 0.97, tilt: 0),
        Pose(lift: 0.03, scaleX: 1.0, tilt: 0),
    ]

    /// Four frames at the flying speed (0.14 s each): a wobble from one side to the other, higher off the ground.
    public static let fly: [Pose] = [
        Pose(lift: 0.04, scaleX: 1.0, tilt: -7),
        Pose(lift: 0.08, scaleX: 0.98, tilt: 0),
        Pose(lift: 0.04, scaleX: 1.0, tilt: 7),
        Pose(lift: 0.08, scaleX: 0.98, tilt: 0),
    ]

    /// Room left around the picture on each side, as a fraction of its size, so no pose is ever cut off.
    /// The tallest lift is 8%, squash at most 4% and a 7° tilt moves a corner about 6%.
    public static let margin = 0.12

    /// The longest side of a finished frame, in pixels. Pixel look: few pixels, drawn big and blocky on purpose.
    /// Otherwise twice the size it is shown at (64 points) so it is sharp on a Retina screen.
    public static func frameSide(pixelLook: Bool) -> Int {
        pixelLook ? 40 : 160
    }

    /// The file names in the order the app's loader reads them (`CharacterFrames.load`).
    public static func fileNames() -> [String] {
        idle.indices.map { "idle_\($0).png" } + fly.indices.map { "fly_\($0).png" }
    }

    /// A folder name from the picture's file name: "My Dog (1).JPG" becomes "my-dog-1". Not one already used:
    /// "my-dog-2" and so on. Never empty.
    public static func folderName(for fileName: String, taken: Set<String>) -> String {
        let base = (fileName as NSString).deletingPathExtension.lowercased()
        var slug = ""
        var lastWasDash = false
        for scalar in base.unicodeScalars {
            if CharacterSet.alphanumerics.contains(scalar) && scalar.isASCII {
                slug.unicodeScalars.append(scalar)
                lastWasDash = false
            } else if !lastWasDash && !slug.isEmpty {
                slug.append("-")
                lastWasDash = true
            }
        }
        while slug.hasSuffix("-") { slug.removeLast() }
        if slug.isEmpty { slug = "character" }
        if slug.count > 40 { slug = String(slug.prefix(40)) }
        var name = slug
        var n = 2
        while taken.contains(name) {
            name = "\(slug)-\(n)"
            n += 1
        }
        return name
    }
}
