import Foundation

public struct AppEvent: Identifiable, Hashable, Sendable {
    public let id: String
    public let eventIdentifier: String?
    /// Identifies the event in Apple Calendar, so it can be shown there.
    public let calendarItemIdentifier: String?
    public let isRecurring: Bool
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
        calendarItemIdentifier: String? = nil,
        isRecurring: Bool = false,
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
        self.calendarItemIdentifier = calendarItemIdentifier
        self.isRecurring = isRecurring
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

    /// The event's own web page, unless Join already opens the same meeting.
    /// Invitations are untrusted, so only plain HTTPS links without embedded credentials are offered.
    var webLink: URL? {
        guard let url, url.scheme?.lowercased() == "https", url.host?.isEmpty == false else { return nil }
        guard url.user == nil, url.password == nil else { return nil }
        let isMeetingLink = meetingLinks.contains { link in
            link.url.host?.lowercased() == url.host?.lowercased() && link.url.path == url.path
        }
        return isMeetingLink ? nil : url
    }

    /// Apple Calendar's own link for showing one event. Recurring events name the clicked occurrence.
    var appleCalendarURL: URL? {
        guard let calendarItemIdentifier, !calendarItemIdentifier.isEmpty else { return nil }
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove("/")
        guard let identifier = calendarItemIdentifier.addingPercentEncoding(withAllowedCharacters: allowed) else { return nil }
        var occurrence = ""
        if isRecurring {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.calendar = Calendar(identifier: .gregorian)
            // All-day events are stored by date, so only timed ones convert to UTC.
            formatter.timeZone = isAllDay ? .autoupdatingCurrent : TimeZone(identifier: "UTC")
            formatter.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
            occurrence = "/" + formatter.string(from: startDate)
        }
        return URL(string: "ical://ekevent\(occurrence)/\(identifier)?method=show&options=more")
    }
}
