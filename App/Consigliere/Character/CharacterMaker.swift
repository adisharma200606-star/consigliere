import AppKit
import ConsigliereCore
import CoreImage
import ImageIO
import UniformTypeIdentifiers
import Vision

/// Turns one picture (a sticker, a drawing, a photo of a dog) into a character he can be: a folder of frames in
/// `~/.consigliere/characters/<name>/` that `CharacterFrames.load` already knows how to read.
///
/// Why (Adi, 14 Dec 2026): his own character art cannot ship, and nobody else should need to draw sprite frames. One
/// picture is enough. What happens to it, in order:
///   1. An animated GIF is kept exactly as it is: it already moves.
///   2. A picture with no transparency (most JPEGs and photos) gets its background cut out. On macOS 14 and
///      later that is Vision's subject lifting, the same thing as "Copy Subject" in Photos, on the Mac, nothing
///      sent anywhere. On macOS 13 a plain background (the colour all round the edges) is made transparent.
///   3. Empty space round the subject is trimmed, and it is fitted into a square with room to move.
///   4. Each pose in `CharacterRecipe` (a bob for idle, a wobble for flying) is drawn as one frame.
/// "Pixel look" makes it small and blocky on purpose, so it sits with the pixel-art dragon; without it the
/// picture stays smooth, drawn at twice its on-screen size so it is sharp on a Retina screen.
enum CharacterMaker {

    enum Problem: Error, LocalizedError {
        case unreadable
        case empty
        case couldNotSave(String)

        var errorDescription: String? {
            switch self {
            case .unreadable: return "That file isn't a picture this Mac can open."
            case .empty: return "Nothing was left after cutting out the background. Try a picture with a clear subject."
            case .couldNotSave(let why): return "Couldn't save the frames: \(why)"
            }
        }
    }

    /// Where uploaded characters live, one folder each.
    static var folder: URL {
        ConsiglierePaths.configDirectory.appendingPathComponent("characters", isDirectory: true)
    }

    /// The kinds of file the upload window offers.
    static let pictureTypes: [UTType] = [.png, .jpeg, .heic, .gif, .webP, .tiff, .image]

    /// Makes the character and returns its folder. Slow (a second or two for a big photo), so it runs away from
    /// the main thread; the caller awaits it.
    static func make(from file: URL, pixelLook: Bool) async throws -> URL {
        try await Task.detached(priority: .userInitiated) {
            try build(from: file, pixelLook: pixelLook)
        }.value
    }

