import AppKit
import Combine
import EventKit
import Foundation
import CalAheadCore

@MainActor
final class AppState: ObservableObject {
    @Published private(set) var accessState: CalendarAccessState = .unknown
    @Published private(set) var calendars: [CalendarInfo] = []
    @Published private(set) var events: [AppEvent] = []
    @Published private(set) var statusTitle = "Calendar"
    @Published var selectedEvent: AppEvent?
    @Published private(set) var agendaByDay: [Date: [AppEvent]] = [:]
    @Published private(set) var daySummaries: [Date: CalendarDaySummary] = [:]
    @Published private(set) var ongoingEvent: AppEvent?
    @Published private(set) var upcomingEvent: AppEvent?
    @Published private(set) var statusTooltip = "Calendar"
    @Published var displayedMonth: Date {
        didSet {
            if displayedMonth != oldValue { scheduleReload() }
        }
    }
    @Published var selectedDate: Date

    @Published var isDemo = false
    @Published var meetingChoice: AppEvent?
    @Published var message: String?
    @Published private(set) var isLoading = false
    var reminders: ReminderCoordinator?
    var showSettings: (() -> Void)?
    var revealPopover: (() -> Void)?
    private var applyingDefaults = false
    private var revision = 0
    private var reloadTask: Task<Void, Never>?
    private let openURL: (URL) -> Bool
    let settings: AppSettings

    private let service: any CalendarService
    private let nowProvider: () -> Date
    private let notificationCenter: NotificationCenter
    private let workspaceNotificationCenter: NotificationCenter
    private let formatter = CountdownFormatter()
    private let calendar = Calendar.autoupdatingCurrent
    private var lastKnownToday: Date
    private var calendarRefreshTimer: Timer?
    private var statusRefreshTimer: Timer?
    private var cancellables = Set<AnyCancellable>()
    private var isRequestingCalendarAccess = false

    init(now: Date = Date(), settings: AppSettings = AppSettings(), service: any CalendarService = EventKitCalendarService(), nowProvider: @escaping () -> Date = Date.init,
         notificationCenter: NotificationCenter = .default,
         workspaceNotificationCenter: NotificationCenter = NSWorkspace.shared.notificationCenter,
         openURL: @escaping (URL) -> Bool = { NSWorkspace.shared.open($0) }) {
        self.openURL = openURL
        self.nowProvider = nowProvider
        self.notificationCenter = notificationCenter
        self.workspaceNotificationCenter = workspaceNotificationCenter
        self.settings = settings
        self.service = service
        let startOfToday = Calendar.autoupdatingCurrent.startOfDay(for: now)
        self.displayedMonth = startOfToday
        self.selectedDate = startOfToday
        self.lastKnownToday = startOfToday

        bindSettings()
        bindSystemChanges()
    }

    func start() async {
        await refresh()
        scheduleCalendarRefreshTimer()
        scheduleStatusRefreshTimer()
    }

    func prepareForPresentation() async {
        updateDateContext(now: nowProvider())
        await refresh()
    }

    func refresh() async {
        guard !isRequestingCalendarAccess else { return }
        accessState = service.currentAccessState()
        await reloadCalendarData()
    }

    /// After an error, ask again if macOS still hasn't decided; otherwise re-read the current state.
    func retryCalendarAccess() async {
        if service.currentAccessState() == .notDetermined {
            await requestCalendarAccess()
        } else {
            await refresh()
        }
    }

    func requestCalendarAccess() async {
        guard !isRequestingCalendarAccess else { return }
        if service.currentAccessState().canReadEvents {
            await refresh()
            return
        }
        isRequestingCalendarAccess = true
        defer { isRequestingCalendarAccess = false }
        accessState = .requesting
        accessState = await service.requestFullAccess()
        await reloadCalendarData()
    }

    func openCalendarPrivacySettings() {
        service.openCalendarPrivacySettings()
    }

