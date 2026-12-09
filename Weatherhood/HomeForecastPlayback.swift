import Foundation

/// An absolute selection lets a manual seek cross midnight into tomorrow’s forecast.
struct HomeForecastPlayback {
    static let duration: TimeInterval = 24 * 3600

    private(set) var start: Date
    private(set) var selection: Date
    private(set) var followsNow = true
    var end: Date { start.addingTimeInterval(Self.duration) }

    init(now: Date = Date()) {
        let minute = Self.minuteStart(now)
        start = minute
        selection = minute
    }

    mutating func follow(now: Date) {
        self = Self(now: now)
    }

    /// Keep a future selection on return to Home, expire a past one, and use today's date labels.
    mutating func refreshWindow(now: Date) {
        let newStart = Self.minuteStart(now)
        if followsNow || selection < newStart || selection > newStart.addingTimeInterval(Self.duration) {
            follow(now: now)
        } else {
            start = newStart
        }
    }

    mutating func seek(to instant: Date) {
        followsNow = false
        selection = min(end, max(start, Self.minuteStart(instant)))
    }

    mutating func advanceHour() {
        seek(to: selection.addingTimeInterval(3600))
    }

    mutating func updateCurrentTime(_ now: Date) {
        if followsNow && Self.minuteStart(now) != start { follow(now: now) }
    }

    static func minuteStart(_ instant: Date) -> Date {
        Date(timeIntervalSince1970: floor(instant.timeIntervalSince1970 / 60) * 60)
    }
}
