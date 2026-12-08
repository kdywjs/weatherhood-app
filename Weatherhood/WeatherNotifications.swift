import Security
import SwiftUI
import UserNotifications

struct WeatherAlertPlan: Codable, Equatable {
    var region: WeatherRegion?
    var morning = false
    var evening = false
    var morningMinute = 7 * 60
    var eveningMinute = 21 * 60
    var enabled: Bool { morning || evening }

    static func time(_ minute: Int) -> String {
        String(format: "%02d:%02d", minute / 60, minute % 60)
    }
}

struct WeatherAlertRoute: Identifiable {
    let regionID: String
    let date: String
    let id = UUID()

    init?(_ payload: [AnyHashable: Any]) {
        guard let region = payload["regionId"] as? String, !region.isEmpty,
              let date = payload["targetDate"] as? String,
              let day = WeatherClock.day(date), WeatherClock.dateKey(day) == date else { return nil }
        self.regionID = region
        self.date = date
    }
}

class WeatherPushDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken data: Data) {
        WeatherNotifications.shared.receivedToken(data.map { String(format: "%02x", $0) }.joined())
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        WeatherNotifications.shared.receivedToken(nil)
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let route = WeatherAlertRoute(response.notification.request.content.userInfo) else { return }
        await MainActor.run { WeatherNotifications.shared.route = route }
    }
}

private enum PushError: LocalizedError {
    case permission, registration, region, credential
    var errorDescription: String? {
        switch self {
        case .permission: "iPhone 설정에서 웨더후드 알림을 허용해 주세요."
        case .registration: "Apple에서 기기 등록을 확인하지 못했어요. 잠시 후 다시 시도해 주세요."
        case .region: "날씨를 받을 동네를 먼저 선택해 주세요."
        case .credential: "이 기기의 알림 설정을 열 수 없어요."
        }
    }
}

@MainActor
final class WeatherNotifications: ObservableObject {
    static let shared = WeatherNotifications()
    private static let planKey = "weather.alerts.plan.v1"
    @Published private(set) var plan: WeatherAlertPlan
    @Published var route: WeatherAlertRoute?
    @Published private(set) var busy = false
    private let api = WeatherAPI()
    private var permissionRequest: Task<Bool, Error>?
    private var handlingActivation = false
    private var token: String?
    private var waiters: [UUID: CheckedContinuation<String, Error>] = [:]

    init() {
        plan = UserDefaults.standard.data(forKey: Self.planKey)
            .flatMap { try? JSONDecoder().decode(WeatherAlertPlan.self, from: $0) } ?? WeatherAlertPlan()
    }

    static var selectedRegion: WeatherRegion? {
        UserDefaults.standard.data(forKey: LiveWeatherStore.savedRegionKey)
            .flatMap { try? JSONDecoder().decode(WeatherRegion.self, from: $0) }
    }

    func receivedToken(_ value: String?) {
        token = value
        let pending = waiters
        waiters.removeAll()
        for waiter in pending.values {
            if let value { waiter.resume(returning: value) }
            else { waiter.resume(throwing: PushError.registration) }
        }
    }

