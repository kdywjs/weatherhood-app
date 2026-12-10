import AuthenticationServices
import Security
import SwiftUI

struct WeatherSession: Codable, Sendable {
    let accessToken: String
    let expiresAt: String

    private static var key: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "co.kr.ansandy.weatherhood.session",
         kSecAttrAccount as String: WeatherAPI().baseURL.absoluteString]
    }

    static func current() -> Self? {
        var query = key
        query[kSecReturnData as String] = true
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data, let session = try? JSONDecoder().decode(Self.self, from: data),
              let expiry = WeatherClock.instant(session.expiresAt), expiry > Date() else { return nil }
        return session
    }

    func persist() throws {
        let data = try JSONEncoder().encode(self)
        var entry = Self.key
        entry[kSecValueData as String] = data
        entry[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        var status = SecItemAdd(entry as CFDictionary, nil)
        if status == errSecDuplicateItem {
            status = SecItemUpdate(Self.key as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        }
        guard status == errSecSuccess else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
        NotificationCenter.default.post(name: .weatherSessionChanged, object: nil)
    }

    static func clear() {
        SecItemDelete(key as CFDictionary)
        NotificationCenter.default.post(name: .weatherSessionChanged, object: nil)
    }
}

extension Notification.Name {
    static let weatherSessionChanged = Self("weather.session.changed")
}

private struct LoginChallenge: Decodable { let challengeId: String; let nonce: String; let expiresAt: String }

struct SavedRegionManagementView: View {
    @ObservedObject var live: LiveWeatherStore
    private var api: WeatherAPI { live.api }
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var session = WeatherSession.current()
    @State private var regions: SavedRegions?
    @State private var message: String?
    @State private var busy = false
    @State private var query = ""
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            List {
                Section {
                    InlineRegionSearch(api: api, query: $query, focused: $focused,
                                       savedIDs: Set((session == nil ? live.guestSavedRegions : regions?.items ?? []).map(\.id))) { item in
                        addAndSelect(item)
                    }
                    .buttonStyle(.plain)
                }
                if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    if session == nil {
                        Section("이 기기에 저장한 지역") {
                            if live.guestSavedRegions.isEmpty { Text("저장한 지역이 없어요.") }
                            ForEach(live.guestSavedRegions) { item in
                                HStack {
                                    Text(item.headerName)
                                    Spacer()
                                    Button(role: .destructive) { removeGuest(item) } label: {
                                        PixelIcon(name: "xmark", size: 14).frame(width: 44, height: 44)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("\(item.headerName) 삭제")
                                }
                            }
                        }
                        Section("계정 지역 관리") {
                            AppleLoginButton(api: api) { session = $0 }
                        }
                    } else {
                        if let regions {
                            Section("저장 지역") {
                                if regions.items.isEmpty { Text("저장한 지역이 없어요.") }
                                ForEach(Array(regions.items.enumerated()), id: \.element.id) { index, item in
                                    HStack {
                                        Text(item.headerName)
                                            .accessibilityLabel(item.name)
                                        Spacer()
                                        Menu {
                                            Button("위로 이동") { move(index, by: -1) }.disabled(index == 0)
                                            Button("아래로 이동") { move(index, by: 1) }
                                                .disabled(index == regions.items.count - 1)
                                            Button("삭제", role: .destructive) { change(.remove(item.id)) }
                                        } label: {
                                            PixelIcon(name: "ellipsis.circle", size: 20).frame(minWidth: 44, minHeight: 44)
                                        }
                                        .accessibilityLabel("\(item.headerName) 관리")
                                    }
                                    .swipeActions(allowsFullSwipe: false) {
                                        Button("삭제", role: .destructive) { change(.remove(item.id)) }
                                    }
                                }
                                .onMove { source, destination in
                                    var ids = regions.items.map(\.id)
                                    ids.move(fromOffsets: source, toOffset: destination)
                                    change(.reorder(ids))
                                }
                            }
                            Section("앱을 열 때 볼 기본 지역") {
                                Picker("기본 지역", selection: Binding(
                                    get: { regions.defaultLocation.region?.id },
                                    set: { change(.setDefault($0)) }
                                )) {
                                    Text("현재 위치").tag(nil as String?)
                                    ForEach(regions.items) { item in Text(item.headerName).tag(Optional(item.id)) }
                                }
                                .pickerStyle(.menu)
                            }
                        }
                        if regions == nil, !busy {
                            Button("다시 불러오기") { change(nil) }
                        }
                    }
                }
                if let message { Text(message).accessibilityLabel("지역 관리 안내, " + message) }
                if busy { ProgressView() }
            }
            .disabled(busy)
            .interactiveDismissDisabled(busy)
            .scrollDismissesKeyboard(.interactively)
            .font(WeatherhoodTypography.font(.body, family: .weeklyPixel))
            .preferredColorScheme(.light)
            .navigationTitle("저장 지역 관리")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("닫기") { dismiss() }.disabled(busy) }
                if (regions?.items.count ?? 0) > 1 {
                    ToolbarItem(placement: .primaryAction) { EditButton().disabled(busy) }
                }
            }
        }
        .task(id: session?.accessToken) {
            regions = nil
            guard let session else { return }
            await perform(nil, session: session)
        }
        .task(id: session?.expiresAt) {
            guard let expiry = session.flatMap({ WeatherClock.instant($0.expiresAt) }) else { return }
            do { try await Task.sleep(for: .seconds(max(0, expiry.timeIntervalSinceNow))) } catch { return }
            session = WeatherSession.current()
        }
        .onReceive(NotificationCenter.default.publisher(for: .weatherSessionChanged)) { _ in
            session = WeatherSession.current()
        }
        .onChange(of: phase) { _, value in
            if value == .active { session = WeatherSession.current() }
        }
    }

    private func addAndSelect(_ item: WeatherRegion) {
        guard WeatherSession.current()?.accessToken == session?.accessToken else {
            session = WeatherSession.current()
            return
        }
        if let session {
            Task { await perform(.add(item.id), session: session, selected: item) }
        } else {
            do {
                try live.saveGuestRegion(item)
                live.select(item)
                query = ""
                message = nil
            } catch { message = LiveWeatherStore.message(error) }
        }
    }

    private func removeGuest(_ item: WeatherRegion) {
        do { try live.removeGuestRegion(item.id); message = nil }
        catch { message = LiveWeatherStore.message(error) }
    }

    private func move(_ index: Int, by offset: Int) {
        guard var ids = regions?.items.map(\.id), ids.indices.contains(index + offset) else { return }
        ids.swapAt(index, index + offset)
        change(.reorder(ids))
    }

    private func change(_ operation: SavedRegionChange?) {
        guard !busy else { return }
        guard let session = WeatherSession.current() else {
            self.session = nil
            return
        }
        Task { await perform(operation, session: session) }
    }

    @MainActor private func perform(_ operation: SavedRegionChange?, session: WeatherSession, selected: WeatherRegion? = nil) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        message = nil
        do {
            let result: SavedRegions
            if let operation {
                let updated = try await api.changeSavedRegions(operation, token: session.accessToken)
                result = updated.regions
                message = updated.conflict?.message
            } else {
                result = try await api.savedRegions(token: session.accessToken)
            }
            guard WeatherSession.current()?.accessToken == session.accessToken else {
                self.session = WeatherSession.current()
                return
            }
            regions = result
            if message == nil, let selected, result.items.contains(where: { $0.id == selected.id }) {
                live.select(selected)
                query = ""
            }
        } catch {
            guard !Task.isCancelled, self.session?.accessToken == session.accessToken else { return }
            if (error as? WeatherAPIError)?.code == "AUTH001" {
                if WeatherSession.current()?.accessToken == session.accessToken { WeatherSession.clear() }
                self.session = WeatherSession.current()
            } else { message = LiveWeatherStore.message(error) }
        }
    }
}

