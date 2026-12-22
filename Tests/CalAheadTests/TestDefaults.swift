import Foundation

/// Keeps test UserDefaults suites out of ~/Library/Preferences.
///
/// `removePersistentDomain` only clears the keys. cfprefsd later writes an empty
/// plist for the suite, so named suites left one file per test run. An absolute
/// path as the suite name stores the plist in a temporary folder instead.
private let testDefaultsDirectory: URL = {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("CalAheadTestDefaults", isDirectory: true)
    try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return directory
}()

func testDefaultsName(_ label: String) -> String {
    testDefaultsDirectory.appendingPathComponent("\(label).\(UUID())").path
}

func removeTestDefaults(_ defaults: UserDefaults, named name: String) {
    defaults.removePersistentDomain(forName: name)
    try? FileManager.default.removeItem(atPath: "\(name).plist")
}
