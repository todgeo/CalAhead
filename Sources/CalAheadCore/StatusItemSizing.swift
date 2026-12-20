import Foundation

public enum MenuBarWidth: String, CaseIterable, Sendable {
    case narrow, compact, standard, wide

    public var maximumLength: Double {
        switch self {
        case .narrow: 100
        case .compact: 160
        case .standard: 220
        case .wide: 280
        }
    }

    /// The most title characters each width shows; the width choice is the one title-length setting.
    public var maxTitleCharacters: Int {
        switch self {
        case .narrow: 16
        case .compact: 28
        case .standard: 36
        case .wide: 44
        }
    }

    public var displayName: String {
        switch self {
        case .narrow: "Narrow"
        case .compact: "Compact"
        case .standard: "Medium"
        case .wide: "Wide"
        }
    }
}

/// A bounded fallback sequence. Becoming visible keeps the successful size;
/// only a change in the surrounding menu-bar layout starts a larger attempt.
public struct StatusItemSizing {
    public enum Presentation: Int {
        case full, compact, countdown, icon
    }

    public private(set) var presentation: Presentation = .full

    public init() {}

    public var maximumLength: Double {
        switch presentation {
        case .full: 280
        case .compact: 180
        case .countdown: 100
        case .icon: 24
        }
    }

    @discardableResult
    public mutating func reduceForOcclusion(menuBarVisible: Bool) -> Bool {
        guard menuBarVisible, let next = Presentation(rawValue: presentation.rawValue + 1) else { return false }
        presentation = next
        return true
    }

    public mutating func reset() { presentation = .full }

    public func title(_ title: String, preservingCountdown: Bool) -> String {
        if presentation == .icon { return "" }
        if presentation == .countdown, preservingCountdown,
           let separator = title.range(of: " · ", options: .backwards) {
            return String(title[separator.upperBound...])
        }
        return title
    }

    public func lengthLimit(availableLength: Double?, preferredWidth: MenuBarWidth = .wide) -> Double {
        let maximum = min(maximumLength, preferredWidth.maximumLength)
        guard let availableLength, availableLength.isFinite else { return maximum }
        return min(maximum, max(24, availableLength))
    }

    public static func availableLength(itemRightEdge: Double, areaMinX: Double, areaMaxX: Double) -> Double? {
        guard itemRightEdge > areaMinX, itemRightEdge <= areaMaxX + 1 else { return nil }
        return itemRightEdge - areaMinX - 8
    }
}
