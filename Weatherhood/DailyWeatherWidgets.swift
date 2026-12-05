import SwiftUI

struct DailyWeatherWidgets: View {
    @ObservedObject var live: LiveWeatherStore
    let regionID: String
    let date: String
    @State private var timeline: WeatherTimeline?
    @State private var loadMessage: String?

    private var today: TodayWeather? {
        guard let today = live.today, today.region.id == regionID, today.date == date else { return nil }
        return today
    }

    private var forecast: (any HourlyWeatherDay)? {
        if let today { return today }
        if let tomorrow = live.tomorrow, tomorrow.region.id == regionID, tomorrow.date == date { return tomorrow }
        return timeline
    }

    var body: some View {
        VStack(spacing: 14) {
            card("시간별 강수확률") {
                if let forecast {
                    HourlyProbabilityChart(values: (0..<24).map { hour in
                        guard let value = forecast.hour(at: hour * 60)?.precipitationProbabilityPercent,
                              (0...100).contains(value) else { return nil }
                        return value
                    })
                } else {
                    availability
                }
            }
            card("일출·일몰") {
                if let forecast {
                    ViewThatFits(in: .horizontal) {
                        HStack { solarTime("일출", forecast.daily.sunriseAt); Spacer(); solarTime("일몰", forecast.daily.sunsetAt) }
                        VStack(alignment: .leading, spacing: 8) {
                            solarTime("일출", forecast.daily.sunriseAt)
                            solarTime("일몰", forecast.daily.sunsetAt)
                        }
                    }
                } else {
                    availability
                }
            }
            if let forecast {
                let air = (0..<24).compactMap { forecast.hour(at: $0 * 60)?.airQuality }
                    + [today?.current.airQuality].compactMap { $0 }
                let pm10 = latest(air.compactMap(\.pm10))
                let pm25 = latest(air.compactMap(\.pm25))
                if pm10 != nil || pm25 != nil || date == WeatherClock.dateKey() {
                    card("미세먼지") {
                        particle("미세먼지 (PM10)", pm10)
                        Divider()
                        particle("초미세먼지 (PM2.5)", pm25)
                    }
                }
            }
        }
        .task {
            guard forecast == nil else { return }
            do {
                let response = try await live.api.timeline(regionID, date: date)
                try Task.checkCancellation()
                guard response.matches(regionID: regionID, date: date) else { throw URLError(.cannotParseResponse) }
                timeline = response
            } catch {
                guard !Task.isCancelled else { return }
                if (error as? WeatherAPIError)?.code == "UNSUPPORTED_FORECAST_DATE" {
                    loadMessage = "이 날짜의 상세 자료가 없어요."
                } else {
                    loadMessage = "자료를 불러오지 못했어요."
                }
            }
        }
    }

    @ViewBuilder private var availability: some View {
        if let loadMessage { Text(loadMessage) } else { ProgressView("불러오는 중") }
    }

    private func solarTime(_ label: String, _ stamp: String?) -> some View {
        let instant = WeatherClock.instant(stamp)
        let value = instant.map { WeatherClock.dateKey($0) == date } == true ? WeatherClock.timeLabel(stamp) : "—"
        return VStack(alignment: .leading, spacing: 3) {
            Text(label)
            Text(value).font(WeatherhoodTypography.font(.headline, weight: .bold, family: .weeklyPixel))
        }
    }

    private func latest(_ particles: [WeatherAirQuality.Particle]) -> WeatherAirQuality.Particle? {
        particles.compactMap { particle -> (Date, WeatherAirQuality.Particle)? in
            guard let end = WeatherClock.instant(particle.periodEnd), (WeatherClock.dateKey(end) == date || (today != nil && end <= Date())),
                  particle.concentration != nil || particle.grade != nil else { return nil }
            return (end, particle)
        }.max { $0.0 < $1.0 }?.1
    }

    private func particle(_ label: String, _ item: WeatherAirQuality.Particle?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(WeatherhoodTypography.font(.footnote, weight: .bold, family: .weeklyPixel))
            if let item {
                let grade = ["good": "좋음", "moderate": "보통", "bad": "나쁨", "very_bad": "매우 나쁨"]
                let concentration = item.concentration.map { "\($0.formatted()) µg/m³" }
                Text([item.grade.flatMap { grade[$0] }, concentration].compactMap { $0 }.joined(separator: " · "))
                let day = WeatherClock.instant(item.periodEnd).map { WeatherClock.dateKey($0) }
                let prefix = day.flatMap { $0 == date ? nil : $0 + " " } ?? ""
                Text("\(prefix)\(WeatherClock.timeLabel(item.periodEnd)) 관측 기준")
                    .font(WeatherhoodTypography.font(.caption, family: .weeklyPixel))
            } else { Text("관측 정보 없음") }
        }
    }

    private func card<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(WeatherhoodTypography.font(.headline, weight: .bold, family: .weeklyPixel))
                .accessibilityAddTraits(.isHeader)
            content()
        }
        .font(WeatherhoodTypography.font(.footnote, family: .weeklyPixel))
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .weeklyPixelPanel(fill: .white)
    }
}

