import SwiftUI

// MARK: - Settings (UserDefaults)
// all the keys in one place so I don't misspell them.
// views use @AppStorage, the rest of the code uses the static vars below
nonisolated enum AppSettings {
    enum Key {
        static let reminderDays = "settings.reminderDays"
        static let notificationsOn = "settings.notificationsOn"
        static let askAfterExpiry = "settings.askAfterExpiry"
        static let country = "settings.country"
        static let hasSeenOnboarding = "hasSeenOnboarding"   // the first-launch guide, shown once

        static let profileName = "profile.name"
        static let profileIcon = "profile.icon"
        static let avatarVersion = "profile.avatarVersion"   // changes when the photo changes so the avatar refreshes

        static let usedCount = "stats.used"   // for a future stats screen, and the rating request
        static let thrownCount = "stats.thrown"
        static let addedCount = "stats.added"   // for the rating request
        static let firstOpenedDay = "rating.firstOpenedDay"   // "2027-01-31"
        static let usedSinceRatingCheck = "rating.usedSinceCheck"
        static let ratingAskedVersion = "rating.askedVersion"
    }

    static let defaultReminderDays = 3

    // how many days before (1-7), used by the notification and the Home list
    static var reminderDays: Int {
        let value = UserDefaults.standard.integer(forKey: Key.reminderDays)
        return value == 0 ? defaultReminderDays : min(max(value, 1), 7)
    }

    static var notificationsOn: Bool { UserDefaults.standard.object(forKey: Key.notificationsOn) as? Bool ?? true }
    static var askAfterExpiry: Bool { UserDefaults.standard.object(forKey: Key.askAfterExpiry) as? Bool ?? true }

    // country from the profile, otherwise the phone region
    static var countryCode: String {
        if let saved = UserDefaults.standard.string(forKey: Key.country), !saved.isEmpty { return saved }
        return defaultCountry
    }
    static var defaultCountry: String { Locale.current.region?.identifier ?? "US" }

    // MARK: Rating
    // ask for a rating after 5 products added, or 1 "Used it". it was 3 "Used it" in 1.0, but
    // that question only comes after the expiry date: people who finish their food in time
    // and delete it never saw it, so they were never asked.
    // not on the first day: someone who fills the pantry right after installing has added
    // 5 products but hasn't got a reminder yet, so they can't know if the app helps them.
    // ContentView picks the moment: right after adding a product or answering "Used it".
    // once per version, like Apple's sample code: the system still decides if the
    // prompt really shows, and never more than 3 times a year
    static let addedBeforeRating = 5
    static let usedBeforeRating = 1

    private static var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
    }

    // the day on this phone's clock, as text: easy to fake in Xcode with the launch argument
    // -rating.firstOpenedDay 2026-12-01 (launch arguments win over what's saved)
    private static var today: String {
        Date.now.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day())
    }

    // every time the app is opened, but only the first one counts. someone updating from 1.0
    // has nothing saved here: today is their first day, and what's in the pantry counts as added
    static func appOpened(pantryCount: Int) {
        let defaults = UserDefaults.standard
        if defaults.string(forKey: Key.firstOpenedDay) == nil { defaults.set(today, forKey: Key.firstOpenedDay) }
        if defaults.object(forKey: Key.addedCount) == nil { defaults.set(pantryCount, forKey: Key.addedCount) }
    }

    static func productAdded() {
        let defaults = UserDefaults.standard
        defaults.set(defaults.integer(forKey: Key.addedCount) + 1, forKey: Key.addedCount)
    }

    // pantryCount too: on a new iPhone the pantry arrives from iCloud after the first opening,
    // so those products aren't in addedCount
    static func shouldAskForRating(pantryCount: Int) -> Bool {
        let defaults = UserDefaults.standard
        let added = max(defaults.integer(forKey: Key.addedCount), pantryCount)
        let used = defaults.integer(forKey: Key.usedCount)
        guard added >= addedBeforeRating || used >= usedBeforeRating,
              let firstDay = defaults.string(forKey: Key.firstOpenedDay), firstDay != today else { return false }
        return defaults.string(forKey: Key.ratingAskedVersion) != appVersion
    }

    // "Used it" on a notification counts while the app is closed, so it's saved until the app
    // is open again. reading it clears it: one answer is one chance to ask, and the next
    // openings don't ask again because of it
    static func productUsed() {
        UserDefaults.standard.set(true, forKey: Key.usedSinceRatingCheck)
    }

    static func takeUsedSinceRatingCheck() -> Bool {
        defer { UserDefaults.standard.removeObject(forKey: Key.usedSinceRatingCheck) }
        return UserDefaults.standard.bool(forKey: Key.usedSinceRatingCheck)
    }

    static func didAskForRating() {
        UserDefaults.standard.set(appVersion, forKey: Key.ratingAskedVersion)
    }
}

// MARK: - Countries
enum Countries {
    // country codes sorted by name
    static let all: [String] = Locale.Region.isoRegions
        .map(\.identifier)
        .filter { $0.count == 2 && $0.allSatisfy(\.isLetter) }
        .sorted { name($0).localizedStandardCompare(name($1)) == .orderedAscending }

    static func name(_ code: String) -> String {
        Locale.current.localizedString(forRegionCode: code) ?? code
    }

    // turns "IT" into the flag emoji
    static func flag(_ code: String) -> String {
        code.uppercased().unicodeScalars
            .compactMap { UnicodeScalar(127_397 + $0.value) }
            .map(String.init)
            .joined()
    }
}

// MARK: - Avatar photo (saved as a jpg file)
enum AvatarStore {
    private static var url: URL {
        URL.applicationSupportDirectory.appending(path: "avatar.jpg")
    }

    static func load() -> UIImage? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }

    static func save(_ image: UIImage) {
        guard let data = image.downscaledJPEG(maxDimension: 600, quality: 0.8) else { return }
        try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
        bumpVersion()
    }

    static func remove() {
        try? FileManager.default.removeItem(at: url)
        bumpVersion()
    }

    private static func bumpVersion() {
        let key = AppSettings.Key.avatarVersion
        UserDefaults.standard.set(UserDefaults.standard.integer(forKey: key) + 1, forKey: key)
    }
}
