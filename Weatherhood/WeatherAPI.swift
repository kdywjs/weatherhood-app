import Foundation

// Shared contracts: weatherhood-specs/contracts/{today-weather,weekly-weather,region}-api.md.
struct WeatherRegion: Codable, Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    var shortName: String? = nil
    var displayAddress: String? = nil

    var headerName: String {
        let parts = (displayAddress ?? name).split(whereSeparator: { $0.isWhitespace })
        guard let locality = parts.last else { return shortName ?? name }
        guard let municipality = parts.dropLast().last else { return String(locality) }
        // Older saved regions can contain a joined municipality, e.g. 안산시상록구.
        var district = String(municipality)
        if district.hasSuffix("구"), let division = district.firstIndex(of: "시"), division != district.startIndex {
            district = String(district[district.index(after: division)...])
        }
        return district + " " + locality
    }
}
struct SavedRegions: Decodable, Sendable {
    struct DefaultLocation: Decodable, Sendable {
        let type: String
        let region: WeatherRegion?
    }
    let items: [WeatherRegion]
    let defaultLocation: DefaultLocation
}

enum SavedRegionChange {
    case add(String)
    case remove(String)
    case reorder([String])
    case setDefault(String?)
}

struct RegionResults: Decodable, Sendable {
    let items: [WeatherRegion]
    let page: Int
    let hasNext: Bool
}
struct WeatherEnvelope<T: Decodable & Sendable>: Decodable, Sendable {
    let data: T?
    let error: WeatherAPIError?
}
struct WeatherAPIError: Decodable, Error, LocalizedError, Sendable {
    let code: String
    let message: String
    let retryAfterSeconds: Int?
    var errorDescription: String? { message }
}
struct WeatherAirQuality: Decodable, Sendable {
    struct Particle: Decodable, Sendable {
        let concentration: Double?
        let grade: String?
        let periodStart: String
        let periodEnd: String
    }
    let pm10: Particle?
    let pm25: Particle?
}
struct WeatherAmount: Decodable, Sendable {
    let kind: String
    let value: Double?
    let lowerBound: Double?
    let upperBound: Double?
    let lowerInclusive: Bool?
    let upperInclusive: Bool?
    let unit: String
    let periodStart: String
    let periodEnd: String
}
struct WeatherHour: Decodable, Sendable {
    let temperatureC: Double?
    let feelsLikeC: Double?
    let sky: String?
    let precipitationType: String?
    let precipitationAmount: WeatherAmount?
    let lightningExpected: Bool?
    let windSpeedMps: Double?
    let humidityPercent: Double?
    let precipitationProbabilityPercent: Double?
    let airQuality: WeatherAirQuality?
}
enum SkyLighting { case morning, daylight, sunset, night }

struct SolarConditions {
    let phase: SolarPhase
    let lighting: SkyLighting
    static let unknown = SolarConditions(phase: .unknown, lighting: .daylight)
}

struct TodayWeather: HourlyWeatherDay {
    struct Current: Decodable, Sendable {
        let temperatureC: Double?
        let feelsLikeC: Double?
        let airQuality: WeatherAirQuality?
    }
    struct Daily: Decodable, Sendable {
        let temperatureMinC: Double?
        let temperatureMaxC: Double?
        let sunriseAt: String?
        let sunsetAt: String?
    }
    let region: WeatherRegion
    let date: String
    let timezone: String
    let current: Current
    let daily: Daily
    let hourly: [String: WeatherHour?]

}

struct WeatherTimeline: HourlyWeatherDay {
    let region: WeatherRegion
    let date: String
    let timezone: String
    let daily: TodayWeather.Daily
    let hourly: [String: WeatherHour?]
}

protocol HourlyWeatherDay: Decodable, Sendable {
    var region: WeatherRegion { get }
    var date: String { get }
    var timezone: String { get }
    var daily: TodayWeather.Daily { get }
    var hourly: [String: WeatherHour?] { get }
}

