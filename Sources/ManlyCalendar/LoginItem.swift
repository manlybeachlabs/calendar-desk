import Cocoa
import ServiceManagement

// MARK: - Open at Login
// macOS 13+ has an official switch for apps that want to start at login: SMAppService. No launch agent files, nothing in
// the user's folders. It only works for an app that lives in a proper .app bundle (a development build cannot register).

enum LoginItem {
    static var status: SMAppService.Status { SMAppService.mainApp.status }
    /// Switched on in Settings: registered and allowed. Off by default: nothing in the app ever switches it on by itself.
    /// (NEXTCAL_NO_LOGIN_ITEM=1, tests: always off.)
    static var isEnabled: Bool { !testsOff && status == .enabled }
    /// Registered but macOS wants the user's OK in System Settings > General > Login Items.
    static var needsApproval: Bool { !testsOff && status == .requiresApproval }
    private static var testsOff: Bool { ProcessInfo.processInfo.environment["NEXTCAL_NO_LOGIN_ITEM"] == "1" }
    static var isBundled: Bool { Bundle.main.bundlePath.hasSuffix(".app") }

    /// Turns it on or off. Returns a plain-words problem for the user, nil when it worked.
    @discardableResult
    static func set(_ on: Bool) -> String? {
        if ProcessInfo.processInfo.environment["NEXTCAL_NO_LOGIN_ITEM"] == "1" { return nil }   // tests: never register a scratch copy with macOS
        guard isBundled else { return "Open at login works from the installed app. Drag Manly Calendar to Applications, open it from there, then try again." }
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            logDetail("open at login: \(error.localizedDescription)")
            return "macOS didn't allow it. You can switch Manly Calendar on in System Settings, General, Login Items."
        }
        if on && needsApproval { return "macOS needs your OK. Switch Manly Calendar on in System Settings, General, Login Items." }
        return nil
    }

    static func openSettings() { SMAppService.openSystemSettingsLoginItems() }
}
