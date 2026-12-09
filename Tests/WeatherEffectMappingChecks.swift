import Foundation

@main
struct WeatherEffectMappingChecks {
    static func main() {
        checkRainStreaks()
        checkStreetSkies()
        precondition(StreetOutfit(temperature: nil) == nil)
        for (temperature, outfit): (Double, StreetOutfit) in [(4.9,.puffer),(5,.jacket),(17,.longSleeve),(24,.tee)] {
            precondition(StreetOutfit(temperature: temperature) == outfit)
        }
        let places = HomeBackground.allCases.filter { $0 != .planet }
        let placeNightArt = places.map { $0.artwork(for: .night, effects: .init(), sunnySky: false) }
        precondition(!places.isEmpty && Set(placeNightArt).count == places.count)
        for (place, night) in zip(places, placeNightArt) {
            precondition(place.artwork(for: .daylight, effects: .init(), sunnySky: true) == place.thumbnail)
            precondition(place.thumbnail != night)
        }
        let clear = WeeklyWeather.HalfDay(forecastAt: nil, sky: "clear", precipitationType: "none")
        let shower = WeeklyWeather.HalfDay(forecastAt: nil, sky: nil, precipitationType: "shower")
        let day = WeeklyWeather.Day(date: "2026-11-29", temperatureMinC: 0, temperatureMaxC: 8,
                                    morning: clear, afternoon: shower)
        let summary = WeeklyPresentation(day: day, fallback: nil)
        precondition(summary.summary == "오늘 오후 비" && summary.effects.symbol == "cloud.rain")
        precondition(WeeklyPresentation(day: nil, fallback: clear.effects).summary == nil)
        var values = WeatherDeveloperValues()
        values.periodEnd = values.periodStart.addingTimeInterval(3600)
        func config() -> WeatherEffectConfiguration {
            values.effectConfiguration(sky: .overcast, rain: .intense, wind: .strong)
        }
        for (amount, expected) in [(0.0, RainPreviewLevel.light), (2.99, .light), (3, .moderate), (15, .heavy), (30, .intense)] {
            values.amount = amount
            precondition(config().rain == expected)
        }
        values.amountKind = "range"; values.lower = 3; values.upper = 15
        values.upperInclusive = false
        precondition(config().rain == .moderate)
        values.upperInclusive = true
        precondition(config().rain == .light)
        values.lower = 30; values.upperUnbounded = true
        precondition(config().rain == .intense)
        values.amountKind = "exact"; values.amount = 35
        values.periodEnd = values.periodStart.addingTimeInterval(86400)
        precondition(config().rain == .light)
        values.periodEnd = values.periodStart.addingTimeInterval(3600)
        values.amountKind = "null"
        precondition(config().rain == .light)
        for (raw, display) in [("rain", "rain"), ("shower", "rain"), ("drizzle", "rain"), ("snow", "snow"),
                               ("snow_flurries", "snow"), ("rain_snow", "rain_snow"), ("drizzle_snow_flurries", "rain_snow"),
                               ("none", "none"), ("null", "null"), ("unrecognized", "null")] {
            values.precipitation = raw
            precondition(config().precipitation == display)
            precondition(values.precipitation == raw)
        }
        for kind in ["none", "null", "snow"] {
            values.precipitation = kind
            precondition(config().rainFactor == 0)
        }
        values.precipitation = "snow"
        let snow = config().snowRate
        values.amountKind = "exact"; values.amount = 100
        precondition(config().snowRate == snow && snow > 0)
        values.precipitation = "rain_snow"
        precondition(config().rainFactor > 0 && config().snowRate > 0)
        for (speed, expected) in [(0.0, WindPreviewLevel.calm), (2, .light), (5, .moderate), (9, .strong)] {
            values.numbers["wind"] = speed
            precondition(config().wind == expected)
        }
        values.missing.insert("wind")
        precondition(config().wind == .calm)
        let baseline = config()
        values.numbers["humidity"] = 100
        values.numbers["temperature"] = -20
        values.numbers["probability"] = 100
        values.grades["hourlyPM10"] = "very_bad"
        values.grades["currentPM25"] = "very_bad"
        values.useCurrentAir = true
        values.hour = 23
        precondition(config() == baseline, "No fog, haze, temperature tint or fixed-hour night effect")
        values.manualEffects = true
        precondition(config().rain == .intense && config().wind == .strong)
        values.slotMissing = true
        precondition(config() == WeatherEffectConfiguration())
        precondition(values.display("humidity", unit: "%", hourly: true) == "정보 없음")
        for sky in SkyPreviewLevel.allCases {
            for phase in [SolarPhase.day, .night, .unknown] {
                let dry = WeatherEffectConfiguration(sky: sky, solarPhase: phase)
                for precipitation in ["rain", "snow", "rain_snow", "null"] {
                    let wet = WeatherEffectConfiguration(sky: sky, solarPhase: phase, precipitation: precipitation)
                    let suffix = ["rain": "Rain", "snow": "Snow", "rain_snow": "Mixed"][precipitation]
                    if let suffix {
                        precondition(wet.backgroundAsset == (phase == .night ? "PixelPlanetNight" : "PixelPlanetDay") + suffix)
                    } else { precondition(wet.backgroundAsset == dry.backgroundAsset) }
                    precondition(wet.starCount == 0, "No stars in precipitation or unknown precipitation")
                }
                if phase != .night || sky == .unknown || sky == .overcast {
                    precondition(dry.starCount == 0)
                }
                if phase == .night && sky == .sunny { precondition(dry.starCount == 64) }
                if phase == .night && sky == .partlyCloudy { precondition(dry.starCount == 22) }
            }
        }
        precondition(WeatherEffectConfiguration(sky: .sunny, solarPhase: .day).backgroundAsset == "PixelPlanetDayClear")
        precondition(WeatherEffectConfiguration(sky: .overcast, solarPhase: .night).backgroundAsset == "PixelPlanetNightOvercast")
        print("PASS: twelve pixel backgrounds; stars limited to known dry clear/partly cloudy nights")
        print("PASS: precipitation grouping, boundaries, ranges, periods, missing data, manual override and excluded effects")
    }

