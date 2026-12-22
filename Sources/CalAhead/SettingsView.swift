import AppKit
import CalAheadCore
import KeyboardShortcuts
import SwiftUI

/// The tabs of the Settings window, in toolbar order.
enum SettingsPane: String, CaseIterable, Identifiable {
    case general
    case calendars
    case meetings
    case reminders
    case about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: "General"
        case .calendars: "Calendars"
        case .meetings: "Meetings"
        case .reminders: "Reminders"
        case .about: "About"
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .calendars: "calendar"
        case .meetings: "video"
        case .reminders: "bell.badge"
        case .about: "info.circle"
        }
    }
}

enum SettingsLayout {
    static let width: CGFloat = 560
    /// The calendar list can be long, so that pane scrolls inside this height.
    static let calendarsHeight: CGFloat = 600
}

/// One Settings tab. Every tab is as tall as its content, and scrolls only past its height limit.
struct SettingsPaneView: View {
    let pane: SettingsPane
    @ObservedObject var state: AppState
    @ObservedObject var loginItem: LoginItemController

    init(pane: SettingsPane, state: AppState, loginItem: LoginItemController = .shared) {
        self.pane = pane
        self.state = state
        self.loginItem = loginItem
    }

    /// Calendars has a fixed cap so long lists scroll; other tabs may use most of the screen.
    private var maxHeight: CGFloat {
        // Leave room for the title bar and toolbar on the current display.
        let available = (NSScreen.main?.visibleFrame.height ?? 800) - 120
        if pane == .calendars {
            return min(SettingsLayout.calendarsHeight, available)
        }
        return max(320, available)
    }

    var body: some View {
        FittedPane(maxHeight: maxHeight) {
            switch pane {
            case .general:
                GeneralSettingsPane(state: state, loginItem: loginItem)
            case .calendars:
                CalendarSettingsPane(state: state)
            case .meetings:
                MeetingSettingsPane(state: state)
            case .reminders:
                ReminderSettingsPane(state: state)
            case .about:
                AboutSettingsPane(state: state)
            }
        }
        .frame(width: SettingsLayout.width)
        // Side effects live here, not in the panes, because FittedPane builds each pane twice.
        .onAppear(perform: refreshSystemState)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            // Coming back from System Settings: pick up changed login-item and notification permissions.
            refreshSystemState()
        }
        .alert("CalAhead", isPresented: Binding(get: { state.message != nil }, set: { if !$0 { state.message = nil } })) {
            Button("OK") { state.message = nil }
        } message: {
            Text(state.message ?? "")
        }
    }
}

extension SettingsPaneView {
    fileprivate func refreshSystemState() {
        switch pane {
        case .general:
            loginItem.refresh()
        case .reminders:
            Task { await state.reminders?.refreshPermission() }
        default:
            break
        }
    }
}

/// Measures a grouped form's full height with a hidden copy, then shows the real,
/// scrollable form at that height up to `maxHeight`.
private struct FittedPane<Content: View>: View {
    let maxHeight: CGFloat
    @ViewBuilder let content: () -> Content
    @State private var contentHeight: CGFloat?

    var body: some View {
        content()
            .formStyle(.grouped)
            .frame(height: min(contentHeight ?? maxHeight, maxHeight))
            .background(alignment: .top) {
                content()
                    .formStyle(.grouped)
                    .scrollDisabled(true)
                    .fixedSize(horizontal: false, vertical: true)
                    .hidden()
                    .disabled(true)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
                    .background {
                        GeometryReader { proxy in
                            Color.clear.preference(key: ContentHeightKey.self, value: proxy.size.height)
                        }
                    }
            }
            .onPreferenceChange(ContentHeightKey.self) { height in
                contentHeight = height
            }
    }
}

private struct ContentHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

@MainActor
private func settingBinding<T>(_ state: AppState, _ key: ReferenceWritableKeyPath<AppSettings, T>) -> Binding<T> {
    Binding(get: { state.settings[keyPath: key] }, set: { state.settings[keyPath: key] = $0 })
}

// MARK: - General

struct GeneralSettingsPane: View {
    @ObservedObject var state: AppState
    @ObservedObject var loginItem: LoginItemController

