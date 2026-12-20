import Foundation

public struct ReminderRequest: Equatable, Sendable, Identifiable {
    public let event: AppEvent
    public let fireDate: Date
    public let plannedFireDate: Date
    public var id: String { event.occurrenceID }
}

public enum ReminderPlan {
    public static func requests(events: [AppEvent], now: Date, leadMinutes: Int,
                                pausedUntil: Date?, muted: Set<String>, opened: Set<String>,
                                snoozed: [String: Date] = [:]) -> [ReminderRequest] {
        var seen = Set<String>()
        return EventFiltering.deduplicated(events).compactMap { event in
            guard !event.isAllDay, !event.meetingLinks.isEmpty, event.endDate > now,
                  !muted.contains(event.occurrenceID), !opened.contains(event.occurrenceID) else { return nil }
            let fire = snoozed[event.occurrenceID] ?? event.startDate.addingTimeInterval(-Double(leadMinutes * 60))
            guard fire < event.endDate, pausedUntil.map({ fire >= $0 }) ?? true else { return nil }
            // Recover an undelivered due alert after refresh/relaunch/wake.
            // Ordinary catch-up ends one minute after the meeting starts;
            // an explicit snooze can still fire during the meeting.
            guard fire > now || snoozed[event.occurrenceID] != nil || now <= event.startDate.addingTimeInterval(60) else { return nil }
            let delivery = fire > now ? fire : now.addingTimeInterval(1)
            guard delivery < event.endDate else { return nil }
            return ReminderRequest(event: event, fireDate: delivery, plannedFireDate: fire)
        }.sorted { $0.fireDate < $1.fireDate }.filter { seen.insert($0.id).inserted }
    }
}
