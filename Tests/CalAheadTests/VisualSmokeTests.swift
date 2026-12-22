import AppKit
import SwiftUI
import ServiceManagement
import Testing
import CalAheadCore
@testable import CalAhead

@MainActor
struct VisualSmokeTests {
    // Opt-in synthetic rendering: never reads the user's calendars or changes their settings.
    @Test func renderCompactScreens() async throws {
        guard let directory = ProcessInfo.processInfo.environment["CALAHEAD_RENDER_DIR"]
            ?? ProcessInfo.processInfo.environment["MENUBAR_RENDER_DIR"] else { return }
        let name = testDefaultsName("CalAhead.Render")
        let defaults = UserDefaults(suiteName: name)!
        defer { removeTestDefaults(defaults, named: name) }
        // A fixed mid-morning clock keeps marketing captures in working hours whenever they run.
        let now = Calendar.autoupdatingCurrent.date(bySettingHour: 10, minute: 20, second: 0, of: Date())!
        let service = RenderCalendarService()
        let state = AppState(now: now, settings: AppSettings(defaults: defaults), service: service, nowProvider: { now })
        let event = AppEvent(id: "preview", calendarIdentifier: "work", calendarTitle: "Work", calendarColorHex: "#0088FF",
            title: "Planning session with a deliberately long title that must remain readable",
            startDate: now, endDate: now.addingTimeInterval(3600), isAllDay: false,
            location: "Office · Second floor", url: URL(string: "https://meet.google.com/abc-defg-hij"))
        service.items = [event,
            AppEvent(id: "next", calendarIdentifier: "work", calendarTitle: "Work", calendarColorHex: "#0088FF", title: "Coffee with Alex", startDate: now.addingTimeInterval(600), endDate: now.addingTimeInterval(2400), isAllDay: false)]
        await state.refresh()
        state.finishOnboarding()
        try #require(state.settings.onboardingComplete)
        let detail = EventDetailView(event: event, state: state).frame(width: PopoverLayout.width, height: PopoverLayout.height)
        try render(detail, to: directory + "/detail.png")
        // The website walkthrough opens the same meeting the demo shows as Now.
        let review = AppEvent(id: "review", calendarIdentifier: "work", calendarTitle: "Work", calendarColorHex: "#0088FF",
            title: "Product review", startDate: now.addingTimeInterval(-1200), endDate: now.addingTimeInterval(900), isAllDay: false,
            location: "Studio · Second floor", url: URL(string: "https://meet.google.com/abc-defg-hij"))
        let reviewDetail = EventDetailView(event: review, state: state).frame(width: PopoverLayout.width, height: PopoverLayout.height)
        try render(reviewDetail, to: directory + "/detail-marketing.png")
        // With reminders on, detail shows the mute toggle in both states.
        state.settings.remindersEnabled = true
        try render(reviewDetail, to: directory + "/detail-reminder.png")
        state.mute(review)
        try render(reviewDetail, to: directory + "/detail-muted.png")
        try render(reviewDetail, to: directory + "/detail-muted-dark.png", colorScheme: .dark)
        state.unmute(review)
        state.settings.remindersEnabled = false
        await state.waitForScheduledReload()
        try render(MainCalendarView(state: state).frame(width: PopoverLayout.width, height: PopoverLayout.height), to: directory + "/calendar.png")
        let tomorrow = Calendar.autoupdatingCurrent.date(byAdding: .day, value: 1,
            to: Calendar.autoupdatingCurrent.startOfDay(for: now))!
        let nextStart = Calendar.autoupdatingCurrent.date(byAdding: .hour, value: 9, to: tomorrow)!
        service.items = [event, AppEvent(id: "tomorrow", calendarIdentifier: "work", calendarTitle: "Work", calendarColorHex: "#0088FF",
            title: "Coffee with Alex", startDate: nextStart, endDate: nextStart.addingTimeInterval(3600), isAllDay: false)]
        await state.refresh()
        try render(MainCalendarView(state: state).frame(width: PopoverLayout.width, height: PopoverLayout.height), to: directory + "/calendar-tomorrow.png")
        // A busy upcoming agenda with no ongoing meeting mirrors daily use.
        service.items = (1...14).flatMap { offset -> [AppEvent] in
            let day = Calendar.autoupdatingCurrent.date(byAdding: .day, value: offset, to: now)!
            let start = Calendar.autoupdatingCurrent.date(bySettingHour: 9, minute: 0, second: 0, of: day)!
            return [AppEvent(id: "agenda-\(offset)", calendarIdentifier: "work", calendarTitle: "Work", calendarColorHex: "#0088FF",
                             title: offset == 1 ? "Coffee with Alex" : "Project planning and weekly catch-up",
                             startDate: start, endDate: start.addingTimeInterval(3600), isAllDay: false),
                    AppEvent(id: "agenda-later-\(offset)", calendarIdentifier: "work", calendarTitle: "Work", calendarColorHex: "#0088FF",
                             title: "Afternoon review", startDate: start.addingTimeInterval(10800),
                             endDate: start.addingTimeInterval(14400), isAllDay: false)]
        }
        let standupStart = Calendar.autoupdatingCurrent.date(bySettingHour: 9, minute: 0, second: 0, of: now)!
        service.items.append(AppEvent(id: "standup", calendarIdentifier: "work", calendarTitle: "Work", calendarColorHex: "#0088FF",
            title: "Morning stand-up", startDate: standupStart, endDate: standupStart.addingTimeInterval(900), isAllDay: false))
        await state.refresh()
        try render(PopoverRootView(state: state), to: directory + "/calendar-agenda.png")
        try render(PopoverRootView(state: state), to: directory + "/calendar-agenda-dark.png", colorScheme: .dark)
        // The website hero shows the demo meetings on a regular calendar, where Join is available.
        service.items = [AppEvent(id: "hero-now", calendarIdentifier: "work", calendarTitle: "Work", calendarColorHex: "#3478F6",
                                  title: "Product review", startDate: now.addingTimeInterval(-1200), endDate: now.addingTimeInterval(900), isAllDay: false,
                                  url: URL(string: "https://meet.google.com/abc-defg-hij")),
                         AppEvent(id: "hero-next", calendarIdentifier: "work", calendarTitle: "Work", calendarColorHex: "#34A879",
                                  title: "Design check-in", startDate: now.addingTimeInterval(600), endDate: now.addingTimeInterval(2400), isAllDay: false,
                                  url: URL(string: "https://example.zoom.us/j/123456789"))]
        let oneOnOneStart = Calendar.autoupdatingCurrent.date(bySettingHour: 14, minute: 0, second: 0, of: now)!
        service.items.append(AppEvent(id: "hero-later", calendarIdentifier: "work", calendarTitle: "Work", calendarColorHex: "#0088FF",
            title: "1:1 with Sam", startDate: oneOnOneStart, endDate: oneOnOneStart.addingTimeInterval(1800), isAllDay: false))
        await state.refresh()
        try render(PopoverRootView(state: state), to: directory + "/calendar-marketing.png")
        try render(PopoverRootView(state: state), to: directory + "/calendar-marketing-dark.png", colorScheme: .dark)
        // The menu-bar title for the same moment, drawn with the item's own icon, font and text.
        let menuBarItem = HStack(spacing: 6) {
            Image(nsImage: StatusBarController.menuBarColumnImage())
            Text(state.statusTitle)
                .font(.system(size: 13, weight: .semibold))
        }
        .fixedSize()
        let itemSize = NSHostingView(rootView: menuBarItem).fittingSize
        try render(menuBarItem, to: directory + "/menu-bar.png", width: ceil(itemSize.width), height: 22, transparent: true)
        await state.setDemo(true)
        try render(PopoverRootView(state: state), to: directory + "/demo.png")
        try render(PopoverRootView(state: state), to: directory + "/demo-dark.png", colorScheme: .dark)
        await state.setDemo(false)
        state.settings.privacyMode = true
        try render(PopoverRootView(state: state), to: directory + "/privacy.png")
        state.settings.privacyMode = false
        let loginService = RenderLoginItemService()
        let loginItem = LoginItemController(defaults: defaults, service: loginService)
        try render(OnboardingView(state: state, login: loginItem).frame(width: PopoverLayout.width, height: PopoverLayout.height), to: directory + "/onboarding-setup.png")
        try render(OnboardingView(state: state, login: loginItem).frame(width: PopoverLayout.width, height: PopoverLayout.height), to: directory + "/onboarding-setup-dark.png", colorScheme: .dark)
        for (file, access) in [("onboarding", CalendarAccessState.notDetermined),
                               ("onboarding-denied", .denied), ("onboarding-write-only", .writeOnly),
                               ("onboarding-restricted", .restricted),
                               ("onboarding-error", .failed("Calendar is temporarily unavailable. Please try again.")),
                               ("onboarding-checking", .unknown), ("onboarding-requesting", .requesting)] {
            service.access = access
            await state.refresh()
            try render(OnboardingView(state: state, login: loginItem).frame(width: PopoverLayout.width, height: PopoverLayout.height), to: directory + "/\(file).png")
            try render(OnboardingView(state: state, login: loginItem).frame(width: PopoverLayout.width, height: PopoverLayout.height), to: directory + "/\(file)-dark.png", colorScheme: .dark)
        }
        service.access = .fullAccess
        service.calendarItems = [CalendarInfo(id: "work", title: "Work calendar with a deliberately long name that should wrap", colorHex: "#0088FF", sourceTitle: "iCloud"),
                                 CalendarInfo(id: "personal", title: "Personal", colorHex: "#FF8800")]
        await state.refresh()
        try render(OnboardingView(state: state, login: loginItem).frame(width: PopoverLayout.width, height: PopoverLayout.height), to: directory + "/onboarding-long-calendar.png")
        service.calendarItems = []
        await state.refresh()
        try render(OnboardingView(state: state, login: loginItem).frame(width: PopoverLayout.width, height: PopoverLayout.height), to: directory + "/onboarding-no-calendars.png")
        // Settings panes, with several accounts and repeated calendar names as in real use.
        service.calendarItems = [
            CalendarInfo(id: "icloud-family", title: "Family", colorHex: "#FF3B30", sourceIdentifier: "icloud", sourceTitle: "iCloud"),
            CalendarInfo(id: "icloud-personal", title: "Personal", colorHex: "#007AFF", sourceIdentifier: "icloud", sourceTitle: "iCloud"),
            CalendarInfo(id: "icloud-work", title: "Work", colorHex: "#34C759", sourceIdentifier: "icloud", sourceTitle: "iCloud"),
            CalendarInfo(id: "google-family", title: "Family", colorHex: "#AF52DE", sourceIdentifier: "google", sourceTitle: "Google"),
            CalendarInfo(id: "google-team", title: "Team meetings", colorHex: "#FF9500", sourceIdentifier: "google", sourceTitle: "Google"),
            CalendarInfo(id: "other-birthdays", title: "Birthdays", colorHex: "#8E8E93", sourceIdentifier: "other", sourceTitle: "Other"),
        ]
        await state.refresh()
        state.settings.selectedCalendarIDs = ["icloud-family", "icloud-work", "google-team"]
        for pane in SettingsPane.allCases {
            try renderPane(pane, state: state, loginItem: loginItem, name: "settings-\(pane.rawValue)")
        }
        state.settings.setSeparateMenuBarCalendars(true)
        try renderPane(.meetings, state: state, loginItem: loginItem, name: "settings-meetings-separate")
        try render(CountdownCalendarsSheet(state: state, groups: CalendarAccountGroup.groups(for: state.calendars)),
                   to: directory + "/settings-countdown-sheet.png", width: 440, height: 520)
        state.settings.remindersEnabled = true
        try renderPane(.reminders, state: state, loginItem: loginItem, name: "settings-reminders-on")
        state.settings.remindersEnabled = false
        loginService.status = .requiresApproval
        loginItem.refresh()
        try renderPane(.general, state: state, loginItem: loginItem, name: "settings-general-approval")
        // States the marketing captures do not cover: a free day, the link chooser and the reminder panel.
        service.items = []
        await state.refresh()
        try render(PopoverRootView(state: state), to: directory + "/empty.png")
        try render(PopoverRootView(state: state), to: directory + "/empty-dark.png", colorScheme: .dark)
        let multiLink = AppEvent(id: "multi", calendarIdentifier: "work", calendarTitle: "Work", calendarColorHex: "#0088FF",
            title: "Quarterly planning", startDate: now.addingTimeInterval(300), endDate: now.addingTimeInterval(3900), isAllDay: false,
            url: URL(string: "https://meet.google.com/abc-defg-hij"),
            notes: "Backup: https://example.zoom.us/j/123456789")
        state.meetingChoice = multiLink
        try render(PopoverRootView(state: state), to: directory + "/meeting-choice.png")
        try render(PopoverRootView(state: state), to: directory + "/meeting-choice-dark.png", colorScheme: .dark)
        state.meetingChoice = nil
        for (suffix, appearance) in [("", ColorScheme.light), ("-dark", .dark)] {
            let panel = MeetingReminderView(title: "Quarterly planning", time: multiLink.startDate, join: {}, snooze: {}, dismiss: {},
                                            colorHex: "#0088FF", provider: "Google Meet", fixedNow: now)
            let height = NSHostingView(rootView: panel).fittingSize.height
            try render(panel, to: directory + "/reminder\(suffix).png", width: 420, height: height, colorScheme: appearance)
        }
    }

