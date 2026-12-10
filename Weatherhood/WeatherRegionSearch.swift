import SwiftUI
import CoreLocation

struct InlineRegionSearch: View {
    let api: WeatherAPI
    @Binding var query: String
    let focused: FocusState<Bool>.Binding
    var savedIDs: Set<String> = []
    let onSelect: (WeatherRegion) -> Void
    @State private var items: [WeatherRegion] = []
    @State private var hasNext = false
    @State private var page = 0
    @State private var loading = false
    @State private var error: String?
    @State private var completedSearch: String?
    private var search: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                PixelIcon(name: "magnifyingglass", size: 20)
                TextField("구·동 또는 읍·면 검색", text: $query)
                    .font(WeatherhoodTypography.font(.body))
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("region-search-field")
                    .focused(focused)
                    .submitLabel(.search)
                if !query.isEmpty {
                    Button { query = ""; focused.wrappedValue = true } label: {
                        PixelIcon(name: "xmark", size: 14).frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("검색어 지우기")
                }
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 52)
            if !search.isEmpty {
                Divider()
                results.padding(.horizontal, 14)
            }
        }
        .background(Color.white)
        .overlay { Rectangle().strokeBorder(WeeklyPixel.ink.opacity(0.4)).allowsHitTesting(false) }
        .task(id: search) {
            items = []; hasNext = false; page = 0; error = nil
            loading = false; completedSearch = nil
            guard (2...100).contains(search.count) else { return }
            do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
            await load(next: false)
        }
    }

    @ViewBuilder private var results: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !(2...100).contains(search.count) {
                Text(search.count < 2 ? "두 글자 이상 입력해 주세요." : "100자 이하로 입력해 주세요.").padding(.vertical, 14)
            } else {
                ForEach(items) { item in
                    Button {
                        focused.wrappedValue = false
                        onSelect(item)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(item.shortName ?? item.headerName)
                                    .font(WeatherhoodTypography.font(.headline, weight: .bold, family: .weeklyPixel))
                                if savedIDs.contains(item.id) {
                                    Text("저장됨").font(WeatherhoodTypography.font(.caption))
                                }
                            }
                            Text(item.displayAddress ?? item.name)
                                .font(WeatherhoodTypography.font(.subheadline))
                        }
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("region-result-" + item.id)
                    Divider()
                }
                if loading {
                    ProgressView("지역 검색 중").padding(.vertical, 12)
                } else if let error {
                    Text(error).padding(.top, 10)
                    Button("다시 검색") { Task { await load(next: !items.isEmpty) } }.frame(minHeight: 44)
                } else if completedSearch == search && items.isEmpty {
                    Text("검색 결과가 없어요.").padding(.vertical, 14)
                } else if hasNext {
                    Button("더 보기") { Task { await load(next: true) } }.frame(minHeight: 44)
                }
            }
        }
    }

    private func load(next: Bool) async {
        let text = search
        guard !loading, (2...100).contains(text.count) else { return }
        loading = true; error = nil
        do {
            let result = try await api.regions(text, page: next ? page + 1 : 0)
            guard !Task.isCancelled, search == text else { return }
            items = next ? items + result.items.filter { item in !items.contains(where: { $0.id == item.id }) } : result.items
            page = result.page; hasNext = result.hasNext; completedSearch = text
        } catch {
            guard !Task.isCancelled, search == text else { return }
            self.error = LiveWeatherStore.message(error)
        }
        loading = false
    }
}

struct WeatherRegionSearch: View {
    let api: WeatherAPI
    let onSelect: (WeatherRegion) -> Void
    @Environment(\.dismiss) private var dismiss
    @StateObject private var location = CurrentLocationLookup()
    @State private var query = ""
    @FocusState private var focused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("지역 검색").font(WeatherhoodTypography.font(.title, weight: .bold, family: .weeklyPixel))
                    Spacer()
                    Button { dismiss() } label: { PixelIcon(name: "xmark", size: 18).frame(width: 44, height: 44) }
                        .accessibilityLabel("지역 검색 닫기")
                }
                InlineRegionSearch(api: api, query: $query, focused: $focused, onSelect: finish)
                if query.isEmpty {
                    CurrentLocationSection(lookup: location) {
                        location.start(api: api, selected: finish)
                    } search: { focused = true }
                }
            }
            .padding(22)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(WeeklyPixel.paper.ignoresSafeArea())
        .buttonStyle(.plain)
        .foregroundStyle(WeeklyPixel.ink)
        .preferredColorScheme(.light)
        .onChange(of: focused) { if focused { location.cancel() } }
        .onDisappear { location.cancel() }
    }

    private func finish(_ region: WeatherRegion) {
        onSelect(region)
        dismiss()
    }
}

struct WeatherRegionPicker: View {
    @ObservedObject var live: LiveWeatherStore
    let select: (WeatherRegion, Bool) -> Void
    let manage: () -> Void
    @Environment(\.dismiss) private var dismiss
    @StateObject private var location = CurrentLocationLookup()
    @State private var query = ""
    @FocusState private var focused: Bool
    @State private var token = WeatherSession.current()?.accessToken
    @Environment(\.scenePhase) private var phase
    @State private var saved: [WeatherRegion] = []
    @State private var loading = false
    @State private var saving = false
    @State private var savedRevision = 0
    @State private var loadError: String?
    @State private var saveError: String?
    @State private var failedRegion: WeatherRegion?
    private var visibleRegions: [WeatherRegion] { token == nil ? live.guestSavedRegions : saved }