    /// The folders already made, newest first, so the settings window can offer them again.
    static func madeBefore() -> [URL] {
        let fm = FileManager.default
        let found = (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.creationDateKey], options: [.skipsHiddenFiles])) ?? []
        return found
            .filter { url in
                let names = (try? fm.contentsOfDirectory(atPath: url.path)) ?? []
                return names.contains("idle_0.png") || names.contains("idle.gif")
            }
            .sorted { a, b in
                let da = (try? a.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
                let db = (try? b.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
                return da > db
            }
    }

    /// Moves a made character to the Trash. Only folders inside `characters/`, so nothing else can be removed.
    static func remove(_ url: URL) {
        let inside = url.standardizedFileURL.deletingLastPathComponent().path == folder.standardizedFileURL.path
        guard inside else { return }
        NSWorkspace.shared.recycle([url])
    }

    // MARK: - The work

    private static func build(from file: URL, pixelLook: Bool) throws -> URL {
        let fm = FileManager.default
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let taken = Set((try? fm.contentsOfDirectory(atPath: folder.path)) ?? [])
        let destination = folder.appendingPathComponent(CharacterRecipe.folderName(for: file.lastPathComponent, taken: taken), isDirectory: true)

        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil) else { throw Problem.unreadable }

        // 1. An animated GIF already moves: keep it whole.
        if CGImageSourceGetCount(source) > 1, (CGImageSourceGetType(source) as String?) == UTType.gif.identifier {
            do {
                try fm.createDirectory(at: destination, withIntermediateDirectories: true)
                try fm.copyItem(at: file, to: destination.appendingPathComponent("idle.gif"))
                return destination
            } catch {
                throw Problem.couldNotSave(error.localizedDescription)
            }
        }

        // Read it at a sensible size (a 12-megapixel photo is far more than a 64-point character needs), turned
        // the right way up from the camera's orientation tag.
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 1024,
        ]
        guard let picture = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { throw Problem.unreadable }

        // 2. No see-through parts: cut the subject out.
        var subject = Bitmap(picture)
        if !subject.hasTransparency {
            if let lifted = liftSubject(picture) {
                subject = Bitmap(lifted)
            } else {
                subject.clearPlainBackground()
            }
        }

        // 3. Trim to what is left.
        guard let trimmed = subject.trimmed() else { throw Problem.empty }

        // 4. One frame per pose.
        let side = CharacterRecipe.frameSide(pixelLook: pixelLook)
        let base = fitted(trimmed, side: side, pixelLook: pixelLook)
        let poses = CharacterRecipe.idle + CharacterRecipe.fly
        let names = CharacterRecipe.fileNames()

        // Write into a hidden folder first and move it into place at the end, so a half-made character never
        // shows up in the list.
        let working = folder.appendingPathComponent(".making-\(UUID().uuidString)", isDirectory: true)
        do {
            try fm.createDirectory(at: working, withIntermediateDirectories: true)
            for (pose, name) in zip(poses, names) {
                guard let frame = draw(base, pose: pose, side: side, pixelLook: pixelLook) else { throw Problem.empty }
                try writePNG(frame, to: working.appendingPathComponent(name))
            }
            try fm.moveItem(at: working, to: destination)
        } catch let problem as Problem {
            try? fm.removeItem(at: working)
            throw problem
        } catch {
            try? fm.removeItem(at: working)
            throw Problem.couldNotSave(error.localizedDescription)
        }
        return destination
    }

    /// Vision's subject lifting (macOS 14 and later). Nil when it finds no subject or is not available.
    private static func liftSubject(_ picture: CGImage) -> CGImage? {
        guard #available(macOS 14.0, *) else { return nil }
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: picture, options: [:])
        do {
            try handler.perform([request])
            guard let result = request.results?.first, !result.allInstances.isEmpty else { return nil }
            let masked = try result.generateMaskedImage(ofInstances: result.allInstances, from: handler, croppedToInstancesExtent: false)
            let image = CIImage(cvPixelBuffer: masked)
            return CIContext().createCGImage(image, from: image.extent)
        } catch {
            NSLog("Consigliere: subject lifting failed: \(error)")
            return nil
        }
    }

    /// The trimmed subject, scaled so its longer side fills the frame minus the room it needs to move.
    private static func fitted(_ image: CGImage, side: Int, pixelLook: Bool) -> CGImage {
        let room = Double(side) * (1 - 2 * CharacterRecipe.margin)
        let scale = room / Double(max(image.width, image.height))
        let width = max(1, Int((Double(image.width) * scale).rounded()))
        let height = max(1, Int((Double(image.height) * scale).rounded()))
        guard let context = Bitmap.context(width: width, height: height) else { return image }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard var small = context.makeImage() else { return image }
        // Pixel look: no half-see-through edge pixels, so the outline is as crisp as hand-drawn pixel art.
        if pixelLook {
            var bitmap = Bitmap(small)
            bitmap.hardenEdges()
            small = bitmap.image ?? small
        }
        return small
    }

    /// One frame: the picture standing at the bottom of the square, moved by the pose.
    private static func draw(_ base: CGImage, pose: CharacterRecipe.Pose, side: Int, pixelLook: Bool) -> CGImage? {
        guard let context = Bitmap.context(width: side, height: side) else { return nil }
        // Pixel art is moved without smoothing, so its pixels stay square.
        context.interpolationQuality = pixelLook ? .none : .high
        let width = Double(base.width), height = Double(base.height)
        let floor = Double(side) * CharacterRecipe.margin
        // Turn and squash about the picture's own middle, then lift it.
        context.translateBy(x: Double(side) / 2, y: floor + height / 2 + pose.lift * height)
        context.rotate(by: -pose.tilt * .pi / 180)
        context.scaleBy(x: pose.scaleX, y: pose.scaleY)
        context.draw(base, in: CGRect(x: -width / 2, y: -height / 2, width: width, height: height))
        return context.makeImage()
    }

    private static func writePNG(_ image: CGImage, to url: URL) throws {
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            throw Problem.couldNotSave("no PNG writer")
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw Problem.couldNotSave(url.lastPathComponent) }
    }
}

