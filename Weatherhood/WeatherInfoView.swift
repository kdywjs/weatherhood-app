import SwiftUI
import Charts

struct WeatherInfoView: View {
    @State private var detail: DayDetailSelection?
    @ObservedObject var live: LiveWeatherStore
    let presentation: WeeklyPresentation
    let isPresented: Bool
    let chooseRegion: () -> Void
    let close: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @ScaledMetric(relativeTo: .caption) private var hourWidth = 56.0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Button(action: chooseRegion) {
                            HStack(spacing: 4) {
                                Text(live.region?.displayAddress ?? live.region?.name ?? "지역 선택")
                                Image(systemName: "chevron.down").imageScale(.small)
                            }
                            .frame(minHeight: 32)
                        }
                        .buttonStyle(.plain)
                        .font(WeatherhoodTypography.font(.footnote, weight: .bold, family: .weeklyPixel))
                        Text("주간 날씨").font(WeatherhoodTypography.font(.largeTitle, weight: .bold, family: .weeklyPixel))
                    }
                    Spacer(minLength: 0)
                    if let summary = presentation.summary {
                        WeeklyForecastSprite(presentation.effects).frame(0)
                            .scaleEffect(2)
                            .frame(width: 64, height: 64)
                            .accessibilityLabel(summary)
                    }
                }
                .foregroundStyle(Color.white)
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .weeklyPixelPanel(fill: WeeklyPixel.ink)
                .simultaneousGesture(returnToHome)
                if live.region != nil {
                    hourlyCard
                    weeklyCard.simultaneousGesture(returnToHome)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
        .foregroundStyle(WeeklyPixel.ink)
        .font(WeatherhoodTypography.font(.callout, family: .weeklyPixel))
        .accessibilityAction(named: "주간 날씨 닫기", close)
        .sheet(item: $detail) { selection in
            DailyWeatherDetail(selection: selection)
                .presentationDragIndicator(.visible)
        }
        .onChange(of: live.region?.id) { detail = nil }
    }

    private var returnToHome: some Gesture {
        DragGesture(minimumDistance: 30).onEnded { drag in
            if drag.translation.width > 60 && drag.translation.width > abs(drag.translation.height) * 1.5 {
                close()
            }
        }
    }

    private var hourlyCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("시간별 날씨").font(WeatherhoodTypography.font(.footnote, weight: .bold, family: .weeklyPixel))
                .padding(.horizontal, 14)
            if live.today != nil || live.tomorrow != nil {
                TimelineView(.everyMinute) { context in
                    hourlyStrip(now: context.date)
                    if WeatherClock.minute(context.date) >= 60, let error = live.timelineError {
                        status(error, title: "내일 시간별 예보", retryAt: live.timelineRetryAt)
                    }
                }
            }
            if live.today == nil {
                status(live.todayError, title: "오늘 시간별 예보", retryAt: live.todayRetryAt).padding(.horizontal, 14)
            }
        }
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .weeklyPixelPanel(fill: WeeklyPixel.paper)
    }

    private func hourlyStrip(now: Date) -> some View {
        let hours = WeatherClock.hourlyWindow(from: now)
        return ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 4) {
                    ForEach(hours.indices, id: \.self) { offset in
                        let instant = hours[offset]
                        let date = WeatherClock.dateKey(instant)
                        let minute = WeatherClock.minute(instant)
                        let hour = minute / 60
                        let day: (any HourlyWeatherDay)? = date == live.today?.date ? live.today :
                            (date == live.tomorrow?.date ? live.tomorrow : nil)
                        let entry = day?.hour(at: minute)
                        let phase = day?.solarPhase(regionID: live.region?.id ?? "", selectedDate: date,
                                                    minute: offset == 0 ? WeatherClock.minute(now) : minute) ?? .unknown
                        let condition = WeatherEffectConfiguration(skyCode: entry?.sky,
                                                                   precipitationType: entry?.precipitationType,
                                                                   solarPhase: phase)
                        VStack(spacing: 5) {
                            Text(offset == 0 ? "지금" : (hour == 0 ? "내일 0시" : "\(hour)시"))
                                .font(WeatherhoodTypography.font(.caption, weight: offset == 0 ? .bold : .regular, family: .weeklyPixel))
                            icon(condition, animate: offset == 0 && isPresented)
                                .overlay(alignment: .topTrailing) {
                                    if entry?.lightningExpected == true {
                                        Image(systemName: "bolt.fill")
                                            .font(.caption2.bold())
                                            .accessibilityLabel("낙뢰 예상")
                                    }
                                }
                            Text(WeatherClock.temperature(entry?.temperatureC))
                                .font(WeatherhoodTypography.font(.callout, weight: .bold, family: .weeklyPixel))
                        }
                        .padding(.vertical, 8)
                        .frame(width: hourWidth)
                        .background(offset == 0 ? WeeklyPixel.highlight : WeeklyPixel.tile)
                        .accessibilityElement(children: .combine)
                        .id(offset)
                    }
                }.padding(.horizontal, 6)
            }.scrollIndicators(.hidden)
            .onChange(of: isPresented, initial: true) { _, visible in
                if visible { proxy.scrollTo(0, anchor: .leading) }
            }
        }
    }

    @ViewBuilder private var weeklyCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("날짜별 날씨")
                .font(WeatherhoodTypography.font(.footnote, weight: .bold, family: .weeklyPixel))
                .padding(.top, 12)
            if let weekly = live.weekly, !weekly.daily.isEmpty {
                let days = weekly.daily.sorted { $0.date < $1.date }
                let minimum = days.compactMap(\.temperatureMinC).min()
                let maximum = days.compactMap(\.temperatureMaxC).max()
                Grid(alignment: .center, horizontalSpacing: 6, verticalSpacing: 0) {
                    if !typeSize.isAccessibilitySize {
                        GridRow {
                            Text("날짜").gridColumnAlignment(.leading)
                            Text("오전")
                            Text("오후")
                            Text("최저")
                            Color.clear.frame(height: 1)
                            Text("최고")
                        }
                        .font(WeatherhoodTypography.font(.caption2, family: .weeklyPixel))
                        .frame(minHeight: 36)
                        Rectangle().fill(WeeklyPixel.tile).frame(height: 2).gridCellUnsizedAxes(.horizontal)
                    }
                    ForEach(days) { day in
                        if day.id != days.first?.id { Rectangle().fill(WeeklyPixel.tile).frame(height: 2).gridCellUnsizedAxes(.horizontal) }
                        Group {
                            if typeSize.isAccessibilitySize {
                                VStack(alignment: .leading, spacing: 6) {
                                    dateLabel(day)
                                    Text("오전 \(day.morning?.effects.title ?? "정보 없음") · 오후 \(day.afternoon?.effects.title ?? "정보 없음")")
                                    Text("최저 \(WeatherClock.temperature(day.temperatureMinC)) · 최고 \(WeatherClock.temperature(day.temperatureMaxC))")
                                }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
                            } else {
                                GridRow {
                                    dateLabel(day).frame(maxWidth: .infinity, alignment: .leading)
                                    icon(day.morning?.effects).frame(minWidth: 34).accessibilityLabel("오전 \(day.morning?.effects.title ?? "정보 없음")")
                                    icon(day.afternoon?.effects).frame(minWidth: 34).accessibilityLabel("오후 \(day.afternoon?.effects.title ?? "정보 없음")")
                                    Text(WeatherClock.temperature(day.temperatureMinC)).frame(minWidth: 32)
                                    range(day, minimum: minimum, maximum: maximum)
                                    Text(WeatherClock.temperature(day.temperatureMaxC))
                                        .font(WeatherhoodTypography.font(.callout, weight: .bold, family: .weeklyPixel)).frame(minWidth: 32)
                                }
                                .frame(minHeight: 53)
                            }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture { detail = DayDetailSelection(day: day, days: days, region: weekly.region.name) }
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(.isButton)
                        .accessibilityHint("이 날짜의 상세 날씨 열기")
                        .accessibilityIdentifier("weekly-day-" + day.date)
                    }
                }
                .font(WeatherhoodTypography.font(.footnote, family: .weeklyPixel))
                .monospacedDigit()
            } else {
                status(live.weeklyError, title: "주간 예보", retryAt: live.weeklyRetryAt).padding(.vertical, 12)
            }
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .weeklyPixelPanel(fill: WeeklyPixel.paper)
    }

    private func dateLabel(_ day: WeeklyWeather.Day) -> some View {
        let weekday = WeatherClock.day(day.date).map {
            ["일","월","화","수","목","금","토"][WeatherClock.calendar.component(.weekday, from: $0) - 1]
        }
        return VStack(alignment: .leading, spacing: 2) {
            Text(day.date == live.date ? "오늘" : weekday ?? day.date).font(WeatherhoodTypography.font(.subheadline, weight: .bold, family: .weeklyPixel))
            Text(String(day.date.suffix(5)).replacingOccurrences(of: "-", with: ".")).font(WeatherhoodTypography.font(.caption2, family: .weeklyPixel))
        }
    }

    @ViewBuilder private func icon(_ effects: WeatherEffectConfiguration?, animate: Bool = false) -> some View {
        let sprite = WeeklyForecastSprite(effects)
        Group {
            if animate && !reduceMotion && scenePhase == .active && sprite != .missing {
                TimelineView(.periodic(from: .now, by: 0.125)) { tick in
                    sprite.frame(Int(tick.date.timeIntervalSinceReferenceDate * 8) % 8)
                }
            } else {
                sprite.frame(0)
            }
        }
        .accessibilityLabel(effects?.title ?? "정보 없음")
    }

    private func range(_ day: WeeklyWeather.Day, minimum: Double?, maximum: Double?) -> some View {
        GeometryReader { bounds in
            if let low = day.temperatureMinC, let high = day.temperatureMaxC,
               let minimum, let maximum, low <= high {
                let span = max(1, maximum - minimum)
                let width = bounds.size.width
                let fill = min(width, max(4, width * (high - low) / span))
                let offset = min(width - fill, width * (low - minimum) / span)
                ZStack(alignment: .leading) {
                    Rectangle().fill(WeeklyPixel.tile)
                    Rectangle().fill(WeeklyPixel.accent).frame(width: fill).offset(x: offset)
                }
            }
        }.frame(minWidth: 44, maxWidth: 108, maxHeight: 5).accessibilityHidden(true)
    }

    @ViewBuilder private func status(_ error: String?, title: String, retryAt: Date?) -> some View {
        if let error {
            Text(error)
            Button("다시 불러오기") { live.refresh() }
                .disabled(live.loading || (retryAt ?? .distantPast) > Date())
        } else if live.loading {
            ProgressView("\(title) 불러오는 중")
        } else {
            Text("\(title) 정보가 없어요.")
        }
    }
}

