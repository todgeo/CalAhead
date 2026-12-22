import Foundation
import Testing
import CalAheadCore
@testable import CalAhead

@MainActor
struct ReminderCoordinatorTests {
    @Test func duePendingReminderIsPreservedAndDeliveredOccurrenceDoesNotRepeat() async {
        let name = "CalAhead.Reminders.\(UUID())"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let now = Date()
        let settings = AppSettings(defaults: defaults)
        settings.remindersEnabled = true; settings.reminderLeadMinutes = 5
        let state = AppState(now: now, settings: settings, service: ReminderCalendarService())
        await state.refresh()
        let sink = FakeReminderNotifications()
        let coordinator = ReminderCoordinator(state: state, notifications: sink)
        state.reminders = coordinator
        let event = AppEvent(id: "fixture", calendarIdentifier: "work", calendarTitle: "Work", calendarColorHex: "#123456", title: "Invented meeting", startDate: now.addingTimeInterval(600), endDate: now.addingTimeInterval(1200), isAllDay: false, notes: "https://meet.google.com/abc-defg-hij")
        coordinator.reconcile(events: [event], now: now)
        await coordinator.waitForReconciliation()
        #expect(sink.schedules == 1 && sink.pending.contains(event.occurrenceID))
        coordinator.reconcile(events: [event], now: now.addingTimeInterval(301))
        await coordinator.waitForReconciliation()
        #expect(sink.schedules == 1 && sink.pending.contains(event.occurrenceID))
        sink.pending = []; sink.delivered = [event.occurrenceID]
        coordinator.reconcile(events: [event], now: now.addingTimeInterval(302))
        await coordinator.waitForReconciliation()
        #expect(sink.schedules == 1 && sink.pending.isEmpty)
        #expect(settings.alertedOccurrences.contains(event.occurrenceID))
    }
    @Test func wakeCatchUpThenCancellationRemovesOnlyStalePendingRequests() async {
        let name = "CalAhead.Reminders.\(UUID())"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let now = Date()
        let settings = AppSettings(defaults: defaults)
        settings.remindersEnabled = true; settings.reminderLeadMinutes = 5
        let state = AppState(now: now, settings: settings, service: ReminderCalendarService())
        await state.refresh()
        let sink = FakeReminderNotifications()
        let coordinator = ReminderCoordinator(state: state, notifications: sink)
        state.reminders = coordinator
        let event = AppEvent(id: "fixture", calendarIdentifier: "work", calendarTitle: "Work", calendarColorHex: "#123456", title: "Invented meeting", startDate: now.addingTimeInterval(120), endDate: now.addingTimeInterval(1200), isAllDay: false, notes: "https://meet.google.com/abc-defg-hij")
        coordinator.reconcile(events: [event], now: now)
        await coordinator.waitForReconciliation()
        #expect(sink.schedules == 1)
        #expect(sink.lastFire == now.addingTimeInterval(1))
        coordinator.reconcile(events: [], now: now)
        await coordinator.waitForReconciliation()
        #expect(sink.pending.isEmpty)
    }
    @Test func privacyChangeReplacesPendingContentAndRevokedAccessClearsReminders() async {
        let name = "CalAhead.Reminders.\(UUID())"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let now = Date()
        let settings = AppSettings(defaults: defaults)
        settings.remindersEnabled = true; settings.setCalendar("work", isSelected: true)
        let service = ReminderCalendarService()
        let event = AppEvent(id: "fixture", calendarIdentifier: "work", calendarTitle: "Work", calendarColorHex: "#123456", title: "Invented meeting", startDate: now.addingTimeInterval(600), endDate: now.addingTimeInterval(1200), isAllDay: false, notes: "https://meet.google.com/abc-defg-hij")
        service.items = [event]
        let state = AppState(now: now, settings: settings, service: service, nowProvider: { now })
        await state.refresh()
        let sink = FakeReminderNotifications()
        let coordinator = ReminderCoordinator(state: state, notifications: sink)
        state.reminders = coordinator
        coordinator.reconcile(events: [event], now: now)
        await coordinator.waitForReconciliation()
        sink.delivered = ["stale-delivered"]
        settings.privacyMode = true
        await state.waitForScheduledReload()
        await coordinator.waitForReconciliation()
        #expect(sink.schedules == 2 && sink.lastPrivacy == true && sink.delivered.isEmpty)
        service.access = .denied
        await state.refresh()
        coordinator.reconcile(events: [event], now: now)
        await coordinator.waitForReconciliation()
        #expect(sink.pending.isEmpty && sink.delivered.isEmpty)
    }
    @Test func changingDisplaySettingsPreservesPendingReminderThroughAppStateRefresh() async {
        let name = "CalAhead.Reminders.\(UUID())"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let now = Date()
        let settings = AppSettings(defaults: defaults)
        settings.remindersEnabled = true; settings.setCalendar("work", isSelected: true)
        let service = ReminderCalendarService()
        let event = AppEvent(id: "fixture", calendarIdentifier: "work", calendarTitle: "Work", calendarColorHex: "#123456", title: "Invented meeting", startDate: now.addingTimeInterval(600), endDate: now.addingTimeInterval(1200), isAllDay: false, notes: "https://meet.google.com/abc-defg-hij")
        service.items = [event]
        let state = AppState(now: now, settings: settings, service: service, nowProvider: { now })
        await state.refresh()
        let sink = FakeReminderNotifications()
        let coordinator = ReminderCoordinator(state: state, notifications: sink)
        state.reminders = coordinator
        await state.refresh()
        await coordinator.waitForReconciliation()
        #expect(sink.schedules == 1 && sink.pending.contains(event.occurrenceID))
        settings.menuBarWidth = .wide
        await state.waitForScheduledReload()
        await coordinator.waitForReconciliation()
        #expect(sink.schedules == 1 && sink.pending.contains(event.occurrenceID))
    }
    @Test func unmutingReschedulesTheReminder() async {
        let name = "CalAhead.Reminders.\(UUID())"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let now = Date()
        let settings = AppSettings(defaults: defaults)
        settings.remindersEnabled = true
        settings.setCalendar("work", isSelected: true)
        let service = ReminderCalendarService()
        let event = AppEvent(id: "fixture", calendarIdentifier: "work", calendarTitle: "Work", calendarColorHex: "#123456", title: "Invented meeting", startDate: now.addingTimeInterval(600), endDate: now.addingTimeInterval(1200), isAllDay: false, notes: "https://meet.google.com/abc-defg-hij")
        service.items = [event]
        let state = AppState(now: now, settings: settings, service: service, nowProvider: { now })
        let sink = FakeReminderNotifications()
        let coordinator = ReminderCoordinator(state: state, notifications: sink)
        state.reminders = coordinator
        await state.refresh()
        await coordinator.waitForReconciliation()
        #expect(sink.pending.contains(event.occurrenceID))
        state.mute(event)
        await state.waitForScheduledReload()
        await coordinator.waitForReconciliation()
        #expect(!sink.pending.contains(event.occurrenceID))
        state.unmute(event)
        await state.waitForScheduledReload()
        await coordinator.waitForReconciliation()
        #expect(sink.pending.contains(event.occurrenceID))
    }
}
@MainActor
private final class FakeReminderNotifications: ReminderNotificationService {
    var pending: Set<String> = []
    var delivered: Set<String> = []
    var schedules = 0
    var lastFire: Date?
    var lastPrivacy: Bool?
    func pendingIDs() async -> Set<String> { pending }
    func deliveredIDs() async -> Set<String> { delivered }
    func schedule(_ request: ReminderRequest, privacy: Bool) async -> Bool {
        schedules += 1; lastFire = request.fireDate; lastPrivacy = privacy; pending.insert(request.id); return true
    }
    func removePending(_ ids: [String]) { pending.subtract(ids) }
    func removeDelivered(_ ids: [String]) { delivered.subtract(ids) }
    func cancelAll() { pending = []; delivered = [] }
}
@MainActor
private final class ReminderCalendarService: CalendarService {
    var access: CalendarAccessState = .fullAccess
    var items: [AppEvent] = []
    func currentAccessState() -> CalendarAccessState { access }
    func requestFullAccess() async -> CalendarAccessState { access }
    func calendars() async -> [CalendarInfo] { [] }
    func events(from: Date, to: Date, selectedCalendarIDs: Set<String>) async -> [AppEvent] { items }
    func openCalendar(for event: AppEvent?) {}
    func openCalendarPrivacySettings() {}
}
