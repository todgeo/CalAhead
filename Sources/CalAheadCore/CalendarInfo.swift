import Foundation

public struct CalendarInfo: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let colorHex: String
    public let sourceIdentifier: String
    public let sourceTitle: String

    public init(
        id: String,
        title: String,
        colorHex: String,
        sourceIdentifier: String = "unknown",
        sourceTitle: String = "Other"
    ) {
        self.id = id
        self.title = title
        self.colorHex = colorHex
        self.sourceIdentifier = sourceIdentifier
        self.sourceTitle = sourceTitle
    }
}
