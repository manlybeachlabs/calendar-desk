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
        guard isBundled else { return "Open at login works from the installed app. Drag Calendar Desk to Applications, open it from there, then try again." }
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            logDetail("open at login: \(error.localizedDescription)")
            return "macOS didn't allow it. You can switch Calendar Desk on in System Settings > General > \(paneName())."
        }
        return nil   // when macOS wants the user's OK, Settings & More shows `approvalText` and the button (the box stays off)
    }

    // MARK: Approval wording
    // macOS 13 and 14 call the pane "Login Items"; macOS 15 and later "Login Items & Extensions".
    static func paneName(osMajor: Int = ProcessInfo.processInfo.operatingSystemVersion.majorVersion) -> String { osMajor >= 15 ? "Login Items & Extensions" : "Login Items" }
    static func approvalText(osMajor: Int = ProcessInfo.processInfo.operatingSystemVersion.majorVersion) -> String {
        "macOS needs your OK. Open System Settings > General > \(paneName(osMajor: osMajor))."
    }
    static let approvalButton = "Open Login Items"
    static let approvalURL = "x-apple.systempreferences:com.apple.LoginItems-Settings.extension"
    static func openApprovalPane() { if let u = URL(string: approvalURL) { openExternal(u) } }

    static func openSettings() { SMAppService.openSystemSettingsLoginItems() }
}
