import AppKit

/// A menu item that runs a closure, so the menu needs no target-action plumbing.
final class MenuAction: NSMenuItem {
    private let run: () -> Void

    init(_ title: String, run: @escaping () -> Void) {
        self.run = run
        super.init(title: title, action: #selector(fire), keyEquivalent: "")
        target = self
    }

    required init(coder: NSCoder) {
        fatalError("not used")
    }

    @objc private func fire() {
        run()
    }
}

/// The menu bar icon's menu. macOS asks for its items just before it opens; they are copied from a freshly
/// built menu each time, so they always match the moment (muted or not, a timer running or not).
final class StatusMenu: NSObject, NSMenuDelegate {
    let menu = NSMenu()
    var build: () -> NSMenu? = { nil }

    override init() {
        super.init()
        menu.delegate = self
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        guard let fresh = build() else { return }
        for item in fresh.items {
            fresh.removeItem(item)
            menu.addItem(item)
        }
    }
}

/// The gear in the menu bar: the same menu as a right-click on the notch, but always there to click.
@MainActor
final class MenuBarIcon {
    private var statusItem: NSStatusItem?
    private let statusMenu = StatusMenu()

    /// `build` makes the menu fresh each time it opens, so "Mute him" and "Cancel the timer" are up to date.
    func show(_ on: Bool, build: @escaping () -> NSMenu?) {
        guard on else {
            if let item = statusItem { NSStatusBar.system.removeStatusItem(item) }
            statusItem = nil
            return
        }
        guard statusItem == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "gearshape", accessibilityDescription: "Consigliere")
        item.button?.toolTip = "Consigliere"
        statusMenu.build = build
        item.menu = statusMenu.menu
        statusItem = item
    }
}