enum WeeklyPixel {
    static let ink = Color(red: 0.16, green: 0.12, blue: 0.28)
    static let paper = Color(red: 1.00, green: 0.98, blue: 0.91)
    static let tile = Color(red: 0.89, green: 0.86, blue: 0.94)
    static let highlight = Color(red: 1.00, green: 0.82, blue: 0.47)
    static let accent = Color(red: 0.42, green: 0.30, blue: 0.64)
}

/// Two square steps at each corner keep the panel edges on the pixel grid.
struct WeeklyPixelPanel: Shape {
    func path(in rect: CGRect) -> Path {
        let x = rect.minX, y = rect.minY, w = rect.maxX, h = rect.maxY
        let step = min(3, rect.width / 4, rect.height / 4)
        var path = Path()
        let points: [CGPoint] = [
            .init(x: x+step, y: y), .init(x: w-step, y: y),
            .init(x: w-step, y: y+step), .init(x: w, y: y+step),
            .init(x: w, y: h-step), .init(x: w-step, y: h-step),
            .init(x: w-step, y: h), .init(x: x+step, y: h),
            .init(x: x+step, y: h-step), .init(x: x, y: h-step),
            .init(x: x, y: y+step), .init(x: x+step, y: y+step)
        ]
        path.addLines(points)
        path.closeSubpath()
        return path
    }
}

