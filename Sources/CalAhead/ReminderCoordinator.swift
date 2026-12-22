import AppKit
import Combine
import SwiftUI
import UserNotifications
import CalAheadCore

@MainActor
final class ReminderCoordinator: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    @Published private(set) var permissionMessage = "Get a heads-up before meetings with a call link."
    /// True when the person turned CalAhead's notifications off in System Settings.
    @Published private(set) var notificationsBlocked = false
    private weak var state: AppState?
    private let center: UNUserNotificationCenter?
    private let notifications: any ReminderNotificationService
    private var generation = 0
    private var requests: [String: ReminderRequest] = [:]
    /// Snoozed alerts handed to macOS, by the time they were due. Once due and no longer pending, they have fired.
    private var scheduledSnoozes: [String: Date] = [:]
    private var schedulingTask: Task<Void, Never>?
    private var lastPrivacy = false
    private var timers: [Timer] = []
    private var window: NSWindow?
    private var visibleID: String?
    private var permissionGranted = false

    init(state: AppState, notifications: (any ReminderNotificationService)? = nil) {
        self.state = state
        let center = notifications == nil ? UNUserNotificationCenter.current() : nil
        self.center = center
        self.notifications = notifications ?? SystemReminderNotifications(center: center!)
        super.init()
        guard let center else { return }
        center.delegate = self
        let join = UNNotificationAction(identifier: "join", title: "Join", options: [.foreground])
        let snooze = UNNotificationAction(identifier: "snooze", title: "Snooze 1 minute")
        center.setNotificationCategories([UNNotificationCategory(identifier: "meeting", actions: [join, snooze], intentIdentifiers: [], options: [.customDismissAction])])
        Task { [weak self] in await self?.refreshPermission() }
    }
    func refreshPermission() async {
        guard let center else { return }
        let status = await withCheckedContinuation { continuation in
            center.getNotificationSettings { @Sendable settings in
                continuation.resume(returning: settings.authorizationStatus)
            }
        }
        permissionGranted = status == .authorized || status == .provisional
        notificationsBlocked = status == .denied
        if permissionGranted {
            permissionMessage = "Allowed. Focus and sleep can still silence reminders."
        } else if notificationsBlocked {
            permissionMessage = "Notifications for CalAhead are off in System Settings, so reminders can’t be sent."
        } else {
            permissionMessage = "Get a heads-up before meetings with a call link."
        }
    }
    func enable() async {
        guard let center else { return }
        do {
            permissionGranted = try await withCheckedThrowingContinuation { continuation in
                center.requestAuthorization(options: [.alert, .sound]) { @Sendable granted, error in
                    if let error { continuation.resume(throwing: error) } else { continuation.resume(returning: granted) }
                }
            }
            state?.settings.remindersEnabled = permissionGranted
            await refreshPermission()
        } catch { permissionMessage = "Notifications could not be enabled. Check System Settings." }
    }
    func reconcile(events: [AppEvent], now: Date) {
        generation += 1
        let token = generation
        timers.forEach { $0.invalidate() }; timers = []
        let previous = schedulingTask
        schedulingTask = Task { [weak self] in
            await previous?.value
            guard let self, self.generation == token else { return }
            await self.apply(events: events, now: now, token: token)
        }
    }
    func waitForReconciliation() async { await schedulingTask?.value }
    private func apply(events: [AppEvent], now: Date, token: Int) async {
        guard let state else { return }
        guard !state.isDemo, state.settings.remindersEnabled, state.accessState.canReadEvents else { cancelAll(); return }
        let delivered = await notifications.deliveredIDs()
        let pending = await notifications.pendingIDs()
        guard generation == token else { return }
        let newlyDelivered = delivered.filter { $0 != "test" }
        // Assigning rewrites the whole list to preferences, so skip it when nothing is new.
        if !newlyDelivered.isSubset(of: state.settings.alertedOccurrences) {
            state.settings.alertedOccurrences.formUnion(newlyDelivered)
        }
        finishFiredSnoozes(delivered: delivered, pending: pending, now: now)
        let privacyChanged = lastPrivacy != state.settings.privacyMode
        if privacyChanged { window?.close(); window = nil; visibleID = nil; notifications.removeDelivered(Array(delivered)) }
        let eligible = Set(events.filter { !$0.isCancelled && !$0.isDeclined && $0.endDate > now && !state.settings.mutedOccurrences.contains($0.occurrenceID) && !state.settings.openedOccurrences.contains($0.occurrenceID) }.map(\.occurrenceID))
        notifications.removeDelivered(delivered.filter { $0 != "test" && !eligible.contains($0) })
        if let visibleID {
            let valid = events.contains { $0.occurrenceID == visibleID && !$0.isCancelled && !$0.isDeclined && $0.endDate > now }
            if !valid || state.settings.mutedOccurrences.contains(visibleID) || state.settings.openedOccurrences.contains(visibleID) || (state.settings.pausedUntil ?? .distantPast) > now {
                window?.close(); window = nil; self.visibleID = nil
            }
        }
        let planned = ReminderPlan.requests(events: events, now: now, leadMinutes: state.settings.reminderLeadMinutes,
            pausedUntil: state.settings.pausedUntil, muted: state.settings.mutedOccurrences,
            opened: state.settings.openedOccurrences.union(state.settings.alertedOccurrences.subtracting(state.settings.snoozedOccurrences.keys)), snoozed: state.settings.snoozedOccurrences)
        let previousRequests = requests
        requests = Dictionary(uniqueKeysWithValues: planned.prefix(60).map { ($0.id, $0) })
        let privacy = state.settings.privacyMode
        let prominent = state.settings.prominentReminders
        lastPrivacy = privacy
        let withdrawn = pending.filter { $0 != "test" && (prominent || requests[$0] == nil) }
        notifications.removePending(Array(withdrawn))
        // A withdrawn alert never fired, so its snooze must survive a pause or a change of reminder style.
        withdrawn.forEach { scheduledSnoozes.removeValue(forKey: $0) }
        for request in planned.prefix(60) {
            if prominent {
                let timer = Timer(fire: request.fireDate, interval: 0, repeats: false) { @Sendable [weak self] _ in
                    Task { @MainActor in
                        guard let self, self.generation == token else { return }
                        self.showPanel(request.event)
                    }
                }
                timers.append(timer); RunLoop.main.add(timer, forMode: .common)
            } else {
                // Preserve an unchanged pending alert even after its lead-time
                // trigger. Replacing it on every refresh can postpone delivery.
                if !privacyChanged, pending.contains(request.id), let previous = previousRequests[request.id],
                   previous.event == request.event, previous.plannedFireDate == request.plannedFireDate { continue }
                let succeeded = await notifications.schedule(request, privacy: privacy)
                guard generation == token else {
                    notifications.removePending([request.id])
                    scheduledSnoozes.removeValue(forKey: request.id)
                    return
                }
                if !succeeded {
                    permissionMessage = "A reminder could not be scheduled. Check notification settings."
                } else if state.settings.snoozedOccurrences[request.id] == request.plannedFireDate {
                    scheduledSnoozes[request.id] = request.plannedFireDate
                }
            }
        }
    }
    /// A snooze is good for one alert. Without this, every refresh would schedule it again until the meeting ended.
    private func finishFiredSnoozes(delivered: Set<String>, pending: Set<String>, now: Date) {
        guard let state else { return }
        let fired = state.settings.snoozedOccurrences.filter { id, due in
            due <= now && !pending.contains(id) && (delivered.contains(id) || scheduledSnoozes[id] == due)
        }
        for id in fired.keys {
            finishSnooze(id)
        }
    }
    /// Records the alert before dropping the snooze, so the occurrence counts as already alerted.
    private func finishSnooze(_ id: String) {
        guard let state else { return }
        if !state.settings.alertedOccurrences.contains(id) {
            state.settings.alertedOccurrences.insert(id)
        }
        scheduledSnoozes.removeValue(forKey: id)
        if state.settings.snoozedOccurrences[id] != nil {
            state.settings.snoozedOccurrences.removeValue(forKey: id)
        }
    }
    func cancelAll() {
        generation += 1
        scheduledSnoozes = [:]
        timers.forEach { $0.invalidate() }; timers = []
        requests = [:]
        notifications.cancelAll()
        window?.close(); window = nil; visibleID = nil
    }
    func suppress(_ id: String) {
        notifications.removePending([id])
        notifications.removeDelivered([id])
        requests.removeValue(forKey: id); state?.settings.snoozedOccurrences.removeValue(forKey: id)
        if visibleID == id { window?.close(); window = nil; visibleID = nil }
    }
    func testReminder() {
        guard let center else { return }
        // Meeting panels are CalAhead's own windows, so they work without notification permission.
        if state?.settings.prominentReminders == true {
            showPanel(DemoSchedule.events(now: Date().addingTimeInterval(1200))[0], test: true)
        } else {
            guard permissionGranted else { permissionMessage = "Enable notifications before sending a test."; return }
            let content = UNMutableNotificationContent()
            content.title = "Your meeting reminders are ready"
            content.body = "This is a test. Real reminders include Join and Snooze actions."
            center.add(UNNotificationRequest(identifier: "test", content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false)))
        }
    }
    private func showPanel(_ event: AppEvent, test: Bool = false) {
        guard let state, test || (requests[event.occurrenceID] != nil && event.endDate > Date()) else { return }
        if !test { finishSnooze(event.occurrenceID) }
        window?.close()
        visibleID = event.occurrenceID
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 420, height: 220), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        panel.title = test ? "Test reminder" : "Meeting reminder"
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isReleasedWhenClosed = false
        panel.contentView = NSHostingView(rootView: MeetingReminderView(title: test ? "Your reminders are ready" : state.displayTitle(event), time: event.startDate,
            join: { [weak self] in if !test { self?.state?.join(event) }; self?.window?.close() },
            snooze: { [weak self] in if !test { self?.handle("snooze", id: event.occurrenceID) }; self?.window?.close() },
            dismiss: { [weak self] in if !test { self?.handle("dismiss", id: event.occurrenceID) }; self?.window?.close() },
            colorHex: test ? nil : event.calendarColorHex,
            provider: test || event.meetingLinks.count != 1 ? nil : event.meetingLinks.first?.provider.rawValue,
            isTest: test))
        // The panel is as tall as its content, so a long title never clips and a short one leaves no dead band.
        if let size = panel.contentView?.fittingSize {
            panel.setContentSize(size)
        }
        let screen = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main
        if let frame = screen?.visibleFrame { panel.setFrameOrigin(NSPoint(x: frame.midX - panel.frame.width / 2, y: frame.midY - panel.frame.height / 2)) }
        window = panel; panel.makeKeyAndOrderFront(nil)
    }
    private func handle(_ action: String, id: String) {
        guard let state, let event = requests[id]?.event ?? state.events.first(where: { $0.occurrenceID == id }), !event.isCancelled, !event.isDeclined, event.endDate > Date(), state.accessState.canReadEvents, !state.settings.mutedOccurrences.contains(id) else { return }
        switch action {
        case "join": state.join(event)
        case "snooze":
            state.settings.snoozedOccurrences[id] = Date().addingTimeInterval(60)
            Task { await state.refresh() }
        case UNNotificationDefaultActionIdentifier: state.openEvent(event); state.revealPopover?()
        default: state.mute(event)
        }
    }
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let id = response.notification.request.content.userInfo["occurrence"] as? String ?? ""
        let action = response.actionIdentifier
        await MainActor.run { self.handle(action, id: id) }
    }
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        let id = notification.request.identifier
        let title = notification.request.content.title
        return await MainActor.run {
            guard let state = self.state, state.accessState.canReadEvents, state.settings.remindersEnabled, !state.settings.mutedOccurrences.contains(id), !state.settings.openedOccurrences.contains(id), (state.settings.pausedUntil ?? .distantPast) <= Date() else { return [] }
            guard id == "test" || state.events.contains(where: { $0.occurrenceID == id && !$0.isCancelled && !$0.isDeclined && $0.endDate > Date() }) else { return [] }
            if id != "test", state.settings.privacyMode, title != "Meeting starting soon" {
                self.notifications.removeDelivered([id])
                return []
            }
            if id != "test" { self.finishSnooze(id) }
            return [.banner, .sound]
        }
    }
}

