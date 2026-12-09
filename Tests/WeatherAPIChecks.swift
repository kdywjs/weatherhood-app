import Foundation

final class WeatherMockProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let url = request.url!
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let region = query.first { $0.name == "regionId" }?.value ?? "A"
        let body: Data
        if region == "fail" {
            body = Data(#"{"data":null,"error":{"code":"WEATHER_UNAVAILABLE","message":"잠시 후 다시 시도해 주세요.","retryAfterSeconds":300}}"#.utf8)
        } else if url.path.hasSuffix("timeline"), let date = query.first(where: { $0.name == "date" })?.value {
            body = WeatherAPIChecks.fixture(region: region, date: date)
        } else if url.path.hasSuffix("today") {
            body = WeatherAPIChecks.fixture(region: region, date: WeatherClock.dateKey())
        } else {
            body = Data("{\"data\":{\"region\":{\"id\":\"\(region)\",\"name\":\"검사 지역\"},\"timezone\":\"Asia/Seoul\",\"daily\":[]},\"error\":null}".utf8)
        }
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: region == "fail" ? 503 : 200, httpVersion: nil, headerFields: ["Content-Type":"application/json"])!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
@main
struct WeatherAPIChecks {
    static func fixture(region: String = "A", date: String = "2026-11-29", rise: String? = "2026-11-29T07:25:00+09:00", set: String? = "2026-11-29T17:15:00+09:00") -> Data {
        var hours = Dictionary(uniqueKeysWithValues: (0..<24).map { (String(format: "%02d:00", $0), NSNull() as Any) })
        hours["07:00"] = ["temperatureC": 0, "sky": "clear", "precipitationType": "none", "windSpeedMps": 0]
        let object: [String: Any] = ["data": ["region": ["id": region, "name": "검사 지역"], "date": date, "timezone": "Asia/Seoul", "current": ["temperatureC": 4, "airQuality": NSNull()], "daily": ["temperatureMinC": NSNull(), "temperatureMaxC": 12, "sunriseAt": rise as Any? ?? NSNull(), "sunsetAt": set as Any? ?? NSNull()], "hourly": hours], "error": NSNull()]
        return try! JSONSerialization.data(withJSONObject: object)
    }
    static func decode(_ data: Data) throws -> TodayWeather {
        try JSONDecoder().decode(WeatherEnvelope<TodayWeather>.self, from: data).data!
    }
    @MainActor static func main() async throws {
        for (address, expected) in [
            ("경기도 안산시상록구 일동", "상록구 일동"),
            ("서울특별시 중구 명동", "중구 명동"),
            ("충청북도 음성군 금왕읍", "음성군 금왕읍"),
            ("세종특별자치시 나성동", "세종특별자치시 나성동")
        ] {
            precondition(WeatherRegion(id: "test", name: address).headerName == expected)
        }
        let searchedRegion = WeatherRegion(id: "test", name: "경기도 안산시상록구 일동",
                                           shortName: "일동", displayAddress: "안산시 상록구 일동")
        precondition(searchedRegion.headerName == "상록구 일동")
        for startHour in [0, 8, 23] {
            let start = WeatherClock.day("2026-12-31")!.addingTimeInterval(Double(startHour * 3600 + 1800))
            let hours = WeatherClock.hourlyWindow(from: start)
            precondition(hours.count == 24 && Set(hours).count == 24)
            precondition(WeatherClock.minute(hours[0]) == startHour * 60)
            precondition(WeatherClock.minute(hours[23]) == ((startHour + 23) % 24) * 60)
            precondition(WeatherClock.dateKey(hours[23]) == (startHour == 0 ? "2026-12-31" : "2027-01-01"))
        }
        for (json, expected): (String, Bool?) in [
            (#"{"lightningExpected":true}"#, true), (#"{"lightningExpected":false}"#, false),
            (#"{"lightningExpected":null}"#, nil), ("{}", nil)
        ] {
            let hour = try JSONDecoder().decode(WeatherHour.self, from: Data(json.utf8))
            precondition(hour.lightningExpected == expected)
        }
        let today = try decode(fixture())
        precondition(today.current.feelsLikeC == nil && today.hour(at: 7 * 60)?.feelsLikeC == nil)
        let currentWithFeelsLike = try JSONDecoder().decode(
            TodayWeather.Current.self, from: Data(#"{"temperatureC":0,"feelsLikeC":-4.9}"#.utf8)
        )
        let hourWithFeelsLike = try JSONDecoder().decode(
            WeatherHour.self, from: Data(#"{"temperatureC":3,"feelsLikeC":0}"#.utf8)
        )
        precondition(currentWithFeelsLike.feelsLikeC == -4.9 && hourWithFeelsLike.feelsLikeC == 0)
        func phase(_ minute: Int) -> SolarPhase { today.solarPhase(regionID: "A", selectedDate: "2026-11-29", minute: minute) }
        let boundaries: [(Int, SkyLighting)] = [
            (0, .night), (414, .night), (415, .morning), (504, .morning),
            (505, .daylight), (974, .daylight), (975, .sunset), (1064, .sunset),
            (1065, .night), (1439, .night)
        ]
        for (minute, expected) in boundaries {
            precondition(today.solarConditions(regionID: "A", selectedDate: today.date, minute: minute).lighting == expected)
        }
        precondition(phase(0) == .night && phase(444) == .night)
        precondition(phase(445) == .day && phase(1034) == .day)
        precondition(phase(1035) == .night && phase(1439) == .night)
        precondition(phase(-1) == .unknown && phase(1440) == .unknown)
        precondition(today.solarPhase(regionID: "B", selectedDate: today.date, minute: 600) == .unknown)
        precondition(today.solarPhase(regionID: "A", selectedDate: "2026-11-30", minute: 600) == .unknown)
        for (rise, set) in [(nil, "2026-11-29T17:15:00+09:00"), ("broken", nil), ("2026-11-28T07:25:00+09:00", "2026-11-29T17:15:00+09:00"), ("2026-11-29T18:00:00+09:00", "2026-11-29T17:15:00+09:00"), ("2026-11-29T17:15:00+09:00", "2026-11-29T17:15:00+09:00")] as [(String?, String?)] {
            let invalid = try decode(fixture(rise: rise, set: set))
            precondition(invalid.solarPhase(regionID: "A", selectedDate: today.date, minute: 600) == .unknown)
        }
        let utc = try decode(fixture(rise: "2026-11-28T22:25:00.000Z", set: "2026-11-29T08:15:00Z"))
        precondition(utc.solarPhase(regionID: "A", selectedDate: today.date, minute: 445) == .day)
        precondition(WeatherClock.dateKey(WeatherClock.instant("2026-11-29T15:00:00Z")!) == "2026-11-30")
        precondition(WeatherClock.day("2026-02-30") == nil)
        precondition(today.hourly.count == 24 && today.hour(at: 8 * 60) == nil)
        precondition(today.hour(at: 7 * 60)?.temperatureC == 0 && today.hour(at: 7 * 60 + 59)?.temperatureC == 0)
        precondition(today.daily.temperatureMinC == nil && today.current.temperatureC == 4)
        let midRange = Data(#"{"region":{"id":"A","name":"검사 지역"},"timezone":"Asia/Seoul","daily":[{"date":"2026-12-01","temperatureMinC":0,"temperatureMaxC":8,"morning":{"forecastAt":null,"sky":"clear","precipitationType":"none"},"afternoon":null}]}"#.utf8)
        let midRangeWeek = try JSONDecoder().decode(WeeklyWeather.self, from: midRange)
        precondition(midRangeWeek.daily.first?.morning?.sky == "clear")
        precondition(midRangeWeek.daily.first?.morning?.forecastAt == nil)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [WeatherMockProtocol.self]
        let api = WeatherAPI(baseURL: URL(string: "https://weather.test")!, session: URLSession(configuration: configuration))
        let result = try await api.today("A")
        precondition(result.region.id == "A")
        do { _ = try await api.today("fail"); preconditionFailure("503 must fail") }
        catch let error as WeatherAPIError { precondition(error.retryAfterSeconds == 300) }
        let suite = "WeatherhoodChecks." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = LiveWeatherStore(api: api, defaults: defaults)
        precondition(store.region == nil)
        store.select(WeatherRegion(id: "A", name: "A"))
        store.select(WeatherRegion(id: "B", name: "B"))
        try await awaitLoad(store)
        precondition(store.today?.region.id == "B" && store.weekly?.region.id == "B")
        precondition(store.tomorrow?.region.id == "B")
        precondition(store.tomorrow?.date == WeatherClock.dateKey(WeatherClock.day(store.date)!.addingTimeInterval(86400)))
        store.select(WeatherRegion(id: "fail", name: "fail"))
        precondition(store.today == nil && store.weekly == nil)
        try await awaitLoad(store)
        precondition(store.todayError != nil && store.todayRetryAt != nil)
        let next = WeatherClock.day(store.date)!.addingTimeInterval(86400)
        store.refreshIfNeeded(now: next)
        precondition(store.date == WeatherClock.dateKey(next) && store.today == nil)
        try await awaitLoad(store)
        // Recreate the store, as after terminating the app: errors must not clear the region.
        let restored = LiveWeatherStore(api: api, defaults: defaults)
        precondition(restored.region?.id == "fail" && restored.today == nil)
        let chosen = WeatherRegion(id: "B", name: "B", shortName: "동", displayAddress: "검사 지역 동")
        restored.select(chosen)
        try await awaitLoad(restored)
        let relaunched = LiveWeatherStore(api: api, defaults: UserDefaults(suiteName: suite)!)
        precondition(relaunched.region == chosen && relaunched.today == nil)
        precondition(relaunched.recentRegions.map(\.id) == ["B", "fail", "A"])
        relaunched.select(WeatherRegion(id: "gps", name: "현재 위치"), usingCurrentLocation: true)
        precondition(relaunched.recentRegions.map(\.id) == ["B", "fail", "A"])
        precondition(relaunched.guestSavedRegions.isEmpty)
        try relaunched.saveGuestRegion(chosen)
        try relaunched.saveGuestRegion(chosen)
        let guest = LiveWeatherStore(api: api, defaults: defaults)
        precondition(guest.guestSavedRegions == [chosen])
        for index in 1...9 {
            try guest.saveGuestRegion(.init(id: String(index), name: String(index)))
        }
        do {
            try guest.saveGuestRegion(.init(id: "over", name: "초과"))
            preconditionFailure("Guest limit must preserve existing saves")
        } catch let error as WeatherAPIError { precondition(error.code == "GUEST_LIMIT") }
        try guest.removeGuestRegion(chosen.id)
        let afterRemoval = LiveWeatherStore(api: api, defaults: defaults)
        precondition(afterRemoval.guestSavedRegions.count == 9 && !afterRemoval.guestSavedRegions.contains(chosen))
        precondition(afterRemoval.region?.id == "gps" && afterRemoval.followsCurrentLocation)
        let afterGPS = LiveWeatherStore(api: api, defaults: defaults)
        precondition(afterGPS.followsCurrentLocation && afterGPS.region?.id == "gps")
        afterGPS.select(WeatherRegion(id: "gps", name: "저장한 동네"))
        precondition(!LiveWeatherStore(api: api, defaults: defaults).followsCurrentLocation)
        relaunched.select(chosen)
        relaunched.refresh()
        try await awaitLoad(relaunched)
        precondition(relaunched.today?.region.id == "B")
        relaunched.select(WeatherRegion(id: "", name: "invalid"))
        precondition(relaunched.region == chosen)
        defaults.set(Data("corrupt".utf8), forKey: LiveWeatherStore.savedRegionKey)
        precondition(LiveWeatherStore(api: api, defaults: defaults).region == nil)
        defaults.set(try JSONEncoder().encode(WeatherRegion(id: " ", name: "bad")), forKey: LiveWeatherStore.savedRegionKey)
        precondition(LiveWeatherStore(api: api, defaults: defaults).region == nil)
        print("PASS: selected region persistence, relaunch, failure retention and corrupted storage")
        print("PASS: sunrise/sunset boundaries, offsets, missing/invalid dates, region isolation, null slots, HTTP errors, region switching and midnight invalidation")
        if CommandLine.arguments.contains("--live") {
            let live = WeatherAPI()
            let regions = try await live.regions("서울특별시 중구 명동")
            guard let region = regions.items.first else { fatalError("No live region") }
            let current = try await live.today(region.id)
            let weekly = try await live.weekly(region.id)
            precondition(current.region.id == region.id && current.hourly.count == 24)
            precondition(current.date == WeatherClock.dateKey() && weekly.region.id == region.id)
            print("LIVE: \(region.name), \(current.date), hourly=\(current.hourly.count), weekly=\(weekly.daily.count), sunrise=\(current.daily.sunriseAt ?? "null"), sunset=\(current.daily.sunsetAt ?? "null")")
        }
    }
    @MainActor static func awaitLoad(_ store: LiveWeatherStore) async throws {
        for _ in 0..<200 {
            if !store.loading { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        preconditionFailure("Loading never finished")
    }
}
