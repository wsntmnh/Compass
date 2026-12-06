// CompassDial.swift — rotating compass rose (Canvas) + fixed north marker,
// sharing the same dial with the level bubble in the center.
// The dial rotates by -heading so the current heading is always at the top,
// like the iOS Compass app. Ticks every 1°, medium every 15°, major every 30°,
// degree numbers every 30°, cardinal labels every 45°.
import SwiftUI
import CoreMotion

struct CompassDial: View {
    /// Current heading in degrees (0 = north). Nil while waiting for a fix.
    var heading: Double?
    /// Gravity vector (device coordinates) driving the level bubble.
    var gravity: CMAcceleration
    /// True when the phone is level (< 1° tilt).
    var isLevel: Bool

    // Unwrapped heading: accumulates the (normalized) delta so crossing
    // 0°/360° does not make the dial spin 359° the other way.
    @State private var smoothHeading: Double = 0
    @State private var lastHeading: Double?
    @State private var initialized = false

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            ZStack {
                // dial background turns green when the level bubble is centered
                if isLevel {
                    Circle()
                        .fill(Color.green)
                        .frame(width: size, height: size)
                }
                dialCanvas(size: size, isLevel: isLevel)
                    .rotationEffect(.degrees(-smoothHeading))
                    .animation(.linear(duration: 0.15), value: smoothHeading)
                // fixed top marker (does not rotate)
                VStack(spacing: 0) {
                    Triangle()
                        .fill(isLevel ? Color.white : Color.red)
                        .frame(width: 22, height: 14)
                    Spacer()
                }
                .frame(width: size, height: size)
                // level bubble in the center — shares this dial with the compass
                levelBubble
            }
            .frame(width: size, height: size)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
            .animation(.easeInOut(duration: 0.25), value: isLevel)
        }
        .onChange(of: heading) { _, newHeading in
            guard let newHeading else { return }
            if !initialized {
                smoothHeading = newHeading
                lastHeading = newHeading
                initialized = true
            } else if let last = lastHeading {
                var delta = newHeading - last
                if delta > 180 { delta -= 360 }
                if delta < -180 { delta += 360 }
                smoothHeading += delta
                lastHeading = newHeading
            }
        }
    }

    /// The bubble moves toward the high side (opposite gravity), capped so it
    /// stays inside the center area and clear of the cardinal labels.
    /// Rendered as a 3D ball: radial gradient lit from the top-left plus a
    /// specular highlight, so it reads as a sphere rather than a flat disc.
    private var levelBubble: some View {
        let bubbleR: CGFloat = 22
        let maxOff: CGFloat = 80
        let ox = CGFloat(-gravity.x) * maxOff
        let oy = CGFloat(gravity.y) * maxOff
        return ZStack {
            Circle()
                .stroke(isLevel ? Color.white : Color.primary.opacity(0.4), lineWidth: 1.5)
                .frame(width: bubbleR * 2, height: bubbleR * 2)
            Circle()
                .fill(
                    RadialGradient(
                        gradient: Gradient(stops: [
                            .init(color: .white, location: 0.0),
                            .init(color: Color(white: 0.93), location: 0.35),
                            .init(color: Color(white: 0.78), location: 0.7),
                            .init(color: Color(white: 0.6), location: 1.0),
                        ]),
                        center: UnitPoint(x: 0.35, y: 0.3),
                        startRadius: 2,
                        endRadius: bubbleR + 2
                    )
                )
                .frame(width: bubbleR * 2, height: bubbleR * 2)
                .overlay(
                    Ellipse()
                        .fill(Color.white.opacity(0.95))
                        .frame(width: 12, height: 8)
                        .offset(x: -8, y: -10)
                        .blur(radius: 1)
                )
                .shadow(color: .black.opacity(0.3), radius: 4, y: 3)
                .offset(x: ox, y: oy)
                .animation(.linear(duration: 0.1), value: gravity.x)
                .animation(.linear(duration: 0.1), value: gravity.y)
        }
    }

    private func dialCanvas(size: CGFloat, isLevel: Bool) -> some View {
        Canvas { context, canvasSize in
            let center = CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2)
            let radius = min(canvasSize.width, canvasSize.height) / 2
            let outer = radius - 4

            // outer ring (white on the green level background)
            var ring = Path()
            ring.addEllipse(in: CGRect(x: center.x - outer, y: center.y - outer,
                                       width: outer * 2, height: outer * 2))
            context.stroke(ring, with: .color(isLevel ? .white.opacity(0.7) : .secondary.opacity(0.5)), lineWidth: 1)

            // ticks: every 1°
            for deg in 0..<360 {
                let angle = CGFloat(deg) * .pi / 180
                let isMajor = deg % 30 == 0
                let isMid = deg % 15 == 0
                let len: CGFloat = isMajor ? 20 : (isMid ? 13 : 7)
                let r1 = outer - len
                let r2 = outer
                let p1 = CGPoint(x: center.x + r1 * sin(angle), y: center.y - r1 * cos(angle))
                let p2 = CGPoint(x: center.x + r2 * sin(angle), y: center.y - r2 * cos(angle))
                var path = Path()
                path.move(to: p1)
                path.addLine(to: p2)
                let color: Color = isLevel ? .white : (deg == 0 ? .red : (isMajor ? .primary : .secondary))
                context.stroke(path, with: .color(color), lineWidth: isMajor ? 2 : 1)
            }

            // degree numbers every 30° (skip 0/90/180/270 — cardinals go there)
            for deg in stride(from: 30, through: 330, by: 30) {
                if deg % 90 == 0 { continue }
                let angle = CGFloat(deg) * .pi / 180
                let r = outer - 38
                let pt = CGPoint(x: center.x + r * sin(angle), y: center.y - r * cos(angle))
                let text = Text("\(deg)").font(.system(size: 13, weight: .medium)).foregroundStyle(isLevel ? Color.white : Color.secondary)
                context.draw(text, at: pt, anchor: .center)
            }

            // cardinal labels every 45°: 北 / 东北 / 东 / 东南 / 南 / 西南 / 西 / 西北
            let cardinals = ["北", "东北", "东", "东南", "南", "西南", "西", "西北"]
            for (i, label) in cardinals.enumerated() {
                let deg = i * 45
                let angle = CGFloat(deg) * .pi / 180
                let r = outer - 38
                let pt = CGPoint(x: center.x + r * sin(angle), y: center.y - r * cos(angle))
                let isNorth = deg == 0
                let text = Text(label)
                    .font(.system(size: isNorth ? 22 : 17, weight: .bold))
                    .foregroundStyle(isLevel ? Color.white : (isNorth ? Color.red : Color.primary))
                context.draw(text, at: pt, anchor: .center)
            }
        }
        .frame(width: size, height: size)
    }
}

/// Downward-pointing triangle (the fixed north marker at the top of the dial).
private struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.closeSubpath()
        return p
    }
}
