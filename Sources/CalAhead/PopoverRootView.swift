import SwiftUI

enum PopoverLayout {
    static let width: CGFloat = 320
    static let height: CGFloat = 560
}

struct PopoverRootView: View {
    @ObservedObject var state: AppState

    var body: some View {
        VStack(spacing: 0) {
            if let event = state.meetingChoice {
                MeetingChoiceView(event: event, state: state)
            } else if !state.settings.onboardingComplete && !state.isDemo {
                OnboardingView(state: state)
            } else if let event = state.selectedEvent {
                if state.isDemo {
                    demoBanner
                }
                EventDetailView(event: event, state: state)
            } else {
                if state.isDemo {
                    demoBanner
                }
                if let until = state.settings.pausedUntil, until > Date() {
                    Label("Reminders paused until \(until.formatted(date: .omitted, time: .shortened))", systemImage: "bell.slash")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .banner()
                }
                MainCalendarView(state: state)
            }
        }
        .frame(width: PopoverLayout.width, height: PopoverLayout.height)
        .alert("CalAhead", isPresented: Binding(get: { state.message != nil }, set: { if !$0 { state.message = nil } })) {
            Button("OK") { state.message = nil }
        } message: { Text(state.message ?? "") }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var demoBanner: some View {
        HStack {
            Label("Demo schedule", systemImage: "info.circle")
                .foregroundStyle(.secondary)
            Spacer()
            Button("Exit Demo") { Task { await state.setDemo(false) } }
                .controlSize(.small)
        }
        .banner()
    }
}

private extension View {
    /// A quiet full-width status strip at the top of the popover.
    func banner() -> some View {
        self
            .font(.caption)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(.primary.opacity(0.04))
    }
}
