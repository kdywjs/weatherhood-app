import Foundation

/// A location chosen by the user, independent of the current weather.
enum HomeBackground: String, CaseIterable, Identifiable {
    case planet
    case lampAlley, hanokLane, cornerShop
    case riverside, railwayStop, bookshop, seaside, bakery
    case bambooGrove, busStop, market, observatory, jejuLane
    case myeongdong, seongsu
    case florist, recordShop, laundromat, bathhouse, cinema, postOffice
    case potteryStudio, harborTackle, rangerLodge, seasideCafe, stationOffice, cycleWorkshop

    var id: String { rawValue }

    var title: String {
        switch self {
        case .planet: "픽셀 행성"
        case .lampAlley: "가로등 골목"
        case .hanokLane: "한옥 담장길"
        case .cornerShop: "동네 슈퍼 앞"
        case .riverside: "한강 산책로"
        case .railwayStop: "시골 간이역"
        case .bookshop: "골목 책방"
        case .seaside: "등대 선착장"
        case .bakery: "동네 빵집"
        case .bambooGrove: "대나무 숲길"
        case .busStop: "버스 정류장"
        case .market: "전통시장"
        case .observatory: "언덕 천문대"
        case .jejuLane: "제주 돌담길"
        case .myeongdong: "명동 쇼핑거리"
        case .seongsu: "성수 벽돌거리"
        case .florist: "연남 꽃집"
        case .recordShop: "홍대 레코드숍"
        case .laundromat: "동네 세탁소"
        case .bathhouse: "동네 목욕탕"
        case .cinema: "단관 극장"
        case .postOffice: "마을 우체국"
        case .potteryStudio: "이천 도예공방"
        case .harborTackle: "속초 낚시점"
        case .rangerLodge: "산길 안내소"
        case .seasideCafe: "바닷가 찻집"
        case .stationOffice: "역전 매표소"
        case .cycleWorkshop: "자전거 수리점"
        }
    }

    var thumbnail: String {
        self == .planet ? "MainPlanetDayClear" : streetArtwork + "Day"
    }

    private var streetArtwork: String {
        "Home" + rawValue.prefix(1).uppercased() + rawValue.dropFirst()
    }

    /// Shared sky artwork is clipped to each street's own painted skyline.
    func skyArtwork(for lighting: SkyLighting, sky: SkyPreviewLevel) -> String? {
        guard self != .planet else { return nil }
        let time = lighting == .night ? "Night" : "Day"
        switch sky {
        case .sunny: return "StreetSky" + time + "Clear"
        case .partlyCloudy: return "StreetSky" + time + "Clouds"
        case .overcast: return "StreetSky" + time + "Overcast"
        case .unknown: return nil
        }
    }

    func artwork(for lighting: SkyLighting, effects: WeatherEffectConfiguration, sunnySky: Bool) -> String {
        if self == .planet { return sunnySky ? thumbnail : effects.artwork(for: lighting) }
        return streetArtwork + (lighting == .night ? "Night" : "Day")
    }
}

/// Visual draft mapping. Does not classify visibility, hazards or snow accumulation.
struct WeatherEffectConfiguration: Equatable {
    var sky: SkyPreviewLevel = .unknown
    var solarPhase: SolarPhase = .unknown
    var precipitation = "none"
    var rain: RainPreviewLevel = .light
    var wind: WindPreviewLevel = .calm

    var backgroundAsset: String {
        let prefix = solarPhase == .night ? "PixelPlanetNight" : "PixelPlanetDay"
        switch precipitation {
        case "rain": return prefix + "Rain"
        case "snow": return prefix + "Snow"
        case "rain_snow": return prefix + "Mixed"
        default:
            switch sky {
            case .sunny: return prefix + "Clear"
            case .partlyCloudy: return prefix + "Clouds"
            case .overcast, .unknown: return prefix + "Overcast"
            }
        }
    }

    // Decorative stars, not an astronomical visibility prediction.
    var starCount: Int {
        guard solarPhase == .night, precipitation == "none" else { return 0 }
        switch sky {
        case .sunny: return 64
        case .partlyCloudy: return 22
        case .overcast, .unknown: return 0
        }
    }

    func artwork(for lighting: SkyLighting) -> String {
        var visual = self
        visual.solarPhase = lighting == .night ? .night : .day
        return visual.backgroundAsset
    }

