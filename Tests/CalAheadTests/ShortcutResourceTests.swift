import Foundation
import Testing
@testable import KeyboardShortcuts

struct ShortcutResourceTests {
    @Test func shortcutResourcesLoadFromRelocatedApp() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let original = directory.appendingPathComponent("original/Fixture.app")
        let resource = original.appendingPathComponent("Contents/Resources/KeyboardShortcuts_KeyboardShortcuts.bundle")
        try FileManager.default.createDirectory(at: resource.appendingPathComponent("en.lproj"), withIntermediateDirectories: true)
        let info: [String: Any] = ["CFBundleIdentifier": "fixture.shortcuts", "CFBundlePackageType": "APPL"]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: original.appendingPathComponent("Contents/Info.plist"))
        try PropertyListSerialization.data(fromPropertyList: ["CFBundleIdentifier": "fixture.resources", "CFBundleDevelopmentRegion": "en"], format: .xml, options: 0)
            .write(to: resource.appendingPathComponent("Info.plist"))
        try "\"record_shortcut\" = \"Record Shortcut\";".write(to: resource.appendingPathComponent("en.lproj/Localizable.strings"), atomically: true, encoding: .utf8)
        let relocated = directory.appendingPathComponent("Relocated.app")
        try FileManager.default.moveItem(at: original, to: relocated)
        let app = try #require(Bundle(url: relocated))
        let bundle = try #require(KeyboardShortcuts.packagedResourceBundle(in: app))
        #expect(bundle.bundleURL.path.hasPrefix(relocated.path))
        #expect(bundle.localizedString(forKey: "record_shortcut", value: nil, table: nil) == "Record Shortcut")
    }
}
