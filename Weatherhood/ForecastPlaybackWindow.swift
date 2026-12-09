import Foundation

struct ForecastPlaybackEvent: Identifiable, Hashable {
    enum Precipitation: String, Hashable {
        case rain, snow, mixed = "rain_snow"

        var label: String {
            switch self {
            case .rain: "비"
            case .snow: "눈"
            case .mixed: "눈비"
            }
        }
    }

    enum Sky: String, Hashable {
        case clear, partlyCloudy = "partly_cloudy", overcast = "cloudy"
    }

    enum Kind: Hashable {
        case begins(Precipitation), ends(Precipitation, sky: Sky?), changesTo(Precipitation)
        case sky(Sky)

        var label: String {
            switch self {
            case .begins(let type): "\(type.label) 시작"
            case .ends(let type, _): "\(type.label) 그침"
            case .changesTo(.snow): "눈으로 바뀜"
            case .changesTo(let type): "\(type.label)로 바뀜"
            case .sky(.clear): "맑아짐"
            case .sky(.partlyCloudy): "구름 많음"
            case .sky(.overcast): "흐려짐"
            }
        }
    }

    let instant: Date
    let kind: Kind
    var solarPhase: SolarPhase = .unknown
    var id: Self { self }
}

struct ForecastPlaybackWindow {
    struct Tick: Identifiable {
        let instant: Date
        let hour: Int
        let clock: String
        let beginsTomorrow: Bool
        var id: Date { instant }
    }

    struct TickLabel: Identifiable {
        let tick: Tick
        let x: Double
        let width: Double
        let showsDay: Bool
        var leading: Double { x - width / 2 }
        var trailing: Double { x + width / 2 }
        var id: Date { tick.id }
    }

    static let minutes = 24 * 60
    let start: Date
    let end: Date
    let midnight: Date
    let ticks: [Tick]
    let events: [ForecastPlaybackEvent]

    init(start: Date, regionID: String?, today: TodayWeather?, tomorrow: WeatherTimeline?) {
        let calendar = WeatherClock.calendar
        let start = calendar.dateInterval(of: .minute, for: start)!.start
        let end = start.addingTimeInterval(Double(Self.minutes * 60))
        self.start = start
        self.end = end
        let midnight = calendar.dateInterval(of: .day, for: start)!.end
        self.midnight = midnight
        let day = calendar.startOfDay(for: start)
        let interval: TimeInterval = 2 * 3600
        var tick = day.addingTimeInterval(ceil(start.timeIntervalSince(day) / interval) * interval)
        var axis: [Tick] = []
        while tick < end {
            axis.append(Tick(instant: tick, hour: calendar.component(.hour, from: tick),
                             clock: Self.clockLabel(tick), beginsTomorrow: tick == midnight))
            tick = tick.addingTimeInterval(interval)
        }
        ticks = axis

        var days: [String: any HourlyWeatherDay] = [:]
        let candidates: [(any HourlyWeatherDay)?] = [today, tomorrow]
        let first = WeatherClock.dateKey(start)
        let last = WeatherClock.dateKey(end)
        for case let day? in candidates where day.region.id == regionID && day.timezone == "Asia/Seoul" &&
            (day.date == first || day.date == last) {
            days[day.date] = day
        }

        var markers: [ForecastPlaybackEvent] = []
        func slot(at instant: Date) -> WeatherHour? {
            days[WeatherClock.dateKey(instant)]?.hour(at: WeatherClock.minute(instant))
        }
        var boundary = calendar.dateInterval(of: .hour, for: start)!.start
        if boundary < start { boundary = boundary.addingTimeInterval(3600) }
        while boundary <= end {
            let before = slot(at: boundary.addingTimeInterval(-3600))
            let after = slot(at: boundary)
            if let before, let after,
               let change = Self.change(from: before, to: after) {
                let key = WeatherClock.dateKey(boundary)
                let phase = days[key]?.solarPhase(regionID: regionID ?? "", selectedDate: key,
                                                  minute: WeatherClock.minute(boundary)) ?? .unknown
                markers.append(.init(instant: boundary, kind: change, solarPhase: phase))
            }
            boundary = boundary.addingTimeInterval(3600)
        }
        events = markers
    }

