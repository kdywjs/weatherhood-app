import CoreLocation
import SwiftUI
import UIKit

// Core Location reports the permission decision through its delegate. Startup and
// the location picker can await the same prompt without starting GPS updates.
@MainActor
final class CurrentLocationPermission: NSObject, @preconcurrency CLLocationManagerDelegate {
    static let shared = CurrentLocationPermission()
    private let manager = CLLocationManager()
    private var waiters: [CheckedContinuation<CLAuthorizationStatus, Never>] = []
    private var requesting = false
    var status: CLAuthorizationStatus { manager.authorizationStatus }

    private override init() {
        super.init()
        manager.delegate = self
        NotificationCenter.default.addObserver(self, selector: #selector(promptWhenActive),
                                               name: UIApplication.didBecomeActiveNotification, object: nil)
    }

    @objc private func promptWhenActive() {
        guard !waiters.isEmpty, !requesting, status == .notDetermined,
              UIApplication.shared.applicationState == .active else { return }
        requesting = true
        manager.requestWhenInUseAuthorization()
    }

    func requestIfNeeded() async -> CLAuthorizationStatus {
        guard status == .notDetermined else { return status }
        return await withCheckedContinuation { continuation in
            waiters.append(continuation)
            promptWhenActive()
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let decision = manager.authorizationStatus
        guard decision != .notDetermined else { return }
        requesting = false
        let pending = waiters
        waiters.removeAll()
        for continuation in pending { continuation.resume(returning: decision) }
    }
}

@MainActor
final class CurrentLocationLookup: NSObject, ObservableObject, @preconcurrency CLLocationManagerDelegate {
    enum State {
        case idle, authorizing, locating, resolving, denied, restricted, failed(String)
    }

    @Published private(set) var state = State.idle
    private var manager: CLLocationManager?
    private var lookup: Task<Void, Never>?
    private var deadline: Task<Void, Never>?
    private var resolve: ((CLLocationCoordinate2D) async throws -> WeatherRegion)?
    private var selected: ((WeatherRegion) -> Void)?
    private var unavailable: (() -> Void)?

    func start(api: WeatherAPI, unavailable: (() -> Void)? = nil, selected: @escaping (WeatherRegion) -> Void) {
        cancel()
        let manager = CLLocationManager()
        self.manager = manager
        self.selected = selected
        self.unavailable = unavailable
        resolve = { try await api.region(at: $0) }
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        manager.delegate = self
        state = .authorizing
        if manager.authorizationStatus == .notDetermined {
            lookup = Task { [weak self] in
                _ = await CurrentLocationPermission.shared.requestIfNeeded()
                guard !Task.isCancelled else { return }
                self?.locationManagerDidChangeAuthorization(manager)
            }
        } else {
            locationManagerDidChangeAuthorization(manager)
        }
    }

    func cancel() {
        deadline?.cancel()
        deadline = nil
        lookup?.cancel()
        lookup = nil
        manager?.delegate = nil
        manager?.stopUpdatingLocation()
        manager = nil
        resolve = nil
        selected = nil
        unavailable = nil
        state = .idle
    }

    private func finish(_ result: State) {
        let unavailable = self.unavailable
        cancel()
        state = result
        unavailable?()
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard manager === self.manager else { return }
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            guard case .authorizing = state else { return }
            state = .locating
            manager.requestLocation()
            deadline = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(20)) } catch { return }
                self?.finish(.failed("현재 위치를 확인하는 데 시간이 걸리고 있어요."))
            }
        case .denied:
            finish(.denied)
        case .restricted:
            finish(.restricted)
        case .notDetermined:
            break
        @unknown default:
            finish(.failed("위치 권한을 확인할 수 없어요."))
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard manager === self.manager, case .locating = state, let resolve else { return }
        guard let fix = locations.last(where: {
            $0.horizontalAccuracy >= 0 && CLLocationCoordinate2DIsValid($0.coordinate)
                && abs($0.timestamp.timeIntervalSinceNow) <= 60
        }) else {
            finish(.failed("최근 위치를 확인할 수 없어요."))
            return
        }
        state = .resolving
        deadline?.cancel()
        lookup = Task { [weak self] in
            do {
                let region = try await resolve(fix.coordinate)
                try Task.checkCancellation()
                let select = self?.selected
                self?.cancel()
                select?(region)
            } catch {
                guard !Task.isCancelled else { return }
                self?.finish(.failed(LiveWeatherStore.message(error)))
            }
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        guard manager === self.manager, case .locating = state else { return }
        finish((error as? CLError)?.code == .denied ? .denied : .failed("현재 위치를 확인하지 못했어요."))
    }
}

extension WeatherAPI {
    func region(at coordinate: CLLocationCoordinate2D) async throws -> WeatherRegion {
        var request = URLRequest(url: baseURL.appendingPathComponent("api/v1/regions/resolve"),
                                 cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(["latitude": coordinate.latitude, "longitude": coordinate.longitude])
        let (data, response) = try await session.data(for: request)
        try Task.checkCancellation()
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        let envelope = try JSONDecoder().decode(WeatherEnvelope<WeatherRegion>.self, from: data)
        if let error = envelope.error { throw error }
        guard (200..<300).contains(http.statusCode), let region = envelope.data,
              !region.id.isEmpty, !region.name.isEmpty else { throw URLError(.badServerResponse) }
        return region
    }
}

struct CurrentLocationSection: View {
    @ObservedObject var lookup: CurrentLocationLookup
    var title = "현재 위치로 날씨 보기"
    var isSelected = false
    let start: () -> Void
    let search: () -> Void
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var phase
    @State private var awaitingSettings = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            switch lookup.state {
            case .idle:
                Button(action: start) {
                    HStack(spacing: 10) {
                        PixelIcon(name: "location", size: 20)
                        Text(title)
                        Spacer()
                        if isSelected {
                            PixelIcon(name: "checkmark", size: 16).accessibilityHidden(true)
                        } else {
                            PixelIcon(name: "chevron.right", size: 16)
                        }
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            case .authorizing, .locating, .resolving:
                ProgressView("현재 위치 확인 중")
                Button("취소", action: lookup.cancel)
            case .denied:
                Text("현재 위치를 사용하려면 위치 권한이 필요해요.")
                Button("설정 열기") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        awaitingSettings = true
                        openURL(url) { if !$0 { awaitingSettings = false } }
                    }
                }
                Button("동네 직접 검색", action: search)
            case .restricted:
                Text("이 기기에서는 위치 사용이 제한되어 있어요.")
                Button("동네 직접 검색", action: search)
            case let .failed(message):
                Text(message)
                Button("다시 시도", action: start)
                Button("지역 직접 찾기", action: search)
            }
        }
        .onChange(of: phase) { _, newPhase in
            guard newPhase == .active, awaitingSettings else { return }
            awaitingSettings = false
            switch CurrentLocationPermission.shared.status {
            case .authorizedAlways, .authorizedWhenInUse: start()
            default: break
            }
        }
    }
}
