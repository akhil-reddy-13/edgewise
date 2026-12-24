import AppKit

let args = CommandLine.arguments
func value(_ flag: String) -> String? { args.firstIndex(of: flag).flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil } }

if args.contains("--selftest") { exit(SelfTest.run()) }
if args.contains("--hardware") { SelfTest.hardware(); exit(0) }
if let p = value("--icon") { MainActor.assumeIsolated { SelfTest.png(IconView(), p, scale: 1) }; exit(0) }
if let p = value("--frames") { MainActor.assumeIsolated { SelfTest.frames(p) }; exit(0) }
if let p = value("--render") { MainActor.assumeIsolated { SelfTest.render(p) }; exit(0) }

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