private extension View {
    func weeklyPixelPanel(fill: Color) -> some View {
        self.background(WeeklyPixelPanel().fill(fill))
            .overlay(WeeklyPixelPanel().stroke(WeeklyPixel.ink, lineWidth: 2))
            .background(WeeklyPixelPanel().fill(WeeklyPixel.ink).offset(x: 2, y: 3))
    }
}

// Rows in the 32 px atlas, each containing eight consecutive animation frames.
private enum WeeklyForecastSprite: Int {
    case sun, moon, sunCloud, moonCloud, overcast, rain, snow, sleet, missing

    init(_ effects: WeatherEffectConfiguration?) {
        guard let effects else { self = .missing; return }
        switch effects.precipitation {
        case "rain": self = .rain
        case "snow": self = .snow
        case "rain_snow": self = .sleet
        default:
            switch effects.sky {
            case .sunny: self = effects.solarPhase == .night ? .moon : .sun
            case .partlyCloudy: self = effects.solarPhase == .night ? .moonCloud : .sunCloud
            case .overcast: self = .overcast
            case .unknown: self = .missing
            }
        }
    }

    func frame(_ index: Int) -> some View {
        Image("WeeklyForecastSprites")
            .resizable()
            .interpolation(.none)
            .frame(width: 8 * 32, height: 9 * 32)
            .offset(x: CGFloat(-index * 32), y: CGFloat(-rawValue * 32))
            .frame(width: 32, height: 32, alignment: .topLeading)
            .clipped()
    }
}