/// A picture as plain RGBA bytes, for the few things done pixel by pixel.
private struct Bitmap {
    let width: Int
    let height: Int
    /// Premultiplied RGBA, 4 bytes a pixel, top row first.
    var pixels: [UInt8]

    init(_ image: CGImage) {
        width = image.width
        height = image.height
        pixels = [UInt8](repeating: 0, count: width * height * 4)
        pixels.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                          bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
    }

    static func context(width: Int, height: Int) -> CGContext? {
        CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }

    var image: CGImage? {
        var copy = pixels
        return copy.withUnsafeMutableBytes { buffer -> CGImage? in
            CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage()
        }
    }

    private func alpha(_ x: Int, _ y: Int) -> UInt8 { pixels[(y * width + x) * 4 + 3] }

    /// Some pixel is see-through: a sticker or a cut-out, which is used as it is.
    var hasTransparency: Bool {
        var index = 3
        var clear = 0
        while index < pixels.count {
            if pixels[index] < 250 { clear += 1 }
            index += 4
        }
        // A stray soft corner is not a cut-out; a real one has plenty of clear pixels.
        return clear > (width * height) / 50
    }

    /// The fallback without Vision: if the edges are all about one colour (a sticker on white, a logo on a
    /// coloured square), everything of that colour joined to the edges becomes see-through.
    mutating func clearPlainBackground() {
        guard width > 2, height > 2 else { return }
        var edge: [Int] = []
        for x in 0..<width { edge.append(x); edge.append((height - 1) * width + x) }
        for y in 0..<height { edge.append(y * width); edge.append(y * width + width - 1) }
        var sum = [0, 0, 0]
        for p in edge { for c in 0..<3 { sum[c] += Int(pixels[p * 4 + c]) } }
        let average = sum.map { $0 / edge.count }
        func near(_ p: Int) -> Bool {
            (0..<3).reduce(0) { $0 + abs(Int(pixels[p * 4 + $1]) - average[$1]) } < 60
        }
        // Not a plain background (a photo of a room): leave the picture whole rather than punch holes in it.
        guard edge.filter(near).count * 10 >= edge.count * 8 else { return }
        var seen = [Bool](repeating: false, count: width * height)
        var stack = edge.filter(near)
        for p in stack { seen[p] = true }
        while let p = stack.popLast() {
            for c in 0..<4 { pixels[p * 4 + c] = 0 }
            let x = p % width, y = p / width
            for (nx, ny) in [(x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)] where nx >= 0 && ny >= 0 && nx < width && ny < height {
                let n = ny * width + nx
                if !seen[n] && near(n) { seen[n] = true; stack.append(n) }
            }
        }
    }

    /// Half-see-through pixels become fully see-through or fully solid.
    mutating func hardenEdges() {
        var index = 0
        while index < pixels.count {
            let a = pixels[index + 3]
            if a < 128 {
                for c in 0..<4 { pixels[index + c] = 0 }
            } else if a < 255 {
                // Premultiplied: undo the fade on the colour as the pixel becomes solid.
                for c in 0..<3 { pixels[index + c] = UInt8(min(255, Int(pixels[index + c]) * 255 / Int(a))) }
                pixels[index + 3] = 255
            }
            index += 4
        }
    }

    /// The smallest picture holding every pixel that can be seen. Nil when nothing can.
    func trimmed() -> CGImage? {
        var minX = width, minY = height, maxX = -1, maxY = -1
        for y in 0..<height {
            for x in 0..<width where alpha(x, y) > 16 {
                minX = min(minX, x); maxX = max(maxX, x)
                minY = min(minY, y); maxY = max(maxY, y)
            }
        }
        guard maxX >= minX, maxY >= minY, let whole = image else { return nil }
        return whole.cropping(to: CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1))
    }
}
