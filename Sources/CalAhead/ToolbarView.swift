import SwiftUI

/// The popover's top row: today's date, then Open Calendar and Settings.
struct ToolbarView: View {
    @ObservedObject var state: AppState

    var body: some View {
        HStack(spacing: 2) {
            Text(state.currentDate.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                .font(.headline)
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .accessibilityAddTraits(.isHeader)

            Spacer()

            Button {
                state.openCalendarApp()
            } label: {
                Image(systemName: "calendar")
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Open Calendar")
            .accessibilityLabel("Open Calendar")

            Button {
                state.showSettings?()
            } label: {
                Image(systemName: "gearshape")
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Settings")
            .accessibilityLabel("Settings")
        }
        .font(.system(size: 15, weight: .regular))
        .foregroundStyle(.secondary)
    }
}
