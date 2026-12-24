import SwiftUI
import ServiceManagement

extension Edge {
    var color: Color {
        switch self { case .left: Color(red: 1, green: 0.82, blue: 0.2); case .right: Color(red: 0.2, green: 0.85, blue: 0.95)
        case .bottom: Color(red: 0.35, green: 0.95, blue: 0.5) }
    }
}
let topColor = Color(red: 1, green: 0.45, blue: 0.25)

/// The trackpad drawn with its zones, to scale with the real ones.
struct PadView: View {
    @ObservedObject var m: Model
    static let size = CGSize(width: 340, height: 214)

    var body: some View {
        let w = Self.size.width, h = Self.size.height, gap = 4.0
        let side = w * Layout.side, top = h * Layout.top, bottom = h * Layout.bottom
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 16).fill(.black.opacity(0.82))
            HStack(spacing: gap) {
                ForEach(0..<Layout.buttons, id: \.self) { button($0) }
            }.frame(width: w, height: top - gap / 2)
            slider(.left).frame(width: side - gap / 2, height: h - top - gap / 2).offset(y: top + gap / 2)
            slider(.right).frame(width: side - gap / 2, height: h - top - gap / 2).offset(x: w - side + gap / 2, y: top + gap / 2)
            slider(.bottom).frame(width: w - 2 * side - gap, height: bottom - gap / 2).offset(x: side + gap / 2, y: h - bottom + gap / 2)
            if let f = m.finger {
                Circle().fill(.white).frame(width: 20, height: 20)
                    .shadow(color: .white.opacity(0.8), radius: 10)
                    .offset(x: f.x * w - 10, y: (1 - f.y) * h - 10)
            }
        }
        .frame(width: w, height: h)
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 21).fill(.black.opacity(0.55)))
        .overlay(RoundedRectangle(cornerRadius: 21).strokeBorder(.white.opacity(0.14)))
    }

    private func glow(_ color: Color, _ on: Bool, fill: Double) -> some View {
        RoundedRectangle(cornerRadius: 9).fill(color.opacity(fill))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(color.opacity(on ? 1 : 0.55), lineWidth: on ? 2 : 1))
            .shadow(color: color.opacity(on ? 0.9 : 0.25), radius: on ? 12 : 4)
    }

    private func button(_ i: Int) -> some View {
        let a = m.buttons[i], on = m.hover == i || m.flash == i
        return ZStack {
            glow(topColor, on, fill: a == .off ? 0.03 : on ? 0.55 : 0.13)
            if a != .off {
                VStack(spacing: 2) {
                    Image(systemName: a.icon).font(.system(size: 16, weight: .semibold))
                    Text(a.title).font(.system(size: 9, weight: .medium)).lineLimit(1).minimumScaleFactor(0.7)
                }.foregroundStyle(.white).padding(.horizontal, 2)
            }
        }
    }

    private func slider(_ e: Edge) -> some View {
        let a = m.sliders[e] ?? .off, on = m.zone == .slider(e)
        return ZStack {
            glow(e.color, on, fill: a == .off ? 0.03 : on ? 0.25 : 0.1)
            if let v = m.levels[e], case .level? = a.kind {
                GeometryReader { g in
                    let across = e == .bottom
                    RoundedRectangle(cornerRadius: 9).fill(e.color.opacity(on ? 0.85 : 0.4))
                        .frame(width: across ? g.size.width * v : nil, height: across ? nil : g.size.height * v)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: across ? .leading : .bottom)
                }.clipShape(RoundedRectangle(cornerRadius: 9))
            }
            if a != .off {
                Image(systemName: a.icon).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white).shadow(color: .black.opacity(0.6), radius: 2)
            }
        }
    }
}