    var body: some View {
        Form {
            Section("Menu Bar") {
                Picker("Show", selection: settingBinding(state, \.titleStyle)) {
                    ForEach(MenuBarTitleStyle.allCases, id: \.self) { style in
                        Text(style.displayName).tag(style)
                    }
                }
                Picker(selection: settingBinding(state, \.menuBarWidth)) {
                    ForEach(MenuBarWidth.allCases, id: \.self) { width in
                        Text(width.displayName).tag(width)
                    }
                } label: {
                    Text("Maximum width")
                    Text("Narrow fits a crowded menu bar. Wider shows more of each meeting’s name.")
                }
                Toggle(isOn: settingBinding(state, \.privacyMode)) {
                    Text("Hide meeting titles")
                    Text("The menu bar shows only the countdown, and the agenda and reminders say “Meeting”. Event details leave out the location and link.")
                }
            }

            Section("Startup") {
                Toggle(isOn: Binding {
                    loginItem.isEnabled || loginItem.needsApproval
                } set: { loginItem.setEnabled($0) }) {
                    Text("Launch at login")
                    if let error = loginItem.errorMessage {
                        Text(error)
                    } else if loginItem.needsApproval {
                        Text("Awaiting your approval in System Settings.")
                    }
                }
                if loginItem.needsApproval {
                    LabeledContent("Login Items") {
                        Button("Open System Settings…") { loginItem.openSettings() }
                    }
                }
            }

            Section {
                KeyboardShortcuts.Recorder("Open CalAhead", name: .openCalendar)
                KeyboardShortcuts.Recorder("Join current meeting", name: .joinMeeting)
            } header: {
                Text("Keyboard Shortcuts")
            } footer: {
                Text("Shortcuts work from any app.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Calendars

struct CalendarSettingsPane: View {
    @ObservedObject var state: AppState

    private var calendarGroups: [CalendarAccountGroup] {
        CalendarAccountGroup.groups(for: state.calendars)
    }

    private var refreshChoices: [Int] {
        let standard = [1, 2, 5, 10, 15, 30, 60]
        let current = state.settings.refreshIntervalMinutes
        return standard.contains(current) ? standard : (standard + [current]).sorted()
    }

    private var calendarsScope: String {
        state.settings.useSeparateMenuBarCalendars
            ? "Checked calendars appear in the agenda and month. The countdown and Now/Next use the calendars chosen in Meetings."
            : "Checked calendars appear in the agenda, the month, the countdown and Now/Next."
    }

    var body: some View {
        Form {
            // The two behavior rows come first so a long calendar list never hides them.
            Section("Agenda and Sync") {
                Toggle(isOn: Binding {
                    state.settings.includeAllDayInAgenda
                } set: { state.settings.includeAllDayInAgenda = $0 }) {
                    Text("Show all-day events")
                    Text("Month dots always include all-day events.")
                }
                Picker("Check for changes", selection: settingBinding(state, \.refreshIntervalMinutes)) {
                    ForEach(refreshChoices, id: \.self) { minutes in
                        Text(minutes == 1 ? "Every minute" : "Every \(minutes) minutes").tag(minutes)
                    }
                }
            }

            if state.isDemo {
                Section {
                    Text("Exit the demo to choose your calendars.")
                        .foregroundStyle(.secondary)
                }
            } else if !state.accessState.canReadEvents {
                Section {
                    CalendarAccessRow(state: state)
                }
            } else if state.calendars.isEmpty {
                Section {
                    LabeledContent {
                        Button("Open Apple Calendar") { state.openCalendarApp() }
                    } label: {
                        Text("No calendars found")
                        Text("Add an account in Apple Calendar → Settings → Accounts.")
                    }
                }
            } else {
                ForEach(calendarGroups) { group in
                    Section {
                        ForEach(group.calendars) { calendar in
                            Toggle(isOn: Binding {
                                state.settings.isCalendarSelected(calendar.id)
                            } set: { isSelected in
                                state.setCalendar(calendar.id, isSelected: isSelected)
                            }) {
                                CalendarLabel(calendar: group.displayCalendar(calendar))
                            }
                            .toggleStyle(.checkbox)
                        }
                    } header: {
                        if group.id == calendarGroups.first?.id {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(calendarsScope)
                                    .font(.caption)
                                    .fontWeight(.regular)
                                    .foregroundStyle(.secondary)
                                Text(group.title)
                            }
                        } else {
                            Text(group.title)
                        }
                    } footer: {
                        if group.id == calendarGroups.last?.id {
                            Text("Cancelled and declined events are hidden, and CalAhead never edits your calendars.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }
}

/// The right way back to calendar access for each state, as in onboarding.
private struct CalendarAccessRow: View {
    @ObservedObject var state: AppState

    var body: some View {
        switch state.accessState {
        case .restricted:
            LabeledContent("Calendar access is restricted") {
                Text("Ask this Mac’s administrator")
                    .foregroundStyle(.secondary)
            }
        case .failed:
            LabeledContent {
                Button("Try Again") { Task { await state.retryCalendarAccess() } }
            } label: {
                Text("Calendar didn’t respond")
                Text(state.accessState.message)
            }
        case .notDetermined:
            LabeledContent {
                Button("Allow Access…") { Task { await state.requestCalendarAccess() } }
            } label: {
                Text("CalAhead needs Calendar access")
                Text("It reads events and never edits them.")
            }
        case .unknown, .requesting:
            LabeledContent("Checking Calendar access") {
                ProgressView()
                    .controlSize(.small)
            }
        default:
            LabeledContent {
                Button("Open Privacy Settings…") { state.openCalendarPrivacySettings() }
            } label: {
                Text("Calendar access is off")
                Text("Allow full Calendar access so CalAhead can list your calendars.")
            }
        }
    }
}

// MARK: - Meetings

/// Which meeting the menu-bar countdown and Now/Next show.
struct MeetingSettingsPane: View {
    @ObservedObject var state: AppState
    @State private var isChoosingCountdownCalendars = false

    private var countdownSummary: String {
        let chosen = state.calendars.filter { state.settings.menuBarCalendarIDs.contains($0.id) }.count
        return "\(chosen) of \(state.calendars.count) calendars"
    }

    var body: some View {
        Form {
            Section {
                Picker("Switch to the next meeting", selection: settingBinding(state, \.upcomingPriorityMinutes)) {
                    ForEach([5, 10, 15], id: \.self) { Text("\($0) minutes before").tag($0) }
                }
                Toggle(isOn: settingBinding(state, \.linksOnly)) {
                    Text("Only meetings with call links")
                    Text("The agenda still shows everything.")
                }
                Toggle(isOn: settingBinding(state, \.hideFree)) {
                    Text("Skip events marked free")
                    Text("Also leaves them out of reminders.")
                }
                Toggle(isOn: Binding {
                    state.settings.useSeparateMenuBarCalendars
                } set: { state.settings.setSeparateMenuBarCalendars($0) }) {
                    Text("Use different calendars")
                    Text("Pick calendars for the countdown, Now/Next and reminders, separate from the agenda.")
                }
                .disabled(state.isDemo || state.calendars.isEmpty)
                if state.settings.useSeparateMenuBarCalendars && !state.isDemo {
                    if state.calendars.isEmpty {
                        Text("Calendars appear here once CalAhead can read them.")
                            .foregroundStyle(.secondary)
                    } else {
                        LabeledContent {
                            Button("Choose Calendars…") { isChoosingCountdownCalendars = true }
                        } label: {
                            Text(countdownSummary)
                            if state.settings.menuBarCalendarIDs.isEmpty {
                                Text("With none chosen, the countdown, Now/Next and reminders stay empty.")
                            }
                        }
                    }
                }
            } header: {
                Text("Countdown and Now/Next")
            } footer: {
                Text("Meeting links and Join shortcuts are experimental. Check the invitation if a link is missing.")
            }
        }
        .sheet(isPresented: $isChoosingCountdownCalendars) {
            CountdownCalendarsSheet(state: state, groups: CalendarAccountGroup.groups(for: state.calendars))
        }
    }
}

/// Picks the countdown's calendars, grouped by account like the main list.
struct CountdownCalendarsSheet: View {
    @ObservedObject var state: AppState
    let groups: [CalendarAccountGroup]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Countdown Calendars")
                    .font(.headline)
                Text("These calendars feed the menu-bar countdown, Now/Next and reminders. The agenda keeps using your main selection.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding([.horizontal, .top], 20)
            Form {
                ForEach(groups) { group in
                    Section(group.title) {
                        ForEach(group.calendars) { calendar in
                            Toggle(isOn: Binding {
                                state.settings.menuBarCalendarIDs.contains(calendar.id)
                            } set: { enabled in
                                if enabled {
                                    state.settings.menuBarCalendarIDs.insert(calendar.id)
                                } else {
                                    state.settings.menuBarCalendarIDs.remove(calendar.id)
                                }
                            }) {
                                CalendarLabel(calendar: group.displayCalendar(calendar))
                            }
                            .toggleStyle(.checkbox)
                        }
                    }
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                if state.settings.menuBarCalendarIDs.isEmpty {
                    Label("No calendars chosen, so the countdown and reminders stay empty.", systemImage: "exclamationmark.circle")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(14)
        }
        .frame(width: 440, height: 520)
    }
}

struct CalendarAccountGroup: Identifiable {
    let id: String
    let title: String
    let calendars: [CalendarInfo]

    /// Accounts in Calendar.app's spirit: iCloud first, real accounts by name, then Subscribed and Other.
    static func groups(for calendars: [CalendarInfo]) -> [CalendarAccountGroup] {
        let grouped = Dictionary(grouping: calendars, by: \.sourceIdentifier)
        let groups = grouped.map { _, calendars in
            let sorted = calendars.sorted { lhs, rhs in
                let order = lhs.title.localizedStandardCompare(rhs.title)
                return order == .orderedSame ? lhs.id < rhs.id : order == .orderedAscending
            }
            let title = sorted.first?.sourceTitle ?? "Other"
            return CalendarAccountGroup(id: sorted.first?.sourceIdentifier ?? title, title: title, calendars: sorted)
        }
        return groups.sorted { lhs, rhs in
            if lhs.rank != rhs.rank {
                return lhs.rank < rhs.rank
            }
            return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
        }
    }

    private var rank: Int {
        switch title.lowercased() {
        case "icloud": 0
        case "subscribed calendars", "subscribed": 2
        case "other", "on my mac": 3
        default: 1
        }
    }

    /// Repeated names inside one account get a number, so each checkbox is identifiable.
    func displayCalendar(_ calendar: CalendarInfo) -> CalendarInfo {
        let twins = calendars.filter { $0.title == calendar.title }
        guard twins.count > 1, let index = twins.firstIndex(where: { $0.id == calendar.id }) else { return calendar }
        return CalendarInfo(id: calendar.id, title: "\(calendar.title) (\(index + 1))", colorHex: calendar.colorHex,
                            sourceIdentifier: calendar.sourceIdentifier, sourceTitle: calendar.sourceTitle)
    }
}

// MARK: - Reminders

struct ReminderSettingsPane: View {
    @ObservedObject var state: AppState

    var body: some View {
        Form {
            Section {
                Toggle(isOn: Binding(get: { state.settings.remindersEnabled }, set: { enabled in
                    if enabled {
                        Task { await state.reminders?.enable() }
                    } else {
                        state.settings.remindersEnabled = false
                        state.reminders?.cancelAll()
                    }
                })) {
                    Text("Meeting reminders (experimental)")
                    if let reminders = state.reminders {
                        ReminderStatusText(reminders: reminders, settings: state.settings)
                    } else {
                        Text("Get a heads-up before meetings with a call link.")
                    }
                }
                if let reminders = state.reminders {
                    NotificationSettingsRow(reminders: reminders)
                }
            }

            if state.settings.remindersEnabled {
            Section {
                Picker("Remind me", selection: settingBinding(state, \.reminderLeadMinutes)) {
                    Text("When it starts").tag(0)
                    ForEach([1, 5, 10], id: \.self) { Text("\($0) minute\($0 == 1 ? "" : "s") before").tag($0) }
                }
                Toggle(isOn: settingBinding(state, \.prominentReminders)) {
                    Text("Show a meeting panel")
                    Text("A panel with Join appears over other apps. It doesn’t follow Focus, so pause reminders before presenting.")
                }
                LabeledContent {
                    if let until = state.settings.pausedUntil, until > Date() {
                        Button("Resume") { state.settings.pausedUntil = nil }
                    } else {
                        Menu("Pause") {
                            Button("For 30 Minutes") { state.settings.pausedUntil = Date().addingTimeInterval(1800) }
                            Button("For One Hour") { state.settings.pausedUntil = Date().addingTimeInterval(3600) }
                            Button("Until Tomorrow") {
                                state.settings.pausedUntil = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: Date()))
                            }
                        }
                        .fixedSize()
                    }
                } label: {
                    Text("Pause reminders")
                    if let until = state.settings.pausedUntil, until > Date() {
                        Text("Paused until \(until.formatted(date: .omitted, time: .shortened))")
                    }
                }
                if let reminders = state.reminders {
                    TestReminderRow(reminders: reminders, usesPanel: state.settings.prominentReminders)
                }
            } footer: {
                Text("Reminders are sent only for meetings with a call link, while CalAhead is running.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            }
        }
    }
}

/// Sending a test only makes sense when macOS lets notifications through.
private struct TestReminderRow: View {
    @ObservedObject var reminders: ReminderCoordinator
    /// Panels are CalAhead's own windows and work without notification permission.
    let usesPanel: Bool

    private var isBlocked: Bool {
        reminders.notificationsBlocked && !usesPanel
    }

    var body: some View {
        LabeledContent {
            Button("Send") { reminders.testReminder() }
                .disabled(isBlocked)
        } label: {
            Text("Test reminder")
            if isBlocked {
                Text("Allow notifications first.")
            }
        }
    }
}

private struct ReminderStatusText: View {
    @ObservedObject var reminders: ReminderCoordinator
    @ObservedObject var settings: AppSettings

    var body: some View {
        if reminders.notificationsBlocked && settings.remindersEnabled && settings.prominentReminders {
            Text("Notifications for CalAhead are off, so only meeting panels appear.")
        } else {
            Text(reminders.permissionMessage)
        }
    }
}

/// Offers a way out when macOS blocks CalAhead's notifications.
private struct NotificationSettingsRow: View {
    @ObservedObject var reminders: ReminderCoordinator

    var body: some View {
        if reminders.notificationsBlocked {
            LabeledContent("Allow notifications for CalAhead") {
                Button("Open Notification Settings…") {
                    let id = Bundle.main.bundleIdentifier ?? ""
                    if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(id)") {
                        NSWorkspace.shared.open(url)
                    }
                }
            }
        }
    }
}

// MARK: - About

/// Pages on GitHub that open only when the person clicks.
enum ProjectLinks {
    static let repository = URL(string: "https://github.com/todgeo/CalAhead")!
    static let releases = URL(string: "https://github.com/todgeo/CalAhead/releases/latest")!
    static let newIssue = URL(string: "https://github.com/todgeo/CalAhead/issues/new/choose")!
}

struct AboutSettingsPane: View {
    @ObservedObject var state: AppState

    private var build: BuildInformation { BuildInformation() }

    private var versionText: String {
        let base = "\(build.version) (\(build.build))"
        return build.channel == build.version ? base : "\(base) · \(build.channel)"
    }

    var body: some View {
        Form {
            Section("About") {
                LabeledContent("Version") {
                    HStack {
                        Text(versionText)
                            .textSelection(.enabled)
                        Button("About CalAhead") { showAboutPanel() }
                    }
                }
                if build.needsInstallation {
                    LabeledContent {
                        Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL]) }
                    } label: {
                        Text("Not in Applications")
                        Text("Move CalAhead to Applications to launch at login.")
                            .foregroundStyle(.orange)
                    }
                }
                LabeledContent {
                    Button("Export…") { Diagnostics.export(state: state) }
                } label: {
                    Text("Diagnostic summary")
                    Text("For support. Includes versions and counts, never event details.")
                }
            }

            Section {
                LabeledContent {
                    Button("View Releases") { NSWorkspace.shared.open(ProjectLinks.releases) }
                } label: {
                    Text("Updates")
                    Text("CalAhead never checks by itself. Compare your version with the latest release.")
                }
                LabeledContent {
                    Button("Report an Issue") { NSWorkspace.shared.open(ProjectLinks.newIssue) }
                } label: {
                    Text("Feedback")
                    Text("Use invented event names. Issues are public.")
                }
                LabeledContent {
                    Button("View Source") { NSWorkspace.shared.open(ProjectLinks.repository) }
                } label: {
                    Text("Source code")
                    Text("Free software under the GNU GPL version 3, without warranty.")
                }
            } header: {
                Text("Open Source")
            } footer: {
                Text("These open GitHub in your browser.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func showAboutPanel() {
        let credits = """
        Calendar content stays on this Mac. Add accounts in Apple Calendar → Settings → Accounts. \
        Meeting links and reminders are experimental. Keep your usual calendar alerts enabled.
        """
        NSApp.orderFrontStandardAboutPanel(options: [
            .applicationVersion: versionText,
            .credits: NSAttributedString(string: credits, attributes: [
                .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
                .foregroundColor: NSColor.secondaryLabelColor,
            ]),
        ])
        NSApp.activate(ignoringOtherApps: true)
    }
}
