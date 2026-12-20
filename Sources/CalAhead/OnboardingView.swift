import CalAheadCore
import SwiftUI

struct OnboardingView: View {
    @ObservedObject var state: AppState
    @ObservedObject private var login: LoginItemController

    init(state: AppState, login: LoginItemController = .shared) {
        self.state = state
        self.login = login
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header

                if state.accessState.canReadEvents {
                    calendarSelection
                    preferences
                } else {
                    VStack(alignment: .leading, spacing: 14) {
                        AccessStateView(state: state, presentation: .onboarding)

                        Button("Explore a Demo Schedule") { Task { await state.setDemo(true) } }
                            .buttonStyle(.bordered)
                    }

                    experimentalNote
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
        }
        // Keep the one primary action on screen however long the calendar list gets.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if state.accessState.canReadEvents {
                VStack(alignment: .leading, spacing: 8) {
                    Button { state.finishOnboarding() } label: {
                        actionLabel("Finish Setup")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!state.hasAvailableSelectedCalendar)

                    if !state.hasAvailableSelectedCalendar && !state.calendars.isEmpty {
                        Text("Select at least one calendar to finish setup.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        experimentalNote
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
                .background(.bar)
                .overlay(alignment: .top) { Divider() }
            }
        }
        .onAppear { login.refresh() }
    }

    /// Explains a denied notification request; otherwise describes what reminders need.
    private var reminderCaption: String {
        if let reminders = state.reminders, reminders.notificationsBlocked, !state.settings.remindersEnabled {
            return reminders.permissionMessage
        }
        return "Uses macOS notifications. Focus, sleep, or quitting the app can prevent alerts."
    }

    private var experimentalNote: some View {
        Text("Meeting links and reminders are experimental. Keep your usual alerts on.")
            .font(.caption)
            .foregroundStyle(.secondary)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: "calendar.badge.clock")
                .font(.system(size: 26, weight: .medium))
                .foregroundStyle(.tint)
                .frame(width: 48, height: 48)
                .background(.tint.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
                .accessibilityHidden(true)

            Text(state.accessState.canReadEvents ? "Make it yours" : "Know what comes next")
                .font(.title3.bold())
                .accessibilityAddTraits(.isHeader)

            Text(state.accessState.canReadEvents
                 ? "Choose the calendars and extras that work for you."
                 : "Upcoming events and meeting links, one glance away.")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var calendarSelection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Your calendars").font(.headline).accessibilityAddTraits(.isHeader)

            ForEach(state.calendars) { calendar in
                Toggle(isOn: Binding(
                    get: { state.settings.selectedCalendarIDs.contains(calendar.id) },
                    set: { state.setCalendar(calendar.id, isSelected: $0) }
                )) {
                    CalendarLabel(calendar: calendar)
                }
                .toggleStyle(.checkbox)
            }

            if state.calendars.isEmpty && state.isLoading {
                ProgressView("Loading calendars…")
                    .controlSize(.small)
            } else if state.calendars.isEmpty {
                Text("No calendars found. Add your account in Apple Calendar → Settings → Accounts, then refresh.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("Open Apple Calendar") { state.openCalendarApp() }
                    Button("Refresh") { Task { await state.refresh() } }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12))
    }

    private var preferences: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Toggle(isOn: Binding(
                    get: { login.isEnabled || login.needsApproval },
                    set: { login.setEnabled($0) }
                )) {
                    Text("Launch at login")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .toggleStyle(.switch)
                .controlSize(.small)
                Text(login.statusMessage).font(.caption).foregroundStyle(.secondary)
                if login.needsApproval {
                    Button("Allow in Login Items…") { login.openSettings() }
                }
                if let error = login.errorMessage {
                    Text(error).font(.caption).foregroundStyle(.red)
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 4) {
                Toggle(isOn: Binding(
                    get: { state.settings.remindersEnabled },
                    set: { enabled in
                        if enabled {
                            Task { await state.reminders?.enable() }
                        } else {
                            state.settings.remindersEnabled = false
                            state.reminders?.cancelAll()
                        }
                    }
                )) {
                    Text("Meeting reminders")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .toggleStyle(.switch)
                .controlSize(.small)
                Text(reminderCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if state.settings.remindersEnabled {
                    Button("Send Test Reminder") { state.reminders?.testReminder() }
                        .controlSize(.small)
                        .padding(.top, 4)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12))
    }

    private func actionLabel(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 13, weight: .semibold))
            .frame(maxWidth: .infinity, minHeight: 28)
    }
}

/// A calendar's color dot and name, as in Apple Calendar's sidebar.
struct CalendarLabel: View {
    let calendar: CalendarInfo

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Circle()
                .fill(Color(hex: calendar.colorHex))
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)
            Text(calendar.title)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
