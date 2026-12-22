import Foundation

public enum EventFiltering {
    public static func deduplicated(_ events: [AppEvent]) -> [AppEvent] {
        var seen = Set<String>()
        return events.filter { !$0.isCancelled && !$0.isDeclined }.sorted { $0.id < $1.id }.filter { event in
            // External series identity plus occurrence and exact timing: never title-only matching.
            let key = "\(event.occurrenceID)|\(event.startDate.timeIntervalSinceReferenceDate)|\(event.endDate.timeIntervalSinceReferenceDate)"
            return seen.insert(key).inserted
        }
    }

    public static func meetingCandidates(_ events: [AppEvent], hideFree: Bool, linksOnly: Bool) -> [AppEvent] {
        deduplicated(events).filter { (!hideFree || !$0.isFree) && (!linksOnly || !$0.meetingLinks.isEmpty) }
    }

    public static func selectedCalendars(
        from calendars: [CalendarInfo],
        selectedCalendarIDs: Set<String>
    ) -> [CalendarInfo] {
        return calendars.filter { selectedCalendarIDs.contains($0.id) }
    }

    public static func visibleEvents(
        from events: [AppEvent],
        selectedCalendarIDs: Set<String>,
        includeAllDay: Bool,
        now: Date
    ) -> [AppEvent] {
        deduplicated(events.filter { selectedCalendarIDs.contains($0.calendarIdentifier) })
            .filter { includeAllDay || !$0.isAllDay }
            .filter { $0.isUpcomingOrOngoing(at: now) }
            .sorted { lhs, rhs in
                if lhs.startDate == rhs.startDate {
                    return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
                }
                return lhs.startDate < rhs.startDate
            }
    }

    public static func displayableEvents(
        from events: [AppEvent],
        selectedCalendarIDs: Set<String>,
        includeAllDay: Bool
    ) -> [AppEvent] {
        deduplicated(events.filter { selectedCalendarIDs.contains($0.calendarIdentifier) })
            .filter { includeAllDay || !$0.isAllDay }
            .sorted { lhs, rhs in
                if lhs.startDate == rhs.startDate {
                    return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
                }
                return lhs.startDate < rhs.startDate
            }
    }

    /// Timed events that can feed the countdown, Now/Next and reminders, sorted by start.
    /// It does not depend on the clock, so it can be built once per load.
    public static func menuBarBase(
        from events: [AppEvent],
        calendarIDs: Set<String>,
        hideFree: Bool,
        linksOnly: Bool
    ) -> [AppEvent] {
        let inCalendars = events.filter { calendarIDs.contains($0.calendarIdentifier) }
        return meetingCandidates(inCalendars, hideFree: hideFree, linksOnly: linksOnly)
            .filter { !$0.isAllDay }
            .sorted { lhs, rhs in
                if lhs.startDate == rhs.startDate {
                    return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
                }
                return lhs.startDate < rhs.startDate
            }
    }

    /// Applies the clock to a `menuBarBase` list: events that haven't ended and touch the horizon.
    public static func menuBarCandidates(
        fromBase base: [AppEvent],
        now: Date,
        horizon: DateInterval
    ) -> [AppEvent] {
        base.filter {
            $0.isUpcomingOrOngoing(at: now) && $0.startDate < horizon.end && $0.endDate > horizon.start
        }
    }

    public static func nextTimedEvent(
        from events: [AppEvent],
        selectedCalendarIDs: Set<String>,
        now: Date,
        upcomingPriorityMinutes: Int = 15
    ) -> AppEvent? {
        let candidates = visibleEvents(
            from: events,
            selectedCalendarIDs: selectedCalendarIDs,
            includeAllDay: false,
            now: now
        )
        return nextTimedEvent(fromCandidates: candidates, now: now, upcomingPriorityMinutes: upcomingPriorityMinutes)
    }

    /// Picks the menu-bar event from candidates that are already filtered and sorted by start.
    public static func nextTimedEvent(
        fromCandidates candidates: [AppEvent],
        now: Date,
        upcomingPriorityMinutes: Int = 15
    ) -> AppEvent? {
        let upcoming = candidates.first { $0.startDate > now }
        if let upcoming, upcoming.startDate.timeIntervalSince(now) <= Double(upcomingPriorityMinutes * 60) {
            return upcoming
        }
        return candidates.filter { $0.isOngoing(at: now) }.max { $0.startDate < $1.startDate } ?? upcoming
    }

    public static func events(
        from events: [AppEvent],
        on day: Date,
        calendar: Calendar = .current
    ) -> [AppEvent] {
        guard let dayInterval = calendar.dateInterval(of: .day, for: day) else {
            return []
        }

        return sortedForAgenda(
            events.filter {
                $0.startDate < dayInterval.end && $0.endDate > dayInterval.start
            }
        )
    }

    public static func eventsByDay(
        from events: [AppEvent],
        calendar: Calendar = .current
    ) -> [Date: [AppEvent]] {
        var groupedEvents: [Date: [AppEvent]] = [:]

        for event in events where event.endDate > event.startDate {
            var day = calendar.startOfDay(for: event.startDate)

            while day < event.endDate {
                guard let dayInterval = calendar.dateInterval(of: .day, for: day) else {
                    break
                }

                if event.startDate < dayInterval.end && event.endDate > dayInterval.start {
                    groupedEvents[day, default: []].append(event)
                }

                guard dayInterval.end > day else {
                    break
                }
                day = dayInterval.end
            }
        }

        return groupedEvents.mapValues(sortedForAgenda)
    }

    private static func sortedForAgenda(_ events: [AppEvent]) -> [AppEvent] {
        events.sorted { lhs, rhs in
            if lhs.isAllDay != rhs.isAllDay {
                return lhs.isAllDay && !rhs.isAllDay
            }
            if lhs.startDate == rhs.startDate {
                return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
            }
            return lhs.startDate < rhs.startDate
        }
    }
}
