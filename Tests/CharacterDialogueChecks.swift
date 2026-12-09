import Foundation

@main
struct CharacterDialogueChecks {
    private static let now = WeatherClock.instant("2026-12-01T15:30:00+09:00")!
    private static let everyday = Set(CharacterDialogue.everyday)

    static func main() throws {
        let resourceDirectory = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Weatherhood/Dialogue")
        let library = DialogueLibrary(directory: resourceDirectory)

        checkCatalogue(library)
        try checkForecast()
        try checkWeatherTopics()
        checkConversations(library)
        print("PASS: 10 topics and 1,000 unique lines, forecast and missing data, compound weather, deck cycles and 3:1 cadence")
    }

    private static func fixture(
        _ hours: [String: Any], current: [String: Any] = [:], timezone: String = "Asia/Seoul"
    ) throws -> TodayWeather {
        let object: [String: Any] = [
            "region": ["id": "A", "name": "검사 지역"], "date": "2026-12-01", "timezone": timezone,
            "current": current, "daily": [:], "hourly": hours
        ]
        return try JSONDecoder().decode(TodayWeather.self, from: JSONSerialization.data(withJSONObject: object))
    }

    private static func slot(_ precipitation: Any, sky: String = "cloudy") -> [String: Any] {
        ["precipitationType": precipitation, "sky": sky]
    }

    private static func checkCatalogue(_ library: DialogueLibrary) {
        let expectedTopics: Set<DialogueTopic> = [.clear, .partlyCloudy, .overcast, .rain, .snow,
                                                   .mixed, .hot, .cold, .wind, .dust]
        precondition(Set(DialogueTopic.allCases) == expectedTopics)
        var seen = Set<String>()
        for topic in DialogueTopic.allCases {
            let lines = library.lines[topic] ?? []
            precondition(lines.count == 100, "Expected 100 lines for \(topic)")
            for line in lines {
                precondition(!line.isEmpty && line == line.trimmingCharacters(in: .whitespacesAndNewlines))
                precondition(seen.insert(line).inserted, "Duplicate line in \(topic): \(line)")
            }
        }
        precondition(seen.count == 1_000 && seen.isDisjoint(with: everyday))
        precondition(everyday.count == CharacterDialogue.everyday.count)
    }

    private static func checkForecast() throws {
        func read(_ day: TodayWeather?, region: String? = "A", time: Date = now) -> CharacterDialogue.Conditions {
            CharacterDialogue.conditions(today: day, regionID: region, now: time)
        }
        func isEmpty(_ result: CharacterDialogue.Conditions) -> Bool {
            result.topics.isEmpty && result.forecast == nil
        }

        let rain = try fixture(["15:00": slot("none"), "16:00": slot("none"), "17:00": slot("shower"),
                                "18:00": slot("snow")])
        precondition(read(rain).forecast == "오후 5시쯤 비가 올 것 같아.")
        precondition(read(rain).topics == [.overcast])
        precondition(isEmpty(read(nil)) && isEmpty(read(rain, region: nil)) && isEmpty(read(rain, region: "B")))
        precondition(isEmpty(read(rain, time: now.addingTimeInterval(86_400))))
        let wrongZone = try fixture(["15:00": slot("rain")], timezone: "UTC")
        precondition(isEmpty(read(wrongZone)))

        let gap = try fixture(["15:00": slot("none"), "16:00": NSNull(), "17:00": slot("rain")])
        precondition(read(gap).topics == [.overcast] && read(gap).forecast == nil)
        let nullPrecipitation = try fixture(["15:00": slot(NSNull()), "16:00": slot("rain")])
        let futureOnly = try fixture(["16:00": slot("rain")])
        precondition(isEmpty(read(nullPrecipitation)) && isEmpty(read(futureOnly)))
        let unrecognised = try fixture(["15:00": slot("future_code"), "16:00": slot("snow")])
        precondition(isEmpty(read(unrecognised)))
        let unknownNext = try fixture(["15:00": slot("rain"), "16:00": slot("unknown"), "17:00": slot("snow")])
        precondition(read(unknownNext).topics == [.rain] && read(unknownNext).forecast == nil)

        let stop = try fixture(["15:00": slot("snow_flurries"), "16:00": slot("none")])
        precondition(read(stop).topics == [.snow] && read(stop).forecast == "눈은 오후 4시쯤 그칠 것 같아.")
        let skyChange = try fixture(["15:00": slot("none", sky: "partly_cloudy"), "16:00": slot("none", sky: "clear")])
        precondition(read(skyChange).forecast == "오후 4시쯤 맑아질 것 같아.")
        let late = try fixture(["23:00": slot("rain")])
        let night = read(late, time: WeatherClock.instant("2026-12-01T23:30:00+09:00")!)
        precondition(night.topics == [.rain] && night.forecast == nil)
        let past = try fixture(["14:00": slot("rain"), "15:00": slot("none"), "16:00": slot("none")])
        precondition(read(past).topics == [.overcast] && read(past).forecast == nil)
    }

