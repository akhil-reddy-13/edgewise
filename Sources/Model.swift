import AppKit
import SwiftUI

final class Model: ObservableObject, EngineHost {
    let engine = Engine(), input = Input(), trackpad = Trackpad()
    private let store = UserDefaults.standard

    // Settings
    @Published var sliders: [Edge: SliderAction] = [.left: .brightness, .right: .volume, .bottom: .scrub] { didSet { save() } }
    @Published var buttons: [ButtonAction] = [.previous, .playPause, .next, .screenshot, .showDesktop] { didSet { save() } }
    @Published var trigger = Trigger.fn { didSet { input.trigger = trigger; save() } }
    @Published var haptics = false { didSet { save() } }
    @Published var showPad = true { didSet { save() } }
    @Published var paused = false { didSet { if paused { engine.setHeld(false); refresh() } } }

    // Live state for the overlay
    @Published var visible = false
    @Published var zone: Zone?
    @Published var hover: Int?
    @Published var finger: Contact?
    @Published var levels: [Edge: Double] = [:]
    @Published var message: (icon: String, text: String, level: Double?)?
    @Published var flash: Int?
    @Published var trusted = AXIsProcessTrusted()

    private var clearMessage: DispatchWorkItem?

    init(persist: Bool = true) {
        if persist { load() }
        loaded = persist
        engine.host = self
        input.trigger = trigger
    }

    func start() {
        trackpad.onFrame = { [weak self] c in
            guard let self, self.engine.held else { return }
            let was = self.engine.captured
            self.engine.frame(c)
            if self.engine.captured { self.input.holdStill() }
            if was || self.engine.captured { self.refresh() }
        }
        input.onHeld = { [weak self] h in
            guard let self, !self.paused else { return }
            self.engine.setHeld(h)
            if h {
                for e in Edge.allCases { self.levels[e] = self.level(e) }
                // Short delay so fn+arrow and friends don't flash the overlay.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { if self.engine.held { self.visible = true } }
            } else { self.visible = false }
            self.refresh()
        }
        trackpad.start()
        input.start()
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self?.trackpad.start() }
        }
        Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self else { return }
            let t = AXIsProcessTrusted()
            if t != self.trusted { self.trusted = t }
            if t { self.input.installTap() } else if self.input.hasTap { self.input.dropTap() }
        }
    }

    private func refresh() {
        zone = engine.zone; hover = engine.hover; finger = engine.finger
        if engine.captured { visible = true }
    }

    func say(_ icon: String, _ text: String, _ level: Double? = nil) {
        message = (icon, text, level)
        clearMessage?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.message = nil }
        clearMessage = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.1, execute: w)
    }
    private func allowed(_ needs: Bool) -> Bool {
        if needs && !trusted { say("hand.raised.fill", "Needs Accessibility"); return false }
        return true
    }

    // MARK: EngineHost
    func kind(_ e: Edge) -> SliderKind? { sliders[e]?.kind }
    func canCapture() -> Bool { input.ignoreHardware || !CGEventSource.buttonState(.combinedSessionState, button: .left) }
    func level(_ e: Edge) -> Double? {
        switch sliders[e] { case .volume: Volume.get(); case .brightness: Brightness.get(); default: nil }
    }
    func setLevel(_ e: Edge, _ v: Double) {
        guard let a = sliders[e] else { return }
        if a == .volume { Volume.set(v) } else { Brightness.set(v) }
        levels[e] = v
        say(a == .volume && v == 0 ? "speaker.slash.fill" : a.icon, "\(Int((v * 100).rounded()))", v)
    }
    func step(_ e: Edge, _ dir: Int) {
        guard let a = sliders[e], allowed(a.needsPermission) else { return }
        Perform.step(a, dir)
        let words: (String, String) = switch a {
        case .scrub: ("Back", "Forward"); case .tabs: ("Previous tab", "Next tab")
        case .zoom: ("Zoom out", "Zoom in"); default: ("Undo", "Redo")
        }
        say(a.icon, dir > 0 ? words.1 : words.0)
    }
    func press(_ b: Int) {
        let a = buttons[b]
        guard a != .off, allowed(a.needsPermission) else { return }
        Perform.press(a)
        say(a.icon, a == .mute ? (Volume.muted == true ? "Muted" : "Unmuted") : a.title)
        flash = b
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in self?.flash = nil }
    }
    func tick(_ t: Trackpad.Tick) { if haptics { trackpad.tick(t) } }
    func captureBegan() {
        input.freeze()
        if case .slider(let e)? = engine.zone, case .level? = kind(e), engine.value == nil {
            say(sliders[e]!.icon, "Not adjustable here")
        }
    }
    func captureEnded() { input.unfreeze() }

    // MARK: Persistence
    private var loaded = false
    private func save() {
        guard loaded else { return }
        for (e, a) in sliders { store.set(a.rawValue, forKey: "slider.\(e.rawValue)") }
        store.set(buttons.map(\.rawValue), forKey: "buttons")
        store.set(trigger.rawValue, forKey: "trigger")
        store.set(haptics, forKey: "haptics"); store.set(showPad, forKey: "showPad")
    }
    private func load() {
        for e in Edge.allCases { if let s = store.string(forKey: "slider.\(e.rawValue)"), let a = SliderAction(rawValue: s) { sliders[e] = a } }
        if let b = store.stringArray(forKey: "buttons")?.compactMap(ButtonAction.init), b.count == Layout.buttons { buttons = b }
        if let t = store.string(forKey: "trigger").flatMap(Trigger.init) { trigger = t }
        if let h = store.object(forKey: "haptics") as? Bool { haptics = h }
        if let s = store.object(forKey: "showPad") as? Bool { showPad = s }
    }
}
