import Foundation
import Combine

@MainActor
final class LiveWeatherStore: ObservableObject {
    @Published private(set) var region: WeatherRegion?
    @Published private(set) var followsCurrentLocation = false
    private(set) var selectionRevision = 0
    @Published private(set) var guestSavedRegions: [WeatherRegion] = []
    @Published private(set) var recentRegions: [WeatherRegion] = []
    @Published private(set) var today: TodayWeather?
    @Published private(set) var weekly: WeeklyWeather?
    @Published private(set) var loading = false
    @Published private(set) var todayError: String?
    @Published private(set) var weeklyError: String?
    @Published private(set) var date = WeatherClock.dateKey()
    @Published private(set) var todayRetryAt: Date?
    @Published private(set) var weeklyRetryAt: Date?
    @Published private(set) var tomorrow: WeatherTimeline?
    @Published private(set) var timelineError: String?
    @Published private(set) var timelineRetryAt: Date?
    static let savedRegionKey = "weather.selectedRegion.v1"
    private static let currentLocationModeKey = "weather.followsCurrentLocation.v1"
    private static let guestSavedKey = "weather.guestSavedRegions.v1"
    private static let recentRegionsKey = "weather.recentRegions.v1"
    private static let recentLimit = 10
    private let defaults: UserDefaults
    let api: WeatherAPI
    private var generation = UUID()
    private var request: Task<Void, Never>?
    private var loadedAt: Date?

