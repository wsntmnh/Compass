// LevelView.swift — bubble level （水平仪） embedded in the compass screen.
// The bubble moves toward the high side (opposite the gravity vector);
// the card turns green and shows 0° when the phone is level.
import SwiftUI

struct LevelView: View {
    @ObservedObject var level: LevelManager

    private var isGreen: Bool { level.isLevel && level.isActive }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Image(systemName: "target")
                    .foregroundStyle(isGreen ? .white : .indigo)
                Text("水平仪")
                    .font(.headline)
                    .foregroundStyle(isGreen ? .white : .primary)
                Spacer()
            }
            if !level.isAvailable {
                Text("此设备不支持水平仪")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ZStack {
                    // outer ring
                    Circle()
                        .stroke(isGreen ? Color.white.opacity(0.8) : Color.primary.opacity(0.5), lineWidth: 2)
                        .frame(width: 200, height: 200)
                    // crosshairs
                    Path { p in
                        p.move(to: CGPoint(x: -100, y: 0))
                        p.addLine(to: CGPoint(x: 100, y: 0))
                        p.move(to: CGPoint(x: 0, y: -100))
                        p.addLine(to: CGPoint(x: 0, y: 100))
                    }
                    .stroke(isGreen ? Color.white.opacity(0.5) : Color.primary.opacity(0.25), lineWidth: 1)
                    .frame(width: 200, height: 200)
                    // center target
                    Circle()
                        .stroke(isGreen ? Color.white.opacity(0.8) : Color.primary.opacity(0.4), lineWidth: 1.5)
                        .frame(width: 52, height: 52)
                    // bubble
                    Circle()
                        .fill(Color.white)
                        .frame(width: 52, height: 52)
                        .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
                        .offset(x: bubbleOffsetX, y: bubbleOffsetY)
                        .animation(.linear(duration: 0.1), value: level.gravity.x)
                        .animation(.linear(duration: 0.1), value: level.gravity.y)
                }
                .frame(height: 200)
                HStack(spacing: 8) {
                    Text("\(Int(level.tiltDegrees.rounded()))°")
                        .font(.system(size: 36, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(isGreen ? .white : .primary)
                    Text(isGreen ? "水平" : "倾斜")
                        .font(.title3)
                        .foregroundStyle(isGreen ? .white : .secondary)
                }
            }
        }
        .padding(14)
        .background(isGreen ? Color.green : Color(.secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 16))
    }

    /// Bubble displacement, capped at the ring edge (radius 100 - bubble radius 26).
    private var bubbleOffsetX: CGFloat {
        CGFloat(-level.gravity.x) * 74
    }

    private var bubbleOffsetY: CGFloat {
        CGFloat(level.gravity.y) * 74
    }
}
