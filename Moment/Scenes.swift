import SwiftUI

extension CountdownEvent {
    func intensity(at now: Date) -> Double {
        if countsUp { return 0.62 }
        let seconds = max(0, nextOccurrence(after: now).timeIntervalSince(now))
        // A slow shift over the whole wait with a second, faster change in the final hour.
        return 0.22 + 0.4 * progress(at: now) + 0.38 * exp(-seconds / 1800)
    }
}

/// Draw from elapsed time so a delayed frame never changes the speed of a scene.
struct SceneBackdrop: View {
    let scene: SceneStyle
    let intensity: Double
    var animated = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase

    var body: some View {
        let moving = animated && !reduceMotion && phase == .active && scene != .classic
        Group {
            if moving {
                TimelineView(.animation(minimumInterval: ProcessInfo.processInfo.isLowPowerModeEnabled ? 0.12 : 1 / 24.0)) { frame in
                    canvas(at: frame.date.timeIntervalSinceReferenceDate)
                }
            } else {
                canvas(at: 4.0)
            }
        }
        .clipped().allowsHitTesting(false).accessibilityHidden(true)
    }

    private func canvas(at time: Double) -> some View {
        Canvas(opaque: true) { context, size in
            guard size.width > 0, size.height > 0 else { return }
            let painter = ScenePainter(width: size.width, height: size.height, time: time, strength: intensity)
            painter.draw(scene, in: &context)
        }
    }
}

private struct ScenePainter {
    let width: CGFloat
    let height: CGFloat
    let time: Double
    let strength: Double
    private var horizon: CGFloat { height * 0.72 }
    private var scale: CGFloat { min(width, height * 1.16) }
    private var bounds: CGRect { CGRect(x: 0, y: 0, width: width, height: height) }

    private func unit(_ x: Double) -> Double { x - floor(x) }
    private func seed(_ i: Int) -> Double { unit(sin(Double(i) * 127.1 + 41.53) * 43758.5453) }

    func draw(_ style: SceneStyle, in g: inout GraphicsContext) {
        let colors: [Color]
        switch style {
        case .classic: colors = [Palette.night, Palette.night]
        case .stars: colors = [Color(hex: 0x060b25), Color(hex: 0x1c2662), Color(hex: 0x865b92), Color(hex: 0x101947)]
        case .aurora: colors = [Color(hex: 0x050f2a), Color(hex: 0x0d334b), Color(hex: 0x237173), Color(hex: 0x081630)]
        case .rain: colors = [Color(hex: 0x101a34), Color(hex: 0x263a59), Color(hex: 0x895a72), Color(hex: 0x081122)]
        case .neon: colors = [Color(hex: 0x10082d), Color(hex: 0x352576), Color(hex: 0xbb3796), Color(hex: 0x0d0a31)]
        case .sunset: colors = [Color(hex: 0x130d41), Color(hex: 0x693987), Color(hex: 0xf24d89), Color(hex: 0xff985b)]
        }
        g.fill(Path(bounds), with: .linearGradient(Gradient(colors: colors), startPoint: .zero,
                                                   endPoint: CGPoint(x: 0, y: horizon)))
        switch style {
        case .classic: return
        case .stars:
            glow(&g, at: CGPoint(x: width * 0.3, y: height * 0.52), radius: scale * 0.55,
                 color: .indigo.opacity(0.65))
            stars(&g, count: 126)
            let phase = unit(time / 12)
            if phase < 0.12 {
                let x = width * (0.82 - 5 * phase)
                let y = height * (0.07 + 2.45 * phase)
                let tail = CGPoint(x: x + scale * 0.22, y: y - scale * 0.11)
                let head = CGPoint(x: x, y: y)
                var streak = Path()
                streak.move(to: tail)
                streak.addLine(to: head)
                let color = Color.white.opacity(sin(phase / 0.12 * .pi))
                g.stroke(streak, with: .linearGradient(Gradient(colors: [.clear, color]),
                                                      startPoint: tail, endPoint: head), lineWidth: 1.5)
            }
            mountains(&g)
        case .aurora:
            stars(&g, count: 78)
            ribbons(&g)
            mountains(&g)
        case .rain: rain(&g)
        case .neon:
            stars(&g, count: 52)
            sun(&g, x: width * 0.65, striped: true)
            grid(&g)
        case .sunset:
            stars(&g, count: 44)
            sun(&g, x: width * 0.67, striped: false)
            clouds(&g)
            sea(&g)
            palm(&g, right: false)
            palm(&g, right: true)
        }
    }

    private func glow(_ g: inout GraphicsContext, at point: CGPoint, radius: CGFloat, color: Color) {
        g.fill(Path(bounds), with: .radialGradient(Gradient(colors: [color, color.opacity(0)]),
                                                  center: point, startRadius: 0, endRadius: radius))
    }

