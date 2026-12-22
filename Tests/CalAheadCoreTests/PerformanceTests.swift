import Foundation
import Testing
@testable import CalAheadCore

@Suite("Load performance helpers")
struct PerformanceTests {
    private let now = Date(timeIntervalSinceReferenceDate: 820_000_000)

    @Test func linkCacheScansRepeatedTextOnceAndMatchesDetector() {
        var cache = MeetingLinkCache()
        let notes = "Invented standup &amp; notes https://meet.google.com/abc-defg-hij"
        cache.beginPass()
        let first = cache.links(url: nil, location: nil, notes: notes)
        let second = cache.links(url: nil, location: nil, notes: notes)
        #expect(first == MeetingLinkDetector.detect(notes: notes))
        #expect(second == first)
        #expect(cache.detections == 1)
    }

    @Test func linkCacheKeepsEntriesUsedLastPassAndDropsTheRest() {
        var cache = MeetingLinkCache()
        cache.beginPass()
        _ = cache.links(url: nil, location: "https://zoom.us/j/111", notes: nil)
        _ = cache.links(url: nil, location: "https://zoom.us/j/222", notes: nil)
        cache.beginPass()
        _ = cache.links(url: nil, location: "https://zoom.us/j/111", notes: nil)
        #expect(cache.detections == 2)
        cache.beginPass()
        _ = cache.links(url: nil, location: "https://zoom.us/j/111", notes: nil)
        _ = cache.links(url: nil, location: "https://zoom.us/j/222", notes: nil)
        #expect(cache.detections == 3)
    }

    @Test func linkCacheSeparatesUrlLocationAndNotes() {
        var cache = MeetingLinkCache()
        cache.beginPass()
        let inLocation = cache.links(url: nil, location: "https://zoom.us/j/333", notes: nil)
        let empty = cache.links(url: nil, location: nil, notes: nil)
        #expect(inLocation.count == 1)
        #expect(empty.isEmpty)
    }

    @Test func precomputedMenuBarCandidatesMatchTheFullFilter() {
        let ids: Set<String> = ["work"]
        let events = sampleEvents()
        let base = EventFiltering.menuBarBase(from: events, calendarIDs: ids, hideFree: true, linksOnly: false)
        let horizon = DateInterval(start: now.addingTimeInterval(-86400), duration: 365 * 86400)
        for minutes in stride(from: -90, through: 240, by: 15) {
            let clock = now.addingTimeInterval(Double(minutes) * 60)
            let candidates = EventFiltering.menuBarCandidates(fromBase: base, now: clock, horizon: horizon)
            let reference = EventFiltering.visibleEvents(
                from: EventFiltering.meetingCandidates(events.filter { ids.contains($0.calendarIdentifier) },
                                                       hideFree: true, linksOnly: false)
                    .filter { $0.startDate < horizon.end && $0.endDate > horizon.start },
                selectedCalendarIDs: ids, includeAllDay: false, now: clock)
            #expect(candidates.map(\.id) == reference.map(\.id))
            let next = EventFiltering.nextTimedEvent(fromCandidates: candidates, now: clock, upcomingPriorityMinutes: 10)
            let referenceNext = EventFiltering.nextTimedEvent(from: reference, selectedCalendarIDs: ids,
                                                              now: clock, upcomingPriorityMinutes: 10)
            #expect(next?.id == referenceNext?.id)
        }
    }

    @Test func coverageRequiresEachRangeInsideOneFetchedRange() {
        let fetched = [DateInterval(start: now, duration: 100)]
        #expect(CalendarCoverage.covers(fetched, [DateInterval(start: now.addingTimeInterval(10), duration: 50)]))
        #expect(CalendarCoverage.covers(fetched, [DateInterval(start: now, duration: 100)]))
        #expect(!CalendarCoverage.covers(fetched, [DateInterval(start: now.addingTimeInterval(-1), duration: 50)]))
        #expect(!CalendarCoverage.covers(fetched, [DateInterval(start: now.addingTimeInterval(60), duration: 50)]))
        #expect(!CalendarCoverage.covers([], [DateInterval(start: now, duration: 1)]))
    }

