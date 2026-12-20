import Foundation
import CalAheadCore
import Testing

@Suite("Event filtering")
struct EventFilteringTests {
    @Test func selectedCalendarsFiltersCalendarList() {
        let calendars = [
            CalendarInfo(id: "work", title: "Work", colorHex: "#FF3B30"),
            CalendarInfo(id: "home", title: "Home", colorHex: "#34C759")
        ]

        #expect(EventFiltering.selectedCalendars(from: calendars, selectedCalendarIDs: ["home"]) == [calendars[1]])
    }

    @Test func emptyCalendarSelectionMeansNoVisibleEvents() {
        let now = date(hour: 10)
        let event = makeEvent(id: "future", startHour: 11, endHour: 12)

        let result = EventFiltering.visibleEvents(
            from: [event],
            selectedCalendarIDs: [],
            includeAllDay: true,
            now: now
        )

        #expect(result.isEmpty)
    }

    @Test func visibleEventsRespectCalendarSelectionAndAllDaySetting() {
        let now = date(hour: 10)
        let timedWork = makeEvent(id: "timed-work", calendarID: "work", startHour: 11, endHour: 12)
        let allDayWork = makeEvent(id: "all-day-work", calendarID: "work", startHour: 0, endHour: 23, isAllDay: true)
        let timedHome = makeEvent(id: "timed-home", calendarID: "home", startHour: 11, endHour: 12)

        let result = EventFiltering.visibleEvents(
            from: [timedHome, allDayWork, timedWork],
            selectedCalendarIDs: ["work"],
            includeAllDay: false,
            now: now
        )

        #expect(result.map(\.id) == ["timed-work"])
    }

    @Test func nextTimedEventIgnoresAllDayAndPastEvents() {
        let now = date(hour: 10)
        let past = makeEvent(id: "past", startHour: 8, endHour: 9)
        let allDay = makeEvent(id: "all-day", startHour: 0, endHour: 23, isAllDay: true)
        let future = makeEvent(id: "future", startHour: 11, endHour: 12)

        let result = EventFiltering.nextTimedEvent(
            from: [future, allDay, past],
            selectedCalendarIDs: ["work"],
            now: now
        )

        #expect(result?.id == "future")
    }

    @Test func displayableEventsCanIncludePastEvents() {
        let past = makeEvent(id: "past", startHour: 8, endHour: 9)
        let future = makeEvent(id: "future", startHour: 11, endHour: 12)

        let result = EventFiltering.displayableEvents(
            from: [future, past],
            selectedCalendarIDs: ["work"],
            includeAllDay: true
        )

        #expect(result.map(\.id) == ["past", "future"])
    }

    @Test func ongoingEventCanBeNextTimedEvent() {
        let now = date(hour: 10)
        let ongoing = makeEvent(id: "ongoing", startHour: 9, endHour: 11)
        let future = makeEvent(id: "future", startHour: 12, endHour: 13)

        let result = EventFiltering.nextTimedEvent(
            from: [future, ongoing],
            selectedCalendarIDs: ["work"],
            now: now
        )

        #expect(result?.id == "ongoing")
    }

    @Test func eventsOnDayAreSortedWithAllDayFirst() {
        let calendar = Calendar(identifier: .gregorian)
        let day = date(hour: 0)
        let timed = makeEvent(id: "timed", startHour: 9, endHour: 10)
        let allDay = makeEvent(id: "all-day", startHour: 0, endHour: 23, isAllDay: true)

        let result = EventFiltering.events(from: [timed, allDay], on: day, calendar: calendar)

        #expect(result.map(\.id) == ["all-day", "timed"])
    }

    @Test func multiDayEventAppearsOnEveryIntersectingDay() {
        let calendar = utcCalendar()
        let event = makeEvent(
            id: "overnight",
            startDate: date(day: 22, hour: 22),
            endDate: date(day: 24, hour: 0)
        )

        let firstDay = EventFiltering.events(
            from: [event],
            on: date(day: 22, hour: 12),
            calendar: calendar
        )
        let secondDay = EventFiltering.events(
            from: [event],
            on: date(day: 23, hour: 12),
            calendar: calendar
        )
        let exclusiveEndDay = EventFiltering.events(
            from: [event],
            on: date(day: 24, hour: 12),
            calendar: calendar
        )

        #expect(firstDay.map(\.id) == ["overnight"])
        #expect(secondDay.map(\.id) == ["overnight"])
        #expect(exclusiveEndDay.isEmpty)
    }

    @Test func eventsByDayExpandsMultiDayEvents() {
        let calendar = utcCalendar()
        let event = makeEvent(
            id: "conference",
            startDate: date(day: 22, hour: 9),
            endDate: date(day: 24, hour: 17)
        )

        let result = EventFiltering.eventsByDay(from: [event], calendar: calendar)
        let days = result.keys.sorted()

        #expect(days == [
            date(day: 22, hour: 0),
            date(day: 23, hour: 0),
            date(day: 24, hour: 0)
        ])
        #expect(days.allSatisfy { result[$0]?.map(\.id) == ["conference"] })
    }

    private func makeEvent(
        id: String,
        calendarID: String = "work",
        startHour: Int,
        endHour: Int,
        isAllDay: Bool = false
    ) -> AppEvent {
        AppEvent(
            id: id,
            calendarIdentifier: calendarID,
            calendarTitle: calendarID,
            calendarColorHex: "#FF3B30",
            title: id,
            startDate: date(hour: startHour),
            endDate: date(hour: endHour),
            isAllDay: isAllDay
        )
    }

    private func makeEvent(
        id: String,
        calendarID: String = "work",
        startDate: Date,
        endDate: Date,
        isAllDay: Bool = false
    ) -> AppEvent {
        AppEvent(
            id: id,
            calendarIdentifier: calendarID,
            calendarTitle: calendarID,
            calendarColorHex: "#FF3B30",
            title: id,
            startDate: startDate,
            endDate: endDate,
            isAllDay: isAllDay
        )
    }

    private func date(hour: Int) -> Date {
        date(day: 22, hour: hour)
    }

    private func date(day: Int, hour: Int) -> Date {
        var components = DateComponents()
        components.calendar = Calendar(identifier: .gregorian)
        components.timeZone = TimeZone(secondsFromGMT: 0)
        components.year = 2026
        components.month = 5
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