    fileprivate func requestAuthorizationIfNeeded() async throws -> Bool {
        let center = UNUserNotificationCenter.current()
        switch await center.notificationSettings().authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        case .notDetermined:
            if let permissionRequest { return try await permissionRequest.value }
            let request = Task { try await center.requestAuthorization(options: [.alert, .badge, .sound]) }
            permissionRequest = request
            defer { permissionRequest = nil }
            return try await request.value
        case .denied:
            return false
        @unknown default:
            throw PushError.registration
        }
    }

    private func deviceToken() async throws -> String {
        guard try await requestAuthorizationIfNeeded() else { throw PushError.permission }
        if let token { return token }
        let id = UUID()
        return try await withCheckedThrowingContinuation { continuation in
            waiters[id] = continuation
            UIApplication.shared.registerForRemoteNotifications()
            Task {
                try? await Task.sleep(for: .seconds(15))
                waiters.removeValue(forKey: id)?.resume(throwing: PushError.registration)
            }
        }
    }

    private static func installationKey() throws -> String {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrService as String: "co.kr.ansandy.weatherhood.push",
                                    kSecAttrAccount as String: "installation"]
        var read = query
        read[kSecReturnData as String] = true
        var found: CFTypeRef?
        let status = SecItemCopyMatching(read as CFDictionary, &found)
        if status == errSecSuccess, let data = found as? Data, data.count == 32 {
            return data.map { String(format: "%02x", $0) }.joined()
        }
        guard status == errSecItemNotFound else { throw PushError.credential }
        var bytes = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else { throw PushError.credential }
        var create = query
        create[kSecValueData as String] = Data(bytes)
        create[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        guard SecItemAdd(create as CFDictionary, nil) == errSecSuccess else { throw PushError.credential }
        return bytes.map { String(format: "%02x", $0) }.joined()
    }

    private func requestBody(_ value: WeatherAlertPlan) async throws -> [String: String] {
        guard let region = value.region else { throw PushError.region }
        guard let environment = Bundle.main.object(forInfoDictionaryKey: "WeatherhoodAPNSEnvironment") as? String,
              ["development", "production"].contains(environment) else { throw PushError.registration }
        var body = ["deviceToken": try await deviceToken(), "environment": environment, "regionId": region.id]
        if value.morning { body["morning"] = WeatherAlertPlan.time(value.morningMinute) }
        if value.evening { body["evening"] = WeatherAlertPlan.time(value.eveningMinute) }
        return body
    }

    private func sync(_ value: WeatherAlertPlan) async throws {
        var request = URLRequest(url: api.baseURL.appendingPathComponent("api/v1/notifications/subscription"))
        request.httpMethod = value.enabled ? "PUT" : "DELETE"
        request.setValue(try Self.installationKey(), forHTTPHeaderField: "X-Installation-Key")
        if value.enabled {
            request.httpBody = try JSONEncoder().encode(await requestBody(value))
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let _: [String: Bool] = try await api.send(request)
    }

    func save(_ value: WeatherAlertPlan) async throws {
        guard !busy else { throw URLError(.resourceUnavailable) }
        busy = true
        defer { busy = false }
        try await sync(value)
        UserDefaults.standard.set(try JSONEncoder().encode(value), forKey: Self.planKey)
        plan = value
    }

    func handleAppActivation() async {
        guard !handlingActivation else { return }
        handlingActivation = true
        defer { handlingActivation = false }
        guard let authorized = try? await requestAuthorizationIfNeeded(), plan.enabled, !busy else { return }
        busy = true
        defer { busy = false }
        token = nil
        if authorized {
            try? await sync(plan)
        } else {
            var suspended = plan
            suspended.morning = false
            suspended.evening = false
            try? await sync(suspended)
        }
    }

    #if DEBUG || WEATHERHOOD_TESTING
    func sendTest(using session: WeatherSession) async throws {
        var test = WeatherAlertPlan()
        test.region = plan.region ?? Self.selectedRegion
        let body = try await requestBody(test)
        let result: [String: Bool] = try await api.accountRequest("me/notifications/test", method: "POST",
                                                                 token: session.accessToken, body: body)
        guard result["accepted"] == true else { throw PushError.registration }
    }
    #endif
}

struct WeatherAlertSettings: View {
    @EnvironmentObject private var alerts: WeatherNotifications
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var phase
    @State private var draft = WeatherAlertPlan()
    @State private var deniedPeriod: WritableKeyPath<WeatherAlertPlan, Bool>?
    @State private var awaitingSettings = false
    @State private var choosing = false
    @State private var message: String?
    @State private var permissionDenied = false

    var body: some View {
        NavigationStack {
            Form {
                Section("알림 받을 동네") {
                    Button(draft.region?.headerName ?? "동네 선택") { choosing = true }
                }
                Section("한국 시각") {
                    Toggle("아침 · 오늘 날씨", isOn: period(\.morning))
                    if draft.morning { timePicker("아침 시각", minute: $draft.morningMinute) }
                    Toggle("저녁 · 내일 날씨", isOn: period(\.evening))
                    if draft.evening { timePicker("저녁 시각", minute: $draft.eveningMinute) }
                }
                Button("저장") {
                    Task {
                        do { try await alerts.save(draft); dismiss() }
                        catch {
                            message = error.localizedDescription
                            permissionDenied = (error as? PushError) == .permission
                        }
                    }
                }
                .font(WeatherhoodTypography.font(.body, weight: .bold, family: .weeklyPixel))
                .disabled(alerts.busy || (draft.enabled && draft.region == nil))
                if let message {
                    Text(message).font(WeatherhoodTypography.font(.body))
                }
            }
            .font(WeatherhoodTypography.font(.subheadline, family: .weeklyPixel))
            .navigationTitle("날씨 알림")
            .toolbar { Button("닫기") { dismiss() } }
            .sheet(isPresented: $choosing) {
                WeatherRegionSearch(api: WeatherAPI(), region: draft.region, recentRegions: [],
                                    requiresSelection: false) { region, _ in draft.region = region }
            }
        }
        .alert("날씨 알림 권한이 필요해요", isPresented: $permissionDenied) {
            Button("알림 설정 열기") {
                guard let url = URL(string: UIApplication.openNotificationSettingsURLString) else { return }
                awaitingSettings = true
                openURL(url) { if !$0 { awaitingSettings = false } }
            }
            Button("취소", role: .cancel) { deniedPeriod = nil }
        } message: {
            Text("아침·저녁 알림을 받으려면 iPhone 설정에서 웨더후드 알림을 허용해 주세요.")
        }
        .onChange(of: phase) { _, newPhase in
            guard newPhase == .active, awaitingSettings else { return }
            awaitingSettings = false
            Task {
                let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
                if status == .authorized || status == .provisional || status == .ephemeral {
                    if let deniedPeriod { draft[keyPath: deniedPeriod] = true }
                    message = nil
                }
                deniedPeriod = nil
            }
        }
        .onAppear {
            draft = alerts.plan
            if draft.region == nil { draft.region = WeatherNotifications.selectedRegion }
        }
    }

