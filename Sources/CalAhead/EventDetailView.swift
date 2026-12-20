import CalAheadCore
import SwiftUI

struct EventDetailView: View {
    let event: AppEvent
    @ObservedObject var state: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Button { state.selectedEvent = nil } label: {
                    Label("Back", systemImage: "chevron.left")
                        .frame(minHeight: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)
                .accessibilityLabel("Back to calendar")
                Spacer()
            }
            .padding(14)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(state.displayTitle(event))
                        .font(.title3.bold())
                        .textSelection(.enabled)
                    Label {
                        Text(event.calendarTitle)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    } icon: {
                        Circle()
                            .fill(Color(hex: event.calendarColorHex))
                            .frame(width: 8, height: 8)
                            .frame(width: 18)
                    }
                    Label {
                        Text(dateText)
                            .font(.system(size: 12))
                    } icon: {
                        Image(systemName: "clock")
                            .foregroundStyle(.secondary)
                            .frame(width: 18)
                    }
                    if !event.meetingLinks.isEmpty {
                        Label {
                            MeetingActionsView(event: event, state: state, prominent: event.endDate > state.currentDate)
                        } icon: {
                            Image(systemName: "video")
                                .foregroundStyle(.secondary)
                                .frame(width: 18)
                        }
                    }
                    if let location = event.location, !location.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Label {
                            Text(location)
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                        } icon: {
                            Image(systemName: "mappin.and.ellipse")
                                .foregroundStyle(.secondary)
                                .frame(width: 18)
                        }
                        .textSelection(.enabled)
                    }
                    if let url = otherEventLink {
                        Link(destination: url) {
                            Label {
                                Text("Open event link")
                            } icon: {
                                Image(systemName: "link")
                                    .frame(width: 18)
                            }
                        }
                        Text(url.host ?? url.absoluteString)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.leading, 26)
                    }
                    Button("Show Date in Calendar") { state.openEventInCalendar(event) }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .padding(.leading, 26)
                }
                .font(.system(size: 13))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
            }
            Spacer(minLength: 0)
        }
    }

    /// The event's own link, unless Join already opens the same meeting.
    private var otherEventLink: URL? {
        guard let url = event.url, ["https", "http"].contains(url.scheme?.lowercased() ?? "") else { return nil }
        let isMeetingLink = event.meetingLinks.contains { link in
            link.url.host?.lowercased() == url.host?.lowercased() && link.url.path == url.path
        }
        return isMeetingLink ? nil : url
    }

    private var dateText: String {
        if event.isAllDay {
            let calendar = Calendar.autoupdatingCurrent
            let lastDay = calendar.startOfDay(for: event.endDate.addingTimeInterval(-1))
            let start = event.startDate.formatted(date: .abbreviated, time: .omitted)
            if calendar.isDate(event.startDate, inSameDayAs: lastDay) { return "\(start) · All day" }
            return "\(start) – \(lastDay.formatted(date: .abbreviated, time: .omitted)) · All day"
        }
        let calendar = Calendar.autoupdatingCurrent
        let start = event.startDate.formatted(date: .abbreviated, time: .shortened)
        if calendar.isDate(event.startDate, inSameDayAs: event.endDate) {
            return "\(start) – \(event.endDate.formatted(date: .omitted, time: .shortened))"
        }
        return "\(start) – \(event.endDate.formatted(date: .abbreviated, time: .shortened))"
    }
}
