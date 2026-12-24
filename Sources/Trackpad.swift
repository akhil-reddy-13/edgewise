import Foundation

struct Contact { var id: Int32; var x: Double; var y: Double }   // normalized, origin bottom-left

/// Raw finger contacts and haptic ticks from the built-in trackpad, through Apple's private
/// MultitouchSupport framework (resolved at run time with dlsym).
final class Trackpad {
    private typealias Ptr = UnsafeMutableRawPointer
    private typealias CreateList = @convention(c) () -> Unmanaged<CFArray>?
    private typealias GetID = @convention(c) (Ptr, UnsafeMutablePointer<UInt64>) -> Int32
    private typealias IsBuiltIn = @convention(c) (Ptr) -> Bool
    private typealias FrameCallback = @convention(c) (UnsafeMutableRawPointer?, UnsafeMutableRawPointer?, Int32, Double, Int32) -> Int32
    private typealias Register = @convention(c) (Ptr, FrameCallback) -> Void
    private typealias Start = @convention(c) (Ptr, Int32) -> Void
    private typealias Stop = @convention(c) (Ptr) -> Void
    private typealias ActuatorCreate = @convention(c) (UInt64) -> Unmanaged<CFTypeRef>?
    private typealias ActuatorOpen = @convention(c) (CFTypeRef) -> Int32
    private typealias Actuate = @convention(c) (CFTypeRef, Int32, UInt32, Float, Float) -> Int32

    private let lib = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_NOW)
    private func sym<T>(_ name: String, _: T.Type) -> T? {
        guard let lib, let p = dlsym(lib, name) else { return nil }
        return unsafeBitCast(p, to: T.self)
    }

    private var list: CFArray?
    private var device: UnsafeMutableRawPointer?
    private var actuator: CFTypeRef?
    private lazy var actuate = sym("MTActuatorActuate", Actuate.self)

    private(set) var running = false
    var hapticsAvailable: Bool { actuator != nil && actuate != nil }
    /// Called on the main queue for every touch frame.
    var onFrame: (([Contact]) -> Void)?
    var ignoreHardware = false            // tests feed onFrame themselves
    fileprivate static weak var shared: Trackpad?

    /// Safe to call again (e.g. after wake) to reattach.
    func start() {
        Trackpad.shared = self
        if let device {
            sym("MTUnregisterContactFrameCallback", Register.self)?(device, Trackpad.callback)
            sym("MTDeviceStop", Stop.self)?(device)
        }
        running = false; device = nil; actuator = nil
        guard let create = sym("MTDeviceCreateList", CreateList.self), let getID = sym("MTDeviceGetDeviceID", GetID.self),
              let register = sym("MTRegisterContactFrameCallback", Register.self), let begin = sym("MTDeviceStart", Start.self),
              let l = create()?.takeRetainedValue() else { return }
        list = l
        let builtIn = sym("MTDeviceIsBuiltIn", IsBuiltIn.self)
        var id: UInt64 = 0
        for i in 0..<CFArrayGetCount(l) {
            guard let raw = CFArrayGetValueAtIndex(l, i) else { continue }
            let dev = UnsafeMutableRawPointer(mutating: raw)
            if device == nil || builtIn?(dev) ?? false { device = dev; _ = getID(dev, &id) }
        }
        guard let device else { return }
        if let make = sym("MTActuatorCreateFromDeviceID", ActuatorCreate.self), let open = sym("MTActuatorOpen", ActuatorOpen.self),
           let ref = make(id)?.takeRetainedValue(), open(ref) == 0 { actuator = ref }
        register(device, Trackpad.callback)
        begin(device, 0)
        running = true
    }

    enum Tick: Int32 { case light = 3, medium = 4, strong = 6 }
    @discardableResult func tick(_ t: Tick) -> Bool {
        guard let actuator, let actuate else { return false }
        return actuate(actuator, t.rawValue, 0, 0, 0) == 0
    }

    /// Contact records are 96 bytes: id @16, state @20 (3…5 = touching), normalized x @32, y @36.
    private static let callback: FrameCallback = { _, data, count, _, _ in
        var out: [Contact] = []
        if let data {
            for i in 0..<Int(max(0, count)) {
                let r = data.advanced(by: i * 96)
                guard (3...5).contains(r.load(fromByteOffset: 20, as: Int32.self)) else { continue }
                out.append(Contact(id: r.load(fromByteOffset: 16, as: Int32.self),
                                   x: Double(r.load(fromByteOffset: 32, as: Float.self)),
                                   y: Double(r.load(fromByteOffset: 36, as: Float.self))))
            }
        }
        DispatchQueue.main.async {
            guard let t = Trackpad.shared, !t.ignoreHardware else { return }
            t.onFrame?(out)
        }
        return 0
    }
}
