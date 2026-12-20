import SwiftUI

struct EmptyStateView: View {
    let title: String
    let message: String
    var isError = false

    var body: some View {
        VStack(spacing: 8) {
            Text(title)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(isError ? AnyShapeStyle(.red) : AnyShapeStyle(.primary))

            Text(message)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
    }
}

struct AccessStateView: View {
    enum Presentation {
        case emptyState
        case onboarding
    }

    @ObservedObject var state: AppState
    var presentation: Presentation = .emptyState

    var body: some View {
        VStack(alignment: presentation == .onboarding ? .leading : .center, spacing: 14) {
            if presentation == .onboarding {
                VStack(alignment: .leading, spacing: 8) {
                    Text(accessTitle)
                        .font(.headline)
                        .foregroundStyle(isError ? AnyShapeStyle(.red) : AnyShapeStyle(.primary))
                        .accessibilityAddTraits(.isHeader)
                    Text(accessMessage)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .background(.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12))
            } else {
                EmptyStateView(title: accessTitle, message: accessMessage, isError: isError)
            }

            switch state.accessState {
            case .notDetermined:
                Button {
                    Task {
                        await state.requestCalendarAccess()
                    }
                } label: {
                    actionLabel("Grant Calendar Access")
                }
                .buttonStyle(.borderedProminent)

            case .denied, .writeOnly:
                Button {
                    state.openCalendarPrivacySettings()
                } label: {
                    actionLabel("Open System Settings")
                }
                .buttonStyle(.borderedProminent)

                Button("Check Again") {
                    Task {
                        await state.refresh()
                    }
                }

            case .failed:
                Button {
                    Task {
                        await state.retryCalendarAccess()
                    }
                } label: {
                    actionLabel("Try Again")
                }
                .buttonStyle(.borderedProminent)

            case .unknown, .requesting:
                ProgressView()
                    .controlSize(.small)
                    .frame(maxWidth: .infinity, alignment: presentation == .onboarding ? .leading : .center)
                    .accessibilityLabel(state.accessState == .unknown ? "Checking calendar access" : "Requesting calendar access")

            default:
                EmptyView()
            }
        }
    }

    private var isError: Bool {
        if case .failed = state.accessState {
            return true
        }
        return false
    }

    private var accessTitle: String {
        switch state.accessState {
        case .unknown:
            "Checking calendar access"
        case .notDetermined:
            "Connect your calendar"
        case .requesting:
            "Requesting calendar access"
        case .denied, .restricted, .writeOnly:
            "Calendar access needed"
        case .failed:
            "Calendar error"
        default:
            "Calendar access"
        }
    }

    private var accessMessage: String {
        if presentation == .onboarding, state.accessState == .notDetermined {
            return "macOS asks for full Calendar access. CalAhead reads events without editing or uploading them."
        }

        if !state.accessState.message.isEmpty {
            return state.accessState.message
        }

        return switch state.accessState {
        case .unknown:
            "This only takes a moment."
        case .notDetermined:
            "Allow read access to show upcoming events. CalAhead does not edit your calendars."
        case .requesting:
            "Waiting for your response to the macOS permission request."
        default:
            "Calendar access is needed to show upcoming events."
        }
    }

    private func actionLabel(_ title: String) -> some View {
        Text(title)
            .font(presentation == .onboarding ? .system(size: 13, weight: .semibold) : .body)
            .frame(maxWidth: presentation == .onboarding ? .infinity : nil,
                   minHeight: presentation == .onboarding ? 28 : nil)
    }
}
