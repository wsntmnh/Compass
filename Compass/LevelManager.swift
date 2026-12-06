// LevelManager.swift — CoreMotion wrapper for the level （水平仪）.
// Uses deviceMotion gravity to measure how far the phone is from level.
import Foundation
import CoreMotion
import Combine

@MainActor
final class LevelManager: ObservableObject {
    private let motion = CMMotionManager()

    /// Gravity vector in device coordinates (unit vector, points toward the ground).
    @Published var gravity = CMAcceleration(x: 0, y: 0, z: -1)
    @Published var isActive = false

    var isAvailable: Bool { motion.isDeviceMotionAvailable }

    /// Tilt from level, in degrees. 0 = perfectly level (phone lying flat).
    var tiltDegrees: Double {
        let z = max(-1, min(1, -gravity.z))
        return acos(z) * 180 / .pi
    }

    /// True when within 1° of level.
    var isLevel: Bool { tiltDegrees < 1 }

    func start() {
        guard motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive else { return }
        motion.deviceMotionUpdateInterval = 1.0 / 30.0
        motion.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
            guard let self, let g = data?.gravity else { return }
            Task { @MainActor in
                self.gravity = g
                self.isActive = true
            }
        }
    }

    func stop() {
        motion.stopDeviceMotionUpdates()
        isActive = false
    }
}
