// LevelManager.swift — CoreMotion wrapper for the level （水平仪）.
// Uses deviceMotion gravity to measure how far the phone is from level.
import Foundation
import CoreMotion
import Combine

@MainActor
final class LevelManager: ObservableObject {
    private let motion = CMMotionManager()
    private var lastPublishedGravity: CMAcceleration?
    private var lastPublishTime = Date.distantPast

    /// Gravity vector in device coordinates (unit vector, points toward the ground).
    /// Starts neutral, but `hasData` is false until the first real sample, so
    /// the neutral value can never read as "level" before the sensor starts.
    @Published var gravity = CMAcceleration(x: 0, y: 0, z: -1)
    /// True once a real device-motion sample has arrived.
    @Published var hasData = false
    @Published var isActive = false

    var isAvailable: Bool { motion.isDeviceMotionAvailable }

    /// Sensor is running and has delivered data; only then is level meaningful.
    var isReady: Bool { isAvailable && isActive && hasData }

    /// Tilt from level, in degrees. 0 = perfectly level (phone lying flat).
    /// Meaningful only when `isReady`; otherwise returns 0 as a placeholder
    /// and callers must show "未就绪" instead of a level reading.
    var tiltDegrees: Double {
        guard isReady else { return 0 }
        let z = max(-1, min(1, -gravity.z))
        return acos(z) * 180 / .pi
    }

    /// True when within 1° of level — never true without real sensor data.
    var isLevel: Bool { isReady && tiltDegrees < 1 }

    func start() {
        guard motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive else { return }
        hasData = false
        lastPublishedGravity = nil
        motion.deviceMotionUpdateInterval = 1.0 / 30.0
        motion.startDeviceMotionUpdates(to: .main) { [weak self] data, error in
            guard let self else { return }
            Task { @MainActor in
                guard error == nil, let g = data?.gravity else {
                    // No sample: stay not-ready rather than showing the
                    // neutral default as a green "level" dial.
                    self.hasData = false
                    self.isActive = self.motion.isDeviceMotionActive
                    return
                }
                self.isActive = true
                // Redraw throttle: 30 Hz samples, but republish only when
                // gravity moved meaningfully (~0.17°), the level boundary
                // flips, or 0.5 s passed (heartbeat so the readout settles).
                if self.hasData, let last = self.lastPublishedGravity {
                    let dx = g.x - last.x, dy = g.y - last.y, dz = g.z - last.z
                    let delta = (dx * dx + dy * dy + dz * dz).squareRoot()
                    let wasLevel = self.isLevel
                    let z = max(-1, min(1, -g.z))
                    let willBeLevel = acos(z) * 180 / .pi < 1
                    if delta < 0.003, wasLevel == willBeLevel,
                       Date().timeIntervalSince(self.lastPublishTime) < 0.5 {
                        return
                    }
                }
                self.gravity = g
                self.hasData = true
                self.lastPublishedGravity = g
                self.lastPublishTime = Date()
            }
        }
    }

    func stop() {
        motion.stopDeviceMotionUpdates()
        isActive = false
        hasData = false
        lastPublishedGravity = nil
    }
}
