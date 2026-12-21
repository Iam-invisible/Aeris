import AppKit
import BrowserCore
import SwiftUI

public extension MotionPreset {
    /// The spring behind each preset. `nil` means no animation.
    /// macOS "Reduce motion" always wins: movement becomes a short fade-like ease.
    @MainActor
    var animation: Animation? {
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            return self == .off ? nil : .easeInOut(duration: 0.12)
        }
        switch self {
        case .calm: return .spring(response: 0.55, dampingFraction: 0.88)
        case .standard: return .spring(response: 0.36, dampingFraction: 0.8)
        case .snappy: return .spring(response: 0.24, dampingFraction: 0.86)
        case .off: return nil
        }
    }
}

public extension MotionPreset {
    /// A slower, bouncier spring for brand moments only (the welcome intro, setup's step changes), scaled by
    /// the preset so Calm stays calmer and Snappy quicker. Same rules: `nil` when off, a short ease with
    /// Reduce Motion.
    @MainActor
    var expressive: Animation? {
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            return self == .off ? nil : .easeInOut(duration: 0.15)
        }
        switch self {
        case .calm: return .spring(response: 0.95, dampingFraction: 0.82)
        case .standard: return .spring(response: 0.72, dampingFraction: 0.74)
        case .snappy: return .spring(response: 0.5, dampingFraction: 0.78)
        case .off: return nil
        }
    }

    /// True when big movement (drifting backdrops, sweeping lines) should run: motion on and Reduce Motion off.
    @MainActor
    var allowsAmbientMotion: Bool {
        self != .off && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }
}

/// Like `withMotion`, with the expressive spring. Brand moments only; everyday UI uses `withMotion`.
@MainActor
public func withExpressiveMotion<Result>(_ preset: MotionPreset, _ body: () throws -> Result) rethrows -> Result {
    try withAnimation(preset.expressive, body)
}

/// Every animated state change in Wisp goes through this, so the user's motion setting applies everywhere.
@MainActor
public func withMotion<Result>(_ preset: MotionPreset, _ body: () throws -> Result) rethrows -> Result {
    try withAnimation(preset.animation, body)
}

/// `withMotion`, calling `completion` once the movement has fully finished (right away when motion is off).
/// For things that should stop drawing only after they've slid out of sight.
@MainActor
public func withMotion<Result>(_ preset: MotionPreset, _ body: () throws -> Result,
                               completion: @escaping () -> Void) rethrows -> Result {
    try withAnimation(preset.animation, completionCriteria: .removed, body, completion: completion)
}

public extension EnvironmentValues {
    /// True when Lightweight Mode is on: no glass, blur or shadows.
    @Entry var wispLightweight: Bool = false
    @Entry var wispMotion: MotionPreset = .standard
}

/// For artwork that supplies its own easing and needs a monotonic playhead.
@MainActor
public func withMotion(_ preset: MotionPreset, timeline seconds: TimeInterval, _ body: () -> Void) {
    guard preset.allowsAmbientMotion else { body(); return }
    let rate: Double = switch preset {
    case .calm: 1.3
    case .standard: 1
    case .snappy: 0.76
    case .off: 0
    }
    withAnimation(.linear(duration: seconds * rate), body)
}
