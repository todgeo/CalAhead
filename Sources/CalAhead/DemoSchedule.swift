import Foundation
import CalAheadCore

enum DemoSchedule {
    static func events(now: Date) -> [AppEvent] {
        [AppEvent(id: "demo-now", calendarIdentifier: "demo", calendarTitle: "Demo calendar", calendarColorHex: "#3478F6",
                  title: "Product review", startDate: now.addingTimeInterval(-1200), endDate: now.addingTimeInterval(900), isAllDay: false,
                  url: URL(string: "https://meet.google.com/abc-defg-hij")),
         AppEvent(id: "demo-next", calendarIdentifier: "demo", calendarTitle: "Demo calendar", calendarColorHex: "#34A879",
                  title: "Design check-in", startDate: now.addingTimeInterval(600), endDate: now.addingTimeInterval(2400), isAllDay: false,
                  url: URL(string: "https://example.zoom.us/j/123456789"))]
    }
}
