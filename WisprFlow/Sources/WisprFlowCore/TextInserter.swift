import AppKit
import ApplicationServices

/// Inserts text into the frontmost app: copies to the pasteboard, then (if the
/// app has Accessibility permission) synthesizes ⌘V. Without Accessibility, the
/// text is left on the clipboard for the user to paste manually.
public final class TextInserter: TextInserting {
    public init() {}

    public func insert(_ text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
        if Self.accessibilityGranted {
            pasteViaCommandV()
        }
    }

    private func pasteViaCommandV() {
        let source = CGEventSource(stateID: .combinedSessionState)
        let vKeyCode: CGKeyCode = 9 // ANSI 'v'
        let down = CGEvent(keyboardEventSource: source, virtualKey: vKeyCode, keyDown: true)
        down?.flags = .maskCommand
        let up = CGEvent(keyboardEventSource: source, virtualKey: vKeyCode, keyDown: false)
        up?.flags = .maskCommand
        down?.post(tap: .cgAnnotatedSessionEventTap)
        up?.post(tap: .cgAnnotatedSessionEventTap)
    }

    public static var accessibilityGranted: Bool {
        AXIsProcessTrusted()
    }

    /// Trigger the system Accessibility prompt if not yet trusted.
    @discardableResult
    public static func promptAccessibility() -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        return AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }
}
