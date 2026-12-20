import SwiftUI

struct CalendarMonthView: View {
    @ObservedObject var state: AppState

    private let calendar = Calendar.autoupdatingCurrent
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 7)

    var body: some View {
        VStack(spacing: 2) {
            LazyVGrid(columns: columns, spacing: 2) {
                ForEach(Array(CalendarGrid.weekdaySymbols(calendar: calendar).enumerated()), id: \.offset) { _, symbol in
                    Text(symbol)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(height: 12)
                }
            }

            LazyVGrid(columns: columns, spacing: 2) {
                ForEach(CalendarGrid.days(for: state.displayedMonth, calendar: calendar)) { day in
                    CalendarDayCell(
                        day: day,
                        selectedDate: state.selectedDate,
                        eventColors: state.dayHasEvents(day.date),
                        calendarCount: state.calendarCount(on: day.date)
                    ) {
                        state.selectDay(day.date)
                    }
                }
            }
        }
    }
}

struct CalendarDayCell: View {
    let day: CalendarDay
    let selectedDate: Date
    let eventColors: [String]
    let calendarCount: Int
    let action: () -> Void

    /// Keeps dots inside narrow day cells when many calendars have events.
    static let maximumDots = 3

    private let calendar = Calendar.autoupdatingCurrent

    private var isToday: Bool {
        calendar.isDateInToday(day.date)
    }

    private var isSelected: Bool {
        calendar.isDate(day.date, inSameDayAs: selectedDate)
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 1) {
                Text(day.date.formatted(.dateTime.day()))
                    .font(.system(size: 12, weight: isToday || isSelected ? .bold : .medium))
                    .monospacedDigit()
                    .foregroundStyle(day.isInDisplayedMonth ? .primary : .tertiary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 18)
                    .background(selectionBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

                HStack(spacing: 3) {
                    ForEach(eventColors.prefix(Self.maximumDots), id: \.self) { color in
                        Circle()
                            .fill(Color(hex: color))
                            .frame(width: 5, height: 5)
                            .accessibilityHidden(true)
                    }
                }
                .opacity(day.isInDisplayedMonth ? 1 : 0.4)
                .frame(height: 5)
            }
            .frame(height: 24)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
    }

    private var accessibilityLabel: String {
        var parts = [day.date.formatted(.dateTime.weekday(.wide).month(.wide).day().year())]

        if isToday {
            parts.append("today")
        }
        if isSelected {
            parts.append("selected")
        }

        switch calendarCount {
        case 0:
            parts.append("no events")
        case 1:
            parts.append("events from 1 calendar")
        default:
            parts.append("events from \(calendarCount) calendars")
        }

        return parts.joined(separator: ", ")
    }

    @ViewBuilder
    private var selectionBackground: some View {
        if isSelected {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(Color.accentColor, lineWidth: 2)
                .background(Color.accentColor.opacity(0.18))
        } else if isToday {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.accentColor.opacity(0.18))
        }
    }
}
