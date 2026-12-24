import AppKit
import SwiftUI
import Combine

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let model = Model(persist: !CommandLine.arguments.contains("--livetest"))
    private var panel: NSPanel!
    private var status: NSStatusItem!
    private var settings: NSWindow?
    private var bag: Set<AnyCancellable> = []

    func applicationDidFinishLaunching(_ n: Notification) {
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 420, height: 330), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .screenSaver
        panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = false
        panel.ignoresMouseEvents = true; panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.contentView = NSHostingView(rootView: OverlayView(m: model))

        // Keep the panel on screen only while there's something to show.
        model.$visible.combineLatest(model.$message.map { $0 != nil }).map { $0 || $1 }.removeDuplicates()
            .sink { [weak self] on in
                guard let self else { return }
                if on { self.place(); self.panel.orderFrontRegardless() }
                else { DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                    if !self.model.visible && self.model.message == nil { self.panel.orderOut(nil) }
                } }
            }.store(in: &bag)

        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        status.button?.image = NSImage(systemSymbolName: "rectangle.inset.filled", accessibilityDescription: "Edgewise")
        let menu = NSMenu(); menu.delegate = self; status.menu = menu

        model.start()
        if CommandLine.arguments.contains("--livetest") {
            // A timer, not the main queue: the test spins the run loop and the queue must keep draining.
            Timer.scheduledTimer(withTimeInterval: 0.5, repeats: false) { _ in LiveTest.run(self.model) }
            return
        }
        if !model.trusted || !UserDefaults.standard.bool(forKey: "welcomed") {
            UserDefaults.standard.set(true, forKey: "welcomed")
            openSettings()
        }
    }

    // Opening the app again is the way in if the notch hides the menu bar icon.
    func applicationShouldHandleReopen(_ s: NSApplication, hasVisibleWindows: Bool) -> Bool { openSettings(); return false }
    func applicationWillTerminate(_ n: Notification) { CGAssociateMouseAndMouseCursorPosition(1) }

    private func place() {
        let mouse = NSEvent.mouseLocation
        guard let f = (NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main)?.visibleFrame else { return }
        panel.setFrameOrigin(NSPoint(x: f.midX - panel.frame.width / 2, y: f.minY + 10))
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let hint = NSMenuItem(title: "Hold \(model.trigger.title), touch an edge", action: nil, keyEquivalent: ""); menu.addItem(hint)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Settings…", action: #selector(openSettings), keyEquivalent: ",").target = self
        let p = menu.addItem(withTitle: "Pause", action: #selector(togglePause), keyEquivalent: ""); p.target = self; p.state = model.paused ? .on : .off
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Edgewise", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }
    @objc private func togglePause() { model.paused.toggle() }
    @objc private func openSettings() {
        if settings == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(m: model)))
            w.title = "Edgewise"; w.styleMask = [.titled, .closable]; w.isReleasedWhenClosed = false; w.center()
            settings = w
        }
        for e in Edge.allCases { model.levels[e] = model.level(e) }
        NSApp.activate(ignoringOtherApps: true)
        settings?.makeKeyAndOrderFront(nil)
    }
}