extension HourlyWeatherDay {
    func matches(regionID: String, date: String) -> Bool {
        region.id == regionID && self.date == date && timezone == "Asia/Seoul" &&
            Set(hourly.keys) == Set((0..<24).map { String(format: "%02d:00", $0) })
    }

    func hour(at minute: Int) -> WeatherHour? {
        guard (0..<1440).contains(minute) else { return nil }
        return hourly[String(format: "%02d:00", minute / 60)] ?? nil
    }
    func solarPhase(regionID: String, selectedDate: String, minute: Int) -> SolarPhase {
        solarConditions(regionID: regionID, selectedDate: selectedDate, minute: minute).phase
    }

    func solarConditions(regionID: String, selectedDate: String, minute: Int) -> SolarConditions {
        guard region.id == regionID, date == selectedDate, timezone == "Asia/Seoul",
              (0..<1440).contains(minute),
              let start = WeatherClock.day(date),
              let sunrise = WeatherClock.instant(daily.sunriseAt),
              let sunset = WeatherClock.instant(daily.sunsetAt),
              WeatherClock.dateKey(sunrise) == date, WeatherClock.dateKey(sunset) == date,
              sunrise < sunset else { return .unknown }
        let selected = start.addingTimeInterval(Double(minute * 60))
        let phase: SolarPhase = selected >= sunrise && selected < sunset ? .day : .night
        let lighting: SkyLighting
        if selected < sunrise.addingTimeInterval(-1800) || selected >= sunset.addingTimeInterval(1800) {
            lighting = .night
        } else if selected < sunrise.addingTimeInterval(3600) {
            lighting = .morning
        } else if selected >= sunset.addingTimeInterval(-3600) {
            lighting = .sunset
        } else {
            lighting = .daylight
        }
        return SolarConditions(phase: phase, lighting: lighting)
    }
}
struct WeeklyWeather: Decodable, Sendable {
    struct HalfDay: Decodable, Sendable {
        let forecastAt: String?
        let sky: String?
        let precipitationType: String?
    }
    struct Day: Decodable, Identifiable, Sendable {
        let date: String
        let temperatureMinC: Double?
        let temperatureMaxC: Double?
        let morning: HalfDay?
        let afternoon: HalfDay?
        var id: String { date }
    }
    let region: WeatherRegion
    let timezone: String
    let daily: [Day]
}
enum SolarPhase: String, CaseIterable, Identifiable, Sendable {
    case unknown, day, night
    var id: String { rawValue }
    var title: String {
        switch self { case .unknown: "낮·밤 정보 없음"; case .day: "낮"; case .night: "밤" }
    }
}
enum WeatherClock {
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul")!
        return calendar
    }
    static func hourlyWindow(from now: Date) -> [Date] {
        let start = calendar.dateInterval(of: .hour, for: now)!.start
        return (0..<24).map { start.addingTimeInterval(Double($0) * 3600) }
    }
    static func dateKey(_ date: Date = Date()) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
    }
    static func minute(_ date: Date = Date()) -> Int {
        calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date)
    }
    static func day(_ key: String) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3,
              let date = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])),
              dateKey(date) == key else { return nil }
        return date
    }
    static func instant(_ text: String?) -> Date? {
        guard let text else { return nil }
        let formatter = ISO8601DateFormatter()
        if let date = formatter.date(from: text) { return date }
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: text)
    }
    static func timeLabel(_ text: String?) -> String {
        guard let date = instant(text) else { return "—" }
        let value = minute(date)
        return String(format: "%02d:%02d", value / 60, value % 60)
    }
    static func temperature(_ value: Double?) -> String {
        guard let value, value.isFinite else { return "—°" }
        return value.formatted(.number.precision(.fractionLength(0...1))) + "°"
    }
}
struct WeatherAPI: Sendable {
    let baseURL: URL
    let session: URLSession
    init(baseURL: URL = URL(string: "https://weatherhood-dev-api.ansandy.co.kr")!, session: URLSession = .shared) {
        self.baseURL = baseURL
        self.session = session
    }
    func get<T: Decodable & Sendable>(_ path: String, query: [URLQueryItem] = []) async throws -> T {
        var components = URLComponents(url: baseURL.appendingPathComponent("api/v1/" + path), resolvingAgainstBaseURL: false)!
        components.queryItems = query.isEmpty ? nil : query
        guard let url = components.url else { throw URLError(.badURL) }
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        return try await send(request)
    }

