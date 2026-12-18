#if arch(x86_64)
import AppKit
import SwiftUI

// MenuBarExtra requires macOS 13. Keep the same SwiftUI panel on Monterey.
@main
@MainActor
final class IntelMenu: NSObject, NSApplicationDelegate {
    private let session = Session()
    private let popover = NSPopover()
    private var item: NSStatusItem!

    static func main() {
        let app = NSApplication.shared
        let delegate = IntelMenu()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        session.updates.start(for: session)
        NSApp.mainMenu = Self.makeMainMenu()
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: Panel.symbolName, accessibilityDescription: "Scribe Bar")
        item.button?.toolTip = "Scribe Bar"
        item.button?.target = self
        item.button?.action = #selector(toggle)
        popover.behavior = .transient
        popover.contentViewController = NSHostingController(rootView: Panel(model: session).fixedSize())
        if !UserDefaults.standard.bool(forKey: "hasShownPanel") {
            toggle()
            UserDefaults.standard.set(true, forKey: "hasShownPanel")
        }
    }

    // The AppKit entry point has no default Edit menu. Nil targets route
    // shortcuts to the current field editor through the responder chain.
    static func makeMainMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(withTitle: "Scribe Bar", action: nil, keyEquivalent: "").submenu = NSMenu(title: "Scribe Bar")
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        menu.addItem(withTitle: "Edit", action: nil, keyEquivalent: "").submenu = edit
        return menu
    }

    @objc private func toggle() {
        if popover.isShown { popover.performClose(nil); return }
        guard let button = item.button else { return }
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !popover.isShown { toggle() }
        return true
    }
}
#endif
