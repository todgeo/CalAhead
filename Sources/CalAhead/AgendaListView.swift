import CalAheadCore
import SwiftUI

struct AgendaListView: View {
    @ObservedObject var state: AppState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Set on open until the agenda has data to scroll to; background refreshes never move the list.
    @State private var isWaitingToScroll = true

    private let calendar = Calendar.autoupdatingCurrent

    var body: some View {
        Group {
            if state.isLoading && state.calendars.isEmpty && state.accessState.canReadEvents {
                ProgressView()
                    .controlSize(.small)
                    .accessibilityLabel("Loading events")
            } else if !state.accessState.canReadEvents && !state.isDemo {
                AccessStateView(state: state)
            } else if state.calendars.isEmpty {
                EmptyStateView(title: "No calendars", message: "Add an account in Apple Calendar → Settings → Accounts, then reopen CalAhead.")
            } else if state.settings.selectedCalendarIDs.isEmpty && !state.isDemo {
                EmptyStateView(title: "No calendars selected", message: "Choose at least one calendar in settings to show events.")
            } else if state.agendaByDay.values.allSatisfy(\.isEmpty) {
                EmptyStateView(title: emptyTitle, message: "Pick another day in the calendar to look ahead.")
            } else {
                agenda
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyTitle: String {
        if calendar.isDateInToday(state.selectedDate) {
            return "No events today"
        }
        return "No events on \(state.selectedDate.formatted(.dateTime.weekday(.wide)))"
    }

    private var agenda: some View {
        let groups = groupedEvents()

        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(groups, id: \.day) { group in
                        AgendaDaySection(day: group.day, events: group.events, state: state,
                                         isLast: group.day == groups.last?.day)
                            .id(group.day)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 5)
            }
            .onAppear {
                isWaitingToScroll = state.agendaByDay.isEmpty
                // Rows are laid out after onAppear, so scroll on the next turn of the run loop.
                DispatchQueue.main.async {
                    scrollToSelectedDay(proxy: proxy, animated: false)
                }
            }
            .onChange(of: state.selectedDate) {
                scrollToSelectedDay(proxy: proxy, animated: true)
            }
            .onChange(of: state.agendaByDay) {
                guard isWaitingToScroll else { return }
                isWaitingToScroll = false
                scrollToSelectedDay(proxy: proxy, animated: false)
            }
        }
    }

    /// On today, skip past meetings that have already ended so the agenda opens at now.
    private func firstCurrentTarget(on day: Date) -> (day: Date, row: String?)? {
        guard calendar.isDateInToday(day), let today = state.agendaByDay[day] else { return nil }
        let now = state.currentDate
        guard today.contains(where: { !$0.isAllDay && $0.endDate <= now }) else { return nil }
        for (groupDay, events) in state.agendaByDay.sorted(by: { $0.key < $1.key }) where groupDay >= day {
            if let current = events.first(where: { !$0.isAllDay && $0.endDate > now }) {
                // On a later day the day header gives context; on today, skip to the row.
                return groupDay == day ? (groupDay, AgendaDaySection.rowID(current, day: groupDay)) : (groupDay, nil)
            }
        }
        return nil
    }

    private func groupedEvents() -> [(day: Date, events: [AppEvent])] {
        var grouped = state.agendaByDay
        let selectedDay = calendar.startOfDay(for: state.selectedDate)
        if grouped[selectedDay] == nil { grouped[selectedDay] = [] }
        return grouped.sorted { $0.key < $1.key }.map { (day: $0.key, events: $0.value) }
    }

    private func scrollToSelectedDay(
        proxy: ScrollViewProxy,
        animated: Bool
    ) {
        let day = calendar.startOfDay(for: state.selectedDate)
        let action = {
            if let target = firstCurrentTarget(on: day) {
                if let row = target.row {
                    proxy.scrollTo(row, anchor: .top)
                } else {
                    proxy.scrollTo(target.day, anchor: .top)
                }
            } else {
                proxy.scrollTo(day, anchor: .top)
            }
        }

        if animated && !reduceMotion {
            withAnimation(.easeInOut(duration: 0.18), action)
        } else {
            action()
        }
    }
}

struct AgendaDaySection: View {
    let day: Date
    let events: [AppEvent]
    @ObservedObject var state: AppState
    var isLast = false

