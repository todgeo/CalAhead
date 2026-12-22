import Foundation
import Testing
@testable import CalAheadCore

struct MeetingCoreTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    func event(_ id: String = "a", start: Double = 600, external: String? = nil, declined: Bool = false, cancelled: Bool = false, free: Bool = false, notes: String? = "https://meet.google.com/abc-defg-hij") -> AppEvent {
        AppEvent(id: id, calendarIdentifier: "work", calendarTitle: "Work", calendarColorHex: "#00FF00", title: "Review", startDate: now.addingTimeInterval(start), endDate: now.addingTimeInterval(start + 3600), isAllDay: false, externalIdentifier: external, isDeclined: declined, isCancelled: cancelled, isFree: free, notes: notes)
    }
    @Test func knownProvidersAcrossFieldsAndHTML() {
        let links = MeetingLinkDetector.detect(url: URL(string: "https://acme.zoom.us/j/123?pwd=x"), location: "https://meet.google.com/abc-defg-hij", notes: "<a href=\"https://teams.microsoft.com/l/meetup-join/abc?x=1&amp;y=2\">Join</a> https://acme.webex.com/acme/j.php?MTID=a")
        #expect(links.map(\.provider) == [.zoom, .meet, .teams, .webex])
        #expect(links[2].url.query == "x=1&y=2")
    }
    @Test(arguments: ["https://zoom.us.evil.com/j/1", "http://zoom.us/j/1", "https://zoom.us@evil.com/j/1", "https://evil.com@zoom.us/j/1", "https://zoom.us:1234/j/1", "https://zoom.us/pricing", "https://meet.google.com/", "https://teams.microsoft.com/", "https://webex.com/about"])
    func unsafeOrNonMeetingLinksAreNotJoinActions(_ url: String) { #expect(MeetingLinkDetector.detect(notes: url).isEmpty) }
    @Test(arguments: ["http://example.com/agenda", "https://user:secret@example.com/agenda", "https://user@example.com/", "file:///etc/hosts", "zoommtg://zoom.us/join", "https:///agenda"])
    func eventPageOffersOnlyPlainHTTPS(_ text: String) {
        #expect(linked(text).webLink == nil)
    }
    @Test func eventPageIsOfferedUnlessJoinOpensTheSameMeeting() {
        #expect(linked("https://example.com/agenda").webLink?.absoluteString == "https://example.com/agenda")
        #expect(linked("https://zoom.us/j/123?pwd=a").webLink == nil)
    }
    private func linked(_ text: String) -> AppEvent {
        AppEvent(id: "web", calendarIdentifier: "work", calendarTitle: "Work", calendarColorHex: "#00FF00", title: "Review",
                 startDate: now, endDate: now.addingTimeInterval(3600), isAllDay: false, url: URL(string: text))
    }
    @Test func calendarLinkNamesTheEventAndTheClickedOccurrence() {
        func link(_ identifier: String?, recurring: Bool = false) -> String? {
            AppEvent(id: "show", calendarItemIdentifier: identifier, isRecurring: recurring, calendarIdentifier: "work",
                     calendarTitle: "Work", calendarColorHex: "#00FF00", title: "Review", startDate: now,
                     endDate: now.addingTimeInterval(3600), isAllDay: false).appleCalendarURL?.absoluteString
        }
        #expect(link("ABC-123") == "ical://ekevent/ABC-123?method=show&options=more")
        #expect(link("ABC-123", recurring: true) == "ical://ekevent/20270115T080000Z/ABC-123?method=show&options=more")
        #expect(link("a/b?c") == "ical://ekevent/a%2Fb%3Fc?method=show&options=more")
        #expect(link(nil) == nil)
    }
    @Test func numericHTMLNotesDecodeWithoutLosingMeetingParameters() {
        let links = MeetingLinkDetector.detect(notes: "<a href=&quot;https:&#x2f;&#x2f;zoom.us/j/123?pwd=a&#38;b=c&quot;>Join</a>")
        #expect(links.first?.url.absoluteString == "https://zoom.us/j/123?pwd=a&b=c")
    }
    @Test func identicalLinksAppearOnceAndMultipleLinksRemainChoices() {
        let links = MeetingLinkDetector.detect(notes: "https://meet.google.com/abc-defg-hij https://meet.google.com/abc-defg-hij https://zoom.us/j/123")
        #expect(links.count == 2)
    }
    @Test func dedupUsesIdentityAndOccurrenceNotTitle() {
        #expect(EventFiltering.deduplicated([event("a"), event("b")]).count == 2)
        #expect(EventFiltering.deduplicated([event("a", external: "uid"), event("b", external: "uid")]).count == 1)
        #expect(EventFiltering.deduplicated([event("a", external: "uid"), event("b", start: 86400, external: "uid")]).count == 2)
    }
    @Test func unselectedDuplicateCannotHideSelectedOccurrence() {
        let selected = event("z", external: "shared")
        let unselected = AppEvent(id: "a", calendarIdentifier: "other", calendarTitle: "Other", calendarColorHex: "#000000", title: "Review", startDate: selected.startDate, endDate: selected.endDate, isAllDay: false, externalIdentifier: "shared")
        #expect(EventFiltering.displayableEvents(from: [unselected, selected], selectedCalendarIDs: ["work"], includeAllDay: true).map(\.id) == ["z"])
    }
    @Test func declinedCancelledAndOptionalFilters() {
        let events = [event("accepted"), event("declined", declined: true), event("cancelled", cancelled: true), event("free", free: true), event("no-link", notes: nil)]
        #expect(EventFiltering.meetingCandidates(events, hideFree: true, linksOnly: true).map(\.id) == ["accepted"])
        #expect(EventFiltering.displayableEvents(from: events, selectedCalendarIDs: ["work"], includeAllDay: true).count == 3)
    }
    @Test func configurableUpcomingPriority() {
        let ongoing = event("now", start: -600)
        let next = event("next", start: 600)
        #expect(EventFiltering.nextTimedEvent(from: [ongoing, next], selectedCalendarIDs: ["work"], now: now, upcomingPriorityMinutes: 5)?.id == "now")
        #expect(EventFiltering.nextTimedEvent(from: [ongoing, next], selectedCalendarIDs: ["work"], now: now, upcomingPriorityMinutes: 15)?.id == "next")
    }
    @Test func remindersRespectPauseMuteOpenedSnoozeAndCancellation() {
        let e = event()
        func plan(pause: Date? = nil, muted: Set<String> = [], opened: Set<String> = [], snoozed: [String: Date] = [:]) -> [ReminderRequest] {
            ReminderPlan.requests(events: [e], now: now, leadMinutes: 5, pausedUntil: pause, muted: muted, opened: opened, snoozed: snoozed)
        }
        #expect(plan().first?.fireDate == now.addingTimeInterval(300))
        #expect(plan(pause: now.addingTimeInterval(400)).isEmpty)
        #expect(plan(muted: [e.occurrenceID]).isEmpty)
        #expect(plan(opened: [e.occurrenceID]).isEmpty)
        #expect(plan(snoozed: [e.occurrenceID: now.addingTimeInterval(60)]).first?.fireDate == now.addingTimeInterval(60))
        #expect(ReminderPlan.requests(events: [event(cancelled: true)], now: now, leadMinutes: 5, pausedUntil: nil, muted: [], opened: []).isEmpty)
        #expect(plan(snoozed: [e.occurrenceID: e.endDate]).isEmpty)
    }
    @Test func remindersCatchUpDueTriggersAndStopAfterStartGracePeriod() {
        let e = event()
        #expect(ReminderPlan.requests(events: [e], now: now.addingTimeInterval(301), leadMinutes: 5, pausedUntil: nil, muted: [], opened: []).first?.fireDate == now.addingTimeInterval(302))
        #expect(ReminderPlan.requests(events: [e], now: now.addingTimeInterval(661), leadMinutes: 5, pausedUntil: nil, muted: [], opened: []).isEmpty)
        #expect(ReminderPlan.requests(events: [e], now: now, leadMinutes: 0, pausedUntil: nil, muted: [], opened: []).first?.fireDate == e.startDate)
    }
}
