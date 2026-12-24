import AppKit
import CoreAudio

enum SliderAction: String, CaseIterable, Identifiable {
    case volume, brightness, scrub, tabs, zoom, undo, off
    var id: String { rawValue }
    var title: String {
        switch self {
        case .volume: "Volume"; case .brightness: "Brightness"; case .scrub: "Scrub (arrow keys)"
        case .tabs: "Switch tabs"; case .zoom: "Zoom"; case .undo: "Undo / Redo"; case .off: "Off"
        }
    }
    var icon: String {
        switch self {
        case .volume: "speaker.wave.2.fill"; case .brightness: "sun.max.fill"; case .scrub: "arrow.left.and.right"
        case .tabs: "square.on.square"; case .zoom: "plus.magnifyingglass"; case .undo: "arrow.uturn.backward"; case .off: "nosign"
        }
    }
    var kind: SliderKind? {
        switch self {
        case .volume, .brightness: .level
        case .scrub: .steps(0.045); case .tabs: .steps(0.12); case .zoom: .steps(0.1); case .undo: .steps(0.1)
        case .off: nil
        }
    }
    var needsPermission: Bool { if case .steps? = kind { true } else { false } }
}

enum ButtonAction: String, CaseIterable, Identifiable {
    case previous, playPause, next, mute, screenshot, showDesktop, missionControl, spotlight, notes, lock, off
    var id: String { rawValue }
    var title: String {
        switch self {
        case .previous: "Previous"; case .playPause: "Play/Pause"; case .next: "Next"; case .mute: "Mute"
        case .screenshot: "Screenshot"; case .showDesktop: "Desktop"; case .missionControl: "Mission Control"
        case .spotlight: "Spotlight"; case .notes: "Notes"; case .lock: "Lock"; case .off: "Off"
        }
    }
    var icon: String {
        switch self {
        case .previous: "backward.fill"; case .playPause: "playpause.fill"; case .next: "forward.fill"
        case .mute: "speaker.slash.fill"; case .screenshot: "camera.viewfinder"; case .showDesktop: "menubar.dock.rectangle"
        case .missionControl: "rectangle.3.group"; case .spotlight: "magnifyingglass"; case .notes: "note.text"
        case .lock: "lock.fill"; case .off: "nosign"
        }
    }
    var needsPermission: Bool {
        switch self { case .mute, .showDesktop, .missionControl, .notes, .off: false; default: true }
    }
}

enum Volume {
    private static func address(_ sel: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope) -> AudioObjectPropertyAddress {
        .init(mSelector: sel, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
    private static var device: AudioObjectID? {
        var a = address(kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal)
        var d = AudioObjectID(0), n = UInt32(MemoryLayout<AudioObjectID>.size)
        return AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &n, &d) == noErr && d != 0 ? d : nil
    }
    private static let virtualMain = AudioObjectPropertySelector(0x766D_7663)   // 'vmvc'

    static func get() -> Double? {
        guard let device else { return nil }
        var a = address(virtualMain, kAudioDevicePropertyScopeOutput), settable: DarwinBoolean = false
        guard AudioObjectIsPropertySettable(device, &a, &settable) == noErr, settable.boolValue else { return nil }
        var v: Float32 = 0, n = UInt32(4)
        return AudioObjectGetPropertyData(device, &a, 0, nil, &n, &v) == noErr ? Double(v) : nil
    }
    static func set(_ v: Double) {
        guard let device else { return }
        var a = address(virtualMain, kAudioDevicePropertyScopeOutput), f = Float32(v)
        AudioObjectSetPropertyData(device, &a, 0, nil, 4, &f)
        if v > 0, muted == true { muted = false }
    }
    static var muted: Bool? {
        get {
            guard let device else { return nil }
            var a = address(kAudioDevicePropertyMute, kAudioDevicePropertyScopeOutput), m: UInt32 = 0, n = UInt32(4)
            return AudioObjectGetPropertyData(device, &a, 0, nil, &n, &m) == noErr ? m != 0 : nil
        }
        set {
            guard let device, let newValue else { return }
            var a = address(kAudioDevicePropertyMute, kAudioDevicePropertyScopeOutput), m: UInt32 = newValue ? 1 : 0
            AudioObjectSetPropertyData(device, &a, 0, nil, 4, &m)
        }
    }
}

enum Brightness {
    private typealias Get = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
    private typealias Set = @convention(c) (UInt32, Float) -> Int32
    private static let lib = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW)
    private static let getter = dlsym(lib, "DisplayServicesGetBrightness").map { unsafeBitCast($0, to: Get.self) }
    private static let setter = dlsym(lib, "DisplayServicesSetBrightness").map { unsafeBitCast($0, to: Set.self) }
    private static var display: CGDirectDisplayID {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16), n: UInt32 = 0
        CGGetOnlineDisplayList(16, &ids, &n)
        return ids.prefix(Int(n)).first { CGDisplayIsBuiltin($0) != 0 } ?? CGMainDisplayID()
    }
    static func get() -> Double? {
        var v: Float = 0
        return getter?(display, &v) == 0 ? Double(v) : nil
    }
    static func set(_ v: Double) { _ = setter?(display, Float(v)) }
}

enum Keys {
    /// Marks events we post, so our own event tap ignores them.
    static let tag: Int64 = 0x45444745

    static func press(_ code: CGKeyCode, _ flags: CGEventFlags = []) {
        let src = CGEventSource(stateID: .privateState)
        for down in [true, false] {
            guard let e = CGEvent(keyboardEventSource: src, virtualKey: code, keyDown: down) else { return }
            e.flags = flags                      // explicit, so the held trigger key doesn't leak in
            e.setIntegerValueField(.eventSourceUserData, value: tag)
            e.post(tap: .cghidEventTap)
        }
    }
    static func media(_ key: Int) {
        for (state, flags) in [(0xA, 0xA00), (0xB, 0xB00)] {
            let e = NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: .init(rawValue: UInt(flags)),
                                       timestamp: 0, windowNumber: 0, context: nil, subtype: 8,
                                       data1: key << 16 | state << 8, data2: -1)?.cgEvent
            e?.setIntegerValueField(.eventSourceUserData, value: tag)
            e?.post(tap: .cghidEventTap)
        }
    }
}

enum Perform {
    static func step(_ a: SliderAction, _ dir: Int) {
        let fwd = dir > 0
        switch a {
        case .scrub: Keys.press(fwd ? 124 : 123, [.maskSecondaryFn, .maskNumericPad])
        case .tabs: Keys.press(48, fwd ? .maskControl : [.maskControl, .maskShift])
        case .zoom: Keys.press(fwd ? 24 : 27, .maskCommand)
        case .undo: Keys.press(6, fwd ? [.maskCommand, .maskShift] : .maskCommand)
        default: break
        }
    }
    static func press(_ a: ButtonAction) {
        switch a {
        case .previous: Keys.media(18)
        case .playPause: Keys.media(16)
        case .next: Keys.media(17)
        case .mute: Volume.muted = !(Volume.muted ?? false)
        case .screenshot: Keys.press(21, [.maskCommand, .maskShift])
        case .showDesktop: missionControl(["1"])
        case .missionControl: missionControl([])
        case .spotlight: Keys.press(49, .maskCommand)
        case .notes: NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: "/System/Applications/Notes.app"), configuration: .init())
        case .lock: Keys.press(12, [.maskCommand, .maskControl])
        case .off: break
        }
    }
    private static func missionControl(_ args: [String]) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/System/Applications/Mission Control.app/Contents/MacOS/Mission Control")
        p.arguments = args
        try? p.run()
    }
}
