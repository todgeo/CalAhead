import Foundation
import Testing
@testable import CalAhead

struct CalendarGridTests {
    @Test(arguments: [
        (2021, 2, 2, 28), // Four weeks, Monday first.
        (2026, 10, 2, 35), // Five weeks, including the month in the reported popup.
        (2026, 11, 2, 42), // Six weeks are needed when November starts on Sunday.
        (2026, 11, 1, 35), // The same month fits five weeks with Sunday first.
        (2020, 8, 2, 42), // A 31-day month needing six weeks.
        (2024, 2, 2, 35) // Leap February.
    ])
    func gridUsesOnlyRequiredWeeks(year: Int, month: Int, firstWeekday: Int, expectedDays: Int) throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.firstWeekday = firstWeekday
        let monthStart = try #require(calendar.date(from: DateComponents(year: year, month: month, day: 1)))
        let daysInMonth = try #require(calendar.range(of: .day, in: .month, for: monthStart))
        let grid = CalendarGrid.days(for: monthStart, calendar: calendar)

        #expect(grid.count == expectedDays)
        #expect(Set(grid.map(\.id)).count == grid.count)
        #expect(calendar.component(.weekday, from: try #require(grid.first).date) == firstWeekday)
        let monthDays = grid.filter(\.isInDisplayedMonth)
        #expect(monthDays.map { calendar.component(.day, from: $0.date) } == Array(daysInMonth))
        for pair in zip(grid, grid.dropFirst()) {
            #expect(calendar.date(byAdding: .day, value: 1, to: pair.0.date) == pair.1.date)
        }
    }
}