    func accountRequest<T: Decodable & Sendable>(_ path: String, method: String = "GET",
                                                  token: String? = nil, body: [String: String]? = nil) async throws -> T {
        try await accountRequest(path, method: method, token: token, encodedBody: body.map { try JSONEncoder().encode($0) })
    }

    private func accountRequest<T: Decodable & Sendable>(_ path: String, method: String,
                                                          token: String?, encodedBody: Data?) async throws -> T {
        var request = URLRequest(url: baseURL.appendingPathComponent("api/v1/" + path),
                                 cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.httpMethod = method
        if let token { request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization") }
        if let encodedBody {
            request.httpBody = encodedBody
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return try await send(request)
    }

    func send<T: Decodable & Sendable>(_ original: URLRequest) async throws -> T {
        var request = original
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await session.data(for: request)
        try Task.checkCancellation()
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        let envelope = try? JSONDecoder().decode(WeatherEnvelope<T>.self, from: data)
        if let error = envelope?.error { throw error }
        guard (200..<300).contains(http.statusCode), let payload = envelope?.data else {
            throw WeatherAPIError(code: "INVALID_RESPONSE", message: "서버 응답을 확인할 수 없어요. 잠시 후 다시 시도해 주세요.", retryAfterSeconds: nil)
        }
        return payload
    }
    func regions(_ query: String, page: Int = 0) async throws -> RegionResults {
        try await get("regions", query: [.init(name: "query", value: query), .init(name: "page", value: String(page))])
    }
    func savedRegions(token: String) async throws -> SavedRegions {
        try await accountRequest("me/regions", token: token)
    }

    func saveRegion(_ id: String, token: String) async throws -> SavedRegions {
        try await accountRequest("me/regions/" + id, method: "PUT", token: token)
    }

    /// Conflicting edits on another device return the authoritative list for review.
    func changeSavedRegions(_ change: SavedRegionChange, token: String) async throws
        -> (regions: SavedRegions, conflict: WeatherAPIError?) {
        let regions: SavedRegions
        do {
            switch change {
            case .add(let id):
                regions = try await saveRegion(id, token: token)
            case .remove(let id):
                regions = try await accountRequest("me/regions/" + id, method: "DELETE", token: token)
            case .reorder(let ids):
                let body = try JSONEncoder().encode(["regionIds": ids])
                regions = try await accountRequest("me/regions/order", method: "PUT", token: token, encodedBody: body)
            case .setDefault(let id):
                let body: [String: String?] = ["type": id == nil ? "current_location" : "saved_region", "regionId": id]
                regions = try await accountRequest("me/default-location", method: "PUT", token: token,
                                                   encodedBody: JSONEncoder().encode(body))
            }
            return (regions, nil)
        } catch let error as WeatherAPIError where ["REGION004", "REGION005", "REGION006"].contains(error.code) {
            return (try await savedRegions(token: token), error)
        }
    }

    func today(_ regionID: String) async throws -> TodayWeather {
        try await get("weather/today", query: [.init(name: "regionId", value: regionID)])
    }
    func timeline(_ regionID: String, date: String) async throws -> WeatherTimeline {
        try await get("weather/timeline", query: [.init(name: "regionId", value: regionID), .init(name: "date", value: date)])
    }
    func weekly(_ regionID: String) async throws -> WeeklyWeather {
        try await get("weather/weekly", query: [.init(name: "regionId", value: regionID)])
    }
}
