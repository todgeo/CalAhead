import SwiftUI
import CalAheadCore

struct MainCalendarView: View {
    @ObservedObject var state: AppState

    var body: some View {
        VStack(spacing: 0) {
            // What's now and next comes first: it is what people open the popover for.
            ToolbarView(state: state)
                .padding(.leading, 14)
                .padding(.trailing, 8)
                .padding(.top, 8)
                .padding(.bottom, 4)

            if state.ongoingEvent == nil && state.upcomingEvent == nil {
                Text("Nothing coming up")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 10)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    if let ongoing = state.ongoingEvent {
                        summaryButton("Now", event: ongoing, dateText: state.remainingText(for: ongoing))
                    }
                    if let upcoming = state.upcomingEvent {
                        summaryButton("Next", event: upcoming, dateText: state.summaryDateText(for: upcoming))
                    }
                    if state.hasOverlap {
                        Label("Meetings overlap", systemImage: "exclamationmark.circle")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 10)
            }

            Divider()

            CalendarHeaderView(state: state)
                .padding(.horizontal, 14)
                .padding(.top, 6)

            CalendarMonthView(state: state)
                .padding(.horizontal, 14)
                .padding(.top, 2)
                .padding(.bottom, 6)

            Divider()

            AgendaListView(state: state)
        }
    }

    /// The meeting whose Join is the popover's one primary action.
    private var primaryJoinEvent: AppEvent? {
        [state.ongoingEvent, state.upcomingEvent]
            .compactMap { $0 }
            .first { !$0.meetingLinks.isEmpty }
    }

    private func summaryButton(_ label: String, event: AppEvent, dateText: String? = nil) -> some View {
        HStack(alignment: .center, spacing: 8) {
            Button { state.openEvent(event) } label: {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(label)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(width: 32, alignment: .leading)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(state.displayTitle(event))
                            .font(.system(size: 13, weight: .semibold))
                            .lineLimit(1)
                        HStack(spacing: 4) {
                            if let dateText {
                                Text(dateText)
                                    .font(.system(size: 12, weight: .medium))
                                    .monospacedDigit()
                                    .lineLimit(1)
                                    .layoutPriority(1)
                            }
                            if let provider = event.meetingLinks.first?.provider {
                                if dateText != nil {
                                    Text("·")
                                }
                                Text(provider.rawValue)
                                    .lineLimit(1)
                            }
                        }
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(state.displayTitle(event))
            if !event.meetingLinks.isEmpty {
                let title = state.settings.openedOccurrences.contains(event.occurrenceID) && event.isOngoing(at: state.currentDate) ? "Rejoin" : "Join"
                if event.occurrenceID == primaryJoinEvent?.occurrenceID {
                    joinButton(title, event: event)
                        .buttonStyle(.borderedProminent)
                } else {
                    joinButton(title, event: event)
                        .buttonStyle(.bordered)
                }
            }
        }
    }

    private func joinButton(_ title: String, event: AppEvent) -> some View {
        Button(title) { state.join(event) }
            .controlSize(.small)
            .accessibilityLabel("\(title) \(state.displayTitle(event))")
    }
}
