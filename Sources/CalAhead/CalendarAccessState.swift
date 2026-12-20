import Foundation

enum CalendarAccessState: Equatable {
    case unknown
    case notDetermined
    case requesting
    case fullAccess
    case denied
    case restricted
    case writeOnly
    case failed(String)

    var canReadEvents: Bool {
        self == .fullAccess
    }

    var message: String {
        switch self {
        case .unknown, .notDetermined, .requesting, .fullAccess:
            ""
        case .denied:
            "Calendar access is denied. Enable it in System Settings to show events."
        case .restricted:
            "Calendar access is restricted by Screen Time or a device profile. Ask this Mac’s administrator to allow it."
        case .writeOnly:
            "Add-only access can’t read events. Allow full Calendar access to show your meetings. CalAhead never edits your calendars."
        case .failed(let message):
            message
        }
    }
}
