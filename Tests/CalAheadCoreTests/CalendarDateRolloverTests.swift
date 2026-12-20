import Foundation
import CalAheadCore
import Testing

@Suite("Calendar date rollover")
struct CalendarDateRolloverTests {
    @Test func followingTodayAdvancesAfterMidnight() {
        let calendar = utcCalendar()
        let previousToday = date(day: 22, hour: 0)

        let result = CalendarDateRollover.updatedContext(
            selectedDate: previousToday,
            displayedMonth: previousToday,
            previousToday: previousToday,
            now: date(day: 23, hour: 0),
            calendar: calendar
        )

        #expect(result.didChangeDay)
        #expect(result.selectedDate == date(day: 23, hour: 0))
        #expect(result.displayedMonth == date(day: 23, hour: 0))
        #expect(result.today == date(day: 23, hour: 0))
    }

    @Test func intentionalBrowsingIsPreservedAfterMidnight() {
        let calendar = utcCalendar()
        let previousToday = date(day: 22, hour: 0)
        let browsedDate = date(day: 10, hour: 0)
        let browsedMonth = date(month: 4, day: 1, hour: 0)

        let result = CalendarDateRollover.updatedContext(
            selectedDate: browsedDate,
            displayedMonth: browsedMonth,
            previousToday: previousToday,
            now: date(day: 23, hour: 8),
            calendar: calendar
        )

        #expect(result.didChangeDay)
        #expect(result.selectedDate == browsedDate)
        #expect(result.displayedMonth == browsedMonth)
        #expect(result.today == date(day: 23, hour: 0))
    }

    @Test func browsingEarlierInTheCurrentMonthIsPreservedAcrossMonthEnd() {
        let calendar = utcCalendar()
        let previousToday = date(month: 1, day: 31, hour: 0)
        let browsedDate = date(month: 1, day: 10, hour: 0)
        let browsedMonth = date(month: 1, day: 1, hour: 0)

        let result = CalendarDateRollover.updatedContext(
            selectedDate: browsedDate,
            displayedMonth: browsedMonth,
            previousToday: previousToday,
            now: date(month: 2, day: 1, hour: 0),
            calendar: calendar
        )

        #expect(result.selectedDate == browsedDate)
        #expect(result.displayedMonth == browsedMonth)
        #expect(result.today == date(month: 2, day: 1, hour: 0))
    }

    private func date(month: Int = 5, day: Int, hour: Int) -> Date {
        var components = DateComponents()
        components.calendar = utcCalendar()
        components.timeZone = TimeZone(secondsFromGMT: 0)
        components.year = 2026
        components.month = month
        components.day = day
        components.hour = hour
        return components.date!
    }

    private func utcCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }
}
