import AppKit

/// His head in the menu bar while a job is active: a real menu bar item, like every other app's icon.
///
/// Why: until 6 December 2026 the head was drawn by the notch library as a little black wing beside the notch.
/// That wing is a window floating *over* the menu bar, so it covered whatever icons sat under it. Adi keeps
/// about 20 icons up there and wanted him to take his place among them like the rest. A menu bar item gets its
/// own slot: macOS moves the other icons along to make room, and hides it rather than overlapping when the bar
/// is full. Command-drag moves him, and macOS remembers where (that is what `autosaveName` is for).
///
/// The item is made once and only shown or hidden afterwards, so it keeps the place he was dragged to.
@MainActor
final class MenuBarHead {
    /// Clicking him: opens the jobs list.
    var onClick: () -> Void = {}

    private var item: NSStatusItem?
    private var frames: [NSImage] = []
    private var interval = 0.55
    private var timer: Timer?
    private var index = 0

    /// The pictures he cycles through, already sized for the menu bar. Call again when his art changes.
    func use(_ character: CharacterFrames) {
        frames = character.idle.map(MenuBarHead.menuBarSized)
        interval = max(character.idleInterval, 0.1)
        index = 0
        if item?.isVisible == true { startAnimating() }
    }

    /// Adi's rule (10 Nov 2026): "if active jobs, keep gengar ON notch, else NO." Only where he sits changed.
    func show(_ on: Bool) {
        if on {
            let item = self.item ?? makeItem()
            item.isVisible = true
            startAnimating()
        } else {
            item?.isVisible = false
            timer?.invalidate()
            timer = nil
        }
    }

    private func makeItem() -> NSStatusItem {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.autosaveName = "consigliere.head"
        item.button?.imageScaling = .scaleProportionallyDown
        item.button?.toolTip = "Jobs waiting"
        item.button?.setAccessibilityLabel("Consigliere: jobs waiting")
        item.button?.target = self
        item.button?.action = #selector(clicked)
        self.item = item
        return item
    }

    @objc private func clicked() {
        onClick()
    }

    /// Changes the picture every `interval` seconds: the same idle animation as in the notch. Swapping an image
    /// a couple of times a second costs next to nothing.
    private func startAnimating() {
        timer?.invalidate()
        showFrame()
        guard frames.count > 1 else { return }
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self = self else { return }
                self.index = (self.index + 1) % self.frames.count
                self.showFrame()
            }
        }
    }

    private func showFrame() {
        guard frames.indices.contains(index) else { return }
        item?.button?.image = frames[index]
    }

    /// 18 points tall (the height of menu bar icons), drawn with hard pixel edges so the sprite is not blurred.
    /// The drawing is redone at the screen's own resolution, so it stays sharp on a Retina screen.
    private static func menuBarSized(_ picture: NSImage) -> NSImage {
        let height: CGFloat = 18
        let aspect = picture.size.height > 0 ? picture.size.width / picture.size.height : 1
        let size = NSSize(width: min(height * aspect, 24), height: height)
        let image = NSImage(size: size, flipped: false) { rect in
            NSGraphicsContext.current?.imageInterpolation = .none
            let fit = min(rect.width / max(picture.size.width, 1), rect.height / max(picture.size.height, 1))
            let drawn = NSSize(width: picture.size.width * fit, height: picture.size.height * fit)
            picture.draw(in: NSRect(x: (rect.width - drawn.width) / 2, y: (rect.height - drawn.height) / 2,
                                    width: drawn.width, height: drawn.height))
            return true
        }
        // Not a "template": he keeps his own colours instead of being turned black and white like system icons.
        image.isTemplate = false
        return image
    }
}
