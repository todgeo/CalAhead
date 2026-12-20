import Testing
@testable import CalAheadCore

struct StatusItemSizingTests {
    @Test func crowdingConvergesToIconWithoutGrowingOnVisibility() {
        var sizing = StatusItemSizing()
        #expect(sizing.maximumLength == 280)
        let compacted = sizing.reduceForOcclusion(menuBarVisible: true)
        #expect(compacted)
        #expect(sizing.maximumLength == 180)
        let countdownOnly = sizing.reduceForOcclusion(menuBarVisible: true)
        #expect(countdownOnly)
        #expect(sizing.title("Family · 👨‍👩‍👧‍👦 · ends in 25m", preservingCountdown: true) == "ends in 25m")
        let iconOnly = sizing.reduceForOcclusion(menuBarVisible: true)
        #expect(iconOnly)
        #expect(sizing.title("Meeting · in 5m", preservingCountdown: true).isEmpty)
        let reducedPastIcon = sizing.reduceForOcclusion(menuBarVisible: true)
        #expect(!reducedPastIcon)
        #expect(sizing.presentation == .icon)
        sizing.reset()
        #expect(sizing.presentation == .full)
    }

    @Test func hiddenMenuBarDoesNotConsumeFallbacks() {
        var sizing = StatusItemSizing()
        let reduced = sizing.reduceForOcclusion(menuBarVisible: false)
        #expect(!reduced)
        #expect(sizing.presentation == .full)
    }

    @Test func notchBudgetRestrictsFullTitleWithoutMinimum56PointFloor() {
        let sizing = StatusItemSizing()
        #expect(sizing.lengthLimit(availableLength: 45) == 45)
        #expect(sizing.lengthLimit(availableLength: 4) == 24)
        #expect(sizing.lengthLimit(availableLength: 600) == 280)
        #expect(sizing.lengthLimit(availableLength: nil) == 280)
    }

    @Test func widthPreferenceAppliesEvenWithoutReliableWindowCoordinates() {
        var sizing = StatusItemSizing()
        #expect(sizing.lengthLimit(availableLength: nil, preferredWidth: .compact) == 160)
        #expect(sizing.lengthLimit(availableLength: nil, preferredWidth: .narrow) == 100)
        #expect(sizing.lengthLimit(availableLength: nil, preferredWidth: .standard) == 220)
        #expect(sizing.lengthLimit(availableLength: 70, preferredWidth: .compact) == 70)
        sizing.reduceForOcclusion(menuBarVisible: true)
        sizing.reset()
        #expect(sizing.lengthLimit(availableLength: nil, preferredWidth: .compact) == 160)
    }

    @Test func titleOnlyStyleDoesNotExtractAnEmbeddedSeparator() {
        var sizing = StatusItemSizing()
        sizing.reduceForOcclusion(menuBarVisible: true)
        sizing.reduceForOcclusion(menuBarVisible: true)
        #expect(sizing.title("Family · dinner", preservingCountdown: false) == "Family · dinner")
    }

    @Test func partiallyClippedButVisibleItemFitsToNotchBoundary() throws {
        // Observed on the local display: the 280pt button occupied 1043...1323,
        // crossing the notch's 1064pt boundary while occlusion remained visible.
        let available = try #require(StatusItemSizing.availableLength(itemRightEdge: 1323,
            areaMinX: 1064, areaMaxX: 1920))
        let limit = StatusItemSizing().lengthLimit(availableLength: available)
        #expect(limit == 251)
        #expect(1323 - limit >= 1064 + 8)
        #expect(StatusItemSizing.availableLength(itemRightEdge: 0, areaMinX: 1064, areaMaxX: 1920) == nil)
        #expect(StatusItemSizing.availableLength(itemRightEdge: 4000, areaMinX: 1064, areaMaxX: 1920) == nil)
    }

    @Test(arguments: [-1.0, 0, 0.5, 1, 5, 10, 16, 25, 100])
    func everyFittedTitleRespectsEvenTinyBudgets(width: Double) {
        let title = "👨‍👩‍👧‍👦 long meeting · tmrw in 23h 59m"
        let fitted = StatusTitleFitting.fit(title, preservingCountdown: true, maximumWidth: width) { Double($0.count) }
        #expect(Double(fitted.count) <= max(0, width))
    }

    @Test func countdownOnlyFitsWithoutSeparatorOrEllipsisWhenEventCannotFit() {
        let fitted = StatusTitleFitting.fit("Meeting · in 54m", preservingCountdown: true, maximumWidth: 6) { Double($0.count) }
        #expect(fitted == "in 54m")
    }
}
