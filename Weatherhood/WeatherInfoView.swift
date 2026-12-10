import SwiftUI
import Charts

struct WeatherInfoView: View {
    @State private var detail: DayDetailSelection?
    @ObservedObject var live: LiveWeatherStore
    let presentation: WeeklyPresentation
    let isPresented: Bool
    let chooseRegion: () -> Void
    let dragBack: (CGFloat) -> Void
    let cancelDrag: () -> Void
    let close: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @ScaledMetric(relativeTo: .caption) private var hourWidth = 56.0

    @ScaledMetric(relativeTo: .footnote) private var forecastColumn = 36.0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Button(action: chooseRegion) {
                            HStack(spacing: 4) {
                                Text(live.region?.headerName ?? "지역 선택")
                                PixelIcon(name: "chevron.down", size: 12)
                            }
                            .frame(minHeight: 32)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(live.region?.name ?? "지역 미선택"), 지역 선택")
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
                .weeklyPixelPanel(fill: WeeklyPixel.ink.opacity(reduceTransparency ? 1 : 0.64), frosted: !reduceTransparency)
                if live.region != nil {
                    hourlyCard
                    weeklyCard
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(WeatherPanelDismissSwipe(direction: .right, drag: dragBack, cancel: cancelDrag, close: close))
        }
        .scrollIndicators(.hidden)
        .foregroundStyle(WeeklyPixel.ink)
        .font(WeatherhoodTypography.font(.callout, family: .weeklyPixel))
        .accessibilityAction(named: "주간 날씨 닫기", close)
        .sheet(item: $detail) { selection in
            DailyWeatherDetail(selection: selection, live: live)
                .presentationDragIndicator(.visible)
        }
        .onChange(of: live.region?.id) { detail = nil }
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
        .weeklyPixelPanel(fill: WeeklyPixel.paper.opacity(reduceTransparency ? 1 : 0.58), frosted: !reduceTransparency)
    }

