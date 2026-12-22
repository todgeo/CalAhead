import Foundation

public enum CalendarCoverage {
    public static func upcomingRange(now: Date, calendar: Calendar = .autoupdatingCurrent) -> DateInterval {
        let today = calendar.startOfDay(for: now)
        return DateInterval(start: today, end: calendar.date(byAdding: .day, value: 365, to: today)!)
    }

    /// Fetch nearby appointments separately from the browsed month, even years away.
    public static func ranges(now: Date, displayedMonth: Date, calendar: Calendar = .autoupdatingCurrent) -> [DateInterval] {
        let monthStart = calendar.dateInterval(of: .month, for: displayedMonth)!.start
        let offset = (calendar.component(.weekday, from: monthStart) - calendar.firstWeekday + 7) % 7
        let gridStart = calendar.date(byAdding: .day, value: -offset, to: monthStart)!
        let upcoming = upcomingRange(now: now, calendar: calendar)
        let browsing = DateInterval(start: gridStart, end: calendar.date(byAdding: .day, value: 90, to: gridStart)!)
        if upcoming.intersects(browsing) {
            return [DateInterval(start: min(upcoming.start, browsing.start), end: max(upcoming.end, browsing.end))]
        }
        return [upcoming, browsing].sorted { $0.start < $1.start }
    }

    /// True when every needed range sits inside one already-fetched range.
    public static func covers(_ fetched: [DateInterval], _ needed: [DateInterval]) -> Bool {
        needed.allSatisfy { range in
            fetched.contains { $0.start <= range.start && $0.end >= range.end }
        }
    }

    /// The parts of the needed ranges that haven't been fetched yet.
    public static func missing(from fetched: [DateInterval], needed: [DateInterval]) -> [DateInterval] {
        needed.flatMap { range -> [DateInterval] in
            var gaps: [DateInterval] = []
            var cursor = range.start
            for known in merged(fetched) where known.end > range.start && known.start < range.end {
                if known.start > cursor {
                    gaps.append(DateInterval(start: cursor, end: known.start))
                }
                cursor = max(cursor, known.end)
            }
            if cursor < range.end {
                gaps.append(DateInterval(start: cursor, end: range.end))
            }
            return gaps
        }
    }

    /// Joins overlapping and touching ranges.
    public static func merged(_ ranges: [DateInterval]) -> [DateInterval] {
        ranges.sorted { $0.start < $1.start }.reduce(into: []) { result, range in
            if let last = result.last, range.start <= last.end {
                result[result.count - 1] = DateInterval(start: last.start, end: max(last.end, range.end))
            } else {
                result.append(range)
            }
        }
    }
}

/// Keeps per-meeting reminder state (muted, joined, alerted, snoozed) from growing forever.
public enum OccurrenceRetention {
    public static let defaultRetention: TimeInterval = 7 * 86400

    /// The original start that an occurrence ID ends with, or nil when the ID isn't in that format.
    public static func occurrenceDate(of id: String) -> Date? {
        guard let separator = id.lastIndex(of: "|") else { return nil }
        guard let seconds = Double(id[id.index(after: separator)...]) else { return nil }
        return Date(timeIntervalSinceReferenceDate: seconds)
    }

    /// Whether to keep an ID: it names a loaded event, it isn't old yet, or its date can't be read.
    public static func shouldKeep(_ id: String, current: Set<String>, now: Date,
                                  retention: TimeInterval = defaultRetention) -> Bool {
        if current.contains(id) {
            return true
        }
        guard let date = occurrenceDate(of: id) else { return true }
        return date >= now.addingTimeInterval(-retention)
    }

    public static func retained(_ ids: Set<String>, current: Set<String>, now: Date,
                                retention: TimeInterval = defaultRetention) -> Set<String> {
        ids.filter { shouldKeep($0, current: current, now: now, retention: retention) }
    }
}

public struct CalendarDaySummary: Equatable, Sendable {
    public let colors: [String]
    public let calendarCount: Int

    public init(events: [AppEvent]) {
        calendarCount = Set(events.map(\.calendarIdentifier)).count
        var seen = Set<String>()
        colors = Array(events.map(\.calendarColorHex).filter { seen.insert($0).inserted }.prefix(3))
    }
}