    private static func checkWeatherTopics() throws {
        func topics(_ precipitation: String?, _ sky: String? = nil, _ temperature: Double? = nil,
                    wind: Bool = false, dust: Bool = false) -> Set<DialogueTopic> {
            Set(CharacterDialogue.topics(precipitation: precipitation, sky: sky, temperature: temperature,
                                         strongWind: wind, poorAir: dust))
        }
        for code in ["rain", "drizzle", "shower"] { precondition(topics(code, "clear") == [.rain]) }
        for code in ["snow", "snow_flurries"] { precondition(topics(code, "clear") == [.snow]) }
        for code in ["rain_snow", "drizzle_snow_flurries"] { precondition(topics(code, "clear") == [.mixed]) }
        precondition(topics("none", "clear") == [.clear])
        precondition(topics("none", "partly_cloudy") == [.partlyCloudy])
        precondition(topics("none", "cloudy") == [.overcast])
        precondition(topics("none", "unknown").isEmpty && topics(nil, "clear").isEmpty)
        precondition(topics(nil, nil, 5).isEmpty && topics(nil, nil, 23.9).isEmpty)
        precondition(topics("none", "clear", 24, wind: true, dust: true) == [.clear, .hot, .wind, .dust])
        precondition(topics("rain_snow", "clear", 4.9, wind: true, dust: true) == [.mixed, .cold, .wind, .dust])

        func particle(_ grade: String) -> [String: String] {
            ["grade": grade, "periodStart": "2026-12-01T15:00:00+09:00", "periodEnd": "2026-12-01T16:00:00+09:00"]
        }
        func currentTopics(_ day: TodayWeather) -> Set<DialogueTopic> {
            Set(CharacterDialogue.conditions(today: day, regionID: "A", now: now).topics)
        }
        var hour = slot("snow")
        hour["temperatureC"] = 4
        hour["windSpeedMps"] = 9
        hour["airQuality"] = ["pm10": particle("bad"), "pm25": particle("good")]
        let hourly = try fixture(["15:00": hour])
        precondition(currentTopics(hourly) == [.snow, .cold, .wind, .dust])

        hour["windSpeedMps"] = 8.9
        let current = try fixture(["15:00": hour], current: ["temperatureC": 12, "airQuality": ["pm10": particle("good")]])
        precondition(currentTopics(current) == [.snow])
        let mixedSource = try fixture(["15:00": hour], current: ["airQuality": ["pm25": particle("good")]])
        precondition(currentTopics(mixedSource) == [.snow, .cold, .dust])
        let noSlot = try fixture([:], current: ["temperatureC": 24, "airQuality": ["pm25": particle("very_bad")]])
        precondition(currentTopics(noSlot) == [.hot, .dust])
    }

    private static func checkConversations(_ library: DialogueLibrary) {
        let topics: [DialogueTopic] = [.mixed, .cold, .wind, .dust]
        let weather = Set(topics.flatMap { library.lines[$0] ?? [] })
        let conditions = CharacterDialogue.Conditions(topics: topics)
        var conversation = CharacterConversation()
        var weatherCycle = Set<String>()
        var casualCycle = Set<String>()
        var weatherDraws = 0
        var previous: String?
        for turn in 0..<1_068 {
            let line = conversation.next(conditions, library: library)
            precondition(line != previous)
            previous = line
            if turn % 4 == 3 {
                precondition(everyday.contains(line) && casualCycle.insert(line).inserted)
                if casualCycle == everyday { casualCycle.removeAll() }
            } else {
                precondition(weather.contains(line) && weatherCycle.insert(line).inserted)
                weatherDraws += 1
                if weatherDraws.isMultiple(of: weather.count) {
                    precondition(weatherCycle == weather)
                    weatherCycle.removeAll()
                }
            }
        }
        precondition(weatherDraws == 801 && weatherCycle.count == 1)
        let clear = CharacterDialogue.Conditions(topics: [.clear])
        let switched = conversation.next(clear, library: library)
        precondition(library.lines[.clear]?.contains(switched) == true)

        let forecast = "오후 5시쯤 비가 올 것 같아."
        var forecastChat = CharacterConversation()
        let changing = CharacterDialogue.Conditions(topics: [.overcast], forecast: forecast)
        precondition(forecastChat.next(changing, library: library) == forecast)
        for turn in 1..<40 {
            let line = forecastChat.next(changing, library: library)
            if turn % 4 == 3 { precondition(everyday.contains(line)) }
            else { precondition(library.lines[.overcast]?.contains(line) == true) }
        }

        let noLibrary = DialogueLibrary(directory: nil)
        for (fallbackConditions, fallbackLibrary) in [(CharacterDialogue.Conditions(), library), (clear, noLibrary)] {
            var fallback = CharacterConversation()
            var seen = Set<String>()
            var prior: String?
            for _ in 0..<(everyday.count * 2) {
                let line = fallback.next(fallbackConditions, library: fallbackLibrary)
                precondition(line != prior && everyday.contains(line) && seen.insert(line).inserted)
                prior = line
                if seen == everyday { seen.removeAll() }
            }
        }
    }
}