    var rainFactor: CGFloat {
        switch precipitation {
        case "rain": 1
        case "rain_snow": 0.5
        default: 0
        }
    }
    var snowRate: CGFloat {
        switch precipitation {
        case "snow": 22
        case "rain_snow": 14
        default: 0
        }
    }
}

extension WeatherDeveloperValues {
    func effectConfiguration(sky: SkyPreviewLevel, rain: RainPreviewLevel, wind: WindPreviewLevel) -> WeatherEffectConfiguration {
        guard !slotMissing else { return WeatherEffectConfiguration() }
        var result = WeatherEffectConfiguration(sky: sky, precipitation: displayPrecipitation)
        if manualEffects {
            result.rain = rain
            result.wind = wind
        } else {
            func level(_ value: Double) -> RainPreviewLevel {
                if value < 3 { return .light }
                if value < 15 { return .moderate }
                if value < 30 { return .heavy }
                return .intense
            }
            // Never divide a daily total into an invented hourly rate.
            if abs(periodEnd.timeIntervalSince(periodStart) - 3600) < 1 {
                if amountKind == "exact" { result.rain = level(amount) }
                if amountKind == "range", upperUnbounded && lower >= 30 {
                    result.rain = .intense
                } else if amountKind == "range", !upperUnbounded, upper > lower {
                    let top = upperInclusive ? upper : upper.nextDown
                    if level(lower) == level(top) { result.rain = level(lower) }
                }
            }
            if !missing.contains("wind"), let speed = numbers["wind"] {
                result.wind = speed < 2 ? .calm : speed < 5 ? .light : speed < 9 ? .moderate : .strong
            }
        }
        return result
    }
}

enum RainPreviewLevel: String, CaseIterable, Identifiable {
    case none = "비 없음"
    case light = "약한 비 · 1mm/h"
    case moderate = "보통 비 · 7mm/h"
    case heavy = "강한 비 · 20mm/h"
    case intense = "매우 강한 비 · 35mm/h"
    var id: String { rawValue }
    /// Point size of a nearby streak. Distant rain uses the same profile at a smaller scale.
    var streakSize: CGSize {
        switch self {
        case .none: .zero
        case .light: CGSize(width: 2.6, height: 14)
        case .moderate: CGSize(width: 3.3, height: 19)
        case .heavy: CGSize(width: 4.2, height: 25)
        case .intense: CGSize(width: 5, height: 30)
        }
    }

    var density: CGFloat {
        switch self {
        case .none: 0
        case .light: 0.35
        case .moderate: 1
        case .heavy: 2
        case .intense: 3
        }
    }
}

enum WindPreviewLevel: String, CaseIterable, Identifiable {
    case calm = "잔잔함 · 1m/s"
    case light = "약한 바람 · 3m/s"
    case moderate = "제법 부는 바람 · 7m/s"
    case strong = "강한 바람 · 12m/s"
    var id: String { rawValue }
    var angle: CGFloat {
        switch self {
        case .calm: 0
        case .light: 0.12
        case .moderate: 0.30
        case .strong: 0.52
        }
    }
}


/// Six approved daytime compositions; presets are explicit design inspection, not API data.
enum WeatherDesignPreset: String, CaseIterable, Identifiable {
    case clear, partlyCloudy, overcast, rain, snow, mixed
    var id: String { rawValue }
    var title: String {
        switch self {
        case .clear: "맑음"
        case .partlyCloudy: "구름 많음"
        case .overcast: "흐림"
        case .rain: "비"
        case .snow: "눈"
        case .mixed: "비·눈 혼합"
        }
    }
    var sky: SkyPreviewLevel {
        switch self {
        case .clear: .sunny
        case .partlyCloudy: .partlyCloudy
        default: .overcast
        }
    }
    var precipitation: String {
        switch self {
        case .rain: "rain"
        case .snow: "snow"
        case .mixed: "rain_snow"
        default: "none"
        }
    }
    var values: WeatherDeveloperValues {
        var value = WeatherDeveloperValues()
        value.precipitation = precipitation
        value.amount = precipitation == "none" ? 0 : 7
        value.periodEnd = value.periodStart.addingTimeInterval(3600)
        value.numbers["wind"] = 3
        return value
    }
}