    /// Renders one Settings tab at the size it gives itself in the window.
    private func renderPane(_ pane: SettingsPane, state: AppState, loginItem: LoginItemController, name: String) throws {
        for (suffix, appearance) in [("", ColorScheme.light), ("-dark", .dark)] {
            let view = SettingsPaneView(pane: pane, state: state, loginItem: loginItem)
            let probe = NSHostingView(rootView: view)
            probe.layoutSubtreeIfNeeded()
            // The pane measures its content on the first pass, then settles to that height.
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
            probe.layoutSubtreeIfNeeded()
            let height = max(probe.fittingSize.height, 120)
            try render(view, to: directory(name, suffix), width: SettingsLayout.width, height: height, colorScheme: appearance)
        }
    }

    private func directory(_ name: String, _ suffix: String) -> String {
        let base = ProcessInfo.processInfo.environment["CALAHEAD_RENDER_DIR"] ?? ProcessInfo.processInfo.environment["MENUBAR_RENDER_DIR"] ?? NSTemporaryDirectory()
        return base + "/\(name)\(suffix).png"
    }

    private func render<V: View>(_ view: V, to path: String, width: CGFloat = PopoverLayout.width, height: CGFloat = PopoverLayout.height, colorScheme: ColorScheme = .light,
                                 transparent: Bool = false) throws {
        let host = NSHostingView(rootView: view.background(transparent ? Color.clear : Color(nsColor: .windowBackgroundColor))
            .environment(\.colorScheme, colorScheme)
            .environment(\.controlActiveState, .key))
        let appearance = try #require(NSAppearance(named: colorScheme == .dark ? .darkAqua : .aqua))
        host.appearance = appearance
        host.frame = NSRect(x: 0, y: 0, width: width, height: height)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = appearance
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        // One run-loop pass lets onAppear work, such as scrolling the agenda to now, land before capture.
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        host.layoutSubtreeIfNeeded()
        let bitmap = try captureBitmap(for: host)
        appearance.performAsCurrentDrawingAppearance {
            host.cacheDisplay(in: host.bounds, to: bitmap)
        }
        let data = try #require(bitmap.representation(using: .png, properties: [:]))
        try data.write(to: URL(fileURLWithPath: path))
    }
}

