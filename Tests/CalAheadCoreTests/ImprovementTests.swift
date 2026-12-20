import Foundation
import Testing
@testable import CalAheadCore

@Suite("Calendar reliability improvements")
struct ImprovementTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func imminentAppointmentOverridesLongOngoingBlock() {
        let ongoing = event("block", start: -3600, end: 6 * 3600)
        let upcoming = event("meeting", start: 15 * 60, end: 3600)
        #expect(EventFiltering.nextTimedEvent(from: [ongoing, upcoming], selectedCalendarIDs: ["work"], now: now)?.id == "meeting")
        #expect(EventFiltering.nextTimedEvent(from: [ongoing, upcoming], selectedCalendarIDs: ["work"], now: upcoming.startDate)?.id == "meeting")
        #expect(EventFiltering.nextTimedEvent(from: [ongoing, upcoming], selectedCalendarIDs: ["work"], now: now.addingTimeInterval(-1))?.id == "block")
    }

    @Test func calendarCountsAreIndependentOfDotLimitAndSharedColors() {
        let events = (0..<5).map { i in
            AppEvent(id: "\(i)", calendarIdentifier: "calendar\(i)", calendarTitle: "Test",
                     calendarColorHex: i < 2 ? "#FF0000" : "color\(i)", title: "Event",
                     startDate: now, endDate: now.addingTimeInterval(3600), isAllDay: false)
        }
        let summary = CalendarDaySummary(events: events)
        #expect(summary.calendarCount == 5)
        #expect(summary.colors.count == 3)
    }

    @Test func longUnicodeTitleKeepsCountdownIncludingEmbeddedSeparator() {
        let title = "Family · 👨‍👩‍👧‍👦 very long appointment · ends in 25m"
        let fitted = StatusTitleFitting.fit(title, preservingCountdown: true, maximumWidth: 28) { Double($0.count) }
        #expect(fitted.hasSuffix(" · ends in 25m"))
        #expect(fitted.count <= 28)
    }

    @Test func shortTitlesStayUnchanged() {
        #expect(StatusTitleFitting.fit("Walk · in 5m", preservingCountdown: true, maximumWidth: 30) { Double($0.count) } == "Walk · in 5m")
    }

    @Test func coverageIncludesSixWeekGridAcrossDST() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Sofia")!
        let month = calendar.date(from: DateComponents(year: 2030, month: 3, day: 1))!
        let ranges = CalendarCoverage.ranges(now: now, displayedMonth: month, calendar: calendar)
        let lastGridDay = calendar.date(byAdding: .day, value: 41, to: month)!
        #expect(ranges.contains { $0.contains(month) && $0.contains(lastGridDay) })
        #expect(ranges.allSatisfy { $0.duration < 367 * 86400 })
    }

    @Test func dateClassificationUsesProvidedTimeZone() {
        var sofia = Calendar(identifier: .gregorian)
        sofia.timeZone = TimeZone(identifier: "Europe/Sofia")!
        var la = sofia
        la.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        let instant = ISO8601DateFormatter().date(from: "2026-09-08T20:30:00Z")!
        let start = instant.addingTimeInterval(2 * 3600)
        let item = AppEvent(id: "zone", calendarIdentifier: "work", calendarTitle: "Work", calendarColorHex: "#FF0000", title: "Zone", startDate: start, endDate: start.addingTimeInterval(3600), isAllDay: false)
        #expect(CountdownFormatter(calendar: sofia).relativeText(for: item, now: instant).hasPrefix("tmrw"))
        #expect(CountdownFormatter(calendar: la).relativeText(for: item, now: instant) == "in 2h")
    }

    private func event(_ id: String, start: Double, end: Double) -> AppEvent {
        AppEvent(id: id, calendarIdentifier: "work", calendarTitle: "Work", calendarColorHex: "#FF0000",
                 title: id, startDate: now.addingTimeInterval(start), endDate: now.addingTimeInterval(end), isAllDay: false)
    }
}