struct MeetingReminderView: View {
    let title: String
    let time: Date
    let join: () -> Void
    let snooze: () -> Void
    let dismiss: () -> Void
    var colorHex: String?
    var provider: String?
    var isTest = false
    /// Fixed only for rendered captures; the live panel follows the clock.
    var fixedNow: Date?
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    if let colorHex {
                        Circle()
                            .fill(Color(hex: colorHex))
                            .frame(width: 8, height: 8)
                            .accessibilityHidden(true)
                    }
                    Text(title)
                        .font(.title3.bold())
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                TimelineView(.periodic(from: .now, by: 15)) { context in
                    Text(startText(now: fixedNow ?? context.date))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            HStack {
                if isTest {
                    Button("Join", action: join)
                } else {
                    Button("Join", action: join).keyboardShortcut(.defaultAction)
                }
                Button("Snooze 1 Minute", action: snooze)
                Spacer()
                if isTest {
                    Button("Dismiss", action: dismiss).keyboardShortcut(.defaultAction)
                } else {
                    Button("Dismiss", action: dismiss).keyboardShortcut(.cancelAction)
                }
            }
        }
        .padding(24)
        .frame(width: 420, alignment: .leading)
    }

    private func startText(now: Date) -> String {
        let clock = time.formatted(date: .omitted, time: .shortened)
        let seconds = time.timeIntervalSince(now)
        let suffix = provider.map { " · \($0)" } ?? ""
        if seconds <= 0 {
            return "Started at \(clock)\(suffix)"
        }
        if seconds < 60 {
            return "Starts in under a minute · \(clock)\(suffix)"
        }
        let minutes = Int((seconds / 60).rounded(.up))
        return "Starts in \(minutes) min · \(clock)\(suffix)"
    }
}
