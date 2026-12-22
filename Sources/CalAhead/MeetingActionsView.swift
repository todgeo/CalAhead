import SwiftUI
import CalAheadCore

struct MeetingActionsView: View {
    let event: AppEvent
    @ObservedObject var state: AppState
    var prominent = false
    /// Agenda rows show only Join; the provider is on the row's time line and muting lives in event detail.
    var compact = false

    private var joinTitle: String {
        state.settings.openedOccurrences.contains(event.occurrenceID) && event.isOngoing(at: state.currentDate) ? "Rejoin" : "Join"
    }

    private var providers: String {
        event.meetingLinks
            .map { $0.provider.rawValue }
            .reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
            .joined(separator: ", ")
    }

    private var isMuted: Bool {
        state.settings.mutedOccurrences.contains(event.occurrenceID)
    }

    var body: some View {
        if !event.meetingLinks.isEmpty {
            HStack {
                if compact {
                    joinButton
                } else {
                    if prominent {
                        joinButton.buttonStyle(.borderedProminent)
                    } else {
                        joinButton
                    }
                    Text(providers)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    muteButton
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
    }

    // The mute control only means something while reminders are on.
    @ViewBuilder
    private var muteButton: some View {
        if state.settings.remindersEnabled {
            Button {
                if isMuted {
                    state.unmute(event)
                } else {
                    state.mute(event)
                }
            } label: {
                Image(systemName: isMuted ? "bell.slash" : "bell")
            }
            .help(isMuted ? "Reminder muted. Click to turn it back on." : "Mute the reminder for this meeting")
            .accessibilityLabel(isMuted ? "Unmute reminder" : "Mute reminder")
            .accessibilityValue(isMuted ? "Muted" : "On")
            .disabled(state.isDemo)
        }
    }

    private var joinButton: some View {
        Button(joinTitle) { state.join(event) }
            .accessibilityLabel("\(joinTitle) \(state.displayTitle(event))")
    }
}

struct MeetingChoiceView: View {
    let event: AppEvent
    @ObservedObject var state: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Choose a meeting link")
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                    Text(state.displayTitle(event))
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                Spacer()
                Button("Cancel") { state.meetingChoice = nil }
                    .keyboardShortcut(.cancelAction)
                    .controlSize(.small)
            }
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(event.meetingLinks) { link in
                        Button { state.openMeeting(link, event: event) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(link.provider.rawValue)
                                        .font(.system(size: 13, weight: .semibold))
                                    Text(detail(for: link))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 8)
                                Image(systemName: "arrow.up.right")
                                    .foregroundStyle(.secondary)
                                    .accessibilityHidden(true)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .contentShape(Rectangle())
                            .background(.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(link.provider.rawValue), \(detail(for: link))")
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// The host, plus the meeting's path when two links share a provider and host.
    private func detail(for link: MeetingLink) -> String {
        let host = link.url.host ?? ""
        let twins = event.meetingLinks.filter { $0.provider == link.provider && $0.url.host == link.url.host }
        guard twins.count > 1 else { return host }
        let index = (twins.firstIndex { $0.id == link.id } ?? 0) + 1
        let path = link.url.path.split(separator: "/").last.map(String.init) ?? ""
        let samePath = twins.filter { ($0.url.path.split(separator: "/").last.map(String.init) ?? "") == path }
        if !path.isEmpty && samePath.count == 1 {
            return "\(host) · \(path)"
        }
        return "\(host) · option \(index)"
    }
}