@MainActor
private final class RenderLoginItemService: LoginItemService {
    var status: SMAppService.Status = .notRegistered
    func register() throws {}
    func unregister() throws {}
    func openSettings() {}
}

@MainActor
private final class RenderCalendarService: CalendarService {
    var items: [AppEvent] = []
    var access: CalendarAccessState = .fullAccess
    var calendarItems = [CalendarInfo(id: "work", title: "Work", colorHex: "#0088FF", sourceTitle: "iCloud")]
    func currentAccessState() -> CalendarAccessState { access }
    func requestFullAccess() async -> CalendarAccessState { .notDetermined }
    func calendars() -> [CalendarInfo] { calendarItems }
    func events(from: Date, to: Date, selectedCalendarIDs: Set<String>) -> [AppEvent] { items }
    func openCalendar(for event: AppEvent?) {}
    func openCalendarPrivacySettings() {}
}

@MainActor
struct SettingsWindowTests {
    @Test func settingsWindowUsesToolbarTabsAndFitsEachPane() async throws {
        let name = testDefaultsName("CalAhead.SettingsWindow")
        let defaults = UserDefaults(suiteName: name)!
        defer { removeTestDefaults(defaults, named: name) }
        let state = AppState(settings: AppSettings(defaults: defaults), service: SettingsWindowCalendarService())
        await state.refresh()
        let controller = SettingsWindowController(state: state)
        let window = try #require(controller.window)
        let tabs = try #require(window.contentViewController as? SettingsTabViewController)
        #expect(tabs.tabStyle == .toolbar)
        #expect(tabs.tabViewItems.last?.label == "About")
        #expect(tabs.tabViewItems.map(\.label) == SettingsPane.allCases.map { $0.title })
        for (index, pane) in SettingsPane.allCases.enumerated() {
            tabs.selectedTabViewItemIndex = index
            tabs.fitWindowToSelection(animated: false)
            let size = window.contentRect(forFrameRect: window.frame).size
            #expect(window.title == pane.title)
            #expect(abs(size.width - SettingsLayout.width) < 1, "\(pane) width \(size.width)")
            #expect(size.height > 80 && size.height <= SettingsLayout.calendarsHeight + 1, "\(pane) height \(size.height)")
            try captureWindow(window, name: "window-\(pane.rawValue)")
        }
    }

