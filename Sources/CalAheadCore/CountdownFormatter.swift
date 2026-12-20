import Foundation

public enum MenuBarTitleStyle: String, CaseIterable, Sendable {
    case eventAndCountdown
    case countdownOnly
    case eventOnly

    public var displayName: String {
        switch self {
        case .eventAndCountdown:
            "Event and countdown"
        case .countdownOnly:
            "Countdown only"
        case .eventOnly:
            "Event only"
        }
    }
}

public struct CountdownFormatter: Sendable {
    private let calendar: Calendar

    public init(calendar: Calendar = .autoupdatingCurrent) {
        self.calendar = calendar
    }

    public func statusTitle(
        for event: AppEvent?,
        now: Date = Date(),
        style: MenuBarTitleStyle = .eventAndCountdown,
        maxTitleCharacters: Int = 42,
        fallbackDateFormat: Date.FormatStyle = .dateTime.weekday(.abbreviated).day().month(.abbreviated)
    ) -> String {
        guard let event else {
            return now.formatted(fallbackDateFormat)
        }

        switch style {
        case .eventAndCountdown:
            return "\(trimmedTitle(event.title, maxLength: maxTitleCharacters)) · \(relativeText(for: event, now: now))"
        case .countdownOnly:
            return relativeText(for: event, now: now)
        case .eventOnly:
            return trimmedTitle(event.title, maxLength: maxTitleCharacters)
        }
    }

    public func relativeText(for event: AppEvent, now: Date = Date()) -> String {
        if event.isOngoing(at: now) {
            return "ends in \(durationText(from: now, to: event.endDate))"
        }

        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now),
           calendar.isDate(event.startDate, inSameDayAs: tomorrow) {
            let time = event.startDate.formatted(.dateTime.hour().minute())
            return "tmrw \(time)"
        }

        if !calendar.isDate(event.startDate, inSameDayAs: now) {
            let days = max(1, calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: event.startDate)).day ?? 1)
            if days < 7 {
                return "in \(days)d"
            }

            return event.startDate.formatted(.dateTime.month(.abbreviated).day())
        }

        return "in \(durationText(from: now, to: event.startDate))"
    }

    public func appointmentDateText(for date: Date, now: Date = Date()) -> String {
        let timeStyle = Date.FormatStyle(date: .omitted, time: .shortened,
                                        calendar: calendar, timeZone: calendar.timeZone)
        if calendar.isDate(date, inSameDayAs: now) { return date.formatted(timeStyle) }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)),
           calendar.isDate(date, inSameDayAs: tomorrow) {
            return "Tomorrow \(date.formatted(timeStyle))"
        }
        var style = timeStyle.month(.abbreviated).day()
        if !calendar.isDate(date, equalTo: now, toGranularity: .year) { style = style.year() }
        return date.formatted(style)
    }

    /// Next-meeting text for the popover: within the hour it leads with how long until it starts.
    public func upcomingSummaryText(for date: Date, now: Date = Date()) -> String {
        let seconds = date.timeIntervalSince(now)
        let clock = appointmentDateText(for: date, now: now)
        guard seconds > 0, seconds <= 3600 else { return clock }
        let minutes = max(1, Int(ceil(seconds / 60)))
        return "in \(minutes) min · \(clock)"
    }

    private func durationText(from start: Date, to end: Date) -> String {
        let seconds = max(0, Int(end.timeIntervalSince(start)))
        let minutes = max(1, Int(ceil(Double(seconds) / 60.0)))

        if minutes < 60 {
            return "\(minutes)m"
        }

        let hours = minutes / 60
        let remainingMinutes = minutes % 60

        if remainingMinutes == 0 {
            return "\(hours)h"
        }

        return "\(hours)h \(remainingMinutes)m"
    }

    private func trimmedTitle(_ title: String, maxLength: Int) -> String {
        let value = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallback = value.isEmpty ? "Untitled event" : value
        let limit = max(8, maxLength)

        guard fallback.count > limit else {
            return fallback
        }

        return "\(fallback.prefix(limit - 1))…"
    }
}
