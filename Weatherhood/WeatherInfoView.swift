import SwiftUI

/// Read-only weekly API results. Missing days are never filled with samples.
struct WeatherInfoView: View {
    @ObservedObject var live: LiveWeatherStore
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Label("주간 날씨", systemImage: "calendar")
                    .font(WeatherhoodTypography.font(.title2, weight: .bold))
                if live.region == nil {
                    Text("지역을 선택하면 주간 날씨를 볼 수 있어요.")
                } else if live.loading && live.weekly == nil {
                    ProgressView("주간 날씨 불러오는 중")
                }
                if let error = live.weeklyError {
                    Text(error)
                    Button("다시 불러오기") { live.refresh() }.disabled(live.loading)
                }
                if let weekly = live.weekly {
                    if weekly.daily.isEmpty { Text("제공되는 주간 예보가 없어요.") }
                    ForEach(weekly.daily.sorted { $0.date < $1.date }) { day in
                        row(day)
                        temperatureRange(day)
                        if day.id != weekly.daily.sorted(by: { $0.date < $1.date }).last?.id { Divider() }
                    }
                    Text("확보된 날짜의 예보만 표시해요. —는 정보 없음이에요.")
                        .font(WeatherhoodTypography.font(.caption2))
                }
            }
            .font(WeatherhoodTypography.font(.callout))
            .foregroundStyle(WeatherTheme.ink)
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white.opacity(0.94), in: RoundedRectangle(cornerRadius: 24))
        }
        .scrollIndicators(.hidden)
    }
    private func row(_ day: WeeklyWeather.Day) -> some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            VStack(alignment: .leading, spacing: 4) {
                Text(day.date == live.date ? "오늘" : String(day.date.suffix(5)).replacingOccurrences(of: "-", with: "."))
                    .font(WeatherhoodTypography.font(.body, weight: .bold))
                Text("\(WeatherClock.temperature(day.temperatureMinC)) / \(WeatherClock.temperature(day.temperatureMaxC))")
                    .font(WeatherhoodTypography.font(.caption)).monospacedDigit()
            }.frame(maxWidth: .infinity, alignment: .leading)
            half("오전", value: day.morning)
            half("오후", value: day.afternoon)
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }
    @ViewBuilder private func temperatureRange(_ day: WeeklyWeather.Day) -> some View {
        if let low = day.temperatureMinC, let high = day.temperatureMaxC, low <= high {
            let minimum = live.weekly?.daily.compactMap(\.temperatureMinC).min() ?? low
            let maximum = live.weekly?.daily.compactMap(\.temperatureMaxC).max() ?? high
            GeometryReader { geometry in
                let span = max(1, maximum - minimum)
                let offset = CGFloat((low - minimum) / span) * geometry.size.width
                let width = CGFloat((high - low) / span) * geometry.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(.indigo.opacity(0.12))
                    Capsule().fill(LinearGradient(colors: [.blue, .purple], startPoint: .leading, endPoint: .trailing))
                        .frame(width: min(max(3, width), max(0, geometry.size.width - offset))).offset(x: offset)
                }
            }.frame(height: 5).accessibilityHidden(true)
        }
    }
    private func half(_ title: String, value: WeeklyWeather.HalfDay?) -> some View {
        var effects = WeatherEffectConfiguration(sky: SkyPreviewLevel(apiValue: value?.sky))
        var values = WeatherDeveloperValues()
        values.precipitation = value?.precipitationType ?? "null"
        effects.precipitation = values.displayPrecipitation
        return VStack(spacing: 4) {
            Text(title).font(WeatherhoodTypography.font(.caption2))
            Image(systemName: effects.symbol).font(.title3).foregroundStyle(.indigo).accessibilityHidden(true)
            Text(value == nil ? "—" : effects.title)
                .font(WeatherhoodTypography.font(.caption2))
        }.frame(minWidth: 64)
    }
}
