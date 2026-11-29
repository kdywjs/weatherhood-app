import SwiftUI
import Combine

/// Approved urban illustration plates; all interface controls remain native SwiftUI.
struct MainWeatherView: View {
    @Binding var state: MainWeatherState
    var onProfile: (WeatherScene, Int?, Bool, String) -> Void = { _, _, _, _ in }
    @StateObject private var live = LiveWeatherStore()
    @State private var showsRegionSearch = false
    @State private var followsCurrentTime = true
    @State private var didStart = false
    @State private var previewSolarPhase: SolarPhase = .day
    @State private var showsWeekly = false
    @GestureState(resetTransaction: Transaction(animation: .easeInOut(duration: 0.2)))
    private var switcherDrag: CGFloat = 0
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var notice: MainNotice?
    @State private var previewScene: WeatherScene?
    @State private var effectPreview = false
    @State private var showsTestValues = true
    @State private var previewRain: RainPreviewLevel = .moderate
    @State private var previewWind: WindPreviewLevel = .light
    @State private var previewSky: SkyPreviewLevel = .overcast
    @State private var developerValues = WeatherDeveloperValues()
    @State private var showsDeveloperSettings = false
    #if DEBUG || WEATHERHOOD_TESTING
    @State private var showsDeveloperMenu = false
    @State private var developerPosition: CGPoint?
    @State private var developerButtonSize = CGSize(width: 160, height: 44)
    @GestureState private var developerDrag: CGSize = .zero
    #endif
    @ScaledMetric(relativeTo: .largeTitle) private var temperatureSize = 88
    private let clock = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    private var sun: SolarConditions {
        if effectPreview {
            return SolarConditions(phase: previewSolarPhase, lighting: previewSolarPhase == .night ? .night : .daylight)
        }
        guard let region = live.region else { return .unknown }
        return live.today?.solarConditions(regionID: region.id, selectedDate: live.date, minute: state.minute) ?? .unknown
    }
    private var isNight: Bool { sun.lighting == .night }
    private var selectedHour: WeatherHour? { live.today?.hour(at: state.minute) }
    private var scene: WeatherScene {
        if let previewScene { return previewScene }
        if isNight { return displayedEffects.rainFactor > 0 ? .rainNight : .night }
        switch displayedEffects.precipitation {
        case "rain", "rain_snow": return .rain
        case "snow": return .snow
        default: return displayedEffects.sky == .sunny ? .sunny : .cloudy
        }
    }
    private var ink: Color { isNight ? .white : WeatherTheme.ink }
    private var temperatureValue: Double? {
        if effectPreview {
            return developerValues.slotMissing || developerValues.missing.contains("temperature") ? nil : developerValues.numbers["temperature"]
        }
        return followsCurrentTime ? live.today?.current.temperatureC : selectedHour?.temperatureC
    }
    private var temperature: Int? { temperatureValue.map { Int($0.rounded()) } }
    private var displayedCondition: String {
        if effectPreview && developerValues.slotMissing { return "시간 정보 없음" }
        if !effectPreview && selectedHour == nil { return "시간 정보 없음" }
        return displayedEffects.title
    }
    private var displayedEffects: WeatherEffectConfiguration {
        var effects = effectPreview
            ? developerValues.effectConfiguration(sky: previewSky, rain: previewRain, wind: previewWind)
            : (selectedHour?.effects ?? WeatherEffectConfiguration())
        effects.solarPhase = sun.phase
        return effects
    }
    private var backgroundAsset: String { displayedEffects.artwork(for: sun.lighting) }
    private var weeklyPresentation: WeeklyPresentation {
        WeeklyPresentation(day: live.weekly?.daily.first { $0.date == live.date },
                           fallback: live.today?.hour(at: WeatherClock.minute()).map {
                               WeatherEffectConfiguration(skyCode: $0.sky, precipitationType: $0.precipitationType)
                           })
    }
    // The thumb and forecast share a normalized position, regardless of screen width.
    private var weeklyProgress: CGFloat {
        min(1, max(0, (showsWeekly ? 1 : 0) + switcherDrag))
    }

