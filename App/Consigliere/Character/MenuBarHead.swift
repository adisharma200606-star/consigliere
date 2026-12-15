import AppKit

/// His head in the menu bar: a real menu bar item, like every other app's icon.
///
/// Since 14 December 2026 he is always there (Adi: "him make be there always, regardless of a job being active").
/// While a job is active he moves now and then and a click opens the jobs list; with nothing active he sits still
/// and a click opens the same list, whose "add a job" field is ready to type in.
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
    /// Clicking him: opens the jobs list (with the "add a job" field ready).
    var onClick: () -> Void = {}
    /// Right-clicking him: the same menu as the gear icon (Settings, Mute, Quit), so the gear can be switched off.
    var rightClickMenu: () -> NSMenu? = { nil }

    private var item: NSStatusItem?
    private var frames: [NSImage] = []
    private var interval = 0.55
    /// Changes the picture during a burst. Nil while he rests.
    private var frameTimer: Timer?
    /// Starts a new burst about once a minute while he is shown.
    private var restTimer: Timer?
    /// Frames still to show in the current burst.
    private var framesLeft = 0
    /// Goes up each time the timers are stopped or restarted, so a tick already on its way is ignored.
    private var generation = 0
    private var index = 0
    /// A job is active: he plays his bursts. Otherwise he rests on his first frame and no timer runs at all.
    private var waiting = false

    /// How long each burst of animation lasts, and how long he rests between bursts.
    private let burstSeconds = 4.0
    private let restSeconds = 60.0

    /// The pictures he cycles through, already sized for the menu bar. Call again when his art changes.
    func use(_ character: CharacterFrames) {
        let smooth = character.isSmooth
        frames = character.idle.map { MenuBarHead.menuBarSized($0, smooth: smooth) }
        interval = max(character.idleInterval, 0.1)
        index = 0
        if item?.isVisible == true { animate() }
    }

    /// `on` is false only while he is out on the screen being played with (`pet`), so he is never in two places.
    /// `waiting`: a job is active. Then he moves in bursts and says "Jobs waiting"; otherwise he sits still.
    func show(_ on: Bool, waiting: Bool) {
        self.waiting = waiting
        if on {
            let item = self.item ?? makeItem()
            item.isVisible = true
            item.button?.toolTip = waiting ? "Jobs waiting" : "Add a job"
            item.button?.setAccessibilityLabel(waiting ? "Consigliere: jobs waiting" : "Consigliere: add a job")
            animate()
        } else {
            item?.isVisible = false
            stopTimers()
        }
    }

    /// Bursts while a job is active; otherwise still on the first frame, with every timer stopped.
    private func animate() {
        if waiting {
            startBursts()
        } else {
            stopTimers()
            index = 0
            showFrame()
        }
    }

    private func makeItem() -> NSStatusItem {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.autosaveName = "consigliere.head"
        item.button?.imageScaling = .scaleProportionallyDown
        item.button?.target = self
        item.button?.action = #selector(clicked)
        // Hear right clicks as well as left ones, so `clicked` can tell them apart.
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        self.item = item
        return item
    }

    @objc private func clicked() {
        let event = NSApp.currentEvent
        // Command-drag is how macOS moves menu bar items, and that drag ends with the same mouse-up as a click.
        // Without this, moving him opened the jobs list every time (Adi, 15 December 2026). So: Command held, or
        // let go somewhere other than on him, means he was being moved, not clicked.
        if event?.modifierFlags.contains(.command) == true { return }
        if let event = event, let button = item?.button, let window = event.window, window == button.window {
            let point = button.convert(event.locationInWindow, from: nil)
            if !button.bounds.contains(point) { return }
        }
        let rightClick = event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true
        guard rightClick, let item = item, let menu = rightClickMenu() else {
            onClick()
            return
        }
        // The usual way to pop a menu from a menu bar item: attach it, click, take it off again, so an
        // ordinary left click keeps opening the jobs list.
        item.menu = menu
        item.button?.performClick(nil)
        item.menu = nil
    }

    /// Plays the idle animation in short bursts: about 4 seconds of it, then he rests on his first frame, and
    /// another burst about once a minute for as long as he is shown.
    ///
    /// Why (14 Dec 2026): changing a menu bar item's picture is not cheap. Each change makes AppKit redraw the
    /// item for every copy of the menu bar (one per screen and Space) and send it to macOS's MenuBarAgent. Doing
    /// that every 0.55 seconds, all day while a job was active, kept Consigliere at about 20% CPU and MenuBarAgent
    /// at another 20% while the Mac sat idle. Smaller pictures would not fix it: the cost is changing the picture
    /// at all. Resting between bursts brings both back to near 0%, and he still moves now and then.
    private func startBursts() {
        stopTimers()
        let generation = self.generation
        playBurst()
        restTimer = Timer.scheduledTimer(withTimeInterval: restSeconds, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self = self, self.generation == generation, self.item?.isVisible == true else { return }
                self.playBurst()
            }
        }
    }

    /// One burst: the frames at their usual speed for about `burstSeconds`, then back to the first frame.
    private func playBurst() {
        frameTimer?.invalidate()
        frameTimer = nil
        index = 0
        showFrame()
        guard frames.count > 1 else { return }
        framesLeft = max(Int((burstSeconds / interval).rounded()), 1)
        let generation = self.generation
        frameTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self = self, self.generation == generation, self.frameTimer != nil else { return }
                self.framesLeft -= 1
                if self.framesLeft <= 0 {
                    // Rest on the first frame until the next burst; only the once-a-minute timer is left running.
                    self.frameTimer?.invalidate()
                    self.frameTimer = nil
                    self.index = 0
                } else {
                    self.index = (self.index + 1) % self.frames.count
                }
                self.showFrame()
            }
        }
    }

    /// Stops both timers. A tick that was already on its way sees the new `generation` and does nothing.
    private func stopTimers() {
        generation &+= 1
        frameTimer?.invalidate()
        frameTimer = nil
        restTimer?.invalidate()
        restTimer = nil
    }

    private func showFrame() {
        guard frames.indices.contains(index), let button = item?.button else { return }
        // Setting the same picture again would still make AppKit redo the menu bar copies, so skip it.
        if button.image !== frames[index] { button.image = frames[index] }
    }

    /// 18 points tall (the height of menu bar icons), drawn with hard pixel edges so the sprite is not blurred
    /// (smoothed instead for an uploaded photo or sticker, which would look jagged otherwise).
    /// Mirrored, so he faces the other way from the notch (Adi, 6 Dec 2026).
    /// The drawing is redone at the screen's own resolution, so it stays sharp on a Retina screen.
    private static func menuBarSized(_ picture: NSImage, smooth: Bool) -> NSImage {
        let height: CGFloat = 18
        let aspect = picture.size.height > 0 ? picture.size.width / picture.size.height : 1
        let size = NSSize(width: min(height * aspect, 24), height: height)
        let image = NSImage(size: size, flipped: false) { rect in
            NSGraphicsContext.current?.imageInterpolation = smooth ? .high : .none
            // Flip left to right: move the origin to the right edge, then draw with the x axis reversed.
            let flip = NSAffineTransform()
            flip.translateX(by: rect.width, yBy: 0)
            flip.scaleX(by: -1, yBy: 1)
            flip.concat()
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
