// LevelView.swift — bubble level （水平仪）, like the iOS system Compass app.
// The bubble moves toward the high side (opposite the gravity vector);
// the screen turns green and shows 0° when the phone is level.
import SwiftUI

struct LevelView: View {
    @ObservedObject var level: LevelManager

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let radius = size / 2 - 24
            let bubbleR: CGFloat = 30
            let maxOff = radius - bubbleR
            // Bubble moves opposite gravity.x, with gravity.y (SwiftUI y is down,
            // and +gravity.y means the top edge is low, so the high side is down).
            let ox = CGFloat(-level.gravity.x) * maxOff
            let oy = CGFloat(level.gravity.y) * maxOff

            ZStack {
                (level.isLevel && level.isActive ? Color.green : Color(.systemBackground))
                    .ignoresSafeArea()

                if !level.isAvailable {
                    Text("此设备不支持水平仪")
                        .foregroundStyle(.secondary)
                } else {
                    VStack(spacing: 28) {
                        ZStack {
                            // outer ring
                            Circle()
                                .stroke(Color.primary.opacity(0.5), lineWidth: 2)
                                .frame(width: radius * 2, height: radius * 2)
                            // crosshairs
                            Path { p in
                                p.move(to: CGPoint(x: -radius, y: 0))
                                p.addLine(to: CGPoint(x: radius, y: 0))
                                p.move(to: CGPoint(x: 0, y: -radius))
                                p.addLine(to: CGPoint(x: 0, y: radius))
                            }
                            .stroke(Color.primary.opacity(0.25), lineWidth: 1)
                            .frame(width: radius * 2, height: radius * 2)
                            // center target
                            Circle()
                                .stroke(Color.primary.opacity(0.4), lineWidth: 1.5)
                                .frame(width: bubbleR * 2, height: bubbleR * 2)
                            // bubble
                            Circle()
                                .fill(Color.white)
                                .frame(width: bubbleR * 2, height: bubbleR * 2)
                                .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
                                .offset(x: ox, y: oy)
                                .animation(.linear(duration: 0.1), value: level.gravity.x)
                                .animation(.linear(duration: 0.1), value: level.gravity.y)
                        }
                        Text("\(Int(level.tiltDegrees.rounded()))°")
                            .font(.system(size: 72, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(level.isLevel && level.isActive ? .white : .primary)
                        Text(level.isLevel && level.isActive ? "水平" : "倾斜")
                            .font(.title3)
                            .foregroundStyle(level.isLevel && level.isActive ? .white : .secondary)
                    }
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }
}