    private var gpsTitle: String {
        guard live.followsCurrentLocation, let region = live.region else { return "현재 위치" }
        return "현재 위치 · " + region.headerName
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("지역 선택")
                        .font(WeatherhoodTypography.font(.title, weight: .bold, family: .weeklyPixel))
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    if live.region != nil {
                        Button { dismiss() } label: {
                            PixelIcon(name: "xmark", size: 18).frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("지역 선택 닫기")
                    }
                }
                InlineRegionSearch(api: live.api, query: $query, focused: $focused,
                                   savedIDs: Set(visibleRegions.map(\.id))) { item in
                    Task { await saveAndSelect(item) }
                }
                if saving { ProgressView("지역 저장 중") }
                if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    CurrentLocationSection(lookup: location, title: gpsTitle, isSelected: live.followsCurrentLocation) {
                        location.start(api: live.api) { select($0, true) }
                    } search: { location.cancel(); focused = true }
                    Divider()
                    if !visibleRegions.isEmpty || loading || loadError != nil {
                        Text("저장한 지역")
                            .font(WeatherhoodTypography.font(.footnote, weight: .bold, family: .weeklyPixel))
                            .accessibilityAddTraits(.isHeader)
                    }
                    ForEach(visibleRegions) { item in
                        let isSelected = !live.followsCurrentLocation && item.id == live.region?.id
                        Button { location.cancel(); select(item, false) } label: {
                            HStack {
                                Text(item.headerName)
                                Spacer()
                                if isSelected { PixelIcon(name: "checkmark", size: 16) }
                            }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .accessibilityLabel(item.displayAddress ?? item.name)
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                    if loading { ProgressView("저장 지역 확인 중") }
                    if let loadError {
                        Text(loadError)
                        Button("다시 불러오기") { Task { await loadSaved() } }.frame(minHeight: 44)
                    }
                }
                Divider()
                Button("지역 관리") { location.cancel(); manage() }.frame(minHeight: 44)
            }
            .padding(22)
        }
        .scrollDismissesKeyboard(.interactively)
        .disabled(saving)
        .background(WeeklyPixel.paper.ignoresSafeArea())
        .font(WeatherhoodTypography.font(.body, family: .weeklyPixel))
        .foregroundStyle(WeeklyPixel.ink)
        .tint(WeeklyPixel.accent)
        .buttonStyle(.plain)
        .preferredColorScheme(.light)
        .interactiveDismissDisabled(live.region == nil || saving)
        .alert("지역 저장", isPresented: Binding(get: { saveError != nil }, set: { if !$0 { saveError = nil } })) {
            if let failedRegion {
                Button("저장 없이 날씨 보기") { select(failedRegion, false) }
            }
            Button("닫기", role: .cancel) {}
        } message: { Text(saveError ?? "") }
        .task(id: token) { await loadSaved() }
        .onReceive(NotificationCenter.default.publisher(for: .weatherSessionChanged)) { _ in updateSession() }
        .onChange(of: phase) { if phase == .active { updateSession() } }
        .onChange(of: focused) { if focused { location.cancel() } }
        .onDisappear { location.cancel() }
    }

    private func updateSession() {
        let current = WeatherSession.current()?.accessToken
        if token != current {
            savedRevision += 1
            saved = []
            token = current
        }
    }

    private func loadSaved() async {
        loadError = nil
        guard let session = WeatherSession.current() else { saved = []; loading = false; return }
        let revision = savedRevision
        loading = true
        defer { if token == session.accessToken { loading = false } }
        do {
            let result = try await live.api.savedRegions(token: session.accessToken)
            guard !Task.isCancelled, savedRevision == revision, session.accessToken == WeatherSession.current()?.accessToken else { return }
            saved = result.items
        } catch {
            guard !Task.isCancelled, savedRevision == revision, session.accessToken == WeatherSession.current()?.accessToken else { return }
            if (error as? WeatherAPIError)?.code == "AUTH001" { WeatherSession.clear(); saved = [] }
            else { loadError = LiveWeatherStore.message(error) }
        }
    }

    private func saveAndSelect(_ region: WeatherRegion) async {
        guard !saving else { return }
        location.cancel()
        saving = true
        defer { saving = false }
        let attemptedToken = token
        guard WeatherSession.current()?.accessToken == attemptedToken else {
            updateSession()
            return
        }
        do {
            if let attemptedToken {
                let result = try await live.api.saveRegion(region.id, token: attemptedToken)
                guard WeatherSession.current()?.accessToken == attemptedToken, !Task.isCancelled else { return }
                savedRevision += 1
                saved = result.items
            } else {
                try live.saveGuestRegion(region)
            }
            select(region, false)
        } catch {
            guard !Task.isCancelled, WeatherSession.current()?.accessToken == attemptedToken else { return }
            if (error as? WeatherAPIError)?.code == "AUTH001" { WeatherSession.clear() }
            failedRegion = region
            saveError = LiveWeatherStore.message(error)
        }
    }
}