    init(api: WeatherAPI = WeatherAPI(), defaults: UserDefaults = .standard) {
        self.api = api
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.savedRegionKey),
           let saved = try? JSONDecoder().decode(WeatherRegion.self, from: data),
           Self.isValid(saved) {
            region = saved
            followsCurrentLocation = defaults.bool(forKey: Self.currentLocationModeKey)
        } else {
            defaults.removeObject(forKey: Self.savedRegionKey)
        }
        if let data = defaults.data(forKey: Self.guestSavedKey),
           let stored = try? JSONDecoder().decode([WeatherRegion].self, from: data) {
            guestSavedRegions = Array(stored.filter { Self.isValid($0) }.prefix(Self.recentLimit))
        }
        if let data = defaults.data(forKey: Self.recentRegionsKey),
           let history = try? JSONDecoder().decode([WeatherRegion].self, from: data) {
            recentRegions = Array(history.filter { Self.isValid($0) }.prefix(Self.recentLimit))
        } else if let region, !followsCurrentLocation {
            recentRegions = [region]
        }
    }

    private static func isValid(_ region: WeatherRegion) -> Bool {
        !region.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !region.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func saveGuestRegion(_ region: WeatherRegion) throws {
        guard !guestSavedRegions.contains(where: { $0.id == region.id }) else { return }
        guard guestSavedRegions.count < Self.recentLimit else {
            throw WeatherAPIError(code: "GUEST_LIMIT", message: "지역은 10개까지 저장할 수 있어요. 지역 관리에서 한 곳을 삭제해 주세요.", retryAfterSeconds: nil)
        }
        try setGuestRegions(guestSavedRegions + [region])
    }

    func removeGuestRegion(_ id: String) throws {
        try setGuestRegions(guestSavedRegions.filter { $0.id != id })
    }

    private func setGuestRegions(_ items: [WeatherRegion]) throws {
        defaults.set(try JSONEncoder().encode(items), forKey: Self.guestSavedKey)
        guestSavedRegions = items
    }

    func select(_ region: WeatherRegion, usingCurrentLocation: Bool = false) {
        guard Self.isValid(region), let data = try? JSONEncoder().encode(region) else { return }
        defaults.set(data, forKey: Self.savedRegionKey)
        defaults.set(usingCurrentLocation, forKey: Self.currentLocationModeKey)
        followsCurrentLocation = usingCurrentLocation
        selectionRevision += 1
        if !usingCurrentLocation {
            recentRegions = [region] + recentRegions.filter { $0.id != region.id }.prefix(Self.recentLimit - 1)
        }
        if let history = try? JSONEncoder().encode(recentRegions) {
            defaults.set(history, forKey: Self.recentRegionsKey)
        }
        let needsForecast = self.region?.id != region.id || loadedAt == nil
        self.region = region
        guard needsForecast else { return }
        todayRetryAt = nil
        weeklyRetryAt = nil
        timelineRetryAt = nil
        refresh()
    }
    func refresh(now: Date = Date()) {
        guard let region else { return }
        request?.cancel()
        generation = UUID()
        let token = generation
        date = WeatherClock.dateKey(now)
        // Never relabel another day or region's payload as the selected context.
        tomorrow = nil
        timelineError = nil
        today = nil
        weekly = nil
        todayError = nil
        weeklyError = nil
        loading = true
        loadedAt = now
        let expectedDate = date
        request = Task {
            async let todayResult: Void = loadToday(region, date: expectedDate, token: token)
            async let weeklyResult: Void = loadWeekly(region, date: expectedDate, token: token)
            let nextDate = WeatherClock.dateKey(now.addingTimeInterval(86400))
            async let tomorrowResult: Void = loadTomorrow(region, date: nextDate, token: token)
            _ = await (todayResult, weeklyResult, tomorrowResult)
            guard generation == token else { return }
            loading = false
        }
    }
    func refreshIfNeeded(now: Date = Date()) {
        let newDate = WeatherClock.dateKey(now)
        if newDate != date {
            todayRetryAt = nil; weeklyRetryAt = nil
            timelineRetryAt = nil
            refresh(now: now)
        } else if !loading, let loadedAt, now.timeIntervalSince(loadedAt) >= 600 {
            refresh(now: now)
        }
    }
    private func loadToday(_ region: WeatherRegion, date: String, token: UUID) async {
        do {
            if let retry = todayRetryAt, retry > Date() {
                throw WeatherAPIError(code: "RETRY_WAIT", message: "날씨 재조회 대기 중이에요.", retryAfterSeconds: nil)
            }
            let result = try await api.today(region.id)
            guard generation == token else { return }
            guard result.matches(regionID: region.id, date: date) else {
                throw URLError(.cannotParseResponse)
            }
            today = result
            todayRetryAt = nil
        } catch {
            guard generation == token, !Task.isCancelled else { return }
            todayError = Self.message(error)
            if let seconds = (error as? WeatherAPIError)?.retryAfterSeconds {
                todayRetryAt = Date().addingTimeInterval(Double(max(0, seconds)))
            }
        }
    }
    private func loadTomorrow(_ region: WeatherRegion, date: String, token: UUID) async {
        do {
            if let retry = timelineRetryAt, retry > Date() {
                throw WeatherAPIError(code: "RETRY_WAIT", message: "내일 예보 재조회 대기 중이에요.", retryAfterSeconds: nil)
            }
            let result = try await api.timeline(region.id, date: date)
            guard generation == token else { return }
            guard result.matches(regionID: region.id, date: date) else { throw URLError(.cannotParseResponse) }
            tomorrow = result
            timelineRetryAt = nil
        } catch {
            guard generation == token, !Task.isCancelled else { return }
            timelineError = Self.message(error)
            if let seconds = (error as? WeatherAPIError)?.retryAfterSeconds {
                timelineRetryAt = Date().addingTimeInterval(Double(max(0, seconds)))
            }
        }
    }
    private func loadWeekly(_ region: WeatherRegion, date: String, token: UUID) async {
        do {
            if let retry = weeklyRetryAt, retry > Date() {
                throw WeatherAPIError(code: "RETRY_WAIT", message: "주간 날씨 재조회 대기 중이에요.", retryAfterSeconds: nil)
            }
            let result = try await api.weekly(region.id)
            guard generation == token else { return }
            guard result.region.id == region.id, result.timezone == "Asia/Seoul",
                  let start = WeatherClock.day(date),
                  Set(result.daily.map(\.date)).count == result.daily.count,
                  result.daily.allSatisfy({ day in
                      guard let value = WeatherClock.day(day.date) else { return false }
                      return value >= start && value < start.addingTimeInterval(7 * 86400)
                  }) else { throw URLError(.cannotParseResponse) }
            weekly = result
            weeklyRetryAt = nil
        } catch {
            guard generation == token, !Task.isCancelled else { return }
            weeklyError = Self.message(error)
            if let seconds = (error as? WeatherAPIError)?.retryAfterSeconds {
                weeklyRetryAt = Date().addingTimeInterval(Double(max(0, seconds)))
            }
        }
    }
    static func message(_ error: Error) -> String {
        if let error = error as? WeatherAPIError { return error.message }
        return "정보를 불러오지 못했어요. 연결 상태를 확인하고 다시 시도해 주세요."
    }
}