struct AppleLoginView: View {
    let api: WeatherAPI
    var region: WeatherRegion? = nil
    let signedIn: (WeatherSession) -> Void
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(region == nil ? "Apple로 로그인" : "내 지역에 저장")
                    .font(WeatherhoodTypography.font(.title2, weight: .bold, family: .weeklyPixel))
                Spacer()
                Button { dismiss() } label: { PixelIcon(name: "xmark", size: 18).frame(width: 44, height: 44) }
                    .accessibilityLabel("로그인 닫기")
            }
            if let region { Text("Apple로 로그인하면 \(region.headerName)을 내 지역에 저장해요.") }
            AppleLoginButton(api: api, continuing: region != nil, cancelled: { dismiss() }, signedIn: signedIn)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(WeeklyPixel.paper)
        .presentationDetents([.medium, .large])
    }
}

struct AppleLoginButton: View {
    let api: WeatherAPI
    var continuing = false
    var cancelled: () -> Void = {}
    let signedIn: (WeatherSession) -> Void
    @Environment(\.authorizationController) private var authorization
    @State private var attempt: UUID?
    @State private var message: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            NativeAppleButton(continuing: continuing) {
                guard attempt == nil else { return }
                message = nil
                attempt = UUID()
            }
            .frame(height: 50)
            .disabled(attempt != nil)
            if attempt != nil { ProgressView("로그인 중") }
            if let message { Text(message).font(WeatherhoodTypography.font(.footnote)) }
        }
        .task(id: attempt) {
            guard attempt != nil else { return }
            defer { attempt = nil }
            do {
                let challenge: LoginChallenge = try await api.accountRequest("auth/apple/challenges", method: "POST")
                try Task.checkCancellation()
                let request = ASAuthorizationAppleIDProvider().createRequest()
                request.nonce = challenge.nonce
                guard case let .appleID(credential) = try await authorization.performRequest(request),
                      let identity = credential.identityToken.flatMap({ String(data: $0, encoding: .utf8) }),
                      let code = credential.authorizationCode.flatMap({ String(data: $0, encoding: .utf8) }) else {
                    message = "Apple 인증 정보를 받지 못했어요."
                    return
                }
                try Task.checkCancellation()
                let session: WeatherSession = try await api.accountRequest("auth/apple", method: "POST",
                    body: ["challengeId": challenge.challengeId, "identityToken": identity, "authorizationCode": code])
                try Task.checkCancellation()
                try session.persist()
                signedIn(session)
            } catch {
                guard !Task.isCancelled else { return }
                if (error as? ASAuthorizationError)?.code == .canceled { cancelled() }
                else { message = LiveWeatherStore.message(error) }
            }
        }
    }
}

private struct NativeAppleButton: UIViewRepresentable {
    let continuing: Bool
    let tapped: () -> Void

    func makeUIView(context: Context) -> ASAuthorizationAppleIDButton {
        let button = ASAuthorizationAppleIDButton(type: continuing ? .continue : .signIn, style: .black)
        button.addAction(UIAction { _ in tapped() }, for: .touchUpInside)
        return button
    }

    func updateUIView(_ button: ASAuthorizationAppleIDButton, context: Context) {
        button.isEnabled = context.environment.isEnabled
    }
}
