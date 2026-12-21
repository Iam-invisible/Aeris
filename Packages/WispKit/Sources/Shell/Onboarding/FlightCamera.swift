import Foundation
import simd

/// Shared uniforms with Flight/Sky.metal. Both flight phases use the same moving camera.
/// The scene uses the focal length and orientation of the film’s final frame.
struct FlightCamera {
    static let arrival: Double = 4.2
    private var eye: SIMD3<Float>
    private var right: SIMD3<Float>
    private var down: SIMD3<Float>
    private var forward: SIMD3<Float>
    private var aspect: SIMD2<Float>
    private var time: Float
    private var launch: Float
    private var clearing: Float

    init(size: CGSize, hover: Double, departure: Double, clearing: Float = 0) {
        self.clearing = clearing
        let t = Float(hover)
        let d = Float(departure)
        let u = min(1, d / Float(Self.arrival))
        let ratio = Float(size.width / max(1, size.height)) * 9 / 16
        aspect = SIMD2(min(1, ratio), min(1, 1 / ratio))
        launch = d
        func rise(_ start: Float, _ length: Float) -> Float {
            let x = max(0, min(1, (d - start) / length))
            return x * x * (3 - 2 * x)
        }
        // The wind varies on a much slower cycle than the lift from a downstroke.
        // Limit drift so the same bank of clouds is reachable after a long setup.
        let beat = t * (6 * 2 * .pi / 16) + 0.18 * sin(t * 0.79)
        let lift = sin(beat) + 0.21 * sin(2 * beat)
        let drift = sin(t * 0.47)
        let glide = 1 - rise(0, 2.1)
        time = 2.7 + (11 * sin(t / 14) + 3 * drift) * glide + d
        let path = u * u * (1.65 - 0.65 * u) + max(0, d - Float(Self.arrival)) * 0.08
        let sway = sin(.pi * u)
        let climb = rise(0.11, 1.86)
        let push = sin(d * 4.95) * sway
        let x = glide * (14 * drift - 5 * sin(1.55 * t)) + 1480 * path - 92 * sway
        let y = glide * (4.8 * lift + 13 * sin(0.39 * t)) + 1840 * path + 123 * sway + 11 * push
        let z = glide * (17 * sin(0.56 * t)) + 3080 * path
        eye = SIMD3(-4.438 + x, 20.006 + y, 368.657 + z)
        let yaw = -0.006 + glide * (0.032 * drift - 0.005 * sin(beat)) + 0.479 * climb
            - 0.075 * rise(1.82, 1.34) + 0.025 * push
        let pitch = -0.594 - glide * (0.014 * lift + 0.011 * sin(0.85 * t))
            + -0.084 * rise(0, 0.88) + 0.201 * rise(1.04, 1.28) - 0.085 * rise(2.55, 1.1) - 0.028 * push
        let roll = -0.007 + glide * (0.031 * sin(0.92 * t) + 0.008 * sin(beat))
            - 0.169 * rise(0.08, 1.12) + 0.273 * rise(1.22, 1.17) - 0.11 * rise(2.42, 1.4)
        let lateral = SIMD3(cos(yaw), 0, -sin(yaw))
        let vertical = SIMD3(-sin(pitch) * sin(yaw), -cos(pitch), -sin(pitch) * cos(yaw))
        right = (lateral * cos(roll) - vertical * sin(roll)) * (3840 / 3060 as Float)
        down = (lateral * sin(roll) + vertical * cos(roll)) * (2160 / 3060 as Float)
        forward = SIMD3(cos(pitch) * sin(yaw), -sin(pitch), cos(pitch) * cos(yaw))
    }
}
