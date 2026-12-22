import Foundation
import AppKit
import CalAheadCore
import Testing
@testable import CalAhead

@MainActor
struct AppSettingsTests {
    @Test func existingSettingsGetCompactWidthWithoutChangingTitleStyle() {
        let name = testDefaultsName("CalAhead.Width")
        let defaults = UserDefaults(suiteName: name)!
        defer { removeTestDefaults(defaults, named: name) }
        defaults.set(MenuBarTitleStyle.eventOnly.rawValue, forKey: "titleStyle")
        let settings = AppSettings(defaults: defaults)
        #expect(settings.menuBarWidth == .compact)
        #expect(settings.menuBarWidth.maximumLength == 160)
        #expect(settings.titleStyle == .eventOnly)
        settings.menuBarWidth = .narrow
        #expect(AppSettings(defaults: defaults).menuBarWidth == .narrow)
        defaults.set("invalid", forKey: "menuBarWidth")
        #expect(AppSettings(defaults: defaults).menuBarWidth == .compact)
    }

    @Test func compactWidthShortensScreenshotEventWithActualMenuBarFont() {
        let title = "UFC Fight Night: Allen vs D… · in 42m"
        let font = NSFont.systemFont(ofSize: 13, weight: .semibold)
        let measure: (String) -> Double = { ($0 as NSString).size(withAttributes: [.font: font]).width }
        let limit = StatusItemSizing().lengthLimit(availableLength: nil, preferredWidth: .compact)
        let fitted = StatusTitleFitting.fit(title, preservingCountdown: true, maximumWidth: limit - 40, measure: measure)
        #expect(fitted != title)
        #expect(fitted.hasSuffix(" · in 42m"))
        #expect(measure(fitted) + 40 <= 160)
    }

    @Test func titleLimitFollowsMenuBarWidth() {
        let name = testDefaultsName("CalAhead.Settings")
        let defaults = UserDefaults(suiteName: name)!
        defer { removeTestDefaults(defaults, named: name) }
        let settings = AppSettings(defaults: defaults)
        #expect(settings.menuBarWidth == .compact)
        #expect(settings.maxTitleCharacters == 28)
        settings.menuBarWidth = .wide
        #expect(settings.maxTitleCharacters == MenuBarWidth.wide.maxTitleCharacters)
        #expect(AppSettings(defaults: defaults).maxTitleCharacters == MenuBarWidth.wide.maxTitleCharacters)
        let limits = MenuBarWidth.allCases.map(\.maxTitleCharacters)
        #expect(limits == limits.sorted())
    }
}