struct OverlayView: View {
    @ObservedObject var m: Model
    var body: some View {
        VStack(spacing: 12) {
            Spacer(minLength: 0)
            if let msg = m.message {
                HStack(spacing: 12) {
                    Image(systemName: msg.icon).font(.system(size: 15, weight: .semibold)).frame(width: 22)
                    if let l = msg.level {
                        Capsule().fill(.white.opacity(0.2)).frame(width: 170, height: 6)
                            .overlay(alignment: .leading) { Capsule().fill(.white).frame(width: 170 * l, height: 6) }
                    }
                    Text(msg.text).font(.system(size: 14, weight: .semibold)).monospacedDigit().frame(minWidth: 28)
                }
                .foregroundStyle(.white).padding(.horizontal, 18).padding(.vertical, 11)
                .background(Capsule().fill(.black.opacity(0.78))).overlay(Capsule().strokeBorder(.white.opacity(0.14)))
                .transition(.opacity)
            }
            if m.showPad {
                PadView(m: m).opacity(m.visible ? 1 : 0).scaleEffect(m.visible ? 1 : 0.94, anchor: .bottom)
                    .animation(.easeOut(duration: 0.14), value: m.visible)
            }
        }
        .padding(20)
        .frame(width: 420, height: 330)
        .animation(.easeOut(duration: 0.15), value: m.message == nil)
        .environment(\.colorScheme, .dark)
    }
}

struct SettingsView: View {
    @ObservedObject var m: Model
    @State private var login = SMAppService.mainApp.status == .enabled

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if !m.trusted {
                HStack(spacing: 12) {
                    Image(systemName: "hand.raised.fill").font(.title2).foregroundStyle(.orange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Turn on Accessibility").bold()
                        Text("Needed for media keys, scrubbing and screenshots, and to block clicks on the edges. Volume and brightness work without it.")
                            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    Button("Open Settings") { SettingsView.askForAccess() }
                }.padding(12).background(RoundedRectangle(cornerRadius: 10).fill(.orange.opacity(0.12)))
            }
            HStack(spacing: 12) {
                Text("Hold").font(.title3.bold())
                Picker("", selection: $m.trigger) { ForEach(Trigger.allCases) { Text($0.title).tag($0) } }.labelsHidden().frame(width: 120)
                Text("then touch an edge").font(.title3.bold())
            }
            VStack(spacing: 8) {
                HStack(spacing: 6) {
                    ForEach(0..<Layout.buttons, id: \.self) { i in
                        Picker("", selection: $m.buttons[i]) {
                            ForEach(ButtonAction.allCases) { Label($0.title, systemImage: $0.icon).tag($0) }
                        }.labelsHidden()
                    }
                }
                HStack(spacing: 10) { pick(.left); PadView(m: m); pick(.right) }
                pick(.bottom)
            }
            HStack(spacing: 20) {
                Toggle("Show pad on screen", isOn: $m.showPad)
                Toggle("Haptic ticks", isOn: $m.haptics)
                Toggle("Open at login", isOn: $login).onChange(of: login) { _, on in
                    do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } }
                    catch { login = SMAppService.mainApp.status == .enabled }
                }
            }
        }.padding(22).frame(width: 700)
    }
    private func pick(_ e: Edge) -> some View {
        Picker("", selection: Binding(get: { m.sliders[e] ?? .off }, set: { m.sliders[e] = $0; m.levels[e] = m.level(e) })) {
            ForEach(SliderAction.allCases) { Label($0.title, systemImage: $0.icon).tag($0) }
        }.labelsHidden().frame(width: 140)
    }
    static func askForAccess() {
        _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }
}

struct IconView: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 185).fill(LinearGradient(colors: [Color(white: 0.17), Color(white: 0.04)], startPoint: .top, endPoint: .bottom))
            ZStack {
                bar(topColor, 560, 84).offset(y: -178)
                bar(Edge.left.color, 84, 330).offset(x: -238, y: 50)
                bar(Edge.right.color, 84, 330).offset(x: 238, y: 50)
                bar(Edge.bottom.color, 350, 84).offset(y: 173)
            }
        }.frame(width: 824, height: 824).padding(100)
    }
    private func bar(_ c: Color, _ w: CGFloat, _ h: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 32).fill(c).frame(width: w, height: h).shadow(color: c.opacity(0.8), radius: 36)
    }
}
