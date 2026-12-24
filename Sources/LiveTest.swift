import AppKit

/// `--livetest`: the whole running app with a synthetic trigger key and fingers. Keystrokes we'd send
/// to other apps are caught and recorded instead of delivered; volume and brightness are restored.
enum LiveTest {
    static var caught: [String] = []
    static var bad: Int32 = 0
    // Static on purpose: as locals captured by the closure, -O (Swift 6.2) reused their stack slot too early.
    static var before = CGPoint.zero, after = CGPoint.zero

    static func check(_ name: String, _ ok: Bool, _ note: String = "") {
        print(ok ? "ok  " : "FAIL", name, note); if !ok { bad = 1 }
    }
    static func spin(_ s: Double) { RunLoop.main.run(until: Date(timeIntervalSinceNow: s)) }

    static func key(_ code: CGKeyCode, _ down: Bool, _ flags: CGEventFlags, modifier: Bool) {
        let e = CGEvent(keyboardEventSource: CGEventSource(stateID: .hidSystemState), virtualKey: code, keyDown: down)!
        if modifier { e.type = .flagsChanged }
        e.flags = flags
        e.post(tap: .cghidEventTap)
        spin(0.05)
    }
    static func swipe(_ m: Model, _ a: (Double, Double), _ b: (Double, Double), during: (() -> Void)? = nil) {
        for i in 0...30 {
            let t = Double(i) / 30
            m.trackpad.onFrame?([Contact(id: 7, x: a.0 + (b.0 - a.0) * t, y: a.1 + (b.1 - a.1) * t)])
            spin(0.008)
            if i == 15 { during?() }
        }
        m.trackpad.onFrame?([]); spin(0.05)
    }

    static func run(_ m: Model) {
        setvbuf(stdout, nil, _IOLBF, 0)
        m.trackpad.ignoreHardware = true; m.input.ignoreHardware = true
        m.sliders = [.left: .brightness, .right: .volume, .bottom: .scrub]
        m.buttons = [.previous, .playPause, .next, .screenshot, .mute]
        let mask: CGEventMask = 1 << CGEventType.keyDown.rawValue | 1 << CGEventType.keyUp.rawValue | 1 << 14
        guard AXIsProcessTrusted(), m.input.hasTap,
              let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask, callback: { _, type, e, _ in
                  guard e.getIntegerValueField(.eventSourceUserData) == Keys.tag else { return Unmanaged.passUnretained(e) }
                  if type == .keyDown { LiveTest.caught.append("key\(e.getIntegerValueField(.keyboardEventKeycode))") }
                  if type.rawValue == 14, let n = NSEvent(cgEvent: e), n.data1 >> 8 & 0xFF == 0xA { LiveTest.caught.append("media\(n.data1 >> 16)") }
                  return nil
              }, userInfo: nil) else { print("FAIL needs Accessibility"); exit(1) }
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)

        let vol = Volume.get(), mute = Volume.muted, bri = Brightness.get()
        Volume.set(0.3); spin(0.1)

        swipe(m, (0.95, 0.3), (0.95, 0.5)); check("no key: volume untouched", abs((Volume.get() ?? 0) - 0.3) < 0.02)

        key(63, true, .maskSecondaryFn, modifier: true); spin(0.2)
        check("holding fn arms the pad", m.engine.held); check("overlay is showing", m.visible)
        swipe(m, (0.95, 0.3), (0.95, 0.5)) {
            check("touch captured", m.engine.captured)
            before = Input.pointer
            CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: CGPoint(x: before.x + 90, y: before.y + 90), mouseButton: .left)!.post(tap: .cghidEventTap)
            spin(0.03); m.input.holdStill()
            after = Input.pointer
        }
        check("volume went up", (Volume.get() ?? 0) > 0.5, "\(Volume.get() ?? -1)")
        check("pointer stayed put", hypot(after.x - before.x, after.y - before.y) < 2, "\(before) → \(after)")
        let b0 = Brightness.get() ?? 0
        swipe(m, (0.05, 0.5), (0.05, b0 > 0.5 ? 0.4 : 0.6)); spin(0.3)
        check("brightness moved", abs((Brightness.get() ?? 0) - b0) > 0.05, "\(b0) → \(Brightness.get() ?? -1)")
        swipe(m, (0.3, 0.05), (0.6, 0.05)); spin(0.1)
        check("bottom sends right arrows", caught.count >= 4 && caught.allSatisfy { $0 == "key124" }, "\(caught)"); caught = []
        for x in [0.1, 0.3, 0.5, 0.7] { swipe(m, (x, 0.95), (x, 0.95)) }
        spin(0.1); check("top buttons send their keys", caught == ["media18", "media16", "media17", "key21"], "\(caught)"); caught = []
        let m0 = Volume.muted; swipe(m, (0.9, 0.95), (0.9, 0.95)); check("mute toggles", Volume.muted != m0)
        check("still armed after sending keys", m.engine.held)
        key(63, false, [], modifier: true); check("letting go disarms", !m.engine.held && !m.visible)

        if let vol { Volume.set(vol) }; if let mute { Volume.muted = mute }; if let bri { Brightness.set(bri) }
        exit(bad)
    }
}
