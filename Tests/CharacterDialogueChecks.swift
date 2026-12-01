import Foundation
@main struct CharacterDialogueChecks {
    static func main() throws {
        let now = WeatherClock.instant("2026-12-01T15:30:00+09:00")!
        func fixture(_ hours: [String: Any]) throws -> TodayWeather {
            let object: [String: Any] = ["region": ["id": "A", "name": "검사 지역"], "date": "2026-12-01", "timezone": "Asia/Seoul", "current": [:], "daily": [:], "hourly": hours]
            return try JSONDecoder().decode(TodayWeather.self, from: JSONSerialization.data(withJSONObject: object))
        }
        func slot(_ precipitation: Any) -> [String: Any] { ["precipitationType": precipitation, "sky": "cloudy"] }
        let rain = try fixture(["15:00": slot("none"), "16:00": slot("none"), "17:00": slot("shower")])
        precondition(CharacterDialogue.messages(today: rain, regionID: "A", now: now).first == "오후 5시쯤 비가 올 것 같아.")
        precondition(CharacterDialogue.messages(today: rain, regionID: "B", now: now).isEmpty)
        precondition(CharacterDialogue.messages(today: rain, regionID: "A", now: now.addingTimeInterval(86400)).isEmpty)
        let gap = try fixture(["15:00": slot("none"), "16:00": NSNull(), "17:00": slot("rain")])
        precondition(CharacterDialogue.messages(today: gap, regionID: "A", now: now) == ["지금은 하늘이 흐려."])
        let unknown = try fixture(["15:00": slot(NSNull()), "16:00": slot("rain")])
        precondition(CharacterDialogue.messages(today: unknown, regionID: "A", now: now).isEmpty)
        let stop = try fixture(["15:00": slot("snow_flurries"), "16:00": slot("none")])
        precondition(CharacterDialogue.messages(today: stop, regionID: "A", now: now).first == "눈은 오후 4시쯤 그칠 것 같아.")
        let late = try fixture(["23:00": slot("rain")])
        precondition(CharacterDialogue.messages(today: late, regionID: "A", now: WeatherClock.instant("2026-12-01T23:30:00+09:00")!) == ["비 와. 우산 챙겨."])
        let past = try fixture(["14:00": slot("rain"), "15:00": slot("none"), "16:00": slot("none")])
        precondition(CharacterDialogue.messages(today: past, regionID: "A", now: now) == ["지금은 하늘이 흐려."])
        var previous: String?
        var weatherCount = 0
        for index in 0..<40 {
            let message = CharacterDialogue.next(weather: ["지금은 맑아."], tapIndex: index, previous: previous)
            precondition(message != previous)
            if !CharacterDialogue.everyday.contains(message) { weatherCount += 1 }
            previous = message
        }
        precondition(weatherCount == 30, "Weather must remain 75% even after the first cycle")
        for index in 0..<8 {
            precondition(CharacterDialogue.everyday.contains(CharacterDialogue.next(weather: [], tapIndex: index, previous: nil)))
        }
        print("PASS: future-only forecast, date/region isolation, missing slots, null precipitation, alias normalization and midnight boundary")
    }
}
