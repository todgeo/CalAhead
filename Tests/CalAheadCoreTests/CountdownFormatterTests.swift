import Foundation
import CalAheadCore
import Testing

@Suite("Countdown formatting")
struct CountdownFormatterTests {
    private let formatter = CountdownFormatter(calendar: {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }())

    @Test func futureSameDayEventShowsMinutes() {
        let now = date(day: 22, hour: 10, minute: 0)
        let event = makeEvent(title: "walk in the park", start: date(day: 22, hour: 10, minute: 36), end: date(day: 22, hour: 11, minute: 0))

        #expect(formatter.statusTitle(for: event, now: now) == "walk in the park · in 36m")
    }

    @Test func upcomingSummaryLeadsWithMinutesWithinTheHour() {
        let now = date(day: 22, hour: 10, minute: 20)
        let soon = formatter.upcomingSummaryText(for: date(day: 22, hour: 10, minute: 30), now: now)
        let later = formatter.upcomingSummaryText(for: date(day: 22, hour: 14, minute: 0), now: now)
        let tomorrow = formatter.upcomingSummaryText(for: date(day: 23, hour: 9, minute: 0), now: now)

        #expect(soon.hasPrefix("in 10 min · "))
        #expect(!later.hasPrefix("in "))
        #expect(tomorrow.hasPrefix("Tomorrow"))

        let lateNight = date(day: 22, hour: 23, minute: 55)
        let afterMidnight = formatter.upcomingSummaryText(for: date(day: 23, hour: 0, minute: 5), now: lateNight)
        #expect(afterMidnight.hasPrefix("in 10 min · Tomorrow"))
    }

    @Test func ongoingEventShowsEndsIn() {
        let now = date(day: 22, hour: 10, minute: 18)
        let event = makeEvent(title: "standup", start: date(day: 22, hour: 10, minute: 0), end: date(day: 22, hour: 10, minute: 30))

        #expect(formatter.statusTitle(for: event, now: now) == "standup · ends in 12m")
    }

    @Test func hoursAndMinutesAreDisplayed() {
        let now = date(day: 22, hour: 9, minute: 0)
        let event = makeEvent(start: date(day: 22, hour: 11, minute: 15), end: date(day: 22, hour: 12, minute: 0))

        #expect(formatter.relativeText(for: event, now: now) == "in 2h 15m")
    }

    @Test func tomorrowEventUsesCompactTomorrowText() {
        let now = date(day: 22, hour: 20, minute: 0)
        let event = makeEvent(start: date(day: 23, hour: 9, minute: 0), end: date(day: 23, hour: 10, minute: 0))

        #expect(formatter.relativeText(for: event, now: now).hasPrefix("tmrw"))
    }

    @Test func multiDayEventUsesDayDistance() {
        let now = date(day: 22, hour: 10, minute: 0)
        let event = makeEvent(start: date(day: 25, hour: 9, minute: 0), end: date(day: 25, hour: 10, minute: 0))

        #expect(formatter.relativeText(for: event, now: now) == "in 3d")
    }

    @Test func titleStyles() {
        let now = date(day: 22, hour: 10, minute: 0)
        let event = makeEvent(title: "focus", start: date(day: 22, hour: 10, minute: 5), end: date(day: 22, hour: 10, minute: 30))

        #expect(formatter.statusTitle(for: event, now: now, style: .countdownOnly) == "in 5m")
        #expect(formatter.statusTitle(for: event, now: now, style: .eventOnly) == "focus")
    }

    @Test func longTitlesAreLimited() {
        let now = date(day: 22, hour: 10, minute: 0)
        let event = makeEvent(
            title: "a very long planning session title",
            start: date(day: 22, hour: 10, minute: 5),
            end: date(day: 22, hour: 10, minute: 30)
        )

        #expect(formatter.statusTitle(for: event, now: now, style: .eventOnly, maxTitleCharacters: 12) == "a very long…")
    }

    @Test func noEventFallsBackToDateText() {
        let now = date(day: 22, hour: 10, minute: 0)

        #expect(!formatter.statusTitle(for: nil, now: now).isEmpty)
    }

    @Test func summaryIncludesTomorrowAndLaterDateButKeepsTodayCompact() {
        let now = date(day: 22, hour: 10, minute: 0)
        let today = formatter.appointmentDateText(for: date(day: 22, hour: 11, minute: 0), now: now)
        let tomorrow = formatter.appointmentDateText(for: date(day: 23, hour: 9, minute: 0), now: now)
        let later = formatter.appointmentDateText(for: date(day: 25, hour: 9, minute: 0), now: now)
        #expect(!today.contains("May") && !today.contains("Tomorrow"))
        #expect(tomorrow.hasPrefix("Tomorrow "))
        #expect(later.contains("May") && later.contains("25"))
        let nextYear = Calendar(identifier: .gregorian).date(byAdding: .year, value: 1, to: now)!
        #expect(formatter.appointmentDateText(for: nextYear, now: now).contains("2027"))
    }

    @Test func summaryUsesCalendarTimeZoneAcrossMidnight() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Sofia")!
        calendar.locale = Locale(identifier: "en_GB")
        let formatter = CountdownFormatter(calendar: calendar)
        let now = ISO8601DateFormatter().date(from: "2026-09-30T20:30:00Z")!
        let start = now.addingTimeInterval(2 * 3600)
        let text = formatter.appointmentDateText(for: start, now: now)
        #expect(text.hasPrefix("Tomorrow "))
        let time = start.formatted(Date.FormatStyle(date: .omitted, time: .shortened,
                                                  calendar: calendar, timeZone: calendar.timeZone))
        #expect(text == "Tomorrow \(time)")
    }

    private func makeEvent(
        title: String = "event",
        start: Date,
        end: Date,
        isAllDay: Bool = false,
        calendarID: String = "work"
    ) -> AppEvent {
        AppEvent(
            id: UUID().uuidString,
            calendarIdentifier: calendarID,
            calendarTitle: calendarID,
            calendarColorHex: "#FF3B30",
            title: title,
            startDate: start,
            endDate: end,
            isAllDay: isAllDay
        )
    }

    private func date(day: Int, hour: Int, minute: Int) -> Date {
        var components = DateComponents()
        components.calendar = Calendar(identifier: .gregorian)
        components.timeZone = TimeZone(secondsFromGMT: 0)
        components.year = 2026
        components.month = 5
        components.day = day
        components.hour = hour
        components.minute = minute
        return components.date!
    }
}
