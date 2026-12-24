import AppKit
import SwiftUI

/// `--selftest`: fake fingers through the gesture engine, no system side effects.
final class FakeHost: EngineHost {
    var lv = 0.5, steps = 0, pressed: [Int] = [], begun = 0, ended = 0
    func kind(_ e: Edge) -> SliderKind? { e == .bottom ? .steps(0.05) : e == .right ? .level : nil }
    func canCapture() -> Bool { true }
    func level(_ e: Edge) -> Double? { lv }
    func setLevel(_ e: Edge, _ v: Double) { lv = v }
    func step(_ e: Edge, _ d: Int) { steps += d }
    func press(_ b: Int) { pressed.append(b) }
    func tick(_ t: Trackpad.Tick) {}
    func captureBegan() { begun += 1 }
    func captureEnded() { ended += 1 }
}

enum SelfTest {
    static func run() -> Int32 {
        var bad: Int32 = 0
        func check(_ name: String, _ ok: Bool) { print(ok ? "ok  " : "FAIL", name); if !ok { bad = 1 } }
        func make() -> (Engine, FakeHost) { let e = Engine(), h = FakeHost(); e.host = h; return (e, h) }
        func swipe(_ e: Engine, _ a: (Double, Double), _ b: (Double, Double), lift: Bool = true) {
            for i in 0...50 { let t = Double(i) / 50; e.frame([Contact(id: 1, x: a.0 + (b.0 - a.0) * t, y: a.1 + (b.1 - a.1) * t)]) }
            if lift { e.frame([]) }
        }
        do { let (e, h) = make(); swipe(e, (0.95, 0.3), (0.95, 0.6)); check("nothing happens without the key", h.lv == 0.5 && h.begun == 0) }
        do { let (e, h) = make(); e.setHeld(true); swipe(e, (0.95, 0.3), (0.95, 0.5)); check("right edge up raises level", h.lv > 0.75 && h.lv < 0.85)
            swipe(e, (0.95, 0.1), (0.95, 0.8)); check("clamps at 1", h.lv == 1)
            swipe(e, (0.95, 0.7), (0.95, 0.1)); check("comes back down", h.lv < 0.1); check("captures balance", h.begun == h.ended && h.begun == 3) }
        do { let (e, h) = make(); e.setHeld(true); swipe(e, (0.95, 0.3), (0.95, 0.3)); check("resting a finger doesn't jump the level", h.lv == 0.5) }
        do { let (e, h) = make(); e.setHeld(true); swipe(e, (0.5, 0.5), (0.95, 0.5)); check("touch starting in the middle is left alone", h.begun == 0) }
        do { let (e, h) = make(); e.setHeld(true); swipe(e, (0.05, 0.3), (0.05, 0.6)); check("an edge set to Off is left alone", h.begun == 0) }
        do { let (e, h) = make(); e.setHeld(true); swipe(e, (0.2, 0.05), (0.7, 0.05)); check("bottom steps forward", (8...10).contains(h.steps))
            swipe(e, (0.7, 0.05), (0.2, 0.05)); check("and back", h.steps == 0) }
        do { let (e, h) = make(); e.setHeld(true)
            for x in [0.02, 0.32, 0.35, 0.65, 0.68, 0.98] { swipe(e, (x, 0.95), (x, 0.95)) }
            check("three top buttons fill the strip", h.pressed == [0, 0, 1, 1, 2, 2])
            swipe(e, (0.5, 0.95), (0.5, 0.4)); check("sliding off a button cancels", h.pressed.count == 6)
            swipe(e, (0.5, 0.95), (0.5, 0.95), lift: false); e.setHeld(false); check("letting go of the key cancels", h.pressed.count == 6 && h.begun == h.ended) }
        return bad
    }

    /// `--hardware`: reads and nudges the real volume/brightness, then puts them back.
    static func hardware() {
        print("accessibility:", AXIsProcessTrusted())
        if let v = Volume.get() { let t = v > 0.5 ? v - 0.1 : v + 0.1; let mu = Volume.muted; Volume.set(t); usleep(150_000)
            print("volume \(v) → asked \(t), got \(Volume.get() ?? -1), mute \(String(describing: mu))"); Volume.set(v); if let mu { Volume.muted = mu } } else { print("volume: not adjustable") }
        if let b = Brightness.get() { let t = b > 0.5 ? b - 0.1 : b + 0.1; Brightness.set(t); usleep(300_000)
            print("brightness \(b) → asked \(t), got \(Brightness.get() ?? -1)"); Brightness.set(b) } else { print("brightness: not adjustable") }
        let tp = Trackpad(); tp.start()
        print("touch:", tp.running, "haptics:", tp.hapticsAvailable, "tick:", tp.tick(.light))
    }

    @MainActor static func png(_ v: some View, _ path: String, scale: CGFloat = 2) {
        let r = ImageRenderer(content: v); r.scale = scale
        guard let c = r.cgImage, let d = NSBitmapImageRep(cgImage: c).representation(using: .png, properties: [:]) else { return }
        try? d.write(to: URL(fileURLWithPath: path))
    }
    @MainActor static func render(_ path: String) {
        let m = Model(persist: false)
        m.levels = [.left: 0.6, .right: 0.77]; m.visible = true; m.zone = .slider(.right)
        m.finger = Contact(id: 1, x: 0.945, y: 0.62); m.message = ("speaker.wave.2.fill", "77", 0.77)
        png(OverlayView(m: m).background(Color(red: 0.25, green: 0.2, blue: 0.45)), path)
    }
}
