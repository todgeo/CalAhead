import Foundation

struct CalendarDay: Identifiable {
    let id: Date
    let date: Date
    let isInDisplayedMonth: Bool
}

enum CalendarGrid {
    static func days(for displayedMonth: Date, calendar: Calendar = .current) -> [CalendarDay] {
        let monthInterval = calendar.dateInterval(of: .month, for: displayedMonth)
        let monthStart = monthInterval?.start ?? displayedMonth
        let weekdayOffset = calendar.component(.weekday, from: monthStart) - calendar.firstWeekday
        let normalizedOffset = (weekdayOffset + 7) % 7
        let gridStart = calendar.date(byAdding: .day, value: -normalizedOffset, to: monthStart) ?? monthStart

        let daysInMonth = calendar.range(of: .day, in: .month, for: monthStart)?.count ?? 31
        let dayCount = ((normalizedOffset + daysInMonth + 6) / 7) * 7

        return (0..<dayCount).compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: offset, to: gridStart) else {
                return nil
            }

            return CalendarDay(
                id: date,
                date: date,
                isInDisplayedMonth: calendar.isDate(date, equalTo: monthStart, toGranularity: .month)
            )
        }
    }

    static func weekdaySymbols(calendar: Calendar = .current) -> [String] {
        let symbols = calendar.veryShortWeekdaySymbols
        let first = calendar.firstWeekday - 1
        return Array(symbols[first...] + symbols[..<first])
    }
}
