import Cocoa
import Sparkle

// MARK: - Updates (Sparkle 2)
// Calendar Desk looks for a newer version once a day, in the background, and installs one only after the person pressed
// Install Update in Sparkle's standard window: never silently. Check for Updates… (the menu bar menu and Settings & More) asks at
// once. The only request is Sparkle's download of the update feed (appcast.xml) and, after Install Update, of the disk image;
// no system profile is sent (SUEnableSystemProfiling is off) and the user agent names only the app and its version.
//
// The facts live in Info.plist, written by scripts/build-release.sh:
//   SUFeedURL (UpdateFeed.releaseURL below, the one place the address is written), SUPublicEDKey (assets/sparkle-public-key.txt),
//   SUEnableAutomaticChecks (on), SUScheduledCheckInterval (one day), SUAutomaticallyUpdate and SUAllowsAutomaticUpdates (off),
//   SUEnableSystemProfiling (off), SURequireSignedFeed (on: a feed without a valid signature is refused) and
//   SUVerifyUpdateBeforeExtraction (on: the disk image's signature is checked before it is opened).
// A build without a feed or a key (`swift build`, the test runs, scripts/install.sh before the first release key) never starts
// Sparkle: Check for Updates… then says that this copy cannot update itself.

enum UpdateFeed {
    /// Where every Calendar Desk looks for a newer version: the file appcast.xml of the release named "channels" of the public
    /// repository. Moving the feed means changing this one line (scripts/build-release.sh reads it from here).
    static let releaseURL = "https://github.com/manlybeachlabs/calendar-desk/releases/download/channels/appcast.xml"
    /// The key a build carries until the real public key is written into assets/sparkle-public-key.txt: 32 zero bytes, which no
    /// signature can ever match, so such a build refuses every update.
    static let placeholderKey = String(repeating: "A", count: 43) + "="
}

/// What Info.plist says about updates (pure, for the tests).
struct UpdateSettings: Equatable {
    var feed: URL?
    var publicKey: String
    /// Sparkle can run: a feed to read and a real key to check signatures against.
    var canRun: Bool { feed != nil && !publicKey.isEmpty && publicKey != UpdateFeed.placeholderKey }

    init(info: [String: Any]) {
        feed = (info["SUFeedURL"] as? String).flatMap { $0.isEmpty ? nil : URL(string: $0) }
        publicKey = ((info["SUPublicEDKey"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The user agent of the update check: the app's name and version, nothing else.
    static func userAgent(version: String) -> String { "CalendarDesk/\(version)" }
}

/// Words of the updates part of Settings & More and of the menu (the toggle and the button are not counted in the page's budget,
/// like the page's other toggles and buttons).
enum UpdateText {
    static let menuItem = "Check for Updates…"
    static let toggle = "Check for updates automatically"
    static let button = "Check for Updates…"
    static let cannotUpdate = "This copy cannot update itself: download the newest version from GitHub."
}

final class AppUpdater: NSObject, SPUUpdaterDelegate, SPUStandardUserDriverDelegate {
    static let shared = AppUpdater()

    private(set) var controller: SPUStandardUpdaterController?
    let settings = UpdateSettings(info: Bundle.main.infoDictionary ?? [:])
    var isAvailable: Bool { controller != nil }

    /// Starts Sparkle once, after the menu bar item is up (the first daily check is Sparkle's own timer, never at launch time on
    /// the main thread's critical path). A build that cannot update starts nothing.
    func start() {
        guard controller == nil, settings.canRun, Bundle.main.bundleIdentifier != nil else { return }
        let c = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: self, userDriverDelegate: self)
        let version = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "0"
        c.updater.userAgentString = UpdateSettings.userAgent(version: version)
        c.updater.sendsSystemProfile = false
        controller = c
        c.startUpdater()
    }

    /// Check for Updates… (menu bar menu, Settings & More): Sparkle's own window says "up to date", shows the update, or the error.
    @objc func checkForUpdates() {
        guard let c = controller else {
            let a = NSAlert(); a.messageText = UpdateText.cannotUpdate; a.addButton(withTitle: "OK")
            activateApp(); a.runModal(); return
        }
        activateApp()
        c.checkForUpdates(nil)
    }

    var canCheckNow: Bool { controller?.updater.canCheckForUpdates ?? true }

    /// The switch "Check for updates automatically": Sparkle keeps it in the app's preferences (on by default from Info.plist).
    var automaticChecks: Bool {
        get { controller?.updater.automaticallyChecksForUpdates ?? false }
        set { controller?.updater.automaticallyChecksForUpdates = newValue }
    }

    // MARK: SPUStandardUserDriverDelegate
    /// Calendar Desk lives in the menu bar: a newer version found by the daily check would open its window behind other apps.
    /// Sparkle's "gentle reminder" support lets the app bring the window to the front itself.
    var supportsGentleScheduledUpdateReminders: Bool { true }
    func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool) -> Bool { true }
    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        if handleShowingUpdate && !state.userInitiated { activateApp() }
    }
}

/// Test builds only (never the release): a copy whose bundle identifier is not the release's may carry its own scratch folders in
/// Info.plist (`CDTestEnvironment`, written by scripts/build-release.sh from CD_TEST_ENV). Sparkle relaunches an updated app
/// without the environment it was started with, so a throw-away install keeps its own settings folder this way after an update.
enum TestEnvironment {
    static let releaseBundleID = "com.manlybeachlabs.calendar"
    static func apply(info: [String: Any]?, bundleID: String?) {
        guard let bundleID, bundleID != releaseBundleID, let env = info?["CDTestEnvironment"] as? [String: String] else { return }
        for (k, v) in env where k.hasPrefix("NEXTCAL_") { setenv(k, v, 0) }   // a value set by the caller wins
    }
}