    /// Draws the whole window, title bar and toolbar tabs included, for visual review.
    private func captureWindow(_ window: NSWindow, name: String) throws {
        guard let directory = ProcessInfo.processInfo.environment["CALAHEAD_RENDER_DIR"],
              let frameView = window.contentView?.superview else { return }
        for (suffix, appearanceName) in [("", NSAppearance.Name.aqua), ("-dark", .darkAqua)] {
            let appearance = try #require(NSAppearance(named: appearanceName))
            window.appearance = appearance
            frameView.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
            let bitmap = try captureBitmap(for: frameView)
            appearance.performAsCurrentDrawingAppearance {
                frameView.cacheDisplay(in: frameView.bounds, to: bitmap)
            }
            let data = try #require(bitmap.representation(using: .png, properties: [:]))
            try data.write(to: URL(fileURLWithPath: directory + "/\(name)\(suffix).png"))
        }
        window.appearance = nil
    }
}

@MainActor
private final class SettingsWindowCalendarService: CalendarService {
    func currentAccessState() -> CalendarAccessState { .fullAccess }
    func requestFullAccess() async -> CalendarAccessState { .fullAccess }
    func calendars() -> [CalendarInfo] {
        [CalendarInfo(id: "family", title: "Family", colorHex: "#FF3B30", sourceIdentifier: "icloud", sourceTitle: "iCloud"),
         CalendarInfo(id: "work", title: "Work", colorHex: "#34C759", sourceIdentifier: "icloud", sourceTitle: "iCloud"),
         CalendarInfo(id: "team", title: "Team meetings", colorHex: "#FF9500", sourceIdentifier: "google", sourceTitle: "Google")]
    }
    func events(from: Date, to: Date, selectedCalendarIDs: Set<String>) -> [AppEvent] { [] }
    func openCalendar(for event: AppEvent?) {}
    func openCalendarPrivacySettings() {}
}


@MainActor
private func captureBitmap(for view: NSView) throws -> NSBitmapImageRep {
    // Documentation captures can opt into Retina resolution without changing view geometry.
    let scale = max(1, min(3, Int(ProcessInfo.processInfo.environment["CALAHEAD_RENDER_SCALE"] ?? "1") ?? 1))
    let bitmap: NSBitmapImageRep
    if scale == 1 {
        bitmap = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
    } else {
        bitmap = try #require(NSBitmapImageRep(bitmapDataPlanes: nil,
            pixelsWide: Int(view.bounds.width) * scale, pixelsHigh: Int(view.bounds.height) * scale,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        bitmap.size = view.bounds.size
    }
    return bitmap
}
