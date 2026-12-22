import Foundation
import Testing
import CalAheadCore
@testable import CalAhead

@MainActor
struct MeetingIntegrationTests {
    @Test func olderCalendarLoadCannotReplaceNewSelection() async throws {
        let name = testDefaultsName("Meeting.Stale")
        let defaults = UserDefaults(suiteName: name)!
        defer { removeTestDefaults(defaults, named: name) }
        let settings = AppSettings(defaults: defaults)
        settings.configureDefaultCalendarsIfNeeded(["work"])
        let service = SuspendedCalendarService()
        let state = AppState(settings: settings, service: service)
        let old = Task { await state.refresh() }
        while service.continuation == nil { await Task.yield() }
        settings.selectedCalendarIDs = ["personal"]
        await state.refresh()
        #expect(state.events.map(\.calendarIdentifier) == ["personal"])
        service.continuation?.resume(returning: [service.event(calendar: "work")])
        service.continuation = nil
        await old.value
        #expect(state.events.map(\.calendarIdentifier) == ["personal"])
    }

    @Test func joinsUseCurrentSnapshotAndPrivacyHidesTitles() async {
        let name = testDefaultsName("Meeting.Join")
        let defaults = UserDefaults(suiteName: name)!
        defer { removeTestDefaults(defaults, named: name) }
        let settings = AppSettings(defaults: defaults)
        let service = SuspendedCalendarService(); service.suspendFirst = false
        var opened: [URL] = []
        let state = AppState(settings: settings, service: service, openURL: { opened.append($0); return true })
        await state.refresh()
        let event = service.event(calendar: "work")
        state.join(event)
        #expect(opened.count == 1)
        #expect(settings.openedOccurrences.contains(event.occurrenceID))
        settings.privacyMode = true
        await state.refresh()
        #expect(!state.statusTitle.contains("Private title"))
        #expect(!state.statusTooltip.contains("Private title"))
        service.access = .denied
        await state.refresh()
        state.openMeeting(event.meetingLinks[0], event: event)
        #expect(opened.count == 1)
        #expect(state.events.isEmpty)
        await state.setDemo(true)
        state.join(state.events[0])
        #expect(opened.count == 1)
    }

    @Test func syntheticLargeCalendarRefreshMeasurement() async {
        guard ProcessInfo.processInfo.environment["CALAHEAD_MEASURE"] != nil
            || ProcessInfo.processInfo.environment["MENUBAR_MEASURE"] != nil else { return }
        let name = testDefaultsName("Meeting.Performance")
        let defaults = UserDefaults(suiteName: name)!
        defer { removeTestDefaults(defaults, named: name) }
        for count in [100, 20000] {
            let service = SyntheticCalendarService(count: count)
            let state = AppState(settings: AppSettings(defaults: defaults), service: service)
            let start = ContinuousClock.now
            await state.refresh()
            print("Synthetic refresh: \(count) events, \(start.duration(to: .now))")
            #expect(state.events.count == count)
        }
    }
}

@MainActor
private final class SuspendedCalendarService: CalendarService {
    var access: CalendarAccessState = .fullAccess
    var suspendFirst = true
    var continuation: CheckedContinuation<[AppEvent], Never>?
    let now = Date()
    func event(calendar: String) -> AppEvent {
        AppEvent(id: calendar, calendarIdentifier: calendar, calendarTitle: calendar, calendarColorHex: "#123456", title: "Private title", startDate: now.addingTimeInterval(600), endDate: now.addingTimeInterval(3600), isAllDay: false, notes: "https://meet.google.com/abc-defg-hij")
    }
    func currentAccessState() -> CalendarAccessState { access }
    func requestFullAccess() async -> CalendarAccessState { access }
    func calendars() async -> [CalendarInfo] { ["work", "personal"].map { CalendarInfo(id: $0, title: $0, colorHex: "#123456") } }
    func events(from: Date, to: Date, selectedCalendarIDs: Set<String>) async -> [AppEvent] {
        if suspendFirst { suspendFirst = false; return await withCheckedContinuation { continuation = $0 } }
        return selectedCalendarIDs.sorted().map { event(calendar: $0) }
    }
    func openCalendar(for event: AppEvent?) {}
    func openCalendarPrivacySettings() {}
}

@MainActor
private final class SyntheticCalendarService: CalendarService {
    let items: [AppEvent]
    init(count: Int) {
        let now = Date()
        items = (0..<count).map { index in
            let start = now.addingTimeInterval(Double(index % 28) * 86400)
            return AppEvent(id: String(index), calendarIdentifier: "synthetic", calendarTitle: "Synthetic", calendarColorHex: "#123456", title: "Fixture", startDate: start, endDate: start.addingTimeInterval(3600), isAllDay: false)
        }
    }
    func currentAccessState() -> CalendarAccessState { .fullAccess }
    func requestFullAccess() async -> CalendarAccessState { .fullAccess }
    func calendars() async -> [CalendarInfo] { [.init(id: "synthetic", title: "Synthetic", colorHex: "#123456")] }
    func events(from: Date, to: Date, selectedCalendarIDs: Set<String>) async -> [AppEvent] { items }
    func openCalendar(for event: AppEvent?) {}
    func openCalendarPrivacySettings() {}
}
