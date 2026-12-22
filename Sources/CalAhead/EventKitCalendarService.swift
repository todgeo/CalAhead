import AppKit
import EventKit
import Foundation
import CalAheadCore

@MainActor
protocol CalendarService {
    func currentAccessState() -> CalendarAccessState
    func requestFullAccess() async -> CalendarAccessState
    func calendars() async -> [CalendarInfo]
    func events(from: Date, to: Date, selectedCalendarIDs: Set<String>) async -> [AppEvent]
    func openCalendar(for event: AppEvent?)
    func openCalendarPrivacySettings()
}

@MainActor
final class EventKitCalendarService: CalendarService {
    typealias AccessCompletion = @Sendable (Bool, Error?) -> Void
    typealias AccessRequest = (@escaping AccessCompletion) -> Void

    private let authorizationStatus: () -> EKAuthorizationStatus
    private let requestAccess: AccessRequest?
    private let reader = CalendarReader()
    private var confirmedFullAccess = false

    init(authorizationStatus: @escaping () -> EKAuthorizationStatus = {
        EKEventStore.authorizationStatus(for: .event)
    }, requestAccess: AccessRequest? = nil) {
        self.authorizationStatus = authorizationStatus
        self.requestAccess = requestAccess
    }

    func currentAccessState() -> CalendarAccessState {
        switch authorizationStatus() {
        case .notDetermined:
            // An undecided status must not undo a successful completion in this
            // session. Explicit permission loss below always clears confirmation.
            return confirmedFullAccess ? .fullAccess : .notDetermined
        case .restricted:
            confirmedFullAccess = false
            return .restricted
        case .denied:
            confirmedFullAccess = false
            return .denied
        case .fullAccess:
            return .fullAccess
        case .writeOnly:
            confirmedFullAccess = false
            return .writeOnly
        case .authorized:
            return .fullAccess
        @unknown default:
            confirmedFullAccess = false
            return .failed("Calendar access is in an unknown state.")
        }
    }

    func requestFullAccess() async -> CalendarAccessState {
        do {
            let granted: Bool
            if let requestAccess {
                granted = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Bool, Error>) in
                    requestAccess { @Sendable granted, error in
                        if let error {
                            continuation.resume(throwing: error)
                        } else {
                            continuation.resume(returning: granted)
                        }
                    }
                }
            } else {
                granted = try await reader.requestFullAccess()
            }

            confirmedFullAccess = granted
            return granted ? .fullAccess : currentAccessState()
        } catch {
            confirmedFullAccess = false
            return .failed(error.localizedDescription)
        }
    }

    func calendars() async -> [CalendarInfo] { await reader.calendars() }
    func events(from: Date, to: Date, selectedCalendarIDs: Set<String>) async -> [AppEvent] {
        await reader.events(from: from, to: to, selectedCalendarIDs: selectedCalendarIDs)
    }

    func openCalendar(for event: AppEvent? = nil) {
        if let event {
            // Preserve the clicked occurrence instead of looking up a recurring series again.
            openCalendarShowingDate(event.startDate)
            return
        }

        openCalendarApp()
    }

    func openCalendarPrivacySettings() {
        if let privacyURL = URL(
            string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars"
        ), NSWorkspace.shared.open(privacyURL) {
            return
        }

        let settingsURL = URL(fileURLWithPath: "/System/Applications/System Settings.app")
        NSWorkspace.shared.openApplication(at: settingsURL, configuration: .init())
    }

    private func openCalendarShowingDate(_ date: Date) {
        let seconds = Int(date.timeIntervalSinceReferenceDate)

        if let url = URL(string: "calshow:\(seconds)"),
           NSWorkspace.shared.open(url) {
            return
        }

        openCalendarApp()
    }

    private func openCalendarApp() {
        let url = URL(fileURLWithPath: "/System/Applications/Calendar.app")
        NSWorkspace.shared.openApplication(at: url, configuration: .init())
    }

}

private actor CalendarReader {
    // Request access and read data using the same store, owned by this actor.
    // Creating it lazily avoids opening another store before the first grant.
    private lazy var store = EKEventStore()
    // Scanning invitation notes for links dominates load time on busy calendars.
    private var linkCache = MeetingLinkCache()

    func requestFullAccess() async throws -> Bool {
        let granted: Bool = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Bool, Error>) in
            store.requestFullAccessToEvents { @Sendable granted, error in
                // The callback runs on an EventKit queue. Only resume the
                // continuation; all store operations resume on this actor.
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: granted)
                }
            }
        }
        if granted { store.reset() }
        return granted
    }

    func calendars() -> [CalendarInfo] {
        store.calendars(for: .event)
            .map {
                CalendarInfo(
                    id: $0.calendarIdentifier,
                    title: $0.title,
                    colorHex: Self.hexColor(from: $0.cgColor),
                    sourceIdentifier: $0.source.sourceIdentifier,
                    sourceTitle: $0.source.title
                )
            }
            .sorted {
                if $0.sourceTitle == $1.sourceTitle {
                    return $0.title.localizedStandardCompare($1.title) == .orderedAscending
                }

                return $0.sourceTitle.localizedStandardCompare($1.sourceTitle) == .orderedAscending
            }
    }

    func events(
        from startDate: Date,
        to endDate: Date,
        selectedCalendarIDs: Set<String>
    ) -> [AppEvent] {
        guard !selectedCalendarIDs.isEmpty else {
            return []
        }

        let selectedCalendars = store.calendars(for: .event)
            .filter { selectedCalendarIDs.contains($0.calendarIdentifier) }

        guard !selectedCalendars.isEmpty else { return [] }

        let predicate = store.predicateForEvents(
            withStart: startDate,
            end: endDate,
            calendars: selectedCalendars
        )

        linkCache.beginPass()
        return store.events(matching: predicate)
            .map { mapEvent($0) }
    }

    private func mapEvent(_ event: EKEvent) -> AppEvent {
        let links = linkCache.links(url: event.url, location: event.location, notes: event.notes)
        return AppEvent(
            id: [
                event.eventIdentifier,
                event.calendarItemIdentifier,
                "\(event.startDate.timeIntervalSinceReferenceDate)"
            ]
            .compactMap { $0 }
            .joined(separator: "-"),
            eventIdentifier: event.eventIdentifier,
            calendarIdentifier: event.calendar.calendarIdentifier,
            calendarTitle: event.calendar.title,
            calendarColorHex: Self.hexColor(from: event.calendar.cgColor),
            title: event.title ?? "Untitled event",
            startDate: event.startDate,
            endDate: event.endDate,
            isAllDay: event.isAllDay,
            location: event.location,
            url: event.url,
            externalIdentifier: event.calendarItemExternalIdentifier,
            occurrenceDate: event.occurrenceDate,
            isDeclined: event.attendees?.first(where: { $0.isCurrentUser })?.participantStatus == .declined,
            isCancelled: event.status == .canceled,
            isFree: event.availability == .free,
            meetingLinks: links
        )
    }

    nonisolated private static func hexColor(from cgColor: CGColor) -> String {
        let fallback = "#8E8E93"
        guard let color = NSColor(cgColor: cgColor)?.usingColorSpace(.sRGB) else {
            return fallback
        }

        let red = Int(round(color.redComponent * 255))
        let green = Int(round(color.greenComponent * 255))
        let blue = Int(round(color.blueComponent * 255))
        return String(format: "#%02X%02X%02X", red, green, blue)
    }
}
