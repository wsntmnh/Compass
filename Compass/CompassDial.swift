// CompassDial.swift — rotating compass rose (Canvas) + fixed north marker.
// The dial rotates by -heading so the current heading is always at the top,
// like the iOS Compass app. Ticks every 1°, medium every 15°, major every 30°,
// degree numbers every 30°, cardinal labels every 45°.
import SwiftUI

struct CompassDial: View {
    /// Current heading in degrees (0 = north). Nil while waiting for a fix.
    var heading: Double?

    // Unwrapped heading: accumulates the (normalized) delta so crossing
    // 0°/360° does not make the dial spin 359° the other way.
    @State private var smoothHeading: Double = 0
    @State private var lastHeading: Double?
    @State private var initialized = false

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            ZStack {
                dialCanvas(size: size)
                    .rotationEffect(.degrees(-smoothHeading))
                    .animation(.linear(duration: 0.15), value: smoothHeading)
                // fixed top marker (does not rotate)
                VStack(spacing: 0) {
                    Triangle()
                        .fill(Color.red)
                        .frame(width: 22, height: 14)
                    Spacer()
                }
                .frame(width: size, height: size)
                // center readout
                VStack(spacing: 2) {
                    if let h = heading {
                        Text("\(Int(h.rounded()))°")
                            .font(.system(size: 44, weight: .bold, design: .rounded))
                            .monospacedDigit()
                        Text(LocationManager.shortDirectionName(for: h))
                            .font(.title3)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("—°")
                            .font(.system(size: 44, weight: .bold, design: .rounded))
                        Text("等待方向…")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .frame(width: size, height: size)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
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

    private func dialCanvas(size: CGFloat) -> some View {
        Canvas { context, canvasSize in
            let center = CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2)
            let radius = min(canvasSize.width, canvasSize.height) / 2
            let outer = radius - 4

            // outer ring
            var ring = Path()
            ring.addEllipse(in: CGRect(x: center.x - outer, y: center.y - outer,
                                       width: outer * 2, height: outer * 2))
            context.stroke(ring, with: .color(.secondary.opacity(0.5)), lineWidth: 1)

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
                let color: Color = deg == 0 ? .red : (isMajor ? .primary : .secondary)
                context.stroke(path, with: .color(color), lineWidth: isMajor ? 2 : 1)
            }

            // degree numbers every 30° (skip 0/90/180/270 — cardinals go there)
            for deg in stride(from: 30, through: 330, by: 30) {
                if deg % 90 == 0 { continue }
                let angle = CGFloat(deg) * .pi / 180
                let r = outer - 38
                let pt = CGPoint(x: center.x + r * sin(angle), y: center.y - r * cos(angle))
                let text = Text("\(deg)").font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary)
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
                    .foregroundStyle(isNorth ? Color.red : Color.primary)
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