    private static func change(from before: WeatherHour, to after: WeatherHour) -> ForecastPlaybackEvent.Kind? {
        let old = WeatherEffectConfiguration.normalizedPrecipitation(before.precipitationType)
        let new = WeatherEffectConfiguration.normalizedPrecipitation(after.precipitationType)
        guard old != "null", new != "null" else { return nil }
        if old != new {
            if let next = ForecastPlaybackEvent.Precipitation(rawValue: new) {
                return old == "none" ? .begins(next) : .changesTo(next)
            }
            if let previous = ForecastPlaybackEvent.Precipitation(rawValue: old) {
                return .ends(previous, sky: after.sky.flatMap(ForecastPlaybackEvent.Sky.init(rawValue:)))
            }
        }
        guard new == "none", let oldSky = before.sky.flatMap(ForecastPlaybackEvent.Sky.init(rawValue:)),
              let newSky = after.sky.flatMap(ForecastPlaybackEvent.Sky.init(rawValue:)), oldSky != newSky else { return nil }
        return .sky(newSky)
    }

    func clamped(_ instant: Date) -> Date { min(end, max(start, instant)) }

    func fraction(at instant: Date) -> Double {
        clamped(instant).timeIntervalSince(start) / end.timeIntervalSince(start)
    }

    /// Positions clock labels on one line. The rail keeps drawing every two-hour mark.
    func tickLabels(width: Double, inset: Double, clockWidths: [Double], midnightWidth: Double) -> [TickLabel] {
        guard width > 0, ticks.count == clockWidths.count else { return [] }

        func label(_ index: Int, showsDay: Bool = false) -> TickLabel? {
            let textWidth = showsDay ? midnightWidth : clockWidths[index]
            guard textWidth > 0, textWidth <= width else { return nil }
            let tick = ticks[index]
            let position = inset + (width - 2 * inset) * fraction(at: tick.instant)
            let x = min(width - textWidth / 2, max(textWidth / 2, position))
            return TickLabel(tick: tick, x: x, width: textWidth, showsDay: showsDay)
        }
        func fits(_ a: TickLabel, _ b: TickLabel) -> Bool {
            a.trailing + 4 <= b.leading || b.trailing + 4 <= a.leading
        }

        var anchors: [TickLabel] = []
        let midnightIndex = ticks.firstIndex(where: \.beginsTomorrow)
        if let midnightIndex, let midnight = label(midnightIndex) { anchors.append(midnight) }
        if let first = ticks.indices.first, let firstLabel = label(first),
           anchors.allSatisfy({ fits($0, firstLabel) }) {
            anchors.append(firstLabel)
        }
        for hours in [2, 4, 6, 12, 24] {
            let others = ticks.indices.filter { ticks[$0].hour.isMultiple(of: hours) }
                .compactMap { label($0) }
                .filter { tick in anchors.allSatisfy { fits(tick, $0) } }
            var labels = (anchors + others).sorted { $0.tick.instant < $1.tick.instant }
            guard zip(labels, labels.dropFirst()).allSatisfy({ fits($0, $1) }) else { continue }
            if let midnightIndex,
               let index = labels.firstIndex(where: { $0.tick.beginsTomorrow }),
               let extended = label(midnightIndex, showsDay: true),
               labels.allSatisfy({ $0.id == extended.id || fits($0, extended) }) {
                labels[index] = extended
            }
            return labels
        }
        return anchors
    }

    func instant(at fraction: Double) -> Date {
        guard fraction.isFinite else { return start }
        let offset = (min(1, max(0, fraction)) * Double(Self.minutes)).rounded()
        return start.addingTimeInterval(offset * 60)
    }

    static func clockLabel(_ instant: Date) -> String {
        let minute = WeatherClock.minute(instant)
        return String(format: "%02d:%02d", minute / 60, minute % 60)
    }

    func label(_ instant: Date) -> String {
        let date = instant >= midnight ? "내일" : "오늘"
        return "\(date) \(Self.clockLabel(instant))"
    }
}
