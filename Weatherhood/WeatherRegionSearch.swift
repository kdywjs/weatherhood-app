import SwiftUI
import CoreLocation

struct WeatherRegionSearch: View {
    let api: WeatherAPI
    let region: WeatherRegion?
    let recentRegions: [WeatherRegion]
    var requiresSelection = false
    var onSelect: (WeatherRegion, Bool) -> Void
    var offersCurrentLocation = true
    @StateObject private var location = CurrentLocationLookup()
    @Environment(\.dismiss) private var dismiss
    var onSave: ((WeatherRegion) -> Void)? = nil
    var savedIDs: Set<String> = []
    @FocusState private var searchFocused: Bool
    @State private var query = ""
    @State private var items: [WeatherRegion] = []
    @State private var hasNext = false
    @State private var page = 0
    @State private var loading = false
    @State private var error: String?
    @State private var completedSearch: String?
    private var search: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("지역 검색")
                        .font(WeatherhoodTypography.font(.title, weight: .bold, family: .weeklyPixel))
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    if !requiresSelection {
                        Button { dismiss() } label: {
                            PixelIcon(name: "xmark", size: 18).frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("지역 선택 닫기")
                    }
                }
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 10) {
                        PixelIcon(name: "magnifyingglass", size: 20)
                        TextField("구·동 또는 읍·면 검색", text: $query)
                            .font(WeatherhoodTypography.font(.body))
                            .autocorrectionDisabled()
                            .focused($searchFocused)
                            .submitLabel(.search)
                        if !query.isEmpty {
                            Button { query = ""; searchFocused = true } label: {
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
                .background(Color.white, in: RoundedRectangle(cornerRadius: 6))
                .overlay {
                    RoundedRectangle(cornerRadius: 6).strokeBorder(WeeklyPixel.tile, lineWidth: 1)
                        .allowsHitTesting(false)
                }

                if search.isEmpty, !recentRegions.isEmpty {
                    previousRegions
                }
                if offersCurrentLocation, search.isEmpty {
                    CurrentLocationSection(lookup: location) {
                        location.start(api: api) { region in
                            onSelect(region, false)
                            dismiss()
                        }
                    } search: {
                        location.cancel()
                        searchFocused = true
                    }
                }
            }
            .padding(22)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(WeeklyPixel.paper.ignoresSafeArea())
        .buttonStyle(.plain)
        .font(WeatherhoodTypography.font(.subheadline, family: .weeklyPixel))
        .foregroundStyle(WeeklyPixel.ink)
        .tint(WeeklyPixel.accent)
        .onDisappear { location.cancel() }
        .onChange(of: searchFocused) { _, focused in
            if focused { location.cancel() }
        }
        .task(id: search) {
            items = []; hasNext = false; page = 0; error = nil
            loading = false; completedSearch = nil
            guard (2...100).contains(search.count) else { return }
            do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
            await load(next: false)
        }
        .interactiveDismissDisabled(requiresSelection)
        .preferredColorScheme(.light)
    }
    private var previousRegions: some View {
        let alternatives = recentRegions.filter { $0.id != region?.id }
        return VStack(alignment: .leading, spacing: 0) {
            Text("최근 선택한 지역")
                .font(WeatherhoodTypography.font(.footnote, weight: .bold, family: .weeklyPixel))
                .accessibilityAddTraits(.isHeader)
                .padding(.vertical, 10)
            ForEach(alternatives) { item in
                Divider()
                Button {
                    onSelect(item, true)
                    dismiss()
                } label: {
                    HStack {
                        Text(item.headerName)
                        Spacer()
                        PixelIcon(name: "chevron.right", size: 16)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .accessibilityLabel(item.displayAddress ?? item.name)
            }
            if alternatives.isEmpty {
                Text("다른 동네를 선택하면 여기에 표시돼요.")
                    .font(WeatherhoodTypography.font(.subheadline))
                    .padding(.bottom, 10)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)

    }

    @ViewBuilder private var results: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !(2...100).contains(search.count) {
                Text(search.count < 2 ? "두 글자 이상 입력해 주세요." : "100자 이하로 입력해 주세요.").padding(.vertical, 14)
            } else {
                ForEach(items) { item in
                    HStack {
                        Button {
                            onSelect(item, true)
                            dismiss()
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.shortName ?? item.headerName)
                                    .font(WeatherhoodTypography.font(.headline, weight: .bold, family: .weeklyPixel))
                                Text(item.displayAddress ?? item.name)
                                    .font(WeatherhoodTypography.font(.subheadline))
                            }
                            .padding(.vertical, 10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        if let onSave {
                            if savedIDs.contains(item.id) {
                                Text("저장됨").font(WeatherhoodTypography.font(.caption))
                            } else {
                                Button { onSave(item) } label: {
                                    Image(systemName: "bookmark").frame(width: 44, height: 44)
                                }
                                .accessibilityLabel("\(item.headerName) 내 지역에 저장")
                            }
                        }
                    }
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

struct WeatherRegionPicker: View {
    @ObservedObject var live: LiveWeatherStore
    let autoLocate: Bool
    let select: (WeatherRegion, Bool) -> Void
    let manage: () -> Void
    @Environment(\.dismiss) private var dismiss
    @StateObject private var location = CurrentLocationLookup()
    @State private var searching = false
    @State private var interacted = false
    @State private var saved: [WeatherRegion] = []
    @State private var loading = false
    @State private var saving = false
    @State private var savedRevision = 0
    @State private var loadError: String?
    @State private var saveError: String?
    @State private var loginForRegion: WeatherRegion?

    private var gpsTitle: String {
        guard live.followsCurrentLocation, let region = live.region else { return "현재 위치" }
        return "현재 위치 · " + region.headerName
    }

    var body: some View {
        NavigationStack {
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
                    CurrentLocationSection(lookup: location, title: gpsTitle, isSelected: live.followsCurrentLocation) {
                        interacted = true
                        location.start(api: live.api) { select($0, true) }
                    } search: { showSearch() }
                    Divider()
                    if !saved.isEmpty || loading || loadError != nil {
                        Text("저장한 지역")
                            .font(WeatherhoodTypography.font(.footnote, weight: .bold, family: .weeklyPixel))
                            .accessibilityAddTraits(.isHeader)
                    }
                    ForEach(saved) { item in
                        let isSelected = !live.followsCurrentLocation && item.id == live.region?.id
                        Button { interacted = true; location.cancel(); select(item, false) } label: {
                            HStack {
                                Text(item.headerName)
                                Spacer()
                                if isSelected { Image(systemName: "checkmark") }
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
                    Button { showSearch() } label: {
                        Label("다른 지역 검색", systemImage: "magnifyingglass").frame(minHeight: 44)
                    }
                    Divider()
                    Button("지역 관리") { interacted = true; location.cancel(); manage() }.frame(minHeight: 44)
                }
                .padding(22)
            }
            .navigationDestination(isPresented: $searching) {
                WeatherRegionSearch(api: live.api, region: live.region, recentRegions: live.recentRegions,
                                    onSelect: { region, _ in select(region, false) },
                                    offersCurrentLocation: false, onSave: { region in
                                        if let session = WeatherSession.current() { Task { await save(region, using: session) } }
                                        else { loginForRegion = region }
                                    }, savedIDs: Set(saved.map(\.id)))
                    .navigationBarBackButtonHidden()
                    .disabled(saving)
            }
            .background(WeeklyPixel.paper.ignoresSafeArea())
        }
        .font(WeatherhoodTypography.font(.body, family: .weeklyPixel))
        .foregroundStyle(WeeklyPixel.ink)
        .tint(WeeklyPixel.accent)
        .buttonStyle(.plain)
        .preferredColorScheme(.light)
        .interactiveDismissDisabled(live.region == nil)
        .sheet(item: $loginForRegion) { region in
            AppleLoginView(api: live.api, region: region) { session in
                loginForRegion = nil
                Task { await save(region, using: session) }
            }
        }
        .alert("지역 저장", isPresented: Binding(get: { saveError != nil }, set: { if !$0 { saveError = nil } })) {
            Button("확인", role: .cancel) {}
        } message: { Text(saveError ?? "") }
        .task { await loadSaved() }
        .task {
            guard autoLocate else { return }
            let status = await CurrentLocationPermission.shared.requestIfNeeded()
            guard !Task.isCancelled, !interacted, status == .authorizedWhenInUse || status == .authorizedAlways else { return }
            location.start(api: live.api) { select($0, true) }
        }
        .onDisappear { location.cancel() }
    }

    private func showSearch() {
        interacted = true
        location.cancel()
        searching = true
    }

    private func loadSaved() async {
        guard !loading else { return }
        loadError = nil
        guard let session = WeatherSession.current() else { saved = []; return }
        let revision = savedRevision
        loading = true
        defer { loading = false }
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

    private func save(_ region: WeatherRegion, using session: WeatherSession) async {
        guard !saving else { return }
        saving = true
        defer { saving = false }
        do {
            let result = try await live.api.saveRegion(region.id, token: session.accessToken)
            guard session.accessToken == WeatherSession.current()?.accessToken else { return }
            savedRevision += 1
            loadError = nil
            saved = result.items
        } catch {
            guard !Task.isCancelled, session.accessToken == WeatherSession.current()?.accessToken else { return }
            if (error as? WeatherAPIError)?.code == "AUTH001" {
                WeatherSession.clear()
                saved = []
                loginForRegion = region
            } else { saveError = LiveWeatherStore.message(error) }
        }
    }
}