private struct DayDetailSelection: Identifiable {
    let day: WeeklyWeather.Day
    let days: [WeeklyWeather.Day]
    let region: String
    var id: String { day.date }
}

private enum DetailMetric: String, CaseIterable {
    case rain = "강수량", temperature = "기온", wind = "바람"

    var unit: String {
        switch self {
        case .rain: "mm"
        case .temperature: "°"
        case .wind: "m/s"
        }
    }

    // One local, 24-hour preview shared by the summary and the chart.
    var samples: [Double] {
        switch self {
        case .rain: [0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1,2.5,1.5,0,0,0,0,0,0]
        case .temperature: [5,5,4,4,3,3,3,4,5,7,9,11,12,13,14,14,13,12,10,9,8,7,6,6]
        case .wind: [1,1,1,1,1,1,2,2,2,3,3,3,4,4,4,5,6,5,4,3,3,2,2,1]
        }
    }
}

private struct DailyWeatherDetail: View {
    let selection: DayDetailSelection
    @State private var day: WeeklyWeather.Day
    @State private var hour: Int?
    @State private var preferredMetric: DetailMetric = .rain

    private var hasRainForecast: Bool {
        [day.morning, day.afternoon].contains { period in
            switch period?.effects.precipitation {
            case "rain", "rain_snow": true
            default: false
            }
        }
    }

    private var metric: DetailMetric {
        preferredMetric == .rain && !hasRainForecast ? .temperature : preferredMetric
    }

    @Environment(\.dismiss) private var dismiss

    init(selection: DayDetailSelection) {
        self.selection = selection
        _day = State(initialValue: selection.day)
    }

