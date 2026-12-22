import Foundation

public struct AppEvent: Identifiable, Hashable, Sendable {
    public let id: String
    public let eventIdentifier: String?
    public let calendarIdentifier: String
    public let calendarTitle: String
    public let calendarColorHex: String
    public let title: String
    public let startDate: Date
    public let endDate: Date
    public let isAllDay: Bool
    public let location: String?
    public let url: URL?
    public let externalIdentifier: String?
    public let occurrenceDate: Date
    public let isDeclined: Bool
    public let isCancelled: Bool
    public let isFree: Bool
    public let meetingLinks: [MeetingLink]
    public var occurrenceID: String { "\(externalIdentifier ?? id)|\(occurrenceDate.timeIntervalSinceReferenceDate)" }

    public init(
        id: String,
        eventIdentifier: String? = nil,
        calendarIdentifier: String,
        calendarTitle: String,
        calendarColorHex: String,
        title: String,
        startDate: Date,
        endDate: Date,
        isAllDay: Bool,
        location: String? = nil,
        url: URL? = nil,
        externalIdentifier: String? = nil,
        occurrenceDate: Date? = nil,
        isDeclined: Bool = false,
        isCancelled: Bool = false,
        isFree: Bool = false,
        notes: String? = nil,
        meetingLinks: [MeetingLink]? = nil
    ) {
        self.id = id
        self.eventIdentifier = eventIdentifier
        self.calendarIdentifier = calendarIdentifier
        self.calendarTitle = calendarTitle
        self.calendarColorHex = calendarColorHex
        self.title = title
        self.startDate = startDate
        self.endDate = endDate
        self.isAllDay = isAllDay
        self.location = location
        self.url = url
        self.externalIdentifier = externalIdentifier.flatMap { $0.isEmpty ? nil : $0 }
        self.occurrenceDate = occurrenceDate ?? startDate
        self.isDeclined = isDeclined
        self.isCancelled = isCancelled
        self.isFree = isFree
        // Callers that already scanned this text (see MeetingLinkCache) pass the links in.
        self.meetingLinks = meetingLinks ?? MeetingLinkDetector.detect(url: url, location: location, notes: notes)
    }
}

public extension AppEvent {
    func isOngoing(at date: Date) -> Bool {
        startDate <= date && date < endDate
    }

    func isUpcomingOrOngoing(at date: Date) -> Bool {
        endDate > date
    }
}
