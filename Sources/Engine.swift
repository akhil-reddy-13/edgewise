import Foundation

enum Edge: String, CaseIterable { case left, right, bottom }

enum Zone: Equatable { case slider(Edge), button(Int) }

/// Where the zones sit, in normalized trackpad coordinates (origin bottom-left).
enum Layout {
    static let side = 0.16, top = 0.19, bottom = 0.17, buttons = 3
    static func zone(x: Double, y: Double) -> Zone? {
        if y > 1 - top { return .button(min(buttons - 1, max(0, Int(x * Double(buttons))))) }
        if x < side { return .slider(.left) }
        if x > 1 - side { return .slider(.right) }
        if y < bottom { return .slider(.bottom) }
        return nil
    }
}

enum SliderKind { case level; case steps(Double) }   // steps: finger travel per step

protocol EngineHost: AnyObject {
    func kind(_ e: Edge) -> SliderKind?              // nil = edge is off
    func canCapture() -> Bool
    func level(_ e: Edge) -> Double?
    func setLevel(_ e: Edge, _ v: Double)
    func step(_ e: Edge, _ direction: Int)
    func press(_ button: Int)
    func tick(_ t: Trackpad.Tick)
    func captureBegan()
    func captureEnded()
}

/// Turns "key held + finger frames" into slider moves and button presses.
/// A touch belongs to the zone it *starts* in; touches starting in the middle stay normal.
final class Engine {
    weak var host: EngineHost?
    private(set) var held = false
    private(set) var zone: Zone?          // zone of the captured touch
    private(set) var hover: Int?          // button currently under the finger
    private(set) var finger: Contact?
    private(set) var value: Double?       // level of the active slider
    private var id: Int32?
    private var known: Set<Int32> = []
    private var last = 0.0, acc = 0.0, moving = false
    static let travel = 0.6               // finger travel for 0 → 100 %
    static let deadZone = 0.015

    var captured: Bool { id != nil }

    func setHeld(_ h: Bool) {
        guard h != held else { return }
        held = h
        known = []
        if !h { finish() }
    }

    func frame(_ contacts: [Contact]) {
        guard held else { return }
        if let id {
            if let c = contacts.first(where: { $0.id == id }) { move(c) } else {
                let fire = hover
                finish()
                if let fire { host?.tick(.strong); host?.press(fire) }
            }
        } else if contacts.count == 1, let c = contacts.first, !known.contains(c.id),
                  let z = Layout.zone(x: c.x, y: c.y) { begin(c, z) }
        known = Set(contacts.map(\.id))
    }

    private func begin(_ c: Contact, _ z: Zone) {
        guard let host, host.canCapture() else { return }
        if case .slider(let e) = z {
            guard let k = host.kind(e) else { return }
            if case .level = k { value = host.level(e) }
            last = along(e, c)
        } else if case .button(let b) = z { hover = b }
        id = c.id; zone = z; finger = c; acc = 0; moving = false
        host.captureBegan()
        host.tick(.light)
    }

    private func along(_ e: Edge, _ c: Contact) -> Double { e == .bottom ? c.x : c.y }

    private func move(_ c: Contact) {
        finger = c
        switch zone {
        case .button:
            // Slack below the strip so a sloppy tap still counts; further away cancels.
            var now: Int?
            if c.y > 1 - Layout.top - 0.06, case .button(let b)? = Layout.zone(x: c.x, y: 1) { now = b }
            if now != hover { hover = now; if now != nil { host?.tick(.light) } }
        case .slider(let e):
            guard let host, let k = host.kind(e) else { return }
            let p = along(e, c)
            if !moving {
                guard abs(p - last) > Engine.deadZone else { return }
                moving = true; last = p; return
            }
            let d = p - last
            last = p
            switch k {
            case .level:
                guard let old = value else { return }
                let new = min(1, max(0, old + d / Engine.travel))
                guard new != old else { return }
                value = new
                host.setLevel(e, new)
                if new == 0 || new == 1 { host.tick(.strong) }
                else if Int(new * 16) != Int(old * 16) { host.tick(.light) }
            case .steps(let size):
                acc += d
                while abs(acc) >= size {
                    let dir = acc > 0 ? 1 : -1
                    acc -= Double(dir) * size
                    host.step(e, dir)
                    host.tick(.light)
                }
            }
        case nil: break
        }
    }

    private func finish() {
        guard id != nil else { return }
        id = nil; zone = nil; hover = nil; finger = nil; value = nil
        host?.captureEnded()
    }
}
