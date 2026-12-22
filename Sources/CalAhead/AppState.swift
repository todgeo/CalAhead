import AppKit
import Combine
import EventKit
import Foundation
import CalAheadCore

@MainActor
final class AppState: ObservableObject {
    @Published private(set) var accessState: CalendarAccessState = .unknown
    @Published private(set) var calendars: [CalendarInfo] = []
    @Published private(set) var events: [AppEvent] = [] {
        didSet { eventsVersion &+= 1 }
    }
    @Published private(set) var statusTitle = "Calendar"
    @Published var selectedEvent: AppEvent?
    @Published private(set) var agendaByDay: [Date: [AppEvent]] = [:]
    @Published private(set) var daySummaries: [Date: CalendarDaySummary] = [:]
    @Published private(set) var ongoingEvent: AppEvent?
    @Published private(set) var upcomingEvent: AppEvent?
    @Published private(set) var statusTooltip = "Calendar"
    @Published var displayedMonth: Date {
        didSet {
            if displayedMonth != oldValue { displayedMonthChanged() }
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

    /// A popover opened this soon after a completed load reuses it. Store changes still refresh at once.
    static let freshnessInterval: TimeInterval = 60
    private var settingsTask: Task<Void, Never>?
    private var dayCacheTask: Task<Void, Never>?
    private var dayCacheRevision = 0
    private var eventsVersion = 0
    private var menuBarBaseCache: (key: MenuBarBaseKey, events: [AppEvent])?
    /// What the last completed EventKit load covered. Nil when nothing real is loaded.
    private var loadedRanges: [DateInterval]?
    private var loadedCalendarIDs: Set<String>?
    private var lastLoadedAt: Date?
    private var dayCacheInputs: DayCacheInputs?
    private var timerIntervalMinutes: Int?

    private struct MenuBarBaseKey: Equatable {
        let eventsVersion: Int
        let calendarIDs: Set<String>
        let hideFree: Bool
        let linksOnly: Bool
    }

    private struct DayCacheInputs: Equatable {
        let calendarIDs: Set<String>
        let includeAllDay: Bool
    }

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
        let now = nowProvider()
        let dayChanged = updateDateContext(now: now)
        if !dayChanged && hasFreshData(now: now) {
            updateStatusTitle(now: now)
            return
        }
        await refresh()
    }

    /// True when a real load finished recently and Calendar access hasn't changed since.
    private func hasFreshData(now: Date) -> Bool {
        guard !isDemo, !isRequestingCalendarAccess, accessState.canReadEvents else { return false }
        guard let lastLoadedAt, service.currentAccessState() == accessState else { return false }
        let age = now.timeIntervalSince(lastLoadedAt)
        return age >= 0 && age < Self.freshnessInterval
    }

    func refresh() async {
        guard !isRequestingCalendarAccess else { return }
        let access = service.currentAccessState()
        if accessState != access {
            accessState = access
        }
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
        // Until the full reload lands, paging must not extend what it is about to replace.
        loadedRanges = nil
        reloadTask?.cancel()
        reloadTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(40))
            guard !Task.isCancelled else { return }
            if let self { self.updateStatusTitle(now: self.nowProvider()) }
            await self?.refresh()
            self?.scheduleCalendarRefreshTimer()
        }
    }

    /// Paging to an earlier month reads only the days that aren't loaded yet, not the whole year again.
    private func scheduleMonthExtension() {
        revision += 1
        let generation = revision
        reloadTask?.cancel()
        reloadTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(40))
            guard !Task.isCancelled else { return }
            await self?.extendLoadedMonths(generation: generation)
        }
    }

    private func extendLoadedMonths(generation: Int) async {
        guard generation == revision, let loadedRanges, let loadedCalendarIDs else { return }
        guard service.currentAccessState() == accessState, accessState.canReadEvents else {
            await refresh()
            return
        }
        let now = nowProvider()
        let needed = CalendarCoverage.ranges(now: now, displayedMonth: displayedMonth, calendar: calendar)
        let missing = CalendarCoverage.missing(from: loadedRanges, needed: needed)
        var added: [AppEvent] = []
        for range in missing {
            added += await service.events(from: range.start, to: range.end, selectedCalendarIDs: loadedCalendarIDs)
        }
        guard generation == revision, !Task.isCancelled else { return }
        guard service.currentAccessState().canReadEvents else {
            await refresh()
            return
        }
        // An event that crosses the boundary comes back from both reads.
        var uniqueEvents = Dictionary(events.map { ($0.id, $0) }, uniquingKeysWith: { _, new in new })
        for event in added {
            uniqueEvents[event.id] = event
        }
        self.loadedRanges = CalendarCoverage.merged(loadedRanges + missing)
        await finishLoad(uniqueEvents, now: now, generation: generation)
    }

    /// Waits for pending work from settings changes and month paging. Used by tests.
    func waitForScheduledReload() async {
        await settingsTask?.value
        await dayCacheTask?.value
        await reloadTask?.value
    }

    /// Paging within months that are already loaded only regroups the days.
    private func displayedMonthChanged() {
        let needed = CalendarCoverage.ranges(now: nowProvider(), displayedMonth: displayedMonth, calendar: calendar)
        guard let loadedRanges else {
            scheduleReload()
            return
        }
        guard CalendarCoverage.covers(loadedRanges, needed) else {
            scheduleMonthExtension()
            return
        }
        dayCacheTask?.cancel()
        dayCacheTask = Task { @MainActor [weak self] in
            guard !Task.isCancelled else { return }
            await self?.rebuildDayCache()
        }
    }

    private func reloadCalendarData() async {
        revision += 1
        let generation = revision
        // Only empty screens show progress, so a background refresh doesn't redraw for it.
        if calendars.isEmpty && !isLoading {
            isLoading = true
        }
        defer {
            if generation == revision && isLoading {
                isLoading = false
            }
        }

        let now = nowProvider()
        loadedRanges = nil
        loadedCalendarIDs = nil
        lastLoadedAt = nil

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
        if calendars != loadedCalendars {
            calendars = loadedCalendars
        }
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
        loadedRanges = ranges
        loadedCalendarIDs = selectedIDs
        lastLoadedAt = now
        await finishLoad(uniqueEvents, now: now, generation: generation)
    }

    /// Publishes a completed read, skipping whatever didn't change so quiet refreshes don't redraw the popover.
    private func finishLoad(_ uniqueEvents: [String: AppEvent], now: Date, generation: Int) async {
        let sorted = uniqueEvents.values.sorted { lhs, rhs in
            lhs.startDate == rhs.startDate ? lhs.id < rhs.id : lhs.startDate < rhs.startDate
        }
        if events != sorted {
            events = sorted
        }
        await rebuildDayCache()
        guard generation == revision else { return }
        if let selectedEvent {
            let current = events.first { $0.id == selectedEvent.id }
            if current != selectedEvent {
                self.selectedEvent = current
            }
        }

        settings.pruneOccurrences(keeping: Set(events.map(\.occurrenceID)), now: now)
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
        // A reload that starts meanwhile, or a newer rebuild, supersedes this one.
        let generation = revision
        dayCacheRevision += 1
        let token = dayCacheRevision
        let snapshots = events
        let ids = isDemo ? Set(["demo"]) : settings.selectedCalendarIDs
        let includeAllDay = settings.includeAllDayInAgenda
        let inputs = DayCacheInputs(calendarIDs: ids, includeAllDay: includeAllDay)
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
        guard generation == revision, token == dayCacheRevision else { return }
        if daySummaries != cache.0 {
            daySummaries = cache.0
        }
        if agendaByDay != cache.1 {
            agendaByDay = cache.1
        }
        dayCacheInputs = inputs
    }

    private var menuBarCalendarIDs: Set<String> {
        isDemo ? ["demo"] : settings.effectiveMenuBarCalendarIDs
    }

    /// Deduplicated, filtered and sorted once per load or settings change, not on every tick.
    private func menuBarBase() -> [AppEvent] {
        let key = MenuBarBaseKey(eventsVersion: eventsVersion, calendarIDs: menuBarCalendarIDs,
                                 hideFree: settings.hideFree, linksOnly: settings.linksOnly)
        if let cache = menuBarBaseCache, cache.key == key {
            return cache.events
        }
        let base = EventFiltering.menuBarBase(from: events, calendarIDs: key.calendarIDs,
                                              hideFree: key.hideFree, linksOnly: key.linksOnly)
        menuBarBaseCache = (key, base)
        return base
    }

    private func menuBarCandidates(now: Date) -> [AppEvent] {
        let horizon = CalendarCoverage.upcomingRange(now: now, calendar: calendar)
        return EventFiltering.menuBarCandidates(fromBase: menuBarBase(), now: now, horizon: horizon)
    }

    private func updateStatusTitle(now: Date) {
        let candidates = menuBarCandidates(now: now)
        let ongoing = candidates.filter { $0.isOngoing(at: now) }.max { $0.startDate < $1.startDate }
        if ongoingEvent != ongoing {
            ongoingEvent = ongoing
        }
        let upcoming = candidates.first { $0.startDate > now }
        if upcomingEvent != upcoming {
            upcomingEvent = upcoming
        }
        let next = EventFiltering.nextTimedEvent(fromCandidates: candidates, now: now,
                                                 upcomingPriorityMinutes: settings.upcomingPriorityMinutes)
        var tooltip = formatter.statusTitle(for: next, now: now,
            style: settings.privacyMode ? .countdownOnly : .eventAndCountdown, maxTitleCharacters: Int.max)
        var title = formatter.statusTitle(
            for: next, now: now, style: settings.privacyMode ? .countdownOnly : settings.titleStyle,
            maxTitleCharacters: settings.maxTitleCharacters
        )
        if (settings.pausedUntil ?? .distantPast) > now {
            title = "Ⅱ " + title
            tooltip = "Reminders paused · " + tooltip
        }
        if statusTooltip != tooltip {
            statusTooltip = tooltip
        }
        // Always published, even when equal: it redraws clock text such as “15 min remaining”
        // and lets the menu bar pick up a new tooltip.
        statusTitle = title
    }

    var displayedMeeting: AppEvent? {
        let now = nowProvider()
        return EventFiltering.nextTimedEvent(fromCandidates: menuBarCandidates(now: now), now: now,
                                             upcomingPriorityMinutes: settings.upcomingPriorityMinutes)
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
    /// The Join shortcut. It works from any app, so a meeting that can't be joined is explained in the popover.
    func joinDisplayedMeeting() {
        if let event = displayedMeeting, !event.meetingLinks.isEmpty {
            join(event)
            if message != nil {
                revealPopover?()
            }
            return
        }
        message = displayedMeeting == nil
            ? "There’s no current or upcoming meeting to join."
            : "CalAhead found no call link in this meeting. Check the invitation in Calendar."
        revealPopover?()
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
    /// Turns a muted reminder back on. The settings change reschedules it if it's still due.
    func unmute(_ event: AppEvent) {
        guard !isDemo else { return }
        settings.mutedOccurrences.remove(event.occurrenceID)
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
            guard let self else { return }
            self.objectWillChange.send()
            guard !self.applyingDefaults else { return }
            // Published settings send before their new value is assigned, so apply
            // on the next actor turn. A burst of changes is applied once.
            self.settingsTask?.cancel()
            self.settingsTask = Task { @MainActor [weak self] in
                guard !Task.isCancelled else { return }
                await self?.applySettingsChange()
            }
        }.store(in: &cancellables)
    }

    /// Does only the work a settings change needs. Calendar choices refetch from EventKit;
    /// agenda options regroup days; everything else updates the title and reminders.
    private func applySettingsChange() async {
        if calendarRefreshTimer != nil && timerIntervalMinutes != settings.refreshIntervalMinutes {
            scheduleCalendarRefreshTimer()
        }
        let now = nowProvider()
        // Reconcile first, retaining unrelated alerts and recording delivered
        // occurrences before privacy cleanup.
        reminders?.reconcile(events: menuBarCandidates(now: now), now: now)
        let calendarIDs = settings.selectedCalendarIDs.union(settings.effectiveMenuBarCalendarIDs)
        if isDemo || loadedCalendarIDs != calendarIDs {
            scheduleReload()
            return
        }
        let inputs = DayCacheInputs(calendarIDs: settings.selectedCalendarIDs,
                                    includeAllDay: settings.includeAllDayInAgenda)
        if inputs != dayCacheInputs {
            await rebuildDayCache()
        }
        updateStatusTitle(now: nowProvider())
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

        timerIntervalMinutes = settings.refreshIntervalMinutes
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
