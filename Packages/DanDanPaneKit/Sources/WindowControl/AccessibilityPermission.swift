import ApplicationServices
import Foundation

/// The Accessibility permission DanDanPane needs to move other apps' windows.
///
/// macOS ties the grant to the app's code signature, so builds must be signed
/// with a stable identity or the grant is lost on every rebuild.
public enum AccessibilityPermission {
    /// Whether this process is currently trusted.
    public static var isTrusted: Bool {
        AXIsProcessTrusted()
    }

    /// Shows the system prompt that sends the user to System Settings.
    /// Returns the current trust state; the prompt does not wait for an answer.
    @discardableResult
    public static func requestWithPrompt() -> Bool {
        let key = "AXTrustedCheckOptionPrompt"
        return AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    /// System Settings › Privacy & Security › Accessibility.
    public static let settingsURL = URL(
        string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
    )!

    /// Posted (distributed) by the system when any app's Accessibility grant changes.
    public static let didChangeNotification = Notification.Name("com.apple.accessibility.api")
}
