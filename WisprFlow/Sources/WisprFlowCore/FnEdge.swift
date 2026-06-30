import Foundation

/// Transition of the `fn` (secondary-fn) modifier key.
public enum FnEdge: Equatable, Sendable {
    case down   // fn just pressed
    case up     // fn just released
    case none   // no fn-relevant change
}

public enum FnFlag {
    /// `kCGEventFlagMaskSecondaryFn` — the bit CoreGraphics sets while fn is held.
    public static let secondaryFn: UInt64 = 0x800000

    /// `kVK_Function` — the keycode the physical fn key reports on flagsChanged.
    public static let functionKeyCode: Int64 = 63

    /// Pure edge detection. Given whether fn was previously held, the new raw
    /// CGEvent flags bitmask, and the keycode of the key that changed, classify the
    /// transition. Extracted from the event tap so it's unit-testable.
    ///
    /// We require keycode 63: arrow/navigation keys also set the secondary-fn flag
    /// and emit flagsChanged events, so flag-only detection would false-trigger.
    public static func edge(wasDown: Bool, newFlags: UInt64, keyCode: Int64) -> FnEdge {
        guard keyCode == functionKeyCode else { return .none }
        let isDown = (newFlags & secondaryFn) != 0
        if isDown && !wasDown { return .down }
        if !isDown && wasDown { return .up }
        return .none
    }
}
