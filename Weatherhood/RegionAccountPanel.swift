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
    }

    static func clear() { SecItemDelete(key as CFDictionary) }
}

private struct SavedRegions: Decodable { let items: [WeatherRegion] }
private struct LoginChallenge: Decodable { let challengeId: String; let nonce: String; let expiresAt: String }

struct RegionAccountPanel: View {
    let api: WeatherAPI
    let selected: WeatherRegion?
    let choose: (WeatherRegion) -> Void
    @State private var items: [WeatherRegion] = []
    @State private var pending: WeatherRegion?
    @State private var loading = false
    @State private var message: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("내 지역").font(WeatherhoodTypography.font(.footnote, weight: .bold, family: .weeklyPixel))
            ForEach(items) { item in
                Button { choose(item) } label: {
                    HStack {
                        Text(item.headerName)
                        Spacer()
                        if item.id == selected?.id { Text("선택 중") }
                    }.frame(minHeight: 44).contentShape(Rectangle())
                }
            }
            if let selected, !items.contains(where: { $0.id == selected.id }) {
                Button("내 지역에 저장") {
                    if let session = WeatherSession.current() {
                        Task { await update(session, saving: selected) }
                    } else { pending = selected }
                }
                .frame(minHeight: 44)
                .foregroundStyle(WeeklyPixel.accent)
                .disabled(loading)
            } else if selected == nil && items.isEmpty && !loading {
                Text("날씨를 볼 지역을 먼저 선택해 주세요.")
            }
            if loading { ProgressView() }
            if let message { Text(message).font(WeatherhoodTypography.font(.footnote)) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task { if let session = WeatherSession.current() { await update(session) } }
        .sheet(item: $pending) { region in
            AppleLoginView(api: api, region: region) { session in
                pending = nil
                Task { await update(session, saving: region) }
            }
        }
    }

    @MainActor private func update(_ session: WeatherSession, saving region: WeatherRegion? = nil) async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        message = nil
        do {
            let response: SavedRegions
            if let region {
                response = try await api.accountRequest("me/regions/" + region.id, method: "PUT", token: session.accessToken)
            } else {
                response = try await api.accountRequest("me/regions", token: session.accessToken)
            }
            items = response.items
        } catch {
            guard !Task.isCancelled else { return }
            if (error as? WeatherAPIError)?.code == "AUTH001" {
                WeatherSession.clear()
                items = []
                message = "로그인 기간이 끝났어요. 다시 로그인해 주세요."
                pending = region
            } else { message = LiveWeatherStore.message(error) }
        }
    }
}

struct AppleLoginView: View {
    let api: WeatherAPI
    var region: WeatherRegion? = nil
    let signedIn: (WeatherSession) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var challenge: LoginChallenge?
    @State private var message: String?
    @State private var exchanging = false
    @State private var attempt = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(region == nil ? "Apple로 로그인" : "내 지역에 저장").font(WeatherhoodTypography.font(.title2, weight: .bold, family: .weeklyPixel))
                Spacer()
                Button { dismiss() } label: { PixelIcon(name: "xmark", size: 18).frame(width: 44, height: 44) }
                    .accessibilityLabel("로그인 닫기").disabled(exchanging)
            }
            if let region { Text("Apple로 로그인하면 \(region.headerName)을 내 지역에 저장해요.") }
            if let challenge, !exchanging {
                SignInWithAppleButton(region == nil ? .signIn : .continue) { request in
                    request.nonce = challenge.nonce
                } onCompletion: { result in
                    switch result {
                    case .success(let authorization):
                        guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                              let identity = credential.identityToken.flatMap({ String(data: $0, encoding: .utf8) }),
                              let code = credential.authorizationCode.flatMap({ String(data: $0, encoding: .utf8) }) else {
                            self.challenge = nil
                            message = "Apple 인증 정보를 받지 못했어요."
                            return
                        }
                        exchanging = true
                        Task {
                            defer { exchanging = false }
                            do {
                                let session: WeatherSession = try await api.accountRequest("auth/apple", method: "POST",
                                    body: ["challengeId": challenge.challengeId, "identityToken": identity, "authorizationCode": code])
                                try session.persist()
                                signedIn(session)
                            } catch {
                                self.challenge = nil
                                message = LiveWeatherStore.message(error)
                            }
                        }
                    case .failure(let error):
                        switch (error as? ASAuthorizationError)?.code {
                        case .canceled:
                            dismiss()
                        case .unknown:
                            // Apple can close its sheet without reporting a specific reason.
                            // Keep the sign-in button available for another attempt.
                            break
                        default:
                            self.challenge = nil
                            message = "Apple 로그인을 완료하지 못했어요."
                        }
                    }
                }
                .frame(height: 50)
            } else if let message {
                Text(message)
                Button("다시 시도") { attempt += 1 }.frame(minHeight: 44)
            } else {
                ProgressView(exchanging ? "로그인 중" : "로그인 준비 중")
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(WeeklyPixel.paper)
        .interactiveDismissDisabled(exchanging)
        .presentationDetents([.medium, .large])
        .task(id: attempt) {
            message = nil
            do { challenge = try await api.accountRequest("auth/apple/challenges", method: "POST") }
            catch { if !Task.isCancelled { message = LiveWeatherStore.message(error) } }
        }
    }
}
