import CoreGraphics
import Foundation

/// Global fn-key monitor via a listen-only CGEvent tap on `.flagsChanged`.
/// Recognizes hold (push-to-talk) and double-tap (toggle) gestures and fires the
/// matching callback on the main queue. Requires Input Monitoring permission.
public final class HotkeyMonitor {
    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var fnDown = false
    private let recognizer: FnGestureRecognizer
    private let holdDelayMs: Double
    private let doubleWindowMs: Double
    private let onHoldStart: () -> Void
    private let onHoldEnd: () -> Void
    private let onToggle: () -> Void

    public init(holdDelayMs: Double = 200,
                doubleWindowMs: Double = 350,
                onHoldStart: @escaping () -> Void,
                onHoldEnd: @escaping () -> Void,
                onToggle: @escaping () -> Void) {
        self.holdDelayMs = holdDelayMs
        self.doubleWindowMs = doubleWindowMs
        self.recognizer = FnGestureRecognizer(holdDelayMs: holdDelayMs, doubleWindowMs: doubleWindowMs)
        self.onHoldStart = onHoldStart
        self.onHoldEnd = onHoldEnd
        self.onToggle = onToggle
    }

    private func nowMs() -> Double {
        Double(DispatchTime.now().uptimeNanoseconds) / 1_000_000
    }

    /// Returns false if the event tap could not be created (permission missing).
    @discardableResult
    public func start() -> Bool {
        let mask = CGEventMask(1 << CGEventType.flagsChanged.rawValue)
        let callback: CGEventTapCallBack = { _, type, event, refcon in
            guard let refcon else { return Unmanaged.passUnretained(event) }
            let monitor = Unmanaged<HotkeyMonitor>.fromOpaque(refcon).takeUnretainedValue()
            if type == .flagsChanged {
                let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
                monitor.handle(flags: event.flags.rawValue, keyCode: keyCode)
            } else if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                if let tap = monitor.tap { CGEvent.tapEnable(tap: tap, enable: true) }
            }
            return Unmanaged.passUnretained(event)
        }

        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap,
                                          place: .headInsertEventTap,
                                          options: .listenOnly,
                                          eventsOfInterest: mask,
                                          callback: callback,
                                          userInfo: Unmanaged.passUnretained(self).toOpaque())
        else {
            return false
        }
        self.tap = tap
        let src = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        runLoopSource = src
        CFRunLoopAddSource(CFRunLoopGetCurrent(), src, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return true
    }

    public func stop() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let src = runLoopSource { CFRunLoopRemoveSource(CFRunLoopGetCurrent(), src, .commonModes) }
        tap = nil
        runLoopSource = nil
    }

    private func handle(flags: UInt64, keyCode: Int64) {
        let t = nowMs()
        switch FnFlag.edge(wasDown: fnDown, newFlags: flags, keyCode: keyCode) {
        case .down:
            fnDown = true
            emit(recognizer.down(at: t))
            scheduleFlush(afterMs: holdDelayMs)     // detect hold
        case .up:
            fnDown = false
            emit(recognizer.up(at: t))
            scheduleFlush(afterMs: doubleWindowMs)   // expire pending tap
        case .none:
            break
        }
    }

    /// Run a deferred `flush` so time-based gestures (hold threshold, double-tap
    /// window) resolve even without a new key event.
    private func scheduleFlush(afterMs ms: Double) {
        DispatchQueue.main.asyncAfter(deadline: .now() + ms / 1000.0) { [weak self] in
            guard let self else { return }
            self.emit(self.recognizer.flush(now: self.nowMs()))
        }
    }

    private func emit(_ gestures: [FnGesture]) {
        for g in gestures {
            switch g {
            case .holdStart: onHoldStart()
            case .holdEnd:   onHoldEnd()
            case .doubleTap: onToggle()
            }
        }
    }

    // MARK: Input Monitoring permission helpers

    public static var inputMonitoringGranted: Bool {
        CGPreflightListenEventAccess()
    }

    @discardableResult
    public static func requestInputMonitoring() -> Bool {
        CGRequestListenEventAccess()
    }
}
