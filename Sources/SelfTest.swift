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
        do { let (e, h) = make(); e.setHeld(true); swipe(e, (0.85, 0.3), (0.85, 0.5)); check("side edges are forgiving", h.lv > 0.75)
            swipe(e, (0.82, 0.3), (0.82, 0.5)); check("but the middle is still the middle", h.begun == 1) }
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
    /// `--frames <dir>`: the README animation, 20 fps, drawn with the app's real overlay.
    @MainActor static func frames(_ dir: String) {
        let m = Model(persist: false)
        m.levels = [.left: 0.55, .right: 0.4]; m.visible = true
        var n = 0
        func shot() {
            png(OverlayView(m: m).background(LinearGradient(colors: [Color(red: 0.16, green: 0.13, blue: 0.34), Color(red: 0.42, green: 0.25, blue: 0.5)], startPoint: .top, endPoint: .bottom)),
                String(format: "%@/f%03d.png", dir, n)); n += 1
        }
        func rest(_ k: Int) { m.zone = nil; m.hover = nil; m.finger = nil; m.message = nil; for _ in 0..<k { shot() } }
        func ease(_ i: Int, _ k: Int) -> Double { let t = Double(i) / Double(k); return t * t * (3 - 2 * t) }
        func slide(_ e: Edge, _ icon: String, _ from: Double, _ to: Double) {
            let k = 24
            for i in 0...k {
                let v = from + (to - from) * ease(i, k)
                m.zone = .slider(e); m.levels[e] = v; m.message = (icon, "\(Int((v * 100).rounded()))", v)
                m.finger = Contact(id: 1, x: e == .left ? 0.08 : 0.92, y: 0.18 + (v - 0.2) * Engine.travel); shot()
            }
        }
        rest(8)
        slide(.right, "speaker.wave.2.fill", 0.4, 0.85); rest(6)
        slide(.left, "sun.max.fill", 0.55, 0.9); rest(6)
        for i in 0...24 {
            m.zone = .slider(.bottom); m.finger = Contact(id: 1, x: 0.25 + 0.5 * ease(i, 24), y: 0.085)
            m.message = ("arrow.left.and.right", "Forward", nil); shot()
        }
        rest(6)
        for (b, a) in [(1, ButtonAction.playPause), (2, .next)] {
            m.zone = .button(b); m.hover = b; m.finger = Contact(id: 1, x: (Double(b) + 0.5) / 3, y: 0.905); for _ in 0..<6 { shot() }
            m.finger = nil; m.message = (a.icon, a.title, nil); for _ in 0..<12 { shot() }
            rest(4)
        }
    }
    @MainActor static func render(_ path: String) {
        let m = Model(persist: false)
        m.levels = [.left: 0.6, .right: 0.77]; m.visible = true; m.zone = .slider(.right)
        m.finger = Contact(id: 1, x: 0.92, y: 0.62); m.message = ("speaker.wave.2.fill", "77", 0.77)
        png(OverlayView(m: m).background(Color(red: 0.25, green: 0.2, blue: 0.45)), path)
    }
}
