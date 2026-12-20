import Foundation

public struct CalendarDateContext: Equatable, Sendable {
    public let selectedDate: Date
    public let displayedMonth: Date
    public let today: Date
    public let didChangeDay: Bool
}

public enum CalendarDateRollover {
    public static func updatedContext(
        selectedDate: Date,
        displayedMonth: Date,
        previousToday: Date,
        now: Date,
        calendar: Calendar = .current
    ) -> CalendarDateContext {
        let today = calendar.startOfDay(for: now)
        guard today != previousToday else {
            return CalendarDateContext(
                selectedDate: selectedDate,
                displayedMonth: displayedMonth,
                today: previousToday,
                didChangeDay: false
            )
        }

        let wasFollowingToday = selectedDate == previousToday
        let wasShowingCurrentMonth = calendar.isDate(
            displayedMonth,
            equalTo: previousToday,
            toGranularity: .month
        )

        return CalendarDateContext(
            selectedDate: wasFollowingToday ? today : selectedDate,
            displayedMonth: wasFollowingToday && wasShowingCurrentMonth ? today : displayedMonth,
            today: today,
            didChangeDay: true
        )
    }
}
