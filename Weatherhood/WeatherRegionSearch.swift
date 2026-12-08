import SwiftUI

struct WeatherRegionSearch: View {
    let api: WeatherAPI
    let region: WeatherRegion?
    let recentRegions: [WeatherRegion]
    var requiresSelection = false
    var onSelect: (WeatherRegion, Bool) -> Void
    @Environment(\.dismiss) private var dismiss
    @StateObject private var location = CurrentLocationLookup()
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
                    Text("지역 선택")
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

                if search.isEmpty, let region {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("선택한 지역").font(WeatherhoodTypography.font(.caption, family: .weeklyPixel))
                        Text(region.headerName).font(WeatherhoodTypography.font(.title2, weight: .bold, family: .weeklyPixel))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 4)
                    Divider()
                }
                if search.isEmpty && !searchFocused {
                    RegionAccountPanel(api: api, selected: region) { item in
                        location.cancel()
                        onSelect(item, true)
                        dismiss()
                    }
                    Divider()
                    previousRegions
                    Divider()
                }
                CurrentLocationSection(lookup: location) {
                    searchFocused = false
                    location.start(api: api) { region in
                        onSelect(region, false)
                        dismiss()
                    }
                } search: {
                    location.cancel()
                    searchFocused = true
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(22)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(WeeklyPixel.paper.ignoresSafeArea())
        .buttonStyle(.plain)
        .font(WeatherhoodTypography.font(.subheadline, family: .weeklyPixel))
        .foregroundStyle(WeeklyPixel.ink)
        .tint(WeeklyPixel.accent)
        .onChange(of: searchFocused) { _, focused in if focused { location.cancel() } }
        .onDisappear { location.cancel() }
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
                    location.cancel()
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
                    Button {
                        location.cancel()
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
