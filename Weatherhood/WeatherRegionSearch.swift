import SwiftUI

struct WeatherRegionSearch: View {
    let api: WeatherAPI
    var requiresSelection = false
    var onSelect: (WeatherRegion) -> Void
    @Environment(\.dismiss) private var dismiss
    @StateObject private var location = CurrentLocationLookup()
    @FocusState private var searchFocused: Bool
    @State private var query = ""
    @State private var items: [WeatherRegion] = []
    @State private var hasNext = false
    @State private var page = 0
    @State private var loading = false
    @State private var error: String?
    private var search: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            List {
                CurrentLocationSection(lookup: location) {
                    searchFocused = false
                    location.start(api: api) { region in
                        onSelect(region)
                        dismiss()
                    }
                } search: {
                    location.cancel()
                    searchFocused = true
                }
                Section {
                    TextField("지역명 검색 · 예: 중구 명동", text: $query)
                        .autocorrectionDisabled()
                        .focused($searchFocused)
                    Text(requiresSelection ? "시작하려면 현재 위치를 확인하거나 지역을 검색해 선택해 주세요. 선택한 지역은 다음 실행에도 유지돼요." : "날씨를 볼 지역을 선택해 주세요.")
                        .font(WeatherhoodTypography.font(.subheadline)).foregroundStyle(.secondary)
                }
                if loading { ProgressView("지역 검색 중") }
                if let error {
                    Text(error).foregroundStyle(.secondary)
                    Button("다시 검색") { Task { await load(next: false) } }
                }
                if search.count < 2 {
                    Text("지역명을 두 글자 이상 입력해 주세요.")
                } else if !loading && error == nil && items.isEmpty {
                    Text("검색 결과가 없어요.")
                }
                ForEach(items) { region in
                    Button {
                        location.cancel()
                        onSelect(region)
                        dismiss()
                    } label: {
                        Text(region.displayAddress ?? region.name)
                            .foregroundStyle(WeatherTheme.ink)
                    }
                }
                if hasNext {
                    Button("더 보기") { Task { await load(next: true) } }.disabled(loading)
                }
            }
            .font(WeatherhoodTypography.font(.body))
            .scrollContentBackground(.hidden)
            .background(PixelPalette.cream)
            .tint(PixelPalette.violet)
            .navigationTitle("지역 선택")
            .toolbar {
                if !requiresSelection {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("닫기") { location.cancel(); dismiss() }
                    }
                }
            }
            .onChange(of: searchFocused) { _, focused in if focused { location.cancel() } }
            .onDisappear { location.cancel() }
            .task(id: search) {
                items = []; hasNext = false; page = 0; error = nil
                loading = false
                guard (2...100).contains(search.count) else { return }
                do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
                await load(next: false)
            }
        }
        .interactiveDismissDisabled(requiresSelection)
        .preferredColorScheme(.light)
    }
    private func load(next: Bool) async {
        let text = search
        guard (2...100).contains(text.count) else { return }
        loading = true; error = nil
        do {
            let result = try await api.regions(text, page: next ? page + 1 : 0)
            guard !Task.isCancelled, search == text else { return }
            items = next ? items + result.items.filter { item in !items.contains(where: { $0.id == item.id }) } : result.items
            page = result.page; hasNext = result.hasNext
        } catch {
            guard !Task.isCancelled, search == text else { return }
            self.error = LiveWeatherStore.message(error)
        }
        loading = false
    }
}