    private func dateLabel(_ key: String, format: String) -> String {
        guard let date = WeatherClock.day(key) else { return key }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.timeZone = WeatherClock.calendar.timeZone
        formatter.dateFormat = format
        return formatter.string(from: date)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(selection.region).font(WeatherhoodTypography.font(.caption, family: .weeklyPixel))
                        Text("상세 날씨").font(WeatherhoodTypography.font(.title, weight: .bold, family: .weeklyPixel))
                    }
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("닫기")
                }
                datePicker
                VStack(alignment: .leading, spacing: 12) {
                    Text(dateLabel(day.date, format: "M월 d일 EEEE"))
                        .font(WeatherhoodTypography.font(.title2, weight: .bold, family: .weeklyPixel))
                    Text("최저 \(WeatherClock.temperature(day.temperatureMinC))   최고 \(WeatherClock.temperature(day.temperatureMaxC))")
                    HStack {
                        period("오전", day.morning)
                        Spacer()
                        period("오후", day.afternoon)
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .foregroundStyle(.white)
                .weeklyPixelPanel(fill: WeeklyPixel.ink)

                VStack(alignment: .leading, spacing: 12) {
                    ViewThatFits(in: .horizontal) {
                        HStack {
                            chartTitle.fixedSize()
                            Spacer(minLength: 8)
                            metricButtons.fixedSize()
                        }
                        VStack(alignment: .leading, spacing: 0) {
                            chartTitle
                            metricButtons.frame(maxWidth: .infinity, alignment: .trailing)
                        }
                    }
                    let rain = DetailMetric.rain.samples
                    if hasRainForecast, let first = rain.firstIndex(where: { $0 > 0 }),
                       let last = rain.lastIndex(where: { $0 > 0 }) {
                        Text("강수 \(first)~\(last + 1)시 · 총 \(rain.reduce(0, +).formatted()) mm")
                            .font(WeatherhoodTypography.font(.caption, weight: .bold, family: .weeklyPixel))
                    }
                    let values = metric.samples
                    Chart {
                        ForEach(values.indices, id: \.self) { index in
                            if metric == .rain {
                                BarMark(x: .value("시각", index), y: .value(metric.rawValue, values[index]))
                                    .foregroundStyle(WeeklyPixel.accent)
                            } else {
                                LineMark(x: .value("시각", index), y: .value(metric.rawValue, values[index]))
                                    .interpolationMethod(.stepCenter)
                                    .foregroundStyle(WeeklyPixel.accent)
                                    .lineStyle(.init(lineWidth: 3))
                            }
                        }
                        if let hour, values.indices.contains(hour) {
                            RuleMark(x: .value("선택한 시각", hour))
                                .foregroundStyle(WeeklyPixel.accent.opacity(0.45))
                                .annotation(position: .overlay, alignment: .top, spacing: 0,
                                            overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                                    Text(reading(at: hour))
                                        .font(WeatherhoodTypography.font(.caption, weight: .bold, family: .weeklyPixel))
                                        .fixedSize()
                                        .padding(.horizontal, 7).padding(.vertical, 4)
                                        .foregroundStyle(.white)
                                        .background(WeeklyPixelPanel().fill(WeeklyPixel.ink))
                                        .allowsHitTesting(false)
                                }
                            PointMark(x: .value("시각", hour), y: .value(metric.rawValue, values[hour]))
                                .symbol(.square).foregroundStyle(WeeklyPixel.ink)
                        }
                    }
                    .chartXScale(domain: 0...23)
                    .chartXSelection(value: $hour)
                    .chartGesture { proxy in
                        let drag = DragGesture(minimumDistance: 6).onChanged { touch in
                            proxy.selectXValue(at: touch.location.x)
                        }
                        let tap = SpatialTapGesture().onEnded { touch in
                            let previous = hour
                            proxy.selectXValue(at: touch.location.x)
                            if hour == previous { hour = nil }
                        }
                        return drag.exclusively(before: tap)
                    }
                    .chartXAxis {
                        AxisMarks(values: [0, 6, 12, 18, 23]) { value in
                            AxisValueLabel { if let h = value.as(Int.self) { Text("\(h)시") } }
                        }
                    }
                    .frame(height: 160)
                    .accessibilityElement(children: .ignore)
                    .accessibilityIdentifier("detail-hourly-chart")
                    .accessibilityLabel("시간별 \(metric.rawValue) 예시")
                    .accessibilityValue(hour.map { reading(at: $0) } ?? "시각 선택")
                    .accessibilityAdjustableAction { direction in
                        if direction == .increment { hour = min(23, (hour ?? -1) + 1) }
                        if direction == .decrement { hour = max(0, (hour ?? 24) - 1) }
                    }
                }
                .padding(16)
                .weeklyPixelPanel(fill: .white)
            }.padding(18).padding(.top, 12)
        }
        .background(WeeklyPixel.paper)
        .foregroundStyle(WeeklyPixel.ink)
        .preferredColorScheme(.light)
        .font(WeatherhoodTypography.font(.callout, family: .weeklyPixel))
        .buttonStyle(.plain)
    }

    private var chartTitle: some View {
        Text("시간별 예보 · 예시")
            .font(WeatherhoodTypography.font(.footnote, weight: .bold, family: .weeklyPixel))
    }

    private var metricButtons: some View {
        HStack(spacing: 4) {
            ForEach(DetailMetric.allCases.filter { $0 != .rain || hasRainForecast }, id: \.self) { option in
                Button {
                    hour = nil
                    preferredMetric = option
                } label: {
                    Text(option.rawValue)
                        .font(WeatherhoodTypography.font(.caption, weight: .bold, family: .weeklyPixel))
                        .padding(.horizontal, 10)
                        .frame(minWidth: 44, minHeight: 26)
                        .background(metric == option ? WeeklyPixel.highlight : WeeklyPixel.tile)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityAddTraits(metric == option ? .isSelected : [])
            }
        }
    }

    private func reading(at hour: Int) -> String {
        let time = metric == .rain ? "\(hour)~\(hour + 1)시" : "\(hour)시"
        return "\(time) · \(metric.samples[hour].formatted()) \(metric.unit)"
    }

    private var datePicker: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(selection.days) { option in
                        Button {
                            day = option
                            hour = nil
                        } label: {
                            VStack(spacing: 2) {
                                Text(dateLabel(option.date, format: "E")).font(WeatherhoodTypography.font(.caption, family: .weeklyPixel))
                                Text(dateLabel(option.date, format: "d"))
                                    .font(WeatherhoodTypography.font(.footnote, weight: .bold, family: .weeklyPixel))
                            }
                            .padding(4).frame(minWidth: 36)
                            .background(option.id == day.id ? WeeklyPixel.highlight : WeeklyPixel.tile)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .accessibilityLabel(dateLabel(option.date, format: "M월 d일 EEEE"))
                        .accessibilityAddTraits(option.id == day.id ? .isSelected : [])
                        .id(option.id)
                    }
                }
            }
            .scrollIndicators(.hidden)
            .onAppear { proxy.scrollTo(day.id, anchor: .center) }
        }
    }

    private func period(_ title: String, _ half: WeeklyWeather.HalfDay?) -> some View {
        HStack(spacing: 6) {
            WeeklyForecastSprite(half?.effects).frame(0).accessibilityHidden(true)
            VStack(alignment: .leading) {
                Text(title).font(WeatherhoodTypography.font(.caption, family: .weeklyPixel))
                Text(half?.effects.title ?? "정보 없음")
            }
        }
    }
}
