import Foundation

@main
enum ForecastPlaybackChecks {
    private static func instant(_ time: String) -> Date {
        WeatherClock.instant("2026-12-" + time + ":00+09:00")!
    }

    private static func slot(_ precipitation: String? = "none", sky: String = "clear") -> [String: Any] {
        ["sky": sky, "precipitationType": precipitation as Any? ?? NSNull()]
    }

    private static func day<T: Decodable>(_ type: T.Type, _ date: String, _ hours: [String: Any],
                                          sunrise: String? = nil, sunset: String? = nil,
                                          region: String = "A", zone: String = "Asia/Seoul") throws -> T {
        let json: [String: Any] = [
            "region": ["id": region, "name": "슈퍼 앞"], "date": "2026-12-" + date, "timezone": zone,
            "hourly": hours, "daily": ["sunriseAt": sunrise, "sunsetAt": sunset] as [String: String?], "current": [:]
        ]
        return try JSONDecoder().decode(type, from: JSONSerialization.data(withJSONObject: json))
    }

    static func main() throws {
        let anchor = instant("09T15:37")
        let today = try day(TodayWeather.self, "09", [
            "14:00": slot("snow"), "15:00": slot(), "16:00": slot("shower"), "17:00": slot("drizzle"),
            "18:00": slot("snow_flurries"), "19:00": slot("drizzle_snow_flurries"), "20:00": slot(sky: "cloudy"),
            "21:00": NSNull(), "22:00": slot("rain"), "23:00": slot("rain")
        ], sunrise: "2026-12-09T07:22:00+09:00", sunset: "2026-12-09T17:12:00+09:00")
        let tomorrow = try day(WeatherTimeline.self, "10", [
            "00:00": slot(), "01:00": slot(sky: "cloudy"), "02:00": slot(sky: "partly_cloudy"), "03:00": slot(),
            "04:00": slot(nil), "05:00": slot("rain"), "06:00": slot("unknown"), "07:00": slot(),
            "13:00": slot("rain"), "14:00": slot("none", sky: "partly_cloudy"), "15:00": slot("rain"), "16:00": slot()
        ], sunrise: "2026-12-10T07:00:00+09:00", sunset: "2026-12-10T17:13:00+09:00")
        let window = ForecastPlaybackWindow(start: anchor.addingTimeInterval(54), regionID: "A", today: today,
                                            tomorrow: tomorrow)
        precondition(window.start == anchor && window.end == instant("10T15:37") && window.midnight == instant("10T00:00"))
        precondition(window.clamped(anchor.addingTimeInterval(-10)) == anchor)
        precondition(window.clamped(window.end.addingTimeInterval(10)) == window.end)
        precondition(window.instant(at: .nan) == anchor && window.instant(at: 2) == window.end)
        for minute in 0...1440 {
            let value = anchor.addingTimeInterval(Double(minute * 60))
            precondition(window.instant(at: window.fraction(at: value)) == value)
        }
        precondition(window.label(window.midnight) == "내일 00:00" && window.label(anchor) == "오늘 15:37")
        let expected: [(String, ForecastPlaybackEvent.Kind)] = [
            ("09T16:00", .begins(.rain)), ("09T18:00", .changesTo(.snow)),
            ("09T19:00", .changesTo(.mixed)), ("09T20:00", .ends(.mixed, sky: .overcast)),
            ("10T00:00", .ends(.rain, sky: .clear)), ("10T01:00", .sky(.overcast)), ("10T02:00", .sky(.partlyCloudy)),
            ("10T03:00", .sky(.clear)), ("10T14:00", .ends(.rain, sky: .partlyCloudy)), ("10T15:00", .begins(.rain))
        ]
        precondition(window.events.count == expected.count)
        for (event, item) in zip(window.events, expected) {
            precondition(event.instant == instant(item.0) && event.kind == item.1, "\(event) vs \(item)")
        }
        precondition(window.events.first { $0.kind == .sky(.clear) }?.solarPhase == .night)
        let noSky = try day(WeatherTimeline.self, "10", ["00:00": ["precipitationType": "none"]])
        let endEvent = ForecastPlaybackWindow(start: anchor, regionID: "A", today: today, tomorrow: noSky)
            .events.first { $0.instant == window.midnight }
        precondition(endEvent?.kind == .ends(.rain, sky: nil))
        precondition(endEvent?.kind.label == "비 그침")
        precondition(window.events.first { $0.instant == window.midnight }?.solarPhase == .night)
        let wrong = try day(WeatherTimeline.self, "10", ["00:00": slot()], region: "B")
        let foreign = ForecastPlaybackWindow(start: anchor, regionID: "A", today: today, tomorrow: wrong)
        precondition(foreign.events.allSatisfy { $0.instant < window.midnight })

        let sameTime = try day(WeatherTimeline.self, "10", ["00:00": slot(), "01:00": slot("snow")],
                               sunrise: "2026-12-10T01:00:00+09:00", sunset: "2026-12-10T17:13:00+09:00")
        let collision = ForecastPlaybackWindow(start: anchor, regionID: "A", today: today, tomorrow: sameTime)
        precondition(collision.events.filter { $0.instant == instant("10T01:00") }.map(\.kind) == [.begins(.snow)])
        let solarOnly = try day(TodayWeather.self, "09", ["15:00": slot(), "16:00": slot()],
                                sunrise: "2026-12-09T07:22:00+09:00", sunset: "2026-12-09T16:00:00+09:00")
        precondition(ForecastPlaybackWindow(start: anchor, regionID: "A", today: solarOnly, tomorrow: nil).events.isEmpty)
        let wrongDay = try day(WeatherTimeline.self, "11", ["00:00": slot("rain")])
        precondition(ForecastPlaybackWindow(start: anchor, regionID: "A", today: nil, tomorrow: wrongDay).events.isEmpty)
        let wrongTZ = try day(WeatherTimeline.self, "10", ["00:00": slot()], zone: "UTC")
        precondition(ForecastPlaybackWindow(start: anchor, regionID: "A", today: today, tomorrow: wrongTZ).events == foreign.events)
        let futureOnly = ForecastPlaybackWindow(start: instant("09T23:57"), regionID: "A", today: nil, tomorrow: tomorrow)
        precondition(futureOnly.events.first?.instant == instant("10T01:00"))
        let exact = ForecastPlaybackWindow(start: instant("09T16:00"), regionID: "A", today: today, tomorrow: tomorrow)
        precondition(exact.events.first?.instant == exact.start && exact.events.last?.instant == exact.end)
        for (time, first, last) in [
            ("09T19:10", "20:00", "18:00"),
            ("09T18:00", "18:00", "16:00"),
            ("09T00:00", "00:00", "22:00"),
            ("09T00:02", "02:00", "00:00"),
            ("09T23:59", "00:00", "22:00")
        ] {
            let axis = ForecastPlaybackWindow(start: instant(time), regionID: nil, today: nil, tomorrow: nil)
            precondition(axis.ticks.count == 12 && axis.ticks.first?.clock == first && axis.ticks.last?.clock == last)
            precondition(Set(axis.ticks.map(\.clock)).count == 12)
            for tick in axis.ticks {
                precondition(tick.hour.isMultiple(of: 2) && WeatherClock.minute(tick.instant) % 60 == 0)
                precondition(tick.beginsTomorrow == (tick.instant == axis.midnight))
                precondition(tick.instant >= axis.start && tick.instant < axis.end)
            }
            let elapsed = axis.ticks.first!.instant.timeIntervalSince(axis.start)
            precondition(axis.fraction(at: axis.ticks.first!.instant) == elapsed / 86400)
            if time == "09T19:10" { precondition(elapsed == 50 * 60) }
            if time == "09T19:10" { precondition(axis.ticks.prefix(2).map(\.clock) == ["20:00", "22:00"]) }
            // A narrow phone, panel padding, and the largest accessibility font must
            // all produce a single line without dropping or moving the physical ticks.
            for width in [278.0, 304, 320, 343, 359, 375, 402, 768, 1100] {
                for glyphWidth in [24.0, 33, 42, 60, 90, 128] {
                    let widths = axis.ticks.map { $0.hour < 10 ? glyphWidth : glyphWidth + 1 }
                    let labels = axis.tickLabels(width: width, inset: 32, clockWidths: widths,
                                                 midnightWidth: glyphWidth * 1.85)
                    precondition(!labels.isEmpty)
                    if let midnight = axis.ticks.first(where: \.beginsTomorrow) {
                        precondition(labels.contains { $0.id == midnight.id })
                    }
                    if width >= 768 || !axis.ticks.contains(where: \.beginsTomorrow) {
                        precondition(labels.first?.tick.clock == first || glyphWidth > 90)
                    }
                    if time == "09T19:10", width <= 375, glyphWidth >= 90 {
                        precondition(labels.first?.tick.clock == "00:00")
                    }
                    precondition(Set(labels.map(\.id)).isSubset(of: Set(axis.ticks.map(\.id))))
                    precondition(labels.allSatisfy { $0.leading >= 0 && $0.trailing <= width })
                    precondition(zip(labels, labels.dropFirst()).allSatisfy { $0.trailing + 4 <= $1.leading })
                    precondition(labels.allSatisfy { !$0.showsDay || $0.tick.beginsTomorrow })
                    if width >= 768 && glyphWidth <= 33 { precondition(labels.count == 12) }
                    if width <= 375 && glyphWidth >= 42 { precondition(labels.count < 12) }
                    if width == 1100 && glyphWidth == 24 {
                        precondition(labels.filter(\.showsDay).count == axis.ticks.filter(\.beginsTomorrow).count)
                    }
                }
            }
            precondition(axis.tickLabels(width: 8, inset: 1, clockWidths: Array(repeating: 30, count: 12),
                                         midnightWidth: 48).isEmpty)
        }
        print("PASS: rolling 24h, all 1,441 selectable minutes, midnight, gaps, solar-only and coincident changes, aliases, bounds and region/date isolation")
    }
}