    private static let midnightDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.timeZone = WeatherClock.calendar.timeZone
        formatter.dateFormat = "M/d (E)"
        return formatter
    }()

    private func hourlyStrip(now: Date) -> some View {
        let hours = WeatherClock.hourlyWindow(from: now)
        return ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(alignment: .bottom, spacing: 4) {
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
                        VStack(spacing: 2) {
                            if offset > 0 && hour == 0 {
                                Text(instant, formatter: Self.midnightDateFormatter)
                                    .font(WeatherhoodTypography.font(.caption2, family: .weeklyPixel))
                                    .foregroundStyle(WeeklyPixel.accent)
                                    .fixedSize()
                            }
                            VStack(spacing: 5) {
                                Text(offset == 0 ? "지금" : "\(hour)시")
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
                            .background(offset == 0 ? WeeklyPixel.highlight : WeeklyPixel.tile.opacity(reduceTransparency ? 1 : 0.30))
                        }
                        .frame(minWidth: hourWidth)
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
                VStack(spacing: 0) {
                    if !typeSize.isAccessibilitySize {
                        HStack(spacing: 4) {
                            Text("날짜").frame(maxWidth: .infinity, alignment: .leading)
                            Text("오전").frame(width: forecastColumn)
                            Text("오후").frame(width: forecastColumn)
                            Text("최저").frame(width: forecastColumn)
                            Color.clear.frame(maxWidth: .infinity).frame(height: 1)
                            Text("최고").frame(width: forecastColumn)
                        }
                        .font(WeatherhoodTypography.font(.caption2, family: .weeklyPixel))
                        .frame(minHeight: 36)
                    }
                    ForEach(days) { day in
                        Rectangle().fill(WeeklyPixel.tile).frame(height: 2)
                        Button {
                            detail = DayDetailSelection(day: day, days: days, region: weekly.region)
                        } label: {
                            Group {
                                if typeSize.isAccessibilitySize {
                                    VStack(alignment: .leading, spacing: 6) {
                                        dateLabel(day)
                                        Text("오전 \(day.morning?.effects.title ?? "정보 없음") · 오후 \(day.afternoon?.effects.title ?? "정보 없음")")
                                        Text("최저 \(WeatherClock.temperature(day.temperatureMinC)) · 최고 \(WeatherClock.temperature(day.temperatureMaxC))")
                                    }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
                                } else {
                                    HStack(spacing: 4) {
                                        dateLabel(day).frame(maxWidth: .infinity, alignment: .leading)
                                        icon(day.morning?.effects).frame(width: forecastColumn)
                                        icon(day.afternoon?.effects).frame(width: forecastColumn)
                                        Text(WeatherClock.temperature(day.temperatureMinC)).frame(width: forecastColumn)
                                        range(day, minimum: minimum, maximum: maximum).frame(maxWidth: .infinity)
                                        Text(WeatherClock.temperature(day.temperatureMaxC))
                                            .font(WeatherhoodTypography.font(.callout, weight: .bold, family: .weeklyPixel))
                                            .frame(width: forecastColumn)
                                    }.frame(minHeight: 44)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(day.date), 오전 \(day.morning?.effects.title ?? "정보 없음"), 오후 \(day.afternoon?.effects.title ?? "정보 없음"), 최저 \(WeatherClock.temperature(day.temperatureMinC)), 최고 \(WeatherClock.temperature(day.temperatureMaxC))")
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
        .weeklyPixelPanel(fill: WeeklyPixel.paper.opacity(reduceTransparency ? 1 : 0.58), frosted: !reduceTransparency)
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

extension View {
    func weeklyPixelPanel(fill: Color, frosted: Bool = false) -> some View {
        self.background(WeeklyPixelPanel().fill(fill))
            .background {
                if frosted { WeeklyPixelPanel().fill(.ultraThinMaterial).opacity(0.35) }
            }
            .overlay(WeeklyPixelPanel().stroke(WeeklyPixel.ink, lineWidth: 2))
            .background {
                ZStack {
                    WeeklyPixelPanel().fill(WeeklyPixel.ink).offset(x: 2, y: 3)
                    WeeklyPixelPanel().fill(.black).blendMode(.destinationOut)
                }
                .compositingGroup()
                .allowsHitTesting(false)
            }
    }
}

// Rows in the 32 px atlas, each containing eight consecutive animation frames.
enum WeeklyForecastSprite: Int {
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
            .contentShape(Rectangle())
    }
}

struct DayDetailSelection: Identifiable {
    let day: WeeklyWeather.Day
    let days: [WeeklyWeather.Day]
    let region: WeatherRegion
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

struct DailyWeatherDetail: View {
    let selection: DayDetailSelection
    @ObservedObject var live: LiveWeatherStore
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

    init(selection: DayDetailSelection, live: LiveWeatherStore) {
        self.live = live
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
                        Text(selection.region.name).font(WeatherhoodTypography.font(.caption, family: .weeklyPixel))
                        Text("상세 날씨").font(WeatherhoodTypography.font(.title, weight: .bold, family: .weeklyPixel))
                    }
                    Spacer()
                    Button { dismiss() } label: {
                        PixelIcon(name: "xmark", size: 18)
                            .frame(width: 32, height: 32)
                            .background(WeeklyPixelPanel().fill(WeeklyPixel.tile))
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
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
                                    .lineStyle(.init(lineWidth: 3, lineCap: .butt, lineJoin: .miter))
                            }
                        }
                        if let hour, values.indices.contains(hour) {
                            RuleMark(x: .value("선택한 시각", hour))
                                .lineStyle(.init(lineWidth: 2, lineCap: .butt, dash: [4, 2]))
                                .foregroundStyle(WeeklyPixel.accent)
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
                                .symbol(.square).symbolSize(36).foregroundStyle(WeeklyPixel.ink)
                        }
                    }
                    .chartXScale(domain: 0...23)
                    .chartOverlay { proxy in
                        GeometryReader { geometry in
                            if let plotFrame = proxy.plotFrame {
                                let plot = geometry[plotFrame]
                                HorizontalPlotInput(close: { dismiss() }) { x, isTap in
                                    guard let value = proxy.value(atX: x, as: Double.self) else { return }
                                    let selected = min(23, max(0, Int(value.rounded())))
                                    hour = isTap && hour == selected ? nil : selected
                                }
                                .frame(width: plot.width, height: plot.height)
                                .position(x: plot.midX, y: plot.midY)
                            }
                        }
                    }
                    .chartXAxis {
                        AxisMarks(values: [0, 6, 12, 18, 23]) { value in
                            AxisTick(length: 3, stroke: StrokeStyle(lineWidth: 2))
                            AxisValueLabel {
                                if let h = value.as(Int.self) { axisLabel("\(h)시") }
                            }
                        }
                    }
                    .chartYAxis {
                        AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { value in
                            AxisGridLine(stroke: StrokeStyle(lineWidth: 1, lineCap: .butt, dash: [3, 3]))
                                .foregroundStyle(WeeklyPixel.tile)
                            AxisValueLabel {
                                if let number = value.as(Double.self) {
                                    axisLabel("\(number.formatted())\(metric.unit)")
                                }
                            }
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

                DailyWeatherWidgets(live: live, regionID: selection.region.id, date: day.date, close: { dismiss() })
                    .id(day.id)
            }.padding(18).padding(.top, 12)
                .background(WeatherPanelDismissSwipe(direction: .down, close: { dismiss() }))
        }
        .background(WeeklyPixel.paper)
        .foregroundStyle(WeeklyPixel.ink)
        .preferredColorScheme(.light)
        .font(WeatherhoodTypography.font(.callout, family: .weeklyPixel))
        .buttonStyle(.plain)
    }

    private func axisLabel(_ label: String) -> some View {
        Text(label)
            .font(WeatherhoodTypography.font(.caption2, family: .weeklyPixel))
            .foregroundStyle(WeeklyPixel.ink)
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
        ViewThatFits(in: .horizontal) {
            dateButtons.fixedSize(horizontal: true, vertical: false)
            ScrollViewReader { proxy in
                ScrollView(.horizontal) { dateButtons }
                    .scrollIndicators(.hidden)
                    .onAppear { proxy.scrollTo(day.id, anchor: .center) }
            }
        }
    }

    private var dateButtons: some View {
        HStack(spacing: 0) {
            ForEach(selection.days) { option in
                Button {
                    day = option
                    hour = nil
                } label: {
                    VStack(spacing: 2) {
                        Text(dateLabel(option.date, format: "E"))
                            .font(WeatherhoodTypography.font(.caption, family: .weeklyPixel))
                        Text(dateLabel(option.date, format: "d"))
                            .font(WeatherhoodTypography.font(.footnote, weight: .bold, family: .weeklyPixel))
                    }
                    .padding(4)
                    .frame(minWidth: 36)
                    .background(option.id == day.id ? WeeklyPixel.highlight : WeeklyPixel.tile)
                    .frame(minWidth: 44, minHeight: 44)
                    .padding(.horizontal, 3)
                    .contentShape(Rectangle())
                }
                .accessibilityLabel(dateLabel(option.date, format: "M월 d일 EEEE"))
                .accessibilityAddTraits(option.id == day.id ? .isSelected : [])
                .id(option.id)
            }
        }
    }

    private func period(_ title: String, _ half: WeeklyWeather.HalfDay?) -> some View {
        HStack(spacing: 6) {
            WeeklyForecastSprite(half?.effects).frame(0).allowsHitTesting(false).accessibilityHidden(true)
            VStack(alignment: .leading) {
                Text(title).font(WeatherhoodTypography.font(.caption, family: .weeklyPixel))
                Text(half?.effects.title ?? "정보 없음")
            }
        }
    }
}

// Install on the enclosing vertical scroll view so buttons and both scroll axes
// participate in the same gesture decision from the start of a touch.
private struct WeatherPanelDismissSwipe: UIViewRepresentable {
    enum Direction {
        case right, down

        func matches(_ delta: CGPoint, minimum: CGFloat = 0) -> Bool {
            let primary = self == .right ? delta.x : delta.y
            let other = self == .right ? delta.y : delta.x
            return primary > minimum && primary > abs(other) * 1.5
        }
    }

    let direction: Direction
    var drag: ((CGFloat) -> Void)? = nil
    var cancel: (() -> Void)? = nil
    let close: () -> Void

    func makeUIView(context: Context) -> Anchor {
        let view = Anchor()
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: Anchor, context: Context) {
        view.direction = direction
        view.close = close
        view.drag = drag
        view.cancel = cancel
    }

    static func dismantleUIView(_ view: Anchor, coordinator: ()) { view.detach() }

    final class Anchor: UIView, UIGestureRecognizerDelegate {
        var drag: ((CGFloat) -> Void)?
        var cancel: (() -> Void)?
        var direction: Direction = .right
        var close: (() -> Void)?
        private lazy var pan: UIPanGestureRecognizer = {
            let gesture = UIPanGestureRecognizer(target: self, action: #selector(didPan))
            gesture.delegate = self
            gesture.maximumNumberOfTouches = 1
            gesture.cancelsTouchesInView = true
            return gesture
        }()

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil else { detach(); return }
            var parent = superview
            while let view = parent {
                if let scroll = view as? UIScrollView {
                    if pan.view !== scroll { scroll.addGestureRecognizer(pan) }
                    return
                }
                parent = view.superview
            }
        }

        func detach() { pan.view?.removeGestureRecognizer(pan) }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard let scroll = pan.view as? UIScrollView else { return false }
            if direction == .down {
                return scroll.contentOffset.y <= -scroll.adjustedContentInset.top + 1
            }
            var hit = touch.view
            while let view = hit, view !== scroll {
                if view is UIScrollView {
                    // Inside the hourly strip only its leading edge navigates home.
                    return touch.location(in: scroll).x - scroll.bounds.minX <= 44
                }
                hit = view.superview
            }
            return true
        }

        override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            direction.matches(pan.velocity(in: pan.view))
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            guard let scroll = pan.view, let otherView = other.view else { return false }
            return otherView.isDescendant(of: scroll) &&
                (other is UIPanGestureRecognizer || other is UITapGestureRecognizer)
        }

        @objc private func didPan() {
            let distance = pan.translation(in: window)
            switch pan.state {
            case .began, .changed:
                drag?(distance.x / max(1, pan.view?.bounds.width ?? 1))
            case .ended:
                if direction.matches(distance, minimum: 60) { close?() } else { cancel?() }
            case .cancelled, .failed:
                cancel?()
            default: break
            }
        }
    }
}

/// Plots select horizontally and let vertical gestures scroll or dismiss the sheet.
struct HorizontalPlotInput: UIViewRepresentable {
    let close: () -> Void
    let select: (CGFloat, Bool) -> Void

    func makeUIView(context: Context) -> PlotView { PlotView() }

    func updateUIView(_ view: PlotView, context: Context) {
        view.close = close
        view.select = select
    }

    final class PlotView: UIView, UIGestureRecognizerDelegate {
        var close: (() -> Void)?
        private enum PanIntent { case select, dismiss, scroll }
        private var intent = PanIntent.scroll
        var select: ((CGFloat, Bool) -> Void)?

        init() {
            super.init(frame: .zero)
            let pan = UIPanGestureRecognizer(target: self, action: #selector(dragged(_:)))
            pan.maximumNumberOfTouches = 1
            pan.delegate = self
            let tap = UITapGestureRecognizer(target: self, action: #selector(tapped(_:)))
            tap.require(toFail: pan)
            addGestureRecognizer(pan)
            addGestureRecognizer(tap)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("Use init()") }

        override func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
            guard let pan = gesture as? UIPanGestureRecognizer else { return true }
            let delta = pan.translation(in: self)
            var ancestor = superview
            while let parent = ancestor, !(parent is UIScrollView) { ancestor = parent.superview }
            let atTop = (ancestor as? UIScrollView).map {
                $0.contentOffset.y <= -$0.adjustedContentInset.top + 1
            } ?? false
            if abs(delta.x) > abs(delta.y) * 1.5 { intent = .select }
            else if atTop && delta.y > abs(delta.x) * 1.5 { intent = .dismiss }
            else { intent = .scroll }
            return intent != .scroll
        }

        @objc private func dragged(_ gesture: UIPanGestureRecognizer) {
            if intent == .dismiss {
                let delta = gesture.translation(in: self)
                if gesture.state == .ended, delta.y > 60, delta.y > abs(delta.x) * 1.5 { close?() }
            } else if intent == .select, gesture.state == .began || gesture.state == .changed {
                select?(gesture.location(in: self).x, false)
            }
        }

        @objc private func tapped(_ gesture: UITapGestureRecognizer) {
            select?(gesture.location(in: self).x, true)
        }
    }
}
