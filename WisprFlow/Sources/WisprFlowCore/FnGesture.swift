import Foundation

/// High-level fn gestures derived from raw down/up edges + timing.
public enum FnGesture: Equatable, Sendable {
    case holdStart   // fn held past the hold threshold → begin push-to-talk
    case holdEnd     // fn released after a hold → end push-to-talk
    case doubleTap   // two quick taps → toggle hands-free recording
}

/// Pure, timestamp-driven recognizer that turns fn down/up events into
/// `holdStart` / `holdEnd` / `doubleTap`. No clock inside — the caller supplies
/// millisecond timestamps, so it's fully deterministic and unit-testable.
///
/// Rules:
/// - Hold: fn down and still down after `holdDelayMs` → `.holdStart`; the matching
///   release → `.holdEnd`.
/// - Double-tap: two quick taps (each shorter than the hold delay) whose releases
///   are within `doubleWindowMs` → `.doubleTap`.
/// - A lone quick tap is a no-op (it neither records nor toggles).
public final class FnGestureRecognizer {
    private let holdDelayMs: Double
    private let doubleWindowMs: Double

    private var isDown = false
    private var downAt: Double = 0
    private var holdFired = false
    private var pendingTapAt: Double?

    public init(holdDelayMs: Double = 200, doubleWindowMs: Double = 350) {
        self.holdDelayMs = holdDelayMs
        self.doubleWindowMs = doubleWindowMs
    }

    /// fn pressed at time `at` (ms).
    public func down(at: Double) -> [FnGesture] {
        isDown = true
        downAt = at
        holdFired = false
        return []
    }

    /// fn released at time `at` (ms).
    public func up(at: Double) -> [FnGesture] {
        isDown = false
        if holdFired {
            holdFired = false
            return [.holdEnd]
        }
        // It was a tap (released before the hold threshold).
        if let p = pendingTapAt, at - p <= doubleWindowMs {
            pendingTapAt = nil
            return [.doubleTap]
        }
        pendingTapAt = at      // first tap; await a possible second
        return []
    }

    /// Resolve time-based transitions (hold threshold crossed, double-tap window
    /// expired). The caller invokes this from timers scheduled after down/up.
    public func flush(now: Double) -> [FnGesture] {
        var out: [FnGesture] = []
        if isDown && !holdFired && now - downAt >= holdDelayMs {
            holdFired = true
            pendingTapAt = nil          // a hold cancels any pending tap
            out.append(.holdStart)
        }
        if let p = pendingTapAt, now - p >= doubleWindowMs {
            pendingTapAt = nil          // lone tap expired → no-op
        }
        return out
    }
}
