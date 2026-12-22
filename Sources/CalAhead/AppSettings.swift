import Combine
import Foundation
import CalAheadCore

@MainActor
final class AppSettings: ObservableObject {
    @Published var selectedCalendarIDs: Set<String> {
        didSet { defaults.set(Array(selectedCalendarIDs), forKey: Keys.selectedCalendarIDs) }
    }

    @Published var useSeparateMenuBarCalendars: Bool {
        didSet { defaults.set(useSeparateMenuBarCalendars, forKey: Keys.useSeparateMenuBarCalendars) }
    }

    @Published var menuBarCalendarIDs: Set<String> {
        didSet { defaults.set(Array(menuBarCalendarIDs), forKey: Keys.menuBarCalendarIDs) }
    }

    var effectiveMenuBarCalendarIDs: Set<String> {
        useSeparateMenuBarCalendars ? menuBarCalendarIDs : selectedCalendarIDs
    }

    func setSeparateMenuBarCalendars(_ enabled: Bool) {
        if enabled && !useSeparateMenuBarCalendars { menuBarCalendarIDs = selectedCalendarIDs }
        useSeparateMenuBarCalendars = enabled
    }

    @Published var titleStyle: MenuBarTitleStyle {
        didSet { defaults.set(titleStyle.rawValue, forKey: Keys.titleStyle) }
    }

    @Published var menuBarWidth: MenuBarWidth {
        didSet { defaults.set(menuBarWidth.rawValue, forKey: Keys.menuBarWidth) }
    }

    @Published var refreshIntervalMinutes: Int {
        didSet { defaults.set(refreshIntervalMinutes, forKey: Keys.refreshIntervalMinutes) }
    }

    /// Follows the Maximum width choice, so there is one control for title length.
    var maxTitleCharacters: Int {
        menuBarWidth.maxTitleCharacters
    }

    @Published var includeAllDayInAgenda: Bool {
        didSet { defaults.set(includeAllDayInAgenda, forKey: Keys.includeAllDayInAgenda) }
    }

    private(set) var hasConfiguredCalendars: Bool {
        didSet { defaults.set(hasConfiguredCalendars, forKey: Keys.hasConfiguredCalendars) }
    }

    @Published var hideFree: Bool { didSet { defaults.set(hideFree, forKey: "hideFree") } }
    @Published var linksOnly: Bool { didSet { defaults.set(linksOnly, forKey: "linksOnly") } }
    @Published var privacyMode: Bool { didSet { defaults.set(privacyMode, forKey: "privacyMode") } }
    @Published var upcomingPriorityMinutes: Int { didSet { defaults.set(upcomingPriorityMinutes, forKey: "upcomingPriorityMinutes") } }
    @Published var remindersEnabled: Bool { didSet { defaults.set(remindersEnabled, forKey: "remindersEnabled") } }
    @Published var reminderLeadMinutes: Int { didSet { defaults.set(reminderLeadMinutes, forKey: "reminderLeadMinutes") } }
    @Published var prominentReminders: Bool { didSet { defaults.set(prominentReminders, forKey: "prominentReminders") } }
    @Published var pausedUntil: Date? { didSet { defaults.set(pausedUntil, forKey: "pausedUntil") } }
    @Published var onboardingComplete: Bool { didSet { defaults.set(onboardingComplete, forKey: "onboardingComplete") } }
    @Published var mutedOccurrences: Set<String> { didSet { defaults.set(Array(mutedOccurrences), forKey: "mutedOccurrences") } }
    @Published var openedOccurrences: Set<String> { didSet { defaults.set(Array(openedOccurrences), forKey: "openedOccurrences") } }

