import Foundation

public enum StatusTitleFitting {
    public static func fit(_ title: String, preservingCountdown: Bool, maximumWidth: Double,
                           measure: (String) -> Double) -> String {
        guard maximumWidth > 0 else { return "" }
        guard measure(title) > maximumWidth else { return title }
        let separator = preservingCountdown ? title.range(of: " · ", options: .backwards) : nil
        let eventTitle = separator.map { String(title[..<$0.lowerBound]) } ?? title
        let countdown = separator.map { String(title[$0.upperBound...]) }
        let suffix = countdown.map { " · \($0)" } ?? ""
        var prefix = eventTitle
        while !prefix.isEmpty {
            prefix.removeLast()
            let candidate = prefix + "…" + suffix
            if measure(candidate) <= maximumWidth { return candidate }
        }
        if let countdown, measure(countdown) <= maximumWidth { return countdown }
        return measure("…") <= maximumWidth ? "…" : ""
    }
}