    private static func checkStreetSkies() {
        let expected = [("clear", "Clear"), ("partly_cloudy", "Clouds"), ("cloudy", "Overcast")]
        for light in [SkyLighting.daylight, .morning, .sunset, .night] {
            let time = light == .night ? "Night" : "Day"
            for (sky, suffix) in expected {
                for precipitation in ["none", "rain", "snow", "rain_snow"] {
                    let effects = WeatherEffectConfiguration(skyCode: sky, precipitationType: precipitation)
                    let art = HomeBackground.seongsu.skyArtwork(for: light, sky: effects.sky)
                    precondition(art == "StreetSky" + time + suffix)
                    precondition(HomeBackground.planet.skyArtwork(for: light, sky: effects.sky) == nil)
                }
            }
            for code in [nil, "unrecognized"] as [String?] {
                let effects = WeatherEffectConfiguration(skyCode: code, precipitationType: "rain")
                precondition(HomeBackground.seongsu.skyArtwork(for: light, sky: effects.sky) == nil)
            }
        }
        print("PASS: street skies follow hourly sky at all four light levels, independently of precipitation; unknown retains the source plate")
    }

    private static func checkRainStreaks() {
        let start = "2026-12-09T10:00:00+09:00"
        let end = "2026-12-09T11:00:00+09:00"
        func rendering(_ amount: WeatherAmount?, type: String? = "rain") -> WeatherEffectConfiguration {
            WeatherHour(temperatureC: 13, feelsLikeC: nil, sky: "cloudy", precipitationType: type,
                        precipitationAmount: amount, lightningExpected: nil, windSpeedMps: 2,
                        humidityPercent: nil, precipitationProbabilityPercent: nil, airQuality: nil).effects
        }
        let profiles: [RainPreviewLevel] = [1.0, 7, 20, 35].map { mm in
            let amount = WeatherAmount(kind: "exact", value: mm, lowerBound: nil, upperBound: nil,
                                       lowerInclusive: nil, upperInclusive: nil, unit: "mm", periodStart: start, periodEnd: end)
            let weather = rendering(amount)
            precondition(weather.rainFactor == 1)
            return weather.rain
        }
        precondition(profiles == [.light, .moderate, .heavy, .intense])
        for (weaker, stronger) in zip(profiles, profiles.dropFirst()) {
            precondition(weaker.streakSize.width < stronger.streakSize.width)
            precondition(weaker.streakSize.height < stronger.streakSize.height && weaker.density < stronger.density)
        }
        precondition(RainPreviewLevel.none.streakSize == .zero && RainPreviewLevel.none.density == 0)
        let ambiguous = WeatherAmount(kind: "range", value: nil, lowerBound: 1, upperBound: 25,
                                      lowerInclusive: true, upperInclusive: false, unit: "mm", periodStart: start, periodEnd: end)
        for amount in [nil, ambiguous] {
            precondition(rendering(amount).rain == .light && rendering(amount).rainFactor == 1)
            precondition(rendering(amount, type: "none").rainFactor == 0 && rendering(amount, type: nil).rainFactor == 0)
        }
    }
}
