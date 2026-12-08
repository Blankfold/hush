import Foundation
import Observation

/// User preferences, persisted in UserDefaults.
@MainActor
@Observable
final class AppSettings {
    static let intervalChoices: [Int] = [5, 10, 15, 30, 60, 120]

    var showCountInMenuBar: Bool {
        didSet { defaults.set(showCountInMenuBar, forKey: Keys.showCount); onChange?() }
    }

    /// Polling interval in seconds while the menu is closed.
    var backgroundInterval: Int {
        didSet { defaults.set(backgroundInterval, forKey: Keys.interval); onChange?() }
    }

    var hideOtherUsers: Bool {
        didSet { defaults.set(hideOtherUsers, forKey: Keys.hideOthers); onChange?() }
    }

    /// Called after any preference changes.
    @ObservationIgnored var onChange: (@MainActor () -> Void)?

    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [
            Keys.showCount: true,
            Keys.interval: 15,
            Keys.hideOthers: false,
        ])
        showCountInMenuBar = defaults.bool(forKey: Keys.showCount)
        let interval = defaults.integer(forKey: Keys.interval)
        backgroundInterval = interval >= 5 ? interval : 15
        hideOtherUsers = defaults.bool(forKey: Keys.hideOthers)
    }

    private enum Keys {
        static let showCount = "showCountInMenuBar"
        static let interval = "backgroundRefreshInterval"
        static let hideOthers = "hideOtherUsersProcesses"
    }
}
