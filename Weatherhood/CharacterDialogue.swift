import Foundation

/// Uses today's Seoul forecast, never the timeline's selected hour or missing slots.
enum CharacterDialogue {
    static let everyday = [
        "불렀어?", "응, 여기 있어.", "무슨 일이야?", "할 말 있어?",
        "오늘 어디 가?", "준비 다 했어?", "언제 나갈 거야?", "같이 나가자.",
        "나도 데려가.", "잘 다녀와.", "오늘 뭐 했어?", "밥은 먹었어?",
        "잠깐 쉬었다 가.", "오늘은 집에 있을 거야?", "별일 없어. 그냥 서 있었어.",
        "나? 너 기다렸지.", "그냥 눌러봤지?", "나 방금 봤잖아.", "응, 나 맞아.",
        "날씨 보러 온 거 아니었어?", "응, 듣고 있어.", "또 불렀네?", "아직 여기 있어.",
        "천천히 눌러도 돼.", "간지러워.", "이번엔 무슨 얘기 할까?"
    ]

    static func precipitation(_ raw: String?) -> String? {
        switch raw {
        case "rain", "shower", "drizzle": return "rain"
        case "snow", "snow_flurries": return "snow"
        case "rain_snow", "drizzle_snow_flurries": return "rain_snow"
        case "none": return "none"
        default: return nil
        }
    }

    struct Conditions {
        var topics: [DialogueTopic] = []
        var forecast: String?
    }

    static func topics(precipitation raw: String?, sky: String?, temperature: Double?,
                       strongWind: Bool, poorAir: Bool) -> [DialogueTopic] {
        var result: [DialogueTopic] = []
        switch precipitation(raw) {
        case "rain": result.append(.rain)
        case "snow": result.append(.snow)
        case "rain_snow": result.append(.mixed)
        case "none":
            switch sky {
            case "clear": result.append(.clear)
            case "partly_cloudy": result.append(.partlyCloudy)
            case "cloudy": result.append(.overcast)
            default: break
            }
        default: break
        }
        if let temperature {
            if temperature >= 24 { result.append(.hot) }
            if temperature < 5 { result.append(.cold) }
        }
        if strongWind { result.append(.wind) }
        if poorAir { result.append(.dust) }
        return result
    }

    static func conditions(today: TodayWeather?, regionID: String?, now: Date = Date()) -> Conditions {
        guard let today, today.region.id == regionID,
              today.date == WeatherClock.dateKey(now), today.timezone == "Asia/Seoul" else { return Conditions() }
        let hour = WeatherClock.minute(now) / 60
        let currentSlot = today.hour(at: hour * 60)
        let grades = [today.current.airQuality?.pm10?.grade ?? currentSlot?.airQuality?.pm10?.grade,
                      today.current.airQuality?.pm25?.grade ?? currentSlot?.airQuality?.pm25?.grade]
        let currentTopics = topics(
            precipitation: currentSlot?.precipitationType, sky: currentSlot?.sky,
            temperature: today.current.temperatureC ?? currentSlot?.temperatureC,
            strongWind: currentSlot?.windSpeedMps.map { $0 >= 9 } ?? false,
            poorAir: grades.contains("bad") || grades.contains("very_bad"))
        var previous = currentSlot
        var nextChange: String?
        // Stop at gaps rather than inventing a transition across unknown weather.
        if hour < 23, previous != nil {
            for upcoming in (hour + 1)...23 {
                guard let next = today.hour(at: upcoming * 60),
                      let before = precipitation(previous?.precipitationType),
                      let after = precipitation(next.precipitationType) else { break }
                let time = "\(upcoming < 12 ? "오전" : "오후") \(upcoming % 12 == 0 ? 12 : upcoming % 12)시"
                if before != after {
                    switch after {
                    case "rain": nextChange = "\(time)쯤 비가 올 것 같아."
                    case "snow": nextChange = before == "rain" ? "\(time)쯤 비가 눈으로 바뀔 것 같아." : "\(time)쯤 눈이 올 것 같아."
                    case "rain_snow": nextChange = "\(time)쯤 눈이랑 비가 같이 올 것 같아."
                    default:
                        let subject = before == "snow" ? "눈은" : before == "rain" ? "비는" : "눈비는"
                        nextChange = "\(subject) \(time)쯤 그칠 것 같아."
                    }
                } else if after == "none", let priorSky = previous?.sky,
                          ["clear", "partly_cloudy", "cloudy"].contains(priorSky), priorSky != next.sky {
                    if next.sky == "clear" { nextChange = "\(time)쯤 맑아질 것 같아." }
                    if next.sky == "cloudy" { nextChange = "\(time)쯤 흐려질 것 같아." }
                }
                if nextChange != nil { break }
                previous = next
            }
        }
        return Conditions(topics: currentTopics, forecast: nextChange)
    }
}

enum DialogueTopic: String, CaseIterable {
    case clear, partlyCloudy, overcast, rain, snow, mixed, hot, cold, wind, dust
}

struct DialogueLibrary {
    static let bundled = DialogueLibrary(directory: Bundle.main.resourceURL?.appendingPathComponent("Dialogue"))
    let lines: [DialogueTopic: [String]]

    init(directory: URL?) {
        var result: [DialogueTopic: [String]] = [:]
        for topic in DialogueTopic.allCases {
            guard let url = directory?.appendingPathComponent(topic.rawValue + ".txt"),
                  let text = try? String(contentsOf: url, encoding: .utf8) else { continue }
            result[topic] = text.split(whereSeparator: \.isNewline).map(String.init)
        }
        lines = result
    }
}

/// Draw without replacement while the same weather conditions apply.
struct CharacterConversation {
    private var activeTopics: [DialogueTopic] = []
    private var weatherDeck: [String] = []
    private var everydayDeck: [String] = []
    private var last: String?
    private var turn = 0

    mutating func next(_ conditions: CharacterDialogue.Conditions, library: DialogueLibrary = .bundled) -> String {
        if conditions.topics != activeTopics {
            activeTopics = conditions.topics
            weatherDeck.removeAll()
        }
        defer { turn += 1 }
        let line: String
        if turn == 0, let forecast = conditions.forecast {
            line = forecast
        } else if turn % 4 != 3, !activeTopics.isEmpty {
            if weatherDeck.isEmpty {
                weatherDeck = activeTopics.flatMap { library.lines[$0] ?? [] }.shuffled()
                Self.avoidRepeat(&weatherDeck, last: last)
            }
            line = weatherDeck.popLast() ?? casualLine()
        } else {
            line = casualLine()
        }
        last = line
        return line
    }

    private mutating func casualLine() -> String {
        if everydayDeck.isEmpty {
            everydayDeck = CharacterDialogue.everyday.shuffled()
            Self.avoidRepeat(&everydayDeck, last: last)
        }
        return everydayDeck.removeLast()
    }

    private static func avoidRepeat(_ deck: inout [String], last: String?) {
        if deck.count > 1, deck.last == last { deck.swapAt(0, deck.count - 1) }
    }
}