extension WeatherHour {
    var effects: WeatherEffectConfiguration {
        var values = WeatherDeveloperValues()
        values.precipitation = precipitationType ?? "null"
        values.numbers = [:]
        values.numbers["wind"] = windSpeedMps
        values.amountKind = "null"
        if let amount = precipitationAmount, amount.unit == "mm",
           let start = WeatherClock.instant(amount.periodStart),
           let end = WeatherClock.instant(amount.periodEnd), start < end {
            values.periodStart = start
            values.periodEnd = end
            if amount.kind == "exact", let value = amount.value, value >= 0, value.isFinite {
                values.amountKind = "exact"; values.amount = value
            } else if amount.kind == "range", let lower = amount.lowerBound, lower >= 0,
                      amount.upperBound == nil || amount.upperBound! > lower {
                values.amountKind = "range"
                values.lower = lower
                values.upper = amount.upperBound ?? 0
                values.upperUnbounded = amount.upperBound == nil
                values.lowerInclusive = amount.lowerInclusive ?? true
                values.upperInclusive = amount.upperInclusive ?? false
            }
        }
        return values.effectConfiguration(sky: SkyPreviewLevel(apiValue: sky), rain: .light, wind: .calm)
    }
}
extension SkyPreviewLevel {
    init(apiValue: String?) {
        switch apiValue {
        case "clear": self = .sunny
        case "partly_cloudy": self = .partlyCloudy
        case "cloudy": self = .overcast
        default: self = .unknown
        }
    }
}
extension WeatherEffectConfiguration {
    init(skyCode: String?, precipitationType: String?, solarPhase: SolarPhase = .unknown) {
        self.init(sky: SkyPreviewLevel(apiValue: skyCode), solarPhase: solarPhase,
                  precipitation: Self.normalizedPrecipitation(precipitationType))
    }

    static func normalizedPrecipitation(_ precipitation: String?) -> String {
        switch precipitation {
        case "rain", "shower", "drizzle": "rain"
        case "snow", "snow_flurries": "snow"
        case "rain_snow", "drizzle_snow_flurries": "rain_snow"
        case "none": "none"
        default: "null"
        }
    }

    var title: String {
        switch precipitation {
        case "rain": "비"
        case "snow": "눈"
        case "rain_snow": "비·눈 혼합"
        default: sky.rawValue
        }
    }
    var symbol: String {
        switch precipitation {
        case "rain": "cloud.rain"
        case "snow": "cloud.snow"
        case "rain_snow": "cloud.sleet"
        default:
            switch sky {
            case .sunny: solarPhase == .night ? "moon" : "sun.max"
            case .partlyCloudy: "cloud"
            case .overcast: "cloud.fill"
            case .unknown: "questionmark"
            }
        }
    }
}

extension WeeklyWeather.HalfDay {
    var effects: WeatherEffectConfiguration {
        WeatherEffectConfiguration(skyCode: sky, precipitationType: precipitationType)
    }
}

struct WeeklyPresentation {
    let effects: WeatherEffectConfiguration
    let summary: String?

    init(day: WeeklyWeather.Day?, fallback: WeatherEffectConfiguration?) {
        let morning = day?.morning?.effects
        let afternoon = day?.afternoon?.effects
        let periods = [("오전", morning), ("오후", afternoon)].compactMap { label, value in
            value.flatMap { $0.symbol == "questionmark" ? nil : (label, $0) }
        }
        let selected = periods.first { ["rain", "rain_snow", "snow"].contains($0.1.precipitation) } ?? periods.last
        effects = selected?.1 ?? fallback ?? WeatherEffectConfiguration()
        if let selected {
            let qualified = periods.count == 1 || morning?.title != afternoon?.title
            summary = "오늘 " + (qualified ? selected.0 + " " : "") + selected.1.title
        } else {
            summary = nil
        }
    }
}

enum StreetOutfit: String {
    case tee = "WearTee"
    case longSleeve = "WearLongSleeve"
    case jacket = "WearJacket"
    case puffer = "WearPuffer"

    init?(temperature: Double?) {
        guard let temperature, temperature.isFinite else { return nil }
        switch temperature {
        case ..<5: self = .puffer
        case ..<17: self = .jacket
        case ..<24: self = .longSleeve
        default: self = .tee
        }
    }
}
