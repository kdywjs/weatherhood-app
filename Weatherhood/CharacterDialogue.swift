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

    /// Three weather turns followed by one casual turn, repeated for the whole session.
    static func next(weather: [String], tapIndex: Int, previous: String?) -> String {
        guard !weather.isEmpty else {
            return everyday.filter { $0 != previous }.randomElement() ?? "불렀어?"
        }
        if tapIndex == 0 { return weather[0] }
        let pool = tapIndex % 4 == 3 ? everyday : weather.flatMap(variants)
        let alternatives = pool.filter { $0 != previous }
        return (alternatives.isEmpty ? pool : alternatives).randomElement() ?? "불렀어?"
    }

    private static func variants(_ message: String) -> [String] {
        switch message {
        case "비 와. 우산 챙겨.": return [message, "지금 비가 내리고 있어.", "밖에 비 와. 나갈 때 우산 챙겨."]
        case "눈 와. 걸을 때 조심해.": return [message, "지금 눈이 내리고 있어.", "밖에 눈 와. 이동할 때 조심해."]
        case "눈이랑 비가 같이 내려.": return [message, "지금은 눈비가 같이 내리고 있어.", "밖에 눈이랑 비가 섞여 내려."]
        case "지금은 맑아.": return [message, "날씨 맑아. 잠깐 걸을래?", "밖은 지금 맑아."]
        case "지금은 구름이 많아.": return [message, "지금 하늘에 구름이 많아.", "밖은 구름이 많은 날씨야."]
        case "지금은 하늘이 흐려.": return [message, "밖은 지금 흐려.", "지금은 흐린 날씨야."]
        default: return [message]
        }
    }

    static func precipitation(_ raw: String?) -> String? {
        switch raw {
        case "rain", "shower", "drizzle": return "rain"
        case "snow", "snow_flurries": return "snow"
        case "rain_snow", "drizzle_snow_flurries": return "rain_snow"
        case "none": return "none"
        default: return nil
        }
    }

    static func current(_ hour: WeatherHour?) -> String? {
        guard let hour else { return nil }
        switch precipitation(hour.precipitationType) {
        case "rain": return "비 와. 우산 챙겨."
        case "snow": return "눈 와. 걸을 때 조심해."
        case "rain_snow": return "눈이랑 비가 같이 내려."
        case "none":
            switch hour.sky {
            case "clear": return "지금은 맑아."
            case "partly_cloudy": return "지금은 구름이 많아."
            case "cloudy": return "지금은 하늘이 흐려."
            default: return nil
            }
        default: return nil
        }
    }

    static func messages(today: TodayWeather?, regionID: String?, now: Date = Date()) -> [String] {
        guard let today, today.region.id == regionID,
              today.date == WeatherClock.dateKey(now), today.timezone == "Asia/Seoul" else { return [] }
        let hour = WeatherClock.minute(now) / 60
        let currentSlot = today.hour(at: hour * 60)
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
        return [nextChange, current(currentSlot)].compactMap { $0 }
    }
}