    private func stars(_ g: inout GraphicsContext, count: Int) {
        for i in 0..<count {
            let x = unit(seed(i) + time * 0.0012) * width
            let y = seed(i + 232) * horizon
            let r = seed(i + 52) * 1.15 + 0.35
            let alpha = 0.45 + 0.35 * sin(time * 1.4 + Double(i) * 34)
            g.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r)), with: .color(.white.opacity(alpha)))
        }
    }

    private func mountains(_ g: inout GraphicsContext) {
        for layer in 0..<3 {
            var ridge = Path()
            ridge.move(to: CGPoint(x: 0, y: height))
            for i in 0...32 {
                let x = CGFloat(i) / 32
                let z = sin(x * 13 + Double(layer) * 2.4) * 0.06 + seed(i + 51 * layer) * 0.08
                ridge.addLine(to: CGPoint(x: width * x, y: height * (0.72 + CGFloat(layer) * 0.085 - z)))
            }
            ridge.addLine(to: CGPoint(x: width, y: height))
            ridge.closeSubpath()
            g.fill(ridge, with: .color(Color(hex: 0x060e21).opacity(0.52 + Double(layer) * 0.22)))
        }
    }

    private func ribbons(_ g: inout GraphicsContext) {
        for layer in 0...1 {
            let hue = layer == 0 ? Color(hex: 0x8e6cff) : Color(hex: 0x3bffbe)
            let shift = time * 0.32 + Double(layer) * 2.6
            for line in 0..<19 {
                let t = Double(line) / 19
                var ribbon = Path()
                for step in 0...44 {
                    let x = CGFloat(step) / 44
                    let a = sin(shift + x * 6.7 + t * 1.1) * 0.11
                    let b = cos(shift * 1.63 - x * 10.1) * 0.05
                    let y = height * (0.23 + Double(layer) * 0.15 + a + b - t * 0.23)
                    let p = CGPoint(x: width * x, y: y)
                    if step == 0 { ribbon.move(to: p) } else { ribbon.addLine(to: p) }
                }
                let opacity = (1 - t) * (0.16 + 0.1 * strength)
                g.stroke(ribbon, with: .color(hue.opacity(opacity)),
                         style: StrokeStyle(lineWidth: height * (0.024 + t * 0.05), lineJoin: .round))
            }
        }
    }

    private func rain(_ g: inout GraphicsContext) {
        for i in 0..<24 {
            let point = CGPoint(x: width * seed(i), y: height * (0.48 + 0.55 * seed(i + 30)))
            let color: Color = i.isMultiple(of: 3) ? .orange : (i.isMultiple(of: 2) ? .cyan : .pink)
            glow(&g, at: point, radius: scale * (0.025 + seed(i + 71) * 0.13),
                 color: color.opacity(0.26 + 0.12 * sin(time + Double(i))))
        }
        for i in 0..<105 {
            let speed = seed(i + 80)
            let y = unit(seed(i) + time * (0.29 + speed * 0.63)) * (height + 45)
            let x = width * seed(i + 330) + (height * 0.5 - y) * 0.08
            let length = 6 + speed * 33
            var drop = Path()
            drop.move(to: CGPoint(x: x, y: y))
            drop.addLine(to: CGPoint(x: x + length * 0.08, y: y - length))
            g.stroke(drop, with: .color(.white.opacity(0.1 + speed * 0.24)), lineWidth: 0.45 + speed * 0.7)
        }
    }

    private func sun(_ g: inout GraphicsContext, x: CGFloat, striped: Bool) {
        let r = scale * (0.155 + 0.055 * strength)
        let point = CGPoint(x: x, y: horizon - r * (0.5 + 0.6 * strength))
        glow(&g, at: point, radius: r * 2.6, color: Color.orange.opacity(0.4 + strength * 0.35))
        let disc = CGRect(x: x - r, y: point.y - r, width: 2 * r, height: 2 * r)
        var clipped = g
        clipped.clip(to: Path(ellipseIn: disc))
        if striped {
            var bars = Path()
            for i in 0..<13 {
                let dy = CGFloat(i) * disc.height / 13
                bars.addRect(CGRect(x: disc.minX, y: disc.minY + dy, width: disc.width,
                                    height: disc.height / 13 * (1 - 0.05 * CGFloat(i))))
            }
            clipped.clip(to: bars)
        }
        clipped.fill(Path(disc), with: .linearGradient(Gradient(colors: [Color(hex: 0xfff4a1), Color(hex: 0xff527b)]),
                                                      startPoint: CGPoint(x: x, y: disc.minY),
                                                      endPoint: CGPoint(x: x, y: disc.maxY)))
    }

    private func clouds(_ g: inout GraphicsContext) {
        for i in 0..<11 {
            let phase = unit(time * (0.006 + seed(i) * 0.007) + seed(i + 2))
            let x = (1.7 * phase - 0.35) * width
            let y = height * (0.20 + 0.46 * seed(i + 94))
            let w = width * (0.13 + 0.33 * seed(i + 65))
            let h = height * (0.01 + seed(i + 73) * 0.022)
            var cloud = Path()
            cloud.move(to: CGPoint(x: x - w / 2, y: y))
            cloud.addCurve(to: CGPoint(x: x + w / 2, y: y + h),
                           control1: CGPoint(x: x, y: y + h), control2: CGPoint(x: x - w * 0.1, y: y - h * 2))
            cloud.closeSubpath()
            g.fill(cloud, with: .color(.pink.opacity(0.27)))
            g.stroke(cloud, with: .color(.orange.opacity(0.36)), lineWidth: 0.6)
        }
    }

    private func sea(_ g: inout GraphicsContext) {
        let water = CGRect(x: 0, y: horizon, width: width, height: height - horizon)
        g.fill(Path(water), with: .linearGradient(Gradient(colors: [Color(hex: 0x8e3279), Color(hex: 0x260d42)]),
                                                 startPoint: CGPoint(x: 0, y: horizon), endPoint: CGPoint(x: 0, y: height)))
        for i in 0..<70 {
            let depth = seed(i + 70)
            let y = horizon + depth * water.height
            let center = 0.67 + 0.03 * sin(time * 2 + Double(i)) + (seed(i) - 0.5) * (0.34 + 0.42 * depth)
            let w = scale * (0.02 + seed(i + 20) * 0.14)
            let streak = CGRect(x: center * width - w / 2, y: y, width: w, height: 0.8 + depth)
            g.fill(Path(ellipseIn: streak), with: .color(.orange.opacity((1 - depth) * 0.63)))
        }
    }

    private func palm(_ g: inout GraphicsContext, right: Bool) {
        var local = g
        if right { local.translateBy(x: width, y: 0); local.scaleBy(x: -1, y: 1) }
        let size = scale * (right ? 0.54 : 0.78)
        let sway = sin(time * 0.74) * size * 0.012
        let cx = width * (right ? 0.065 : 0.1) + sway
        let cy = horizon - size * (right ? 0.31 : 0.42)
        let silhouette = Color(hex: 0x130f2c)
        var trunk = Path()
        trunk.move(to: CGPoint(x: -size * 0.12, y: height))
        trunk.addQuadCurve(to: CGPoint(x: cx, y: cy), control: CGPoint(x: cx * 0.25, y: cy + size * 0.12))
        trunk.addQuadCurve(to: CGPoint(x: size * 0.02, y: height), control: CGPoint(x: cx * 0.4, y: cy + size * 0.15))
        trunk.closeSubpath()
        local.fill(trunk, with: .color(silhouette))
        local.translateBy(x: cx, y: cy)
        for i in 0..<10 {
            var leaf = local
            let angle = -175 + Double(i) * 21.3 + sin(time * 0.94 + Double(i)) * 2.8
            leaf.rotate(by: .degrees(angle))
            let length = size * (0.21 + 0.19 * seed(i + 12))
            let bend = length * 0.25
            var frond = Path()
            frond.move(to: .zero)
            frond.addQuadCurve(to: CGPoint(x: length, y: bend),
                               control: CGPoint(x: length * 0.56, y: -bend * 1.28))
            for j in (0...18).reversed() {
                let t = CGFloat(j) / 19
                let y = bend * (3 * t * t - 2 * t)
                frond.addLine(to: CGPoint(x: length * t + length * 0.05, y: y + sin(t * .pi) * bend * 0.7))
                frond.addLine(to: CGPoint(x: length * t, y: y + sin(t * .pi) * bend * 0.18))
            }
            frond.closeSubpath()
            leaf.fill(frond, with: .color(silhouette))
        }
    }

    private func grid(_ g: inout GraphicsContext) {
        g.fill(Path(CGRect(x: 0, y: horizon, width: width, height: height - horizon)),
               with: .color(Color(hex: 0x120930)))
        var lines = Path()
        for i in -12...12 {
            lines.move(to: CGPoint(x: width * 0.5, y: horizon))
            lines.addLine(to: CGPoint(x: width * (0.5 + CGFloat(i) * 0.15), y: height))
        }
        for i in 0...10 {
            let t = (Double(i) + unit(time * 0.55)) / 11
            let y = horizon + t * t * (height - horizon)
            lines.move(to: CGPoint(x: 0, y: y))
            lines.addLine(to: CGPoint(x: width, y: y))
        }
        g.stroke(lines, with: .color(.cyan.opacity(0.48)), lineWidth: 1)
    }
}

private extension Color {
    init(hex: Int) {
        self.init(red: Double((hex >> 16) & 255) / 255, green: Double((hex >> 8) & 255) / 255,
                  blue: Double(hex & 255) / 255)
    }
}
