import AppKit
import Carbon   // IsSecureEventInputEnabled

enum Trigger: String, CaseIterable, Identifiable {
    case fn, rightCommand, rightOption
    var id: String { rawValue }
    var title: String { switch self { case .fn: "fn / 🌐"; case .rightCommand: "Right ⌘"; case .rightOption: "Right ⌥" } }
    var code: CGKeyCode { switch self { case .fn: 63; case .rightCommand: 54; case .rightOption: 61 } }
    /// Device-specific flag bit, so left and right modifiers are told apart.
    var mask: UInt64 { switch self { case .fn: CGEventFlags.maskSecondaryFn.rawValue; case .rightCommand: 0x10; case .rightOption: 0x40 } }
}

/// Watches the trigger key and, while a touch is captured, keeps the pointer still.
/// The event tap needs Accessibility. Without it, key state is polled and the pointer is warped back.
final class Input {
    /// Pointer position in global top-left coordinates.
    static var pointer: CGPoint {
        let p = NSEvent.mouseLocation
        return CGPoint(x: p.x, y: CGDisplayBounds(CGMainDisplayID()).height - p.y)
    }

    var trigger = Trigger.fn
    var onHeld: ((Bool) -> Void)?
    private var held = false
    private var spoiled = false          // another key was pressed: it's a shortcut, not us
    private var tap: CFMachPort?
    private var timer: Timer?
    private var frozenAt: CGPoint?
    private var quietUntil = 0.0         // swallow the tap-to-click that follows an edge tap
    private var swallowedDown = false

    var ignoreHardware = false           // tests: only react to events posted by this process
    var hasTap: Bool { tap != nil }

    func start() {
        installTap()
        timer = Timer(timeInterval: 1.0 / 40, repeats: true) { [weak self] _ in self?.poll() }
        RunLoop.main.add(timer!, forMode: .common)
    }

    func installTap() {
        guard tap == nil, AXIsProcessTrusted() else { return }
        let types: [CGEventType] = [.flagsChanged, .keyDown, .mouseMoved, .leftMouseDown, .leftMouseUp, .leftMouseDragged,
                                    .rightMouseDown, .rightMouseUp, .rightMouseDragged, .scrollWheel]
        let mask = types.reduce(CGEventMask(0)) { $0 | 1 << $1.rawValue }
        guard let t = CGEvent.tapCreate(tap: .cghidEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask,
                                        callback: { _, type, event, me in
            Unmanaged<Input>.fromOpaque(me!).takeUnretainedValue().handle(type, event) ? Unmanaged.passUnretained(event) : nil
        }, userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return }
        tap = t
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, t, 0), .commonModes)
    }

    /// Permission was revoked while running.
    func dropTap() { if let tap { CFMachPortInvalidate(tap) }; tap = nil }

    private func poll() {
        // The tap is the source of truth: posting a keystroke resets the polled fn state while fn is still down.
        // Polling is for running without permission, and for secure input (password fields), which hides keys from taps.
        if tap != nil && !IsSecureEventInputEnabled() { return }
        let down = CGEventSource.keyState(.hidSystemState, key: trigger.code)
        if !down { spoiled = false }
        if held && !down { trace("poll says key is up") }
        setHeld(down && !spoiled)
    }
    private func trace(_ s: String) { if CommandLine.arguments.contains("--livetest") { print("     trace:", s) } }

    private func setHeld(_ h: Bool) {
        guard h != held else { return }
        held = h
        onHeld?(h)
    }

    func freeze() {
        frozenAt = Input.pointer
        CGAssociateMouseAndMouseCursorPosition(0)
    }
    func holdStill() {
        guard let p = frozenAt else { return }
        let now = Input.pointer
        guard hypot(now.x - p.x, now.y - p.y) > 1 else { return }
        CGWarpMouseCursorPosition(p)
    }
    func unfreeze() {
        holdStill()
        frozenAt = nil
        quietUntil = CACurrentMediaTime() + 0.3
        CGAssociateMouseAndMouseCursorPosition(1)
    }

    /// Returns false to swallow the event.
    private func handle(_ type: CGEventType, _ e: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return true
        }
        if e.getIntegerValueField(.eventSourceUserData) == Keys.tag { return true }
        if ignoreHardware, type != .mouseMoved, e.getIntegerValueField(.eventSourceUnixProcessID) != Int64(getpid()) { return true }
        switch type {
        case .flagsChanged:
            let down = e.flags.rawValue & trigger.mask != 0
            if e.getIntegerValueField(.keyboardEventKeycode) == Int64(trigger.code) {
                if !down { spoiled = false }
                setHeld(down && !spoiled)
            } else if held { trace("flagsChanged \(e.getIntegerValueField(.keyboardEventKeycode)) flags \(e.flags.rawValue) pid \(e.getIntegerValueField(.eventSourceUnixProcessID))"); spoiled = true; setHeld(false) }
            return true
        case .keyDown:
            if held { trace("keyDown \(e.getIntegerValueField(.keyboardEventKeycode)) pid \(e.getIntegerValueField(.eventSourceUnixProcessID))"); spoiled = true; setHeld(false) }
            return true
        case .leftMouseDown, .rightMouseDown:
            if frozenAt != nil || CACurrentMediaTime() < quietUntil { swallowedDown = true; return false }
            return true
        case .leftMouseUp, .rightMouseUp:
            if swallowedDown { swallowedDown = false; return false }
            return true
        case .leftMouseDragged, .rightMouseDragged:
            return !(swallowedDown || frozenAt != nil)
        default:
            return frozenAt == nil
        }
    }
}