    @Published var snoozedOccurrences: [String: Date] { didSet { defaults.set(snoozedOccurrences, forKey: "snoozedOccurrences") } }
    var alertedOccurrences: Set<String> { didSet { defaults.set(Array(alertedOccurrences), forKey: "alertedOccurrences") } }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        hideFree = defaults.bool(forKey: "hideFree")
        linksOnly = defaults.bool(forKey: "linksOnly")
        privacyMode = defaults.bool(forKey: "privacyMode")
        let priority = defaults.integer(forKey: "upcomingPriorityMinutes")
        upcomingPriorityMinutes = [5, 10, 15].contains(priority) ? priority : 15
        remindersEnabled = defaults.bool(forKey: "remindersEnabled")
        let lead = defaults.object(forKey: "reminderLeadMinutes") as? Int ?? 5
        reminderLeadMinutes = [0, 1, 5, 10].contains(lead) ? lead : 5
        prominentReminders = defaults.bool(forKey: "prominentReminders")
        pausedUntil = defaults.object(forKey: "pausedUntil") as? Date
        onboardingComplete = defaults.bool(forKey: "onboardingComplete")
        mutedOccurrences = Set(defaults.stringArray(forKey: "mutedOccurrences") ?? [])
        openedOccurrences = Set(defaults.stringArray(forKey: "openedOccurrences") ?? [])
        snoozedOccurrences = defaults.dictionary(forKey: "snoozedOccurrences") as? [String: Date] ?? [:]
        alertedOccurrences = Set(defaults.stringArray(forKey: "alertedOccurrences") ?? [])
        if defaults.integer(forKey: "settingsSchemaVersion") < 1 {
            // v0 selections and login choices remain intact; new features are opt-in.
            defaults.set(1, forKey: "settingsSchemaVersion")
        }
        self.selectedCalendarIDs = Set(defaults.stringArray(forKey: Keys.selectedCalendarIDs) ?? [])
        self.useSeparateMenuBarCalendars = defaults.bool(forKey: Keys.useSeparateMenuBarCalendars)
        self.menuBarCalendarIDs = Set(defaults.stringArray(forKey: Keys.menuBarCalendarIDs) ?? [])
        self.titleStyle = MenuBarTitleStyle(rawValue: defaults.string(forKey: Keys.titleStyle) ?? "") ?? .eventAndCountdown
        self.menuBarWidth = MenuBarWidth(rawValue: defaults.string(forKey: Keys.menuBarWidth) ?? "") ?? .compact

        let savedInterval = defaults.integer(forKey: Keys.refreshIntervalMinutes)
        self.refreshIntervalMinutes = savedInterval == 0 ? 5 : min(60, max(1, savedInterval))

        self.includeAllDayInAgenda = defaults.object(forKey: Keys.includeAllDayInAgenda) as? Bool ?? false
        self.hasConfiguredCalendars = defaults.bool(forKey: Keys.hasConfiguredCalendars)
    }

    func configureDefaultCalendarsIfNeeded(_ calendarIDs: [String]) {
        guard !hasConfiguredCalendars, !calendarIDs.isEmpty else {
            return
        }

        selectedCalendarIDs = Set(calendarIDs)
        hasConfiguredCalendars = true
    }

    func setCalendar(_ calendarID: String, isSelected: Bool) {
        hasConfiguredCalendars = true

        if isSelected {
            selectedCalendarIDs.insert(calendarID)
        } else {
            selectedCalendarIDs.remove(calendarID)
        }
    }

    func isCalendarSelected(_ calendarID: String) -> Bool {
        selectedCalendarIDs.contains(calendarID)
    }

    /// Drops reminder state for meetings that ended over a week ago, unless they are still loaded.
    /// Writes only the lists that change.
    func pruneOccurrences(keeping current: Set<String>, now: Date) {
        let muted = OccurrenceRetention.retained(mutedOccurrences, current: current, now: now)
        if muted.count != mutedOccurrences.count {
            mutedOccurrences = muted
        }
        let opened = OccurrenceRetention.retained(openedOccurrences, current: current, now: now)
        if opened.count != openedOccurrences.count {
            openedOccurrences = opened
        }
        let alerted = OccurrenceRetention.retained(alertedOccurrences, current: current, now: now)
        if alerted.count != alertedOccurrences.count {
            alertedOccurrences = alerted
        }
        let snoozed = snoozedOccurrences.filter {
            OccurrenceRetention.shouldKeep($0.key, current: current, now: now)
        }
        if snoozed.count != snoozedOccurrences.count {
            snoozedOccurrences = snoozed
        }
    }
}

private enum Keys {
    static let selectedCalendarIDs = "selectedCalendarIDs"
    static let useSeparateMenuBarCalendars = "useSeparateMenuBarCalendars"
    static let menuBarCalendarIDs = "menuBarCalendarIDs"
    static let titleStyle = "titleStyle"
    static let menuBarWidth = "menuBarWidth"
    static let refreshIntervalMinutes = "refreshIntervalMinutes"
    static let includeAllDayInAgenda = "includeAllDayInAgenda"
    static let hasConfiguredCalendars = "hasConfiguredCalendars"
}