private struct HourlyProbabilityChart: View {
    let values: [Double?]
    @State private var selectedHour: Int?

    var body: some View {
        if let peak = values.compactMap({ $0 }).max(), let first = values.firstIndex(of: peak) {
            VStack(alignment: .leading, spacing: 8) {
                Text(peak == 0 ? "제공된 모든 시간대 0%" : "\(first)시에 가장 높아요 · \(peak.formatted())%")
                    .font(WeatherhoodTypography.font(.subheadline, weight: .bold, family: .weeklyPixel))
                Text(selectedHour.map(reading) ?? "그래프를 누르거나 좌우로 움직여 보세요")
                    .font(WeatherhoodTypography.font(.caption, family: .weeklyPixel))
                HStack(alignment: .top, spacing: 6) {
                    VStack(spacing: 6) {
                        plot.frame(height: 80)
                        HStack {
                            Text("0시")
                            Spacer()
                            Text("12시")
                            Spacer()
                            Text("23시")
                        }
                    }
                    Text("100%").hidden()
                        .frame(height: 80)
                        .overlay {
                            GeometryReader { bounds in
                                ForEach([100, 50, 0], id: \.self) { percent in
                                    Text("\(percent)%")
                                        .fixedSize()
                                        .position(x: bounds.size.width / 2,
                                                  y: bounds.size.height * CGFloat(100 - percent) / 100)
                                }
                            }
                        }
                }
                .font(WeatherhoodTypography.font(.caption, family: .weeklyPixel))
                .padding(.top, 6)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("시간별 강수확률")
            .accessibilityValue(reading(selectedHour ?? first))
            .accessibilityAdjustableAction { direction in
                let hour = selectedHour ?? first
                if direction == .increment { selectedHour = min(values.count - 1, hour + 1) }
                if direction == .decrement { selectedHour = max(0, hour - 1) }
            }
        } else {
            Text("시간별 강수확률 정보가 없어요.")
        }
    }

    private var plot: some View {
        GeometryReader { bounds in
            let step = bounds.size.width / CGFloat(values.count)
            ZStack {
                WeeklyPixel.paper
                Canvas { context, size in
                    var grid = Path()
                    for hour in values.indices where hour.isMultiple(of: 3) || hour == values.count - 1 {
                        let x = (CGFloat(hour) + 0.5) * step
                        grid.move(to: CGPoint(x: x, y: 0))
                        grid.addLine(to: CGPoint(x: x, y: size.height))
                    }
                    for y in [CGFloat.zero, size.height / 2, size.height] {
                        grid.move(to: CGPoint(x: 0, y: y))
                        grid.addLine(to: CGPoint(x: size.width, y: y))
                    }
                    context.stroke(grid, with: .color(WeeklyPixel.tile), lineWidth: 1)
                }
                HStack(alignment: .bottom, spacing: 0) {
                    ForEach(values.indices, id: \.self) { hour in
                        ZStack(alignment: .bottom) {
                            if selectedHour == hour {
                                Rectangle().fill(WeeklyPixel.highlight)
                            }
                            if let value = values[hour] {
                                Rectangle().fill(WeeklyPixel.accent)
                                    .frame(width: step * 0.7, height: max(2, bounds.size.height * CGFloat(value / 100)))
                            } else {
                                Text("–")
                            }
                        }
                        .frame(width: step, height: bounds.size.height, alignment: .bottom)
                    }
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { selectHour(at: $0.x, step: step) }
            .simultaneousGesture(DragGesture(minimumDistance: 6).onChanged { drag in
                guard abs(drag.translation.width) > abs(drag.translation.height) else { return }
                selectHour(at: drag.location.x, step: step)
            })
        }
    }

    private func selectHour(at x: CGFloat, step: CGFloat) {
        guard step > 0 else { return }
        selectedHour = min(values.count - 1, max(0, Int(x / step)))
    }

    private func reading(_ hour: Int) -> String {
        let probability = values[hour].map { "\($0.formatted())%" } ?? "정보 없음"
        return "\(hour)시 · \(probability)"
    }
}