    @Test func missingRangesCoverOnlyTheGaps() {
        func span(_ start: Double, _ end: Double) -> DateInterval {
            DateInterval(start: now.addingTimeInterval(start), end: now.addingTimeInterval(end))
        }
        #expect(CalendarCoverage.missing(from: [span(0, 100)], needed: [span(-20, 50)]) == [span(-20, 0)])
        #expect(CalendarCoverage.missing(from: [span(0, 100)], needed: [span(10, 90)]).isEmpty)
        #expect(CalendarCoverage.missing(from: [span(0, 10), span(20, 30)], needed: [span(-5, 40)]) == [span(-5, 0), span(10, 20), span(30, 40)])
        #expect(CalendarCoverage.missing(from: [span(0, 100)], needed: [span(200, 300)]) == [span(200, 300)])
        #expect(CalendarCoverage.merged([span(0, 100), span(-20, 0), span(200, 300)]) == [span(-20, 100), span(200, 300)])
    }

    @Test func forwardPagingStaysInsideTheFirstLoad() {
        let calendar = Calendar(identifier: .gregorian)
        let loaded = CalendarCoverage.ranges(now: now, displayedMonth: now, calendar: calendar)
        let nextMonth = calendar.date(byAdding: .month, value: 1, to: now)!
        let previousMonth = calendar.date(byAdding: .month, value: -1, to: now)!
        #expect(CalendarCoverage.covers(loaded, CalendarCoverage.ranges(now: now, displayedMonth: nextMonth, calendar: calendar)))
        #expect(!CalendarCoverage.covers(loaded, CalendarCoverage.ranges(now: now, displayedMonth: previousMonth, calendar: calendar)))
    }

    @Test func retentionDropsOnlyOldUnloadedOccurrences() {
        let old = AppEvent(id: "old", calendarIdentifier: "work", calendarTitle: "Work", calendarColorHex: "#000000",
                           title: "Old", startDate: now.addingTimeInterval(-8 * 86400),
                           endDate: now.addingTimeInterval(-8 * 86400 + 1800), isAllDay: false)
        let recent = AppEvent(id: "recent", calendarIdentifier: "work", calendarTitle: "Work", calendarColorHex: "#000000",
                              title: "Recent", startDate: now.addingTimeInterval(-86400),
                              endDate: now.addingTimeInterval(-86400 + 1800), isAllDay: false)
        let movedOccurrence = AppEvent(id: "moved", calendarIdentifier: "work", calendarTitle: "Work", calendarColorHex: "#000000",
                                       title: "Moved", startDate: now.addingTimeInterval(86400),
                                       endDate: now.addingTimeInterval(86400 + 1800), isAllDay: false,
                                       occurrenceDate: now.addingTimeInterval(-30 * 86400))
        #expect(OccurrenceRetention.occurrenceDate(of: old.occurrenceID) == old.occurrenceDate)
        let ids: Set<String> = [old.occurrenceID, recent.occurrenceID, movedOccurrence.occurrenceID, "unrecognised"]
        let kept = OccurrenceRetention.retained(ids, current: [movedOccurrence.occurrenceID], now: now)
        #expect(kept == [recent.occurrenceID, movedOccurrence.occurrenceID, "unrecognised"])
    }

    private func sampleEvents() -> [AppEvent] {
        func event(_ id: String, calendar: String = "work", start: Double, minutes: Double,
                   allDay: Bool = false, free: Bool = false, declined: Bool = false) -> AppEvent {
            AppEvent(id: id, calendarIdentifier: calendar, calendarTitle: calendar, calendarColorHex: "#000000",
                     title: id, startDate: now.addingTimeInterval(start * 60),
                     endDate: now.addingTimeInterval((start + minutes) * 60), isAllDay: allDay,
                     isDeclined: declined, isFree: free)
        }
        return [
            event("overnight", start: -600, minutes: 660),
            event("standup", start: -15, minutes: 15),
            event("b-same-start", start: 30, minutes: 30),
            event("a-same-start", start: 30, minutes: 45),
            event("free", start: 45, minutes: 30, free: true),
            event("declined", start: 50, minutes: 30, declined: true),
            event("all-day", start: 0, minutes: 1440, allDay: true),
            event("personal", calendar: "personal", start: 20, minutes: 30),
            event("review", start: 120, minutes: 60),
            event("next-year", start: 400 * 1440, minutes: 30)
        ]
    }
}