    var body: some View {
        GeometryReader { geometry in
            let height = max(560, geometry.size.height)
            ScrollView(.vertical) {
                VStack(spacing: 0) {
                    header.opacity(1 - weeklyProgress)
                    if typeSize.isAccessibilitySize {
                        sceneContent(height: temperatureSize * 1.5 + 120)
                            .opacity(1 - weeklyProgress)
                        Image(backgroundAsset).resizable().scaledToFit()
                            .overlay { SkyLightWash(lighting: sun.lighting, effects: displayedEffects) }
                            .accessibilityLabel("도시의 \(scene.title) 풍경과 보라색 오리너구리")
                            .padding(.vertical, 16)
                            .opacity(1 - weeklyProgress)
                    } else {
                        // Header (52), timeline (92), and 12pt breathing room above the switcher.
                        sceneContent(height: height - 156)
                            .opacity(1 - weeklyProgress)
                    }
                    timeline
                        .opacity(1 - weeklyProgress)
                }
                .frame(minHeight: height, alignment: .top)
                .padding(.horizontal, 24)
                .contentShape(Rectangle())
            }
            .scrollIndicators(.hidden)
            .scrollDisabled(showsWeekly)
            .allowsHitTesting(!showsWeekly)
            .accessibilityHidden(showsWeekly)
            .overlay(alignment: .top) {
                WeatherInfoView(live: live, presentation: weeklyPresentation, headerInk: ink, isPresented: showsWeekly,
                                chooseRegion: { showsRegionSearch = true }, close: closeWeekly)
                    .offset(x: geometry.size.width * (1 - weeklyProgress))
                    .allowsHitTesting(showsWeekly && switcherDrag == 0)
                    .accessibilityHidden(!showsWeekly)
            }
            .clipped()
        }
        .safeAreaInset(edge: .bottom, spacing: 8) {
            weatherSwitcher
                .padding(.horizontal, 24)
                .padding(.bottom, 8)
        }
        #if DEBUG || WEATHERHOOD_TESTING
        .overlay {
            GeometryReader { geometry in
                let halfWidth = developerButtonSize.width / 2
                let halfHeight = developerButtonSize.height / 2
                let minX = halfWidth + 12
                let maxX = max(minX, geometry.size.width - halfWidth - 12)
                let minY = halfHeight + 8
                let maxY = max(minY, geometry.size.height - halfHeight - 64)
                let origin = developerPosition ?? CGPoint(x: geometry.size.width / 2, y: maxY)
                let center = CGPoint(
                    x: min(maxX, max(minX, origin.x + developerDrag.width)),
                    y: min(maxY, max(minY, origin.y + developerDrag.height))
                )
                developerMenu
                    .frame(width: min(effectPreview ? 280 : 160, max(0, geometry.size.width - 24)))
                    .fixedSize(horizontal: false, vertical: true)
                    .onGeometryChange(for: CGSize.self) { $0.size } action: { developerButtonSize = $0 }
                    .position(center)
                    .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .global)
                        .updating($developerDrag) { value, translation, _ in
                            translation = value.translation
                        }
                        .onEnded { value in
                            if abs(value.translation.width) < 8 && abs(value.translation.height) < 8 {
                                state.pause()
                                showsDeveloperMenu = true
                                return
                            }
                            developerPosition = CGPoint(
                                x: min(maxX, max(minX, origin.x + value.translation.width)),
                                y: min(maxY, max(minY, origin.y + value.translation.height))
                            )
                        })
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { state.pause(); showsDeveloperMenu = true }
                    .accessibilityHint("드래그하여 위치 이동, 탭하여 개발자 설정 열기")
                    .accessibilityAction(named: "버튼 위치 초기화") { developerPosition = nil }
            }
            .opacity(1 - weeklyProgress)
            .allowsHitTesting(!showsWeekly)
            .accessibilityHidden(showsWeekly)
        }
        #endif
        .background {
            GeometryReader { backgroundGeometry in
                // Rain is animated separately; never use a plate with baked-in streaks.
                Image(backgroundAsset)
                    .resizable()
                    .scaledToFill()
                    .overlay { SkyLightWash(lighting: sun.lighting, effects: displayedEffects) }
                    .frame(width: backgroundGeometry.size.width, height: backgroundGeometry.size.height)
                    .clipped()
                    .overlay {
                        if !reduceMotion && weeklyProgress < 1 {
                            RainBackground(active: scenePhase == .active,
                                           rain: effectPreview ? previewRain : .moderate,
                                           wind: effectPreview ? previewWind : .light,
                                           effects: displayedEffects)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                    }
                    .accessibilityHidden(true)
                if weeklyProgress > 0 {
                    // Same upper-right crop as the approved 300 × 652 slice of the 852 × 1846 home art.
                    let size = backgroundGeometry.size
                    let scale = max(size.width / 300, size.height / 652)
                    let effects = weeklyPresentation.effects
                    let asset = effects.artwork(for: sun.lighting)
                    Image(asset)
                        .resizable()
                        .frame(width: 852 * scale, height: 1846 * scale)
                        .overlay { SkyLightWash(lighting: sun.lighting, effects: effects) }
                        .offset(x: -548 * scale, y: 0)
                        .frame(width: size.width, height: size.height, alignment: .topLeading)
                        .clipped()
                        .overlay {
                            if !reduceMotion && (effects.rainFactor > 0 || effects.snowRate > 0) {
                                RainBackground(active: scenePhase == .active, rain: .moderate, wind: .light,
                                               effects: effects)
                            }
                        }
                        .opacity(weeklyProgress)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .ignoresSafeArea()
        }
        .foregroundStyle(ink)
        .preferredColorScheme(isNight ? .dark : .light)
        .alert(item: $notice) { item in
            Alert(title: Text(item.title), message: Text(item.message), dismissButton: .default(Text("확인")))
        }
        .onReceive(clock) { now in
            guard scenePhase == .active else { return }
            live.refreshIfNeeded(now: now)
            if followsCurrentTime && !effectPreview { state.scrub(to: Double(WeatherClock.minute(now))) }
            else if !effectPreview { state.advance() }
        }
        .onChange(of: live.date) { _, _ in resetToNow() }
        .sheet(isPresented: Binding(
            get: { live.region == nil || showsRegionSearch },
            set: { showsRegionSearch = $0 }
        )) {
            WeatherRegionSearch(api: live.api, requiresSelection: live.region == nil) { region in
                effectPreview = false
                resetToNow()
                live.select(region)
            }
        }
        .task {
            guard !didStart else { return }
            didStart = true
            resetToNow()
            if live.region != nil {
                live.refresh()
                return
            }
            #if DEBUG || WEATHERHOOD_TESTING
            if let raw = ProcessInfo.processInfo.environment["WEATHERHOOD_SELECTED_MINUTE"], let minute = Int(raw), (0..<1440).contains(minute) {
                scrub(minute)
            }
            if let id = ProcessInfo.processInfo.environment["WEATHERHOOD_REGION_ID"] {
                do {
                    let region: WeatherRegion = try await live.api.get("regions/" + id)
                    live.select(region)
                } catch { if !Task.isCancelled && live.region == nil { showsRegionSearch = true } }
                return
            }
            #endif
            showsRegionSearch = true
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { state.pause() }
            else { live.refreshIfNeeded() }
        }
        .onDisappear { state.pause() }
        #if DEBUG || WEATHERHOOD_TESTING
        .sheet(isPresented: $showsDeveloperSettings) {
            WeatherDeveloperSettings(values: $developerValues, sky: $previewSky,
                                     enabled: $effectPreview, rain: $previewRain, wind: $previewWind)
        }
        .onChange(of: effectPreview) { _, enabled in
            if enabled { state.pause() }
        }
        .onAppear {
            if ProcessInfo.processInfo.environment["WEATHERHOOD_SHOW_WEEKLY"] == "1" { openWeekly() }
            if let value = ProcessInfo.processInfo.environment["WEATHERHOOD_SOLAR_PREVIEW"],
               let phase = SolarPhase(rawValue: value) { previewSolarPhase = phase }
            if let value = ProcessInfo.processInfo.environment["WEATHERHOOD_DESIGN_PRESET"],
               let preset = WeatherDesignPreset(rawValue: value) { selectDesign(preset) }
            if ProcessInfo.processInfo.environment["WEATHERHOOD_DEVELOPER_SETTINGS"] == "1" {
                showsDeveloperSettings = true
            }
            if let value = ProcessInfo.processInfo.environment["WEATHERHOOD_PREVIEW_SCENE"],
               let selection = WeatherScene(rawValue: value) { selectPreview(selection) }
        }
        #endif
    }

    #if DEBUG || WEATHERHOOD_TESTING
    private var developerMenuContents: some View {
        Group {
            Section("날씨 디자인 가안") {
                ForEach(WeatherDesignPreset.allCases) { preset in
                    Button(preset.title) { selectDesign(preset) }
                }
            }
            Picker("디자인 조명 · 실제 API와 별개", selection: $previewSolarPhase) {
                ForEach(SolarPhase.allCases) { Text($0.title).tag($0) }
            }
            Button("스펙 전체 설정") {
                showsDeveloperMenu = false
                state.pause()
                showsDeveloperSettings = true
            }
            Toggle("배경 효과 미리보기", isOn: $effectPreview)
            Toggle("테스트 수치 표시", isOn: $showsTestValues)
            Picker("강수 형태", selection: $developerValues.precipitation) {
                ForEach(WeatherDeveloperValues.precipitationOptions, id: \.0) { Text($0.1).tag($0.0) }
            }
            Picker("하늘 상태 · 가안", selection: $previewSky) {
                ForEach(SkyPreviewLevel.allCases) { sky in
                    Text(sky.rawValue).tag(sky)
                }
            }
            Picker("강수 단계 · 수동 비교", selection: Binding(get: { previewRain }, set: { previewRain = $0; developerValues.manualEffects = true })) {
                ForEach(RainPreviewLevel.allCases) { level in
                    Text(level.rawValue).tag(level)
                }
            }
            Picker("바람 단계 · 수동 비교", selection: Binding(get: { previewWind }, set: { previewWind = $0; developerValues.manualEffects = true })) {
                ForEach(WindPreviewLevel.allCases) { level in
                    Text(level.rawValue).tag(level)
                }
            }
            Text("단계 선택 후 미리보기를 켜세요. 수치는 테스트값입니다.")
            Toggle("수동 강도 비교", isOn: $developerValues.manualEffects)
            Text("실제 낮·밤은 일출·일몰로 판단합니다. 디자인 조명은 미리보기에서만 적용합니다. 의상·마스크는 미연동입니다.")
            if reduceMotion { Text("동작 줄이기가 켜져 있어 효과가 숨겨집니다.") }
            Button("미리보기 종료", role: .cancel) { effectPreview = false }
        }
    }

    private var developerMenu: some View {
            VStack(spacing: 2) {
                Label(effectPreview ? "개발자 모드 · 테스트 중" : "개발자 모드", systemImage: "slider.horizontal.3")
                if effectPreview {
                    Text("\(previewSolarPhase.title) · \(previewSky.rawValue) · \(developerValues.precipitationTitle) · 가안")
                    Text(developerValues.manualEffects ? "수동: \(previewRain.rawValue) / \(previewWind.rawValue)" : "설정 데이터로 배경 연출 중")
                }
            }
            .font(WeatherhoodTypography.font(.caption2, weight: .bold))
            .foregroundStyle(WeatherTheme.ink)
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
            .environment(\.colorScheme, .light)
            .contentShape(Rectangle())
            .popover(isPresented: $showsDeveloperMenu) {
                NavigationStack {
                    Form { developerMenuContents }
                        .navigationTitle("개발자 모드")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("닫기") { showsDeveloperMenu = false }
                            }
                        }
                }
                .presentationCompactAdaptation(.popover)
                .frame(minWidth: 300, minHeight: 440)
            }
    }
    #endif

    private var weatherSwitcher: some View {
        GeometryReader { geometry in
            let segment = (geometry.size.width - 6) / 2
            let position = segment * weeklyProgress
            ZStack(alignment: .leading) {
                Capsule().fill(.ultraThinMaterial)
                    .overlay { Capsule().fill(WeatherTheme.ink.opacity(0.43 * weeklyProgress)) }
                    .padding(.vertical, 4)
                Capsule()
                    .fill(.white.opacity(0.88))
                    .frame(width: segment, height: 30)
                    .offset(x: 3 + position)
                HStack(spacing: 0) {
                    switchLabel("현재 날씨", selected: position < segment / 2)
                    switchLabel("주간 날씨", selected: position >= segment / 2)
                }
                .padding(.horizontal, 3)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .updating($switcherDrag) { value, translation, transaction in
                    transaction.animation = nil
                    translation = value.translation.width / max(1, segment)
                }
                .onChanged { _ in state.pause() }
                .onEnded { value in
                    let isTap = abs(value.translation.width) < 4 && abs(value.translation.height) < 4
                    let target = isTap
                        ? value.location.x > geometry.size.width / 2
                        : (showsWeekly ? segment : 0) + value.predictedEndTranslation.width > segment / 2
                    if target != showsWeekly {
                        if target { openWeekly() } else { closeWeekly() }
                    }
                })
        }
        .frame(height: 44)
        .frame(maxWidth: typeSize.isAccessibilitySize ? .infinity : 216)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("날씨 화면 전환")
        .accessibilityValue(showsWeekly ? "주간 날씨" : "현재 날씨")
        .accessibilityAdjustableAction { direction in
            if direction == .increment { openWeekly() }
            else if direction == .decrement { closeWeekly() }
        }
    }

    private func switchLabel(_ title: String, selected: Bool) -> some View {
            Text(title)
                .font(WeatherhoodTypography.font(.footnote, weight: .bold))
                .foregroundStyle(selected ? Color(red: 0.36, green: 0.18, blue: 0.85) : .white)
                .frame(maxWidth: .infinity, minHeight: 44)
    }

    private var header: some View {
        locationButton
            .padding(.horizontal, 52)
            .frame(maxWidth: .infinity).frame(height: 52)
            .overlay(alignment: .trailing) {
                Button { state.pause(); onProfile(scene, temperature, effectPreview, backgroundAsset) } label: {
                    Image(systemName: "person.crop.circle")
                        .font(.system(size: 28))
                        .frame(width: 52, height: 52)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel("마이 화면")
            }
    }
    private var locationButton: some View {
        Button { state.pause(); showsRegionSearch = true } label: {
            Text(live.region?.displayAddress ?? live.region?.name ?? "지역 선택")
                .font(WeatherhoodTypography.font(.caption, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .foregroundStyle(ink)
                .padding(.horizontal, 8)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(live.region?.name ?? "지역 미선택"), 지역 선택")
    }
    private func sceneContent(height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            CharacterTemperature(value: temperatureValue, size: temperatureSize,
                                 effects: displayedEffects, isNight: isNight)
                .contentShape(Rectangle())
            .accessibilityLabel("\(effectPreview ? "테스트 기온" : followsCurrentTime ? "최신 기온" : "선택 시간 기온") \(WeatherClock.temperature(temperatureValue))")
            .padding(.top, 24)
            Text(displayedCondition)
                .font(WeatherhoodTypography.font(.title3, weight: .bold))
                .foregroundStyle(ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 4)
            .accessibilityLabel(displayedCondition)
            if !effectPreview && (live.loading || live.todayError != nil) {
                VStack(alignment: .leading, spacing: 6) {
                    if live.loading { ProgressView("날씨 불러오는 중") }
                    if let error = live.todayError {
                        Text(error)
                        Button("다시 불러오기") { live.refresh() }.disabled(live.loading)
                    }
                }
                .font(WeatherhoodTypography.font(.caption))
                .foregroundStyle(WeatherTheme.ink)
                .padding(10)
                .background(.white.opacity(0.88), in: RoundedRectangle(cornerRadius: 12))
                .padding(.top, 16)
            }
            if effectPreview && showsTestValues {
                Text(developerValues.informationSummary)
                    .font(WeatherhoodTypography.font(.caption2))
                    .foregroundStyle(WeatherTheme.ink)
                    .padding(10)
                    .background(.white.opacity(0.85), in: RoundedRectangle(cornerRadius: 12))
                    .padding(.top, 8)
            }
            Spacer(minLength: 0)
            Color.clear.frame(height: 1)
                .accessibilityElement()
                .accessibilityLabel("손을 흔드는 보라색 오리너구리 웨더후드")
        }
        .frame(maxWidth: .infinity, alignment: .leading).frame(height: height)
        .contentShape(Rectangle())
        .simultaneousGesture(DragGesture(minimumDistance: 30).onEnded { value in
            guard !showsWeekly,
                  value.translation.width < -60,
                  abs(value.translation.width) > abs(value.translation.height) * 1.5 else { return }
            openWeekly()
        })
        .accessibilityAction(named: "주간 날씨 보기", openWeekly)
    }
    private var timeline: some View {
        VStack(spacing: 0) {
            HStack {
                Text(effectPreview ? "개발자 테스트" : "오늘 · \(state.timeLabel)")
                Spacer()
                Button("지금으로") {
                    effectPreview = false
                    resetToNow()
                    live.refreshIfNeeded()
                }
                .buttonStyle(.plain)
                .frame(minWidth: 44, minHeight: 44)
            }
            .frame(height: 20)
            .font(WeatherhoodTypography.font(.caption))
            .foregroundStyle(ink)
            SceneTimeRuler(minute: state.minute, ink: ink,
                           forecast: live.today, isPreview: effectPreview) { scrub($0) }
        }
    }
    private func openWeekly() {
        state.pause()
        withAnimation(.easeInOut(duration: 0.2)) { showsWeekly = true }
    }

    private func closeWeekly() {
        withAnimation(.easeInOut(duration: 0.2)) { showsWeekly = false }
    }

    private func scrub(_ minute: Int) {
        followsCurrentTime = false
        effectPreview = false
        previewScene = nil
        state.scrub(to: Double(minute))
    }
    private func resetToNow() {
        followsCurrentTime = true
        previewScene = nil
        state.scrub(to: Double(WeatherClock.minute()))
    }
    private func selectDesign(_ preset: WeatherDesignPreset) {
        state.pause()
        previewScene = nil
        previewSky = preset.sky
        developerValues = preset.values
        previewRain = .moderate
        previewWind = .light
        showsTestValues = false
        effectPreview = true
    }
    private func selectPreview(_ selection: WeatherScene) {
        state.scrub(to: Double(selection.previewMinute))
        previewScene = selection
    }

}

private enum MainNotice: String, Identifiable {
    case location, avatar
    var id: String { rawValue }
    var title: String { self == .location ? "지역 선택 준비 중" : "아바타 꾸미기 준비 중" }
    var message: String {
        self == .location
            ? "서울 중구의 가상 예보예요. 2026년 10월 10일 15시 기준이며 실제 날씨가 아닙니다. 지역 검색은 추후 연결할 예정이에요."
            : "선택한 Violet-Light-02 캐릭터를 적용했어요. 의상 변경과 꾸미기는 추후 연결할 예정이에요."
    }
}

/// A continuous all-day track with one draggable thumb; no tick marks or step buttons.
private struct SceneTimeRuler: View {
    let minute: Int
    let ink: Color
    let forecast: TodayWeather?
    let isPreview: Bool
    let onChange: (Int) -> Void
    @State private var dragOrigin: Int?
    private let hours = [0, 4, 8, 12, 16, 20, 23]
    private let violet = Color(red: 0.58, green: 0.44, blue: 0.80)
    private let cream = Color(red: 1, green: 0.94, blue: 0.80)
    private let yellow = Color(red: 1, green: 0.78, blue: 0.20)

    var body: some View {
        GeometryReader { geometry in
            let inset: CGFloat = 18
            let width = max(1, geometry.size.width - inset * 2)
            let lastMinute = 23 * 60
            let position = CGFloat(min(lastMinute, max(0, minute))) / CGFloat(lastMinute) * width
            VStack(spacing: 0) {
                ZStack(alignment: .leading) {
                    Capsule().fill(violet.opacity(0.7)).frame(height: 2)
                    Circle().fill(violet)
                        .overlay { Circle().strokeBorder(cream, lineWidth: 1.5) }
                        .overlay { Circle().fill(yellow).frame(width: 6, height: 6) }
                        .frame(width: 20, height: 20)
                        .offset(x: position - 10)
                }
                .frame(width: width, height: 24)
                .padding(.horizontal, inset)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 3)
                    .onChanged { value in
                        if dragOrigin == nil { dragOrigin = min(lastMinute, minute) }
                        let value = Double(dragOrigin ?? minute) + Double(value.translation.width / width) * Double(lastMinute)
                        onChange(min(lastMinute, max(0, Int(value.rounded()))))
                    }
                    .onEnded { _ in dragOrigin = nil })
                ZStack(alignment: .topLeading) {
                    ForEach(hours, id: \.self) { hour in
                        let slot = isPreview ? nil : forecast?.hour(at: hour * 60)
                        VStack(spacing: 3) {
                            Text("\(hour)시")
                                .font(WeatherhoodTypography.font(.caption2, weight: minute / 60 == hour ? .bold : .regular))
                            Image(systemName: slot?.effects.symbol ?? "minus")
                                .font(.system(size: 15))
                                .frame(height: 18)
                            Text(WeatherClock.temperature(slot?.temperatureC))
                                .font(WeatherhoodTypography.font(.caption2))
                                .monospacedDigit()
                        }
                        .foregroundStyle(ink.opacity(minute / 60 == hour ? 1 : 0.72))
                        .frame(width: 36)
                        .offset(x: inset + CGFloat(hour) / 23 * width - 18)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(hour)시, \(slot?.effects.title ?? "날씨 정보 없음"), \(WeatherClock.temperature(slot?.temperatureC))")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .frame(height: 48)
            }
        }
        .frame(height: 72)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("날씨 시각")
        .accessibilityValue(String(format: "%02d시 %02d분", minute / 60, minute % 60))
        .accessibilityAdjustableAction { direction in
            let hour = minute / 60
            if direction == .increment { onChange(min(23, hour + 1) * 60) }
            else if direction == .decrement { onChange(max(0, hour - 1) * 60) }
        }
    }
}

extension WeatherScene {
    var temperatureColor: Color {
        switch self {
        case .sunny, .hot: Color(red: 0.83, green: 0.39, blue: 0.04)
        case .cloudy, .wind: Color(red: 0.22, green: 0.34, blue: 0.46)
        case .snow, .cold: Color(red: 0.08, green: 0.36, blue: 0.72)
        case .rain: Color(red: 0.85, green: 0.94, blue: 1)
        case .night, .rainNight, .storm, .dawn, .sunset: Color(red: 0.95, green: 0.97, blue: 1)
        }
    }
}

/// Decorative numerals only; weather data, layout, and the app's text typography stay unchanged.
private struct CharacterTemperature: View {
    let value: Double?
    let size: CGFloat
    let effects: WeatherEffectConfiguration
    let isNight: Bool

    private var wet: Bool { effects.precipitation == "rain" || effects.precipitation == "rain_snow" }
    private var snowy: Bool { effects.precipitation == "snow" || effects.precipitation == "rain_snow" }
    private var cold: Bool { (value ?? 10) <= 0 }
    private var violet: Color { Color(red: 0.48, green: 0.29, blue: 0.73) }
    private var colors: [Color] {
        if value == nil { return [.white, Color(white: 0.75)] }
        if wet || snowy || cold {
            return [Color(red: 0.90, green: 0.85, blue: 1),
                    Color(red: 0.70, green: 0.60, blue: 0.94),
                    Color(red: 0.52, green: 0.40, blue: 0.79)]
        }
        if isNight { return [Color(red: 1, green: 0.97, blue: 0.87), Color(red: 0.94, green: 0.84, blue: 0.69)] }
        if effects.sky == .overcast || effects.sky == .unknown {
            return [Color(red: 0.87, green: 0.86, blue: 0.94), Color(red: 0.62, green: 0.59, blue: 0.73)]
        }
        // Continuous visual warmth, not a new hot-weather classification.
        let warmth = min(1, max(0, ((value ?? 24) - 24) / 8))
        return [Color(red: 1, green: 0.93 - warmth * 0.07, blue: 0.57),
                Color(red: 1, green: 0.78 - warmth * 0.13, blue: 0.24),
                Color(red: 0.91, green: 0.61 - warmth * 0.12, blue: 0.16)]
    }
    private var glyphs: some View {
        Text(WeatherClock.temperature(value))
            .font(.system(size: size, weight: .heavy, design: .rounded))
            .monospacedDigit()
            .lineLimit(1).minimumScaleFactor(0.6)
    }
    var body: some View {
        glyphs
            .foregroundStyle(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
            .background {
                glyphs.foregroundStyle(violet.opacity(0.65)).offset(x: 0, y: 2.5)
            }
            .overlay {
                // Offset glyph masks form a narrow, rounded bevel instead of an outer glow.
                glyphs.foregroundStyle(.white.opacity(0.55))
                    .mask {
                        glyphs.overlay {
                            glyphs.offset(y: 1.5).blendMode(.destinationOut)
                        }.compositingGroup()
                    }
            }
            .overlay {
                GeometryReader { geometry in
                    if value != nil && (snowy || cold) {
                        Canvas { context, bounds in
                            for index in 0..<120 {
                                let x = CGFloat((index * 47) % 127) / 127 * bounds.width
                                let y = CGFloat((index * 31) % 101) / 101 * bounds.height
                                let radius: CGFloat = snowy ? 1.4 : 0.7
                                context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: radius * 2, height: radius * 2)),
                                             with: .color(.white.opacity(snowy ? 0.65 : 0.4)))
                            }
                        }.mask(glyphs)
                    }
                    if value != nil && wet {
                        ForEach(0..<2) { index in
                            Image(systemName: "drop.fill")
                                .font(.system(size: size * (index == 0 ? 0.16 : 0.12)))
                                .foregroundStyle(LinearGradient(colors: [.white, Color(red: 0.72, green: 0.82, blue: 0.98)], startPoint: .topLeading, endPoint: .bottomTrailing))
                                .shadow(color: violet.opacity(0.35), radius: 1, y: 1)
                                .position(x: geometry.size.width * (index == 0 ? 0.69 : 0.18),
                                          y: geometry.size.height * (index == 0 ? 0.30 : 0.72))
                        }
                    }
                }.allowsHitTesting(false).accessibilityHidden(true)
            }
            .shadow(color: violet.opacity(0.22), radius: 2, x: 0, y: 3)
    }
}


/// Gradient stops are in home artwork coordinates, before the weekly sky is cropped.
private struct SkyLightWash: View {
    let lighting: SkyLighting
    let effects: WeatherEffectConfiguration

    var body: some View {
        let muted = effects.sky == .overcast || effects.rainFactor > 0 || effects.snowRate > 0
        switch lighting {
        case .morning:
            LinearGradient(stops: [
                .init(color: Color.indigo.opacity(0.18), location: 0),
                .init(color: Color(red: 1, green: 0.82, blue: 0.51).opacity(muted ? 0.16 : 0.42), location: 0.27),
                .init(color: Color.orange.opacity(0.06), location: 1)
            ], startPoint: .top, endPoint: .bottom)
        case .sunset:
            LinearGradient(stops: [
                .init(color: Color(red: 0.13, green: 0.15, blue: 0.38).opacity(0.48), location: 0),
                .init(color: Color(red: 1, green: 0.50, blue: 0.32).opacity(muted ? 0.22 : 0.58), location: 0.29),
                .init(color: Color.indigo.opacity(0.19), location: 1)
            ], startPoint: .top, endPoint: .bottom)
        case .daylight, .night:
            Color.clear
        }
    }
}