    private func period(_ key: WritableKeyPath<WeatherAlertPlan, Bool>) -> Binding<Bool> {
        Binding(get: { draft[keyPath: key] }, set: { enabled in
            guard enabled else { draft[keyPath: key] = false; return }
            Task {
                do {
                    if try await alerts.requestAuthorizationIfNeeded() {
                        draft[keyPath: key] = true
                    } else {
                        deniedPeriod = key
                        permissionDenied = true
                    }
                } catch { message = error.localizedDescription }
            }
        })
    }

    private func timePicker(_ label: String, minute: Binding<Int>) -> some View {
        let calendar = WeatherClock.calendar
        let start = calendar.startOfDay(for: Date())
        let value = Binding<Date>(
            get: { start.addingTimeInterval(Double(minute.wrappedValue * 60)) },
            set: { minute.wrappedValue = WeatherClock.minute($0) })
        return DatePicker(label, selection: value, displayedComponents: .hourAndMinute)
            .environment(\.timeZone, calendar.timeZone)
    }
}

#if DEBUG || WEATHERHOOD_TESTING
struct WeatherTestPushButton: View {
    @EnvironmentObject private var alerts: WeatherNotifications
    @Environment(\.openURL) private var openURL
    @State private var sending = false
    @State private var showsLogin = false
    @State private var permissionDenied = false
    @State private var status: String?

    var body: some View {
        Button("이 iPhone에 테스트 알림 보내기") {
            status = nil
            permissionDenied = false
            sending = true
            Task {
                do {
                    let authorized = try await alerts.requestAuthorizationIfNeeded()
                    sending = false
                    if !authorized {
                        permissionDenied = true
                    } else if let session = WeatherSession.current() {
                        send(using: session)
                    } else {
                        showsLogin = true
                    }
                } catch {
                    sending = false
                    status = error.localizedDescription
                }
            }
        }
        .font(WeatherhoodTypography.font(.subheadline, weight: .bold, family: .weeklyPixel))
        .disabled(sending)
        .sheet(isPresented: $showsLogin) {
            AppleLoginView(api: WeatherAPI()) { session in
                showsLogin = false
                send(using: session)
            }
        }
        .alert("테스트 알림 권한이 필요해요", isPresented: $permissionDenied) {
            Button("알림 설정 열기") {
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
            }
            Button("취소", role: .cancel) {}
        } message: {
            Text("이 iPhone으로 테스트 알림을 받으려면 웨더후드 알림을 허용해 주세요.")
        }
        if let status { Text(status).font(WeatherhoodTypography.font(.footnote)) }
    }

    private func send(using session: WeatherSession) {
        guard !sending else { return }
        sending = true
        Task {
            defer { sending = false }
            do {
                try await alerts.sendTest(using: session)
                status = "Apple이 테스트 알림을 접수했어요. 알림 센터에서 확인해 주세요."
            } catch let error as WeatherAPIError where error.code == "AUTH001" {
                WeatherSession.clear()
                status = "로그인 기간이 끝났어요. 다시 로그인해 주세요."
                showsLogin = true
            } catch {
                permissionDenied = (error as? PushError) == .permission
                status = error.localizedDescription
            }
        }
    }
}
#endif

struct WeatherAlertDestination: View {
    let route: WeatherAlertRoute
    let close: () -> Void
    @StateObject private var live = LiveWeatherStore()
    @State private var selection: DayDetailSelection?
    @State private var message: String?

    var body: some View {
        Group {
            if let selection {
                DailyWeatherDetail(selection: selection, live: live, onClose: close)
            } else if let message {
                VStack {
                    Text(message)
                    Button("닫기", action: close)
                }
            } else { ProgressView("동네 날씨를 불러오는 중이에요") }
        }
        .task(id: route.id) {
            do {
                let weekly = try await WeatherAPI().weekly(route.regionID)
                guard weekly.region.id == route.regionID,
                      let day = weekly.daily.first(where: { $0.date == route.date }) else {
                    message = "이 날짜의 예보를 확인할 수 없어요."
                    return
                }
                selection = DayDetailSelection(day: day, days: weekly.daily, region: weekly.region)
            } catch { if !Task.isCancelled { message = LiveWeatherStore.message(error) } }
        }
    }
}