    private func scheduleReload() {
        revision += 1
        reloadTask?.cancel()
        reloadTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(40))
            guard !Task.isCancelled else { return }
            if let self { self.updateStatusTitle(now: self.nowProvider()) }
            await self?.refresh()
            self?.scheduleCalendarRefreshTimer()
        }
    }

    func waitForScheduledReload() async { await reloadTask?.value }

    private func reloadCalendarData() async {
        revision += 1
        let generation = revision
        isLoading = true
        defer { if generation == revision { isLoading = false } }

        let now = nowProvider()

        if isDemo {
            calendars = [CalendarInfo(id: "demo", title: "Demo calendar", colorHex: "#3478F6")]
            events = DemoSchedule.events(now: now)
            await rebuildDayCache()
            guard generation == revision else { return }
            updateStatusTitle(now: now)
            return
        }
        guard accessState.canReadEvents else {
            reminders?.cancelAll()
            calendars = []
            events = []
            await rebuildDayCache()
            guard generation == revision else { return }
            selectedEvent = nil
            meetingChoice = nil
            updateStatusTitle(now: now)
            return
        }

        let loadedCalendars = await service.calendars()
        guard generation == revision, !Task.isCancelled else { return }
        calendars = loadedCalendars
        applyingDefaults = true
        settings.configureDefaultCalendarsIfNeeded(calendars.map(\.id))
        applyingDefaults = false

        let ranges = CalendarCoverage.ranges(now: now, displayedMonth: displayedMonth, calendar: calendar)
        let selectedIDs = settings.selectedCalendarIDs.union(settings.effectiveMenuBarCalendarIDs)
        var uniqueEvents: [String: AppEvent] = [:]
        for range in ranges {
            for event in await service.events(from: range.start, to: range.end, selectedCalendarIDs: selectedIDs) {
                uniqueEvents[event.id] = event
            }
        }
        guard generation == revision, !Task.isCancelled else { return }
        guard service.currentAccessState().canReadEvents else {
            accessState = service.currentAccessState()
            await reloadCalendarData()
            return
        }
        events = uniqueEvents.values.sorted { $0.startDate < $1.startDate }
        await rebuildDayCache()
        guard generation == revision else { return }
        if let selectedEvent {
            self.selectedEvent = events.first { $0.id == selectedEvent.id }
        }

        updateStatusTitle(now: now)
        reminders?.reconcile(events: menuBarCandidates(now: now), now: now)
    }

    func openCalendarApp() {
        service.openCalendar(for: nil)
    }

    func openEvent(_ event: AppEvent) {
        selectedEvent = event
    }

    func openEventInCalendar(_ event: AppEvent) {
        service.openCalendar(for: event)
    }

    func setCalendar(_ id: String, isSelected: Bool) {
        // The demo's sample calendar must never leak into the user's real selection.
        guard !isDemo else { return }
        if !settings.hasConfiguredCalendars {
            settings.selectedCalendarIDs = Set(calendars.map(\.id))
        }

        settings.setCalendar(id, isSelected: isSelected)
    }

    func selectToday() {
        let today = calendar.startOfDay(for: nowProvider())
        selectedDate = today
        displayedMonth = today
    }

    /// Selects a day and, for a greyed day from a neighbouring month, shows that month.
    func selectDay(_ date: Date) {
        let day = calendar.startOfDay(for: date)
        selectedDate = day
        if !calendar.isDate(day, equalTo: displayedMonth, toGranularity: .month) {
            displayedMonth = day
        }
    }

    /// Keeps the selected day of the month (clamped to the month's length) so paging doesn't jump to the 1st.
    func moveDisplayedMonth(by value: Int) {
        let monthStart = calendar.dateInterval(of: .month, for: displayedMonth)?.start ?? displayedMonth
        let next = calendar.date(byAdding: .month, value: value, to: monthStart) ?? monthStart
        let selectedDay = calendar.component(.day, from: selectedDate)
        let daysInNext = calendar.range(of: .day, in: .month, for: next)?.count ?? 28
        let offset = min(selectedDay, daysInNext) - 1
        selectedDate = calendar.date(byAdding: .day, value: offset, to: next) ?? next
        displayedMonth = next
    }

    func summaryDateText(for event: AppEvent) -> String {
        formatter.upcomingSummaryText(for: event.startDate, now: nowProvider())
    }

    var currentDate: Date {
        nowProvider()
    }

    func remainingText(for event: AppEvent) -> String {
        let minutes = Int(ceil(event.endDate.timeIntervalSince(nowProvider()) / 60))
        return "\(max(1, minutes)) min remaining"
    }

    func dayHasEvents(_ day: Date) -> [String] {
        daySummaries[calendar.startOfDay(for: day)]?.colors ?? []
    }

    func calendarCount(on day: Date) -> Int {
        daySummaries[calendar.startOfDay(for: day)]?.calendarCount ?? 0
    }

    private func rebuildDayCache() async {
        let token = revision
        let snapshots = events
        let ids = isDemo ? Set(["demo"]) : settings.selectedCalendarIDs
        let includeAllDay = settings.includeAllDayInAgenda
        let ranges = CalendarCoverage.ranges(now: nowProvider(), displayedMonth: displayedMonth, calendar: calendar)
        let calendar = self.calendar
        let cache = await Task.detached(priority: .userInitiated) {
            let selected = EventFiltering.displayableEvents(from: snapshots, selectedCalendarIDs: ids, includeAllDay: true)
            var grouped: [Date: [AppEvent]] = [:]
            // Expand only intersecting event days inside the fetched coverage, never years of a long event.
            for range in ranges {
                for event in selected where event.startDate < range.end && event.endDate > range.start {
                    var day = calendar.startOfDay(for: max(event.startDate, range.start))
                    let end = min(event.endDate, range.end)
                    while day < end {
                        grouped[day, default: []].append(event)
                        guard let next = calendar.date(byAdding: .day, value: 1, to: day), next > day else { break }
                        day = next
                    }
                }
            }
            let summaries = grouped.mapValues { CalendarDaySummary(events: $0) }
            let agenda = grouped.mapValues { events in
                events.filter { includeAllDay || !$0.isAllDay }.sorted { left, right in
                    if left.isAllDay != right.isAllDay { return left.isAllDay }
                    if left.startDate == right.startDate { return left.title.localizedStandardCompare(right.title) == .orderedAscending }
                    return left.startDate < right.startDate
                }
            }.filter { !$0.value.isEmpty }
            return (summaries, agenda)
        }.value
        guard token == revision else { return }
        daySummaries = cache.0
        agendaByDay = cache.1
    }

    private func menuBarCandidates(now: Date) -> [AppEvent] {
        let range = CalendarCoverage.upcomingRange(now: now, calendar: calendar)
        return EventFiltering.visibleEvents(from: EventFiltering.meetingCandidates(events.filter { (isDemo ? Set(["demo"]) : settings.effectiveMenuBarCalendarIDs).contains($0.calendarIdentifier) }, hideFree: settings.hideFree, linksOnly: settings.linksOnly).filter {
            $0.startDate < range.end && $0.endDate > range.start
        },
            selectedCalendarIDs: isDemo ? ["demo"] : settings.effectiveMenuBarCalendarIDs, includeAllDay: false, now: now)
    }

    private func updateStatusTitle(now: Date) {
        let candidates = menuBarCandidates(now: now)
        ongoingEvent = candidates.filter { $0.isOngoing(at: now) }.max { $0.startDate < $1.startDate }
        upcomingEvent = candidates.first { $0.startDate > now }
        let next = EventFiltering.nextTimedEvent(from: candidates,
            selectedCalendarIDs: isDemo ? ["demo"] : settings.effectiveMenuBarCalendarIDs, now: now, upcomingPriorityMinutes: settings.upcomingPriorityMinutes)
        statusTooltip = formatter.statusTitle(for: next, now: now,
            style: settings.privacyMode ? .countdownOnly : .eventAndCountdown, maxTitleCharacters: Int.max)
        statusTitle = formatter.statusTitle(
            for: next, now: now, style: settings.privacyMode ? .countdownOnly : settings.titleStyle,
            maxTitleCharacters: settings.maxTitleCharacters
        )
        if (settings.pausedUntil ?? .distantPast) > now { statusTitle = "Ⅱ " + statusTitle; statusTooltip = "Reminders paused · " + statusTooltip }
    }

    var displayedMeeting: AppEvent? {
        EventFiltering.nextTimedEvent(from: menuBarCandidates(now: nowProvider()),
            selectedCalendarIDs: isDemo ? ["demo"] : settings.effectiveMenuBarCalendarIDs,
            now: nowProvider(), upcomingPriorityMinutes: settings.upcomingPriorityMinutes)
    }
    var hasOverlap: Bool {
        guard let ongoingEvent, let upcomingEvent else { return false }
        return upcomingEvent.startDate < ongoingEvent.endDate
    }
    func displayTitle(_ event: AppEvent) -> String { settings.privacyMode ? "Meeting" : event.title }
    func join(_ event: AppEvent) {
        guard !isDemo else {
            message = "This is a sample meeting. Join opens your real calls once CalAhead is set up with your calendars."
            return
        }
        if event.meetingLinks.count == 1 { openMeeting(event.meetingLinks[0], event: event) }
        else if !event.meetingLinks.isEmpty { meetingChoice = event; revealPopover?() }
    }
    func openMeeting(_ link: MeetingLink, event: AppEvent) {
        guard !isDemo, accessState.canReadEvents,
              let current = events.first(where: { $0.id == event.id }), !current.isCancelled, !current.isDeclined,
              current.meetingLinks.contains(link), event.meetingLinks.contains(link) else {
            meetingChoice = nil
            message = "This meeting changed or calendar access is unavailable. Refresh and choose its current link."
            return
        }
        if openURL(link.url) {
            settings.openedOccurrences.insert(event.occurrenceID)
            reminders?.suppress(event.occurrenceID)
            meetingChoice = nil
        } else { message = "The meeting link could not be opened. Try again or open it from Calendar." }
    }
    func mute(_ event: AppEvent) {
        settings.mutedOccurrences.insert(event.occurrenceID)
        reminders?.suppress(event.occurrenceID)
    }
    func setDemo(_ enabled: Bool) async {
        isDemo = enabled
        reminders?.cancelAll()
        await refresh()
    }
    /// True when at least one selected calendar still exists, so a stale selection cannot finish setup.
    var hasAvailableSelectedCalendar: Bool {
        calendars.contains { settings.selectedCalendarIDs.contains($0.id) }
    }

    func finishOnboarding() {
        guard accessState.canReadEvents, hasAvailableSelectedCalendar, !isDemo else { return }
        settings.onboardingComplete = true
    }
    func configureReminders() {
        reminders = ReminderCoordinator(state: self)
    }

    private func bindSettings() {
        settings.objectWillChange.sink { [weak self] _ in
            self?.objectWillChange.send()
            if self?.applyingDefaults == false {
                // Published settings send before their new value is assigned.
                // Reconcile on the next actor turn, retaining unrelated alerts
                // and recording delivered occurrences before privacy cleanup.
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    let now = self.nowProvider()
                    self.reminders?.reconcile(events: self.menuBarCandidates(now: now), now: now)
                }
                self?.scheduleReload()
            }
        }.store(in: &cancellables)
    }

    private func bindSystemChanges() {
        notificationCenter.publisher(for: .EKEventStoreChanged)
            .debounce(for: .milliseconds(250), scheduler: RunLoop.main)
            .sink { @Sendable [weak self] _ in
                Task { @MainActor [weak self] in
                    await self?.refresh()
                }
            }
            .store(in: &cancellables)

        notificationCenter.publisher(for: .NSCalendarDayChanged)
            .merge(with: notificationCenter.publisher(for: .NSSystemTimeZoneDidChange))
            // System notifications can arrive on a background queue. Schedule
            // delivery on main and explicitly hop to MainActor inside the callback.
            .receive(on: DispatchQueue.main)
            .sink { @Sendable [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.updateDateContext(now: self.nowProvider())
                    await self.refresh()
                }
            }
            .store(in: &cancellables)

        workspaceNotificationCenter.publisher(for: NSWorkspace.didWakeNotification)
            .receive(on: DispatchQueue.main)
            .sink { @Sendable [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.updateDateContext(now: self.nowProvider())
                    await self.refresh()
                }
            }
            .store(in: &cancellables)
    }

    private func scheduleCalendarRefreshTimer() {
        calendarRefreshTimer?.invalidate()

        let minutes = max(1, settings.refreshIntervalMinutes)
        let timer = Timer(timeInterval: TimeInterval(minutes * 60), repeats: true) { @Sendable [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.refresh()
            }
        }
        calendarRefreshTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func scheduleStatusRefreshTimer() {
        statusRefreshTimer?.invalidate()

        let now = nowProvider()
        let minute = floor(now.timeIntervalSinceReferenceDate / 60) + 1
        let nextMinute = Date(timeIntervalSinceReferenceDate: minute * 60 + 0.05)
        let timer = Timer(fire: nextMinute, interval: 60, repeats: true) { @Sendable [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let currentDate = self.nowProvider()
                let dayChanged = self.updateDateContext(now: currentDate)
                self.updateStatusTitle(now: currentDate)

                if dayChanged {
                    await self.refresh()
                }
            }
        }
        statusRefreshTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    @discardableResult
    private func updateDateContext(now: Date) -> Bool {
        let context = CalendarDateRollover.updatedContext(
            selectedDate: selectedDate,
            displayedMonth: displayedMonth,
            previousToday: lastKnownToday,
            now: now,
            calendar: calendar
        )

        guard context.didChangeDay else {
            return false
        }

        selectedDate = context.selectedDate
        displayedMonth = context.displayedMonth
        lastKnownToday = context.today
        return true
    }
}