    private let calendar = Calendar.autoupdatingCurrent

    /// Multi-day events appear under several days, so the row ID includes the day.
    static func rowID(_ event: AppEvent, day: Date) -> String {
        "event-\(day.timeIntervalSinceReferenceDate)-\(event.occurrenceID)"
    }

    private var title: String {
        if calendar.isDateInToday(day) {
            return "Today"
        }
        if calendar.isDateInTomorrow(day) {
            return "Tomorrow"
        }
        return day.formatted(.dateTime.weekday(.wide))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)

                Spacer()

                // The popover header already shows today's date.
                if !calendar.isDateInToday(day) {
                    Text(day.formatted(.dateTime.month(.abbreviated).day()))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }

            if events.isEmpty {
                Text("No events. Pick another day above.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 4)
            }

            ForEach(events) { event in
                HStack(alignment: .center, spacing: 8) {
                    AgendaEventRow(event: event, displayedDay: day, privacyMode: state.settings.privacyMode,
                                   hasEnded: !event.isAllDay && event.endDate <= state.currentDate) {
                        state.openEvent(event)
                    }
                    // Join sits at the row's end, in line with Join in Now/Next.
                    MeetingActionsView(event: event, state: state, compact: true)
                }
                .id(Self.rowID(event, day: day))
            }
        }
        .padding(.vertical, 7)
        .overlay(alignment: .bottom) {
            if !isLast {
                Divider()
            }
        }
    }
}

struct AgendaEventRow: View {
    let event: AppEvent
    let displayedDay: Date
    var privacyMode = false
    var hasEnded = false
    let action: () -> Void

    private let calendar = Calendar.autoupdatingCurrent

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 10) {
                Circle()
                    .fill(Color(hex: event.calendarColorHex))
                    .frame(width: 10, height: 10)
                    .padding(.top, 5)

                VStack(alignment: .leading, spacing: 2) {
                    Text(privacyMode ? "Meeting" : event.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(hasEnded ? .secondary : .primary)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    Text(detailText)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)
            }
            .contentShape(Rectangle())
            .padding(.vertical, 2)
        }
        .buttonStyle(.plain)
        .help(privacyMode ? "Meeting" : "\(event.title) · \(event.calendarTitle)")
        .accessibilityLabel("\(privacyMode ? "Meeting" : event.title), \(timeText), \(event.calendarTitle)")
        .accessibilityHint("Show event details")
    }

    /// The time, plus the call provider when the event has a meeting link.
    private var detailText: String {
        let providers = event.meetingLinks
            .map { $0.provider.rawValue }
            .reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        guard !providers.isEmpty else { return timeText }
        return "\(timeText) · \(providers.joined(separator: ", "))"
    }

    private var timeText: String {
        if event.isAllDay {
            return "All day"
        }

        let dayStart = calendar.startOfDay(for: displayedDay)
        let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) ?? dayStart
        let startsBeforeDay = event.startDate < dayStart
        let endsAfterDay = event.endDate > dayEnd

        if startsBeforeDay && endsAfterDay {
            return "Continues through this day"
        }
        if startsBeforeDay {
            return "Until \(event.endDate.formatted(date: .omitted, time: .shortened))"
        }
        if endsAfterDay {
            return "\(event.startDate.formatted(date: .omitted, time: .shortened)) – continues"
        }

        return "\(event.startDate.formatted(date: .omitted, time: .shortened)) – \(event.endDate.formatted(date: .omitted, time: .shortened))"
    }
}
