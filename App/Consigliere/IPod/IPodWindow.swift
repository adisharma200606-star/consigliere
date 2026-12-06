import AppKit
import SwiftUI

/// The iPod's own floating window: no title bar, above other windows, dragged by its body, and it remembers
/// where it was left. It takes the keyboard while it is in front (arrows, Enter, Escape, Space) and the trackpad
/// (two-finger scroll turns the wheel). Opening it never pauses or starts anything.
@MainActor
final class IPodWindow {
    let model = IPodModel()

    private var panel: IPodPanel?
    private var monitors: [Any] = []
    private var dragStartOrigin: NSPoint = .zero
    private var dragStartMouse: NSPoint = .zero
    private var scrollAccumulated: CGFloat = 0

    private static let originKey = "consigliere.ipod.origin"

    var isVisible: Bool { panel?.isVisible ?? false }

    init() {
        model.onHide = { [weak self] in self?.hide() }
    }

    func toggle() {
        isVisible ? hide() : show()
    }

    func show() {
        let panel = self.panel ?? makePanel()
        model.reset()
        if !panel.isVisible { panel.setFrameOrigin(startingOrigin(for: panel)) }
        panel.makeKeyAndOrderFront(nil)
        installMonitors()
    }

    /// For testing a build: draws the iPod into a PNG file (needs no screen-recording permission).
    func snapshot(to path: String) {
        guard let view = panel?.contentView, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }

    func hide() {
        panel?.orderOut(nil)
        removeMonitors()
    }

    // MARK: The window

    private func makePanel() -> IPodPanel {
        let size = NSSize(width: IPodView.size.width + 48, height: IPodView.size.height + 48)
        let panel = IPodPanel(contentRect: NSRect(origin: .zero, size: size),
                              styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false            // the view draws its own, shaped like the iPod
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        let view = IPodView(model: model) { [weak self] phase in self?.dragged(phase) }
        let host = NSHostingView(rootView: view)
        host.frame = NSRect(origin: .zero, size: size)
        panel.contentView = host
        self.panel = panel
        return panel
    }

    /// Where it was last left, if that is still on a screen; otherwise the right side of the main screen.
    private func startingOrigin(for panel: NSPanel) -> NSPoint {
        if let saved = UserDefaults.standard.string(forKey: IPodWindow.originKey) {
            let point = NSPointFromString(saved)
            let frame = NSRect(origin: point, size: panel.frame.size)
            if NSScreen.screens.contains(where: { $0.visibleFrame.intersects(frame.insetBy(dx: 60, dy: 60)) }) { return point }
        }
        let screen = (NSScreen.main ?? NSScreen.screens[0]).visibleFrame
        return NSPoint(x: screen.maxX - panel.frame.width - 24, y: screen.midY - panel.frame.height / 2)
    }

    /// Moving the window with the body. Mouse positions are read from the screen, not the view, so the window
    /// moving under the pointer cannot make it jitter.
    private func dragged(_ phase: Bool?) {
        guard let panel = panel else { return }
        switch phase {
        case .some(true):
            dragStartOrigin = panel.frame.origin
            dragStartMouse = NSEvent.mouseLocation
        case .some(false):
            let mouse = NSEvent.mouseLocation
            panel.setFrameOrigin(NSPoint(x: dragStartOrigin.x + mouse.x - dragStartMouse.x,
                                         y: dragStartOrigin.y + mouse.y - dragStartMouse.y))
        case .none:
            UserDefaults.standard.set(NSStringFromPoint(panel.frame.origin), forKey: IPodWindow.originKey)
        }
    }

    // MARK: Keyboard and trackpad

    private func installMonitors() {
        removeMonitors()
        let keys = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self = self, event.window === self.panel else { return event }
            return self.key(event) ? nil : event
        }
        let scroll = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self = self, event.window === self.panel else { return event }
            self.scrolled(event)
            return nil
        }
        monitors = [keys, scroll].compactMap { $0 }
    }

    private func removeMonitors() {
        monitors.forEach { NSEvent.removeMonitor($0) }
        monitors = []
    }

    /// True when the key was the iPod's.
    private func key(_ event: NSEvent) -> Bool {
        switch event.keyCode {
        case 125: model.turn(1)                         // down
        case 126: model.turn(-1)                        // up
        case 36, 76, 124: model.centre()                // return, keypad enter, right
        case 53, 123, 51: model.menu()                  // escape, left, backspace
        case 49: model.playPause()                      // space
        default: return false
        }
        return true
    }

    /// A trackpad gives many small movements, a mouse wheel a few big ones; both become wheel clicks.
    private func scrolled(_ event: NSEvent) {
        let step: CGFloat = event.hasPreciseScrollingDeltas ? 16 : 1
        // Like scrolling a page: macOS has already applied the natural-scrolling setting to the number.
        let delta = -event.scrollingDeltaY
        scrollAccumulated += delta
        while scrollAccumulated >= step { model.turn(1); scrollAccumulated -= step }
        while scrollAccumulated <= -step { model.turn(-1); scrollAccumulated += step }
    }
}

/// A borderless panel that can still take the keyboard.
final class IPodPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}
