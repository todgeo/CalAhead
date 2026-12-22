import SwiftUI

struct CalendarHeaderView: View {
    @ObservedObject var state: AppState

    private let calendar = Calendar.autoupdatingCurrent

    private var monthTitle: String {
        state.displayedMonth.formatted(.dateTime.month(.wide).year())
    }

    private var isAtToday: Bool {
        calendar.isDateInToday(state.selectedDate)
            && calendar.isDate(state.displayedMonth, equalTo: Date(), toGranularity: .month)
    }

    var body: some View {
        HStack {
            Text(monthTitle)
                .font(.headline)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .accessibilityAddTraits(.isHeader)

            Spacer()

            if !isAtToday {
                Button("Today") {
                    state.selectToday()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("Return to today")
                .accessibilityLabel("Return to today")
            }

            Button {
                state.moveDisplayedMonth(by: -1)
            } label: {
                Image(systemName: "chevron.left")
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Previous month")
            .accessibilityLabel("Previous month")

            Button {
                state.moveDisplayedMonth(by: 1)
            } label: {
                Image(systemName: "chevron.right")
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Next month")
            .accessibilityLabel("Next month")
        }
    }
}
