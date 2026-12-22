import AppKit
import Combine
import EventKit
import Foundation
import CalAheadCore
import Testing
@testable import CalAhead

@MainActor
@Suite("App state integration")
struct AppStateTests {
    @Test func calendarStoreChangeOnWorkerQueueRefreshesPermissionAndClearsEvents() async throws {
        let center = NotificationCenter()
        let (state, service, defaults, name, now) = fixture(notificationCenter: center)
        defer { removeTestDefaults(defaults, named: name) }
        service.items = [event("one", start: now, end: now.addingTimeInterval(3600))]
        await state.refresh()
        #expect(!state.events.isEmpty)
        service.access = .denied
        await Task.detached {
            center.post(name: .EKEventStoreChanged, object: nil)
        }.value
        for _ in 0..<100 {
            if state.accessState == .denied { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(state.accessState == .denied)
        #expect(state.events.isEmpty)
    }

    @Test func permissionRequestStaysPendingDuringRefreshAndCannotBeDuplicated() async throws {
        let (state, service, defaults, name, _) = fixture()
        defer { removeTestDefaults(defaults, named: name) }
        service.access = .notDetermined
        service.suspendsPermissionRequest = true
        let request = Task { await state.requestCalendarAccess() }
        for _ in 0..<100 {
            if service.permissionContinuation != nil { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(state.accessState == .requesting)
        await state.refresh()
        #expect(state.accessState == .requesting)
        await state.requestCalendarAccess()
        #expect(service.accessRequests == 1)
        service.access = .fullAccess
        service.permissionContinuation?.resume(returning: .fullAccess)
        service.permissionContinuation = nil
        await request.value
        #expect(state.accessState == .fullAccess)
        #expect(!service.queries.isEmpty)
    }

    @Test func existingPermissionDoesNotTriggerAnotherRequest() async {
        let (state, service, defaults, name, _) = fixture()
        defer { removeTestDefaults(defaults, named: name) }
        await state.requestCalendarAccess()
        #expect(service.accessRequests == 0)
        #expect(state.accessState == .fullAccess)
    }

    @Test(arguments: [Notification.Name.NSCalendarDayChanged,
                      .NSSystemTimeZoneDidChange, NSWorkspace.didWakeNotification])
    func backgroundSystemNotificationRefreshesAndRollsOverDate(_ notification: Notification.Name) async throws {
        let name = testDefaultsName("CalAhead.Tests")
        let defaults = UserDefaults(suiteName: name)!
        defer { removeTestDefaults(defaults, named: name) }
        let service = FakeCalendarService()
        let center = NotificationCenter()
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let yesterday = Calendar.autoupdatingCurrent.date(byAdding: .day, value: -1, to: now)!
        let state = AppState(now: yesterday, settings: AppSettings(defaults: defaults),
                             service: service, nowProvider: { now },
                             notificationCenter: center, workspaceNotificationCenter: center)
        await state.refresh()
        service.queries = []

        // Reproduce macOS's midnight notification delivery on a worker thread.
        await Task.detached {
            center.post(name: notification, object: nil)
        }.value

        let today = Calendar.autoupdatingCurrent.startOfDay(for: now)
        for _ in 0..<100 {
            if state.selectedDate == today && !service.queries.isEmpty { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(!service.queries.isEmpty)
        #expect(state.selectedDate == today)
    }

    private func fixture(notificationCenter: NotificationCenter = .default) -> (AppState, FakeCalendarService, UserDefaults, String, Date) {
        let name = testDefaultsName("CalAhead.Tests")
        let defaults = UserDefaults(suiteName: name)!
        let service = FakeCalendarService()
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let settings = AppSettings(defaults: defaults)
        settings.configureDefaultCalendarsIfNeeded(["work"])
        let state = AppState(now: now, settings: settings, service: service, nowProvider: { now },
                             notificationCenter: notificationCenter)
        return (state, service, defaults, name, now)
    }

    @Test func distantMonthLoadsWithoutQueryingYearsBetween() async {
        let (state, service, defaults, name, now) = fixture()
        defer { removeTestDefaults(defaults, named: name) }
        await state.refresh()
        service.queries = []
        state.moveDisplayedMonth(by: 60)
        await state.refresh()
        #expect(service.queries.count == 2)
        #expect(service.queries.allSatisfy { $0.duration < 367 * 86400 })
        #expect(service.queries.contains { $0.contains(state.displayedMonth) })
        #expect(service.queries.contains { $0.contains(now) })
    }

    @Test func monthPagingKeepsDayOfMonthClampedToMonthLength() {
        let (state, _, defaults, name, _) = fixture()
        defer { removeTestDefaults(defaults, named: name) }
        let calendar = Calendar.autoupdatingCurrent
        let january31 = calendar.date(from: DateComponents(year: 2027, month: 1, day: 31))!
        state.selectDay(january31)
        state.moveDisplayedMonth(by: 1)
        #expect(calendar.dateComponents([.month, .day], from: state.selectedDate) == DateComponents(month: 2, day: 28))
        state.moveDisplayedMonth(by: 1)
        #expect(calendar.dateComponents([.month, .day], from: state.selectedDate) == DateComponents(month: 3, day: 28))
        #expect(calendar.isDate(state.displayedMonth, equalTo: state.selectedDate, toGranularity: .month))
    }

    @Test func selectingNeighbouringMonthDayShowsThatMonth() {
        let (state, _, defaults, name, _) = fixture()
        defer { removeTestDefaults(defaults, named: name) }
        let calendar = Calendar.autoupdatingCurrent
        let november = calendar.date(from: DateComponents(year: 2027, month: 11, day: 15, hour: 9))!
        state.selectDay(november)
        let monthBefore = state.displayedMonth
        let sameMonth = calendar.date(from: DateComponents(year: 2027, month: 11, day: 2))!
        state.selectDay(sameMonth)
        #expect(state.displayedMonth == monthBefore)
        let december = calendar.date(from: DateComponents(year: 2027, month: 12, day: 1))!
        state.selectDay(december)
        #expect(state.selectedDate == december)
        #expect(calendar.isDate(state.displayedMonth, equalTo: december, toGranularity: .month))
    }

    @Test func sameCountEditsRefreshDayCacheAndOpenDetails() async {
        let (state, service, defaults, name, now) = fixture()
        defer { removeTestDefaults(defaults, named: name) }
        service.items = [event("one", start: now, end: now.addingTimeInterval(3600))]
        await state.refresh()
        state.openEvent(service.items[0])
        let tomorrow = now.addingTimeInterval(86400)
        service.items = [event("one", start: tomorrow, end: tomorrow.addingTimeInterval(3600))]
        await state.refresh()
        #expect(state.events.count == 1)
        #expect(state.agendaByDay[Calendar.autoupdatingCurrent.startOfDay(for: now)] == nil)
        #expect(state.selectedEvent?.startDate == tomorrow)
        state.openEventInCalendar(service.items[0])
        #expect(service.opened?.startDate == tomorrow)
    }

    @Test func distantMonthDoesNotChangeMenuBarOrCurrentSummary() async {
        let (state, service, defaults, name, now) = fixture()
        defer { removeTestDefaults(defaults, named: name) }
        let distant = Calendar.autoupdatingCurrent.date(byAdding: .year, value: 5, to: now)!
        service.items = [event("far-away", start: distant, end: distant.addingTimeInterval(3600))]
        await state.refresh()
        let title = state.statusTitle
        let tooltip = state.statusTooltip
        state.moveDisplayedMonth(by: 60)
        await state.refresh()
        #expect(state.events.contains { $0.id == "far-away" })
        #expect(state.calendarCount(on: distant) == 1)
        #expect(state.statusTitle == title && state.statusTooltip == tooltip)
        #expect(state.ongoingEvent == nil && state.upcomingEvent == nil)
        state.selectToday()
        #expect(state.statusTitle == title)
    }

    @Test func currentEventsRemainAvailableWhileBrowsingDistantMonth() async {
        let (state, service, defaults, name, now) = fixture()
        defer { removeTestDefaults(defaults, named: name) }
        let calendar = Calendar.autoupdatingCurrent
        let yesterday = calendar.date(byAdding: .day, value: -1, to: now)!
        let distant = calendar.date(byAdding: .year, value: 5, to: now)!
        service.items = [
            event("overnight", start: yesterday, end: now.addingTimeInterval(3600)),
            event("soon", start: now.addingTimeInterval(600), end: now.addingTimeInterval(1800)),
            event("far-away", start: distant, end: distant.addingTimeInterval(3600))
        ]
        await state.refresh()
        let title = state.statusTitle
        state.moveDisplayedMonth(by: 60)
        await state.refresh()
        #expect(state.statusTitle == title)
        #expect(state.ongoingEvent?.id == "overnight")
        #expect(state.upcomingEvent?.id == "soon")
        #expect(state.statusTitle.hasPrefix("soon · "))
    }

    @Test func allDayDotsSurviveAgendaFilterAndCountCalendarsNotColors() async {
        let (state, service, defaults, name, now) = fixture()
        defer { removeTestDefaults(defaults, named: name) }
        service.items = [event("all", start: now, end: now.addingTimeInterval(3600), allDay: true)]
        await state.refresh()
        #expect(state.agendaByDay.isEmpty)
        #expect(state.calendarCount(on: now) == 1)
        #expect(state.dayHasEvents(now).count == 1)
    }

    @Test func permissionLossClearsCachedEventsAndDetails() async {
        let (state, service, defaults, name, now) = fixture()
        defer { removeTestDefaults(defaults, named: name) }
        service.items = [event("one", start: now, end: now.addingTimeInterval(3600))]
        await state.refresh()
        state.openEvent(service.items[0])
        service.access = .denied
        await state.refresh()
        #expect(state.events.isEmpty && state.agendaByDay.isEmpty && state.daySummaries.isEmpty)
        #expect(state.selectedEvent == nil && state.ongoingEvent == nil)
    }

    @Test func separateMenuCalendarsDoNotLeakIntoAgenda() async {
        let (state, service, defaults, name, now) = fixture()
        defer { removeTestDefaults(defaults, named: name) }
        state.settings.setSeparateMenuBarCalendars(true)
        state.settings.menuBarCalendarIDs = ["personal"]
        service.items = [event("personal-event", calendarID: "personal", start: now, end: now.addingTimeInterval(3600))]
        await state.refresh()
        #expect(state.statusTitle.contains("personal-event"))
        #expect(state.agendaByDay.isEmpty)
    }

    @Test func oldSettingsMigrateWithoutChangingSelection() {
        let name = testDefaultsName("CalAhead.Tests")
        let defaults = UserDefaults(suiteName: name)!
        defer { removeTestDefaults(defaults, named: name) }
        defaults.set(["work"], forKey: "selectedCalendarIDs")
        defaults.set(true, forKey: "hasConfiguredCalendars")
        let settings = AppSettings(defaults: defaults)
        #expect(settings.effectiveMenuBarCalendarIDs == ["work"])
        settings.setSeparateMenuBarCalendars(true)
        #expect(settings.menuBarCalendarIDs == ["work"])
        settings.menuBarCalendarIDs = []
        let reloaded = AppSettings(defaults: defaults)
        #expect(reloaded.effectiveMenuBarCalendarIDs.isEmpty)
        #expect(reloaded.selectedCalendarIDs == ["work"])
    }

    @Test func forwardPagingReusesLoadedEventsAndBackwardPagingFetches() async {
        let (state, service, defaults, name, now) = fixture()
        defer { removeTestDefaults(defaults, named: name) }
        let nextMonth = Calendar.autoupdatingCurrent.date(byAdding: .month, value: 1, to: now)!
        service.items = [event("later", start: nextMonth, end: nextMonth.addingTimeInterval(3600))]
        await state.refresh()
        service.queries = []
        state.moveDisplayedMonth(by: 1)
        await state.waitForScheduledReload()
        #expect(service.queries.isEmpty)
        #expect(state.calendarCount(on: nextMonth) == 1)
        state.moveDisplayedMonth(by: -2)
        await state.waitForScheduledReload()
        #expect(!service.queries.isEmpty)
    }

    @Test func backwardPagingReadsOnlyMissingDaysAndKeepsEverythingLoaded() async {
        let (state, service, defaults, name, now) = fixture()
        defer { removeTestDefaults(defaults, named: name) }
        let calendar = Calendar.autoupdatingCurrent
        let past = calendar.date(byAdding: .month, value: -3, to: now)!
        service.items = [event("past", start: past, end: past.addingTimeInterval(3600)),
                         event("soon", start: now.addingTimeInterval(600), end: now.addingTimeInterval(1800))]
        await state.refresh()
        #expect(state.events.map(\.id) == ["soon"])
        service.queries = []
        state.moveDisplayedMonth(by: -3)
        await state.waitForScheduledReload()
        #expect(service.queries.count == 1)
        #expect(service.queries.allSatisfy { $0.duration < 130 * 86400 })
        #expect(state.events.map(\.id) == ["past", "soon"])
        #expect(state.calendarCount(on: past) == 1)
        #expect(state.upcomingEvent?.id == "soon")
        service.queries = []
        state.selectToday()
        await state.waitForScheduledReload()
        #expect(service.queries.isEmpty)
        // Losing access while paging still clears everything.
        service.access = .denied
        state.moveDisplayedMonth(by: -12)
        await state.waitForScheduledReload()
        #expect(state.accessState == .denied && state.events.isEmpty)
    }

    @Test func calendarChoiceIsNotLostWhenPagingRightAway() async {
        let (state, service, defaults, name, now) = fixture()
        defer { removeTestDefaults(defaults, named: name) }
        service.items = [event("personal-event", calendarID: "personal", start: now.addingTimeInterval(600), end: now.addingTimeInterval(1800))]
        state.setCalendar("personal", isSelected: false)
        await state.waitForScheduledReload()
        await state.refresh()
        #expect(state.events.isEmpty)
        state.setCalendar("personal", isSelected: true)
        state.moveDisplayedMonth(by: -1)
        await state.waitForScheduledReload()
        await state.waitForScheduledReload()
        #expect(state.events.map(\.id) == ["personal-event"])
    }

    @Test func unchangedRefreshPublishesOnlyTheClockText() async {
        let (state, service, defaults, name, now) = fixture()
        defer { removeTestDefaults(defaults, named: name) }
        service.items = [event("soon", start: now.addingTimeInterval(600), end: now.addingTimeInterval(1800))]
        await state.refresh()
        var updates = 0
        let observer = state.objectWillChange.sink { updates += 1 }
        await state.refresh()
        #expect(updates == 1)
        service.items = []
        await state.refresh()
        #expect(updates > 2 && state.events.isEmpty)
        observer.cancel()
    }

    @Test func joinShortcutExplainsWhyNothingOpened() async {
        let (state, service, defaults, name, now) = fixture()
        defer { removeTestDefaults(defaults, named: name) }
        var reveals = 0
        state.revealPopover = { reveals += 1 }
        await state.refresh()
        state.joinDisplayedMeeting()
        #expect(state.message?.contains("no current or upcoming meeting") == true)
        service.items = [event("no-link", start: now.addingTimeInterval(600), end: now.addingTimeInterval(1800))]
        await state.refresh()
        state.message = nil
        state.joinDisplayedMeeting()
        #expect(state.message?.contains("no call link") == true)
        #expect(reveals == 2)
        #expect(state.settings.openedOccurrences.isEmpty)
    }

    @Test func reopeningThePopoverSoonReusesTheLoadUntilAccessOrTimeChanges() async {
        let name = testDefaultsName("CalAhead.Tests")
        let defaults = UserDefaults(suiteName: name)!
        defer { removeTestDefaults(defaults, named: name) }
        let service = FakeCalendarService()
        let clock = TestClock(now: Date(timeIntervalSince1970: 1_800_000_000))
        let settings = AppSettings(defaults: defaults)
        settings.configureDefaultCalendarsIfNeeded(["work"])
        let state = AppState(now: clock.now, settings: settings, service: service, nowProvider: { clock.now },
                             notificationCenter: NotificationCenter())
        await state.prepareForPresentation()
        #expect(!service.queries.isEmpty)
        service.queries = []
        clock.now += 30
        await state.prepareForPresentation()
        #expect(service.queries.isEmpty)
        clock.now += AppState.freshnessInterval
        await state.prepareForPresentation()
        #expect(!service.queries.isEmpty)
        service.queries = []
        service.access = .denied
        await state.prepareForPresentation()
        #expect(state.accessState == .denied)
    }

    @Test func displaySettingsUpdateWithoutRefetchingButCalendarChoicesRefetch() async {
        let (state, service, defaults, name, now) = fixture()
        defer { removeTestDefaults(defaults, named: name) }
        service.items = [
            event("timed", start: now.addingTimeInterval(600), end: now.addingTimeInterval(1800)),
            event("holiday", start: now, end: now.addingTimeInterval(86400), allDay: true)
        ]
        await state.refresh()
        service.queries = []
        state.settings.menuBarWidth = .wide
        state.settings.privacyMode = true
        await state.waitForScheduledReload()
        #expect(service.queries.isEmpty)
        #expect(!state.statusTitle.contains("timed"))
        let today = Calendar.autoupdatingCurrent.startOfDay(for: now)
        #expect(state.agendaByDay[today]?.contains { $0.id == "holiday" } != true)
        state.settings.includeAllDayInAgenda = true
        await state.waitForScheduledReload()
        #expect(service.queries.isEmpty)
        #expect(state.agendaByDay[today]?.contains { $0.id == "holiday" } == true)
        state.settings.openedOccurrences.insert("unrelated|0")
        await state.waitForScheduledReload()
        #expect(service.queries.isEmpty)
        state.setCalendar("personal", isSelected: true)
        await state.waitForScheduledReload()
        #expect(!service.queries.isEmpty)
    }

    @Test func loadingPrunesReminderStateForLongPastMeetings() async {
        let (state, service, defaults, name, now) = fixture()
        defer { removeTestDefaults(defaults, named: name) }
        let current = event("current", start: now.addingTimeInterval(600), end: now.addingTimeInterval(1800))
        let lastWeek = "past|\(now.addingTimeInterval(-8 * 86400).timeIntervalSinceReferenceDate)"
        let yesterday = "recent|\(now.addingTimeInterval(-86400).timeIntervalSinceReferenceDate)"
        service.items = [current]
        state.settings.mutedOccurrences = [lastWeek, yesterday, current.occurrenceID]
        state.settings.openedOccurrences = [lastWeek]
        state.settings.alertedOccurrences = [lastWeek, yesterday]
        state.settings.snoozedOccurrences = [lastWeek: now, yesterday: now]
        await state.refresh()
        #expect(state.settings.mutedOccurrences == [yesterday, current.occurrenceID])
        #expect(state.settings.openedOccurrences.isEmpty)
        #expect(state.settings.alertedOccurrences == [yesterday])
        #expect(Set(state.settings.snoozedOccurrences.keys) == [yesterday])
        let reloaded = AppSettings(defaults: defaults)
        #expect(reloaded.mutedOccurrences == [yesterday, current.occurrenceID])
    }

    @Test func unmuteRestoresTheReminderSetting() async {
        let (state, service, defaults, name, now) = fixture()
        defer { removeTestDefaults(defaults, named: name) }
        let meeting = event("meeting", start: now.addingTimeInterval(600), end: now.addingTimeInterval(1800))
        service.items = [meeting]
        await state.refresh()
        state.mute(meeting)
        #expect(state.settings.mutedOccurrences.contains(meeting.occurrenceID))
        state.unmute(meeting)
        #expect(!state.settings.mutedOccurrences.contains(meeting.occurrenceID))
    }

    private func event(_ id: String, calendarID: String = "work", start: Date, end: Date, allDay: Bool = false) -> AppEvent {
        AppEvent(id: id, calendarIdentifier: calendarID, calendarTitle: calendarID,
                 calendarColorHex: "#FF0000", title: id, startDate: start, endDate: end, isAllDay: allDay)
    }
}

@MainActor
private final class TestClock {
    var now: Date
    init(now: Date) { self.now = now }
}

@MainActor
private final class FakeCalendarService: CalendarService {
    var access: CalendarAccessState = .fullAccess
    var items: [AppEvent] = []
    var queries: [DateInterval] = []
    var opened: AppEvent?
    var accessRequests = 0
    var suspendsPermissionRequest = false
    var permissionContinuation: CheckedContinuation<CalendarAccessState, Never>?
    func currentAccessState() -> CalendarAccessState { access }
    func requestFullAccess() async -> CalendarAccessState {
        accessRequests += 1
        if suspendsPermissionRequest {
            return await withCheckedContinuation { permissionContinuation = $0 }
        }
        return access
    }
    func calendars() -> [CalendarInfo] {
        [CalendarInfo(id: "work", title: "Work", colorHex: "#FF0000"),
         CalendarInfo(id: "personal", title: "Personal", colorHex: "#FF0000")]
    }
    func events(from: Date, to: Date, selectedCalendarIDs: Set<String>) -> [AppEvent] {
        queries.append(DateInterval(start: from, end: to))
        return items.filter { selectedCalendarIDs.contains($0.calendarIdentifier) && $0.startDate < to && $0.endDate > from }
    }
    func openCalendar(for event: AppEvent?) { opened = event }
    func openCalendarPrivacySettings() {}
}
