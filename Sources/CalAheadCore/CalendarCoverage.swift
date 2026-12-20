import Foundation

public enum CalendarCoverage {
    public static func upcomingRange(now: Date, calendar: Calendar = .autoupdatingCurrent) -> DateInterval {
        let today = calendar.startOfDay(for: now)
        return DateInterval(start: today, end: calendar.date(byAdding: .day, value: 365, to: today)!)
    }

    /// Fetch nearby appointments separately from the browsed month, even years away.
    public static func ranges(now: Date, displayedMonth: Date, calendar: Calendar = .autoupdatingCurrent) -> [DateInterval] {
        let monthStart = calendar.dateInterval(of: .month, for: displayedMonth)!.start
        let offset = (calendar.component(.weekday, from: monthStart) - calendar.firstWeekday + 7) % 7
        let gridStart = calendar.date(byAdding: .day, value: -offset, to: monthStart)!
        let upcoming = upcomingRange(now: now, calendar: calendar)
        let browsing = DateInterval(start: gridStart, end: calendar.date(byAdding: .day, value: 90, to: gridStart)!)
        if upcoming.intersects(browsing) {
            return [DateInterval(start: min(upcoming.start, browsing.start), end: max(upcoming.end, browsing.end))]
        }
        return [upcoming, browsing].sorted { $0.start < $1.start }
    }
}

public struct CalendarDaySummary: Equatable, Sendable {
    public let colors: [String]
    public let calendarCount: Int

    public init(events: [AppEvent]) {
        calendarCount = Set(events.map(\.calendarIdentifier)).count
        var seen = Set<String>()
        colors = Array(events.map(\.calendarColorHex).filter { seen.insert($0).inserted }.prefix(3))
    }
}
