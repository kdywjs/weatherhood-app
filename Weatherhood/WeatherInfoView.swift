import SwiftUI

struct WeatherInfoView: View {
    @ObservedObject var live: LiveWeatherStore
    let presentation: WeeklyPresentation
    let headerInk: Color
    let isPresented: Bool
    let chooseRegion: () -> Void
    let close: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .caption) private var hourWidth = 56.0
    private let cardFill = Color.white.opacity(0.67)
    private let slate = Color(red: 0.20, green: 0.30, blue: 0.41)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Button(action: chooseRegion) {
                        HStack(spacing: 4) {
                            Text(live.region?.displayAddress ?? live.region?.name ?? "지역 선택")
                            Image(systemName: "chevron.down").imageScale(.small)
                        }
                        .frame(minHeight: 32)
                    }
                    .buttonStyle(.plain)
                    .font(WeatherhoodTypography.font(.footnote, weight: .bold))
                    Text("주간 날씨").font(WeatherhoodTypography.font(.largeTitle, weight: .bold))
                    if let summary = presentation.summary {
                        Text(summary).font(WeatherhoodTypography.font(.headline, weight: .bold))
                    }
                }
                .foregroundStyle(headerInk)
                .padding(.horizontal, 10)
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
        .foregroundStyle(WeatherTheme.ink)
        .font(WeatherhoodTypography.font(.callout))
        .accessibilityAction(named: "주간 날씨 닫기", close)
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
            Text("시간별 날씨").font(WeatherhoodTypography.font(.footnote, weight: .bold))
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
        .background(cardFill, in: RoundedRectangle(cornerRadius: 18))
    }

    private func hourlyStrip(now: Date) -> some View {
        let hours = WeatherClock.hourlyWindow(from: now)
        return ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 2) {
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
                                .font(WeatherhoodTypography.font(.caption, weight: offset == 0 ? .bold : .regular))
                            icon(condition)
                            Text(WeatherClock.temperature(entry?.temperatureC))
                                .font(WeatherhoodTypography.font(.callout, weight: .bold))
                        }
                        .frame(width: hourWidth)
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
                        .font(WeatherhoodTypography.font(.caption2))
                        .frame(minHeight: 36)
                        Divider().gridCellUnsizedAxes(.horizontal)
                    }
                    ForEach(days) { day in
                        if day.id != days.first?.id { Divider().gridCellUnsizedAxes(.horizontal) }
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
                                    .font(WeatherhoodTypography.font(.callout, weight: .bold)).frame(minWidth: 32)
                            }
                            .frame(minHeight: 53)
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
                .font(WeatherhoodTypography.font(.footnote))
                .monospacedDigit()
            } else {
                status(live.weeklyError, title: "주간 예보", retryAt: live.weeklyRetryAt).padding(.vertical, 12)
            }
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardFill, in: RoundedRectangle(cornerRadius: 18))
    }

    private func dateLabel(_ day: WeeklyWeather.Day) -> some View {
        let weekday = WeatherClock.day(day.date).map {
            ["일","월","화","수","목","금","토"][WeatherClock.calendar.component(.weekday, from: $0) - 1]
        }
        return VStack(alignment: .leading, spacing: 2) {
            Text(day.date == live.date ? "오늘" : weekday ?? day.date).font(WeatherhoodTypography.font(.subheadline, weight: .bold))
            Text(String(day.date.suffix(5)).replacingOccurrences(of: "-", with: ".")).font(WeatherhoodTypography.font(.caption2))
        }
    }

    private func icon(_ effects: WeatherEffectConfiguration?) -> some View {
        let symbol = effects?.symbol ?? "questionmark"
        return Image(systemName: symbol == "questionmark" ? "minus" : symbol)
            .font(.body)
            .foregroundStyle(symbol == "sun.max" ? Color(red: 0.60, green: 0.38, blue: 0.10) : slate)
            .frame(minWidth: 24)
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
                    Capsule().fill(slate.opacity(0.24))
                    Capsule().fill(slate.opacity(0.8)).frame(width: fill).offset(x: offset)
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
