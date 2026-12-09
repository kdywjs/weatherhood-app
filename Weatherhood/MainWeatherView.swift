import SwiftUI
import Combine
import SpriteKit
import CoreLocation

/// The chosen home background and weather effects share the selected forecast time.
struct MainWeatherView: View {
    var onProfile: (ProfileWeather) -> Void = { _ in }
    @ObservedObject var live: LiveWeatherStore
    var homeBackground: HomeBackground = .cornerShop
    var onManageRegions: () -> Void = {}
    var profilePresented = false
    var regionManagementPresented = false
    var launchPermissionsResolved = true
    @State private var launchLocationRestored = false
    @StateObject private var passiveLocation = CurrentLocationLookup()
    @State private var openManagementAfterPicker = false
    @State private var regionPickerOpened = false
    @State private var showsRegionSearch = false
    @State private var playback = HomeForecastPlayback()
    @State private var isScrubbing = false
    @State private var forecastWindow = ForecastPlaybackWindow(start: Date(), regionID: nil, today: nil, tomorrow: nil)
    @State private var didStart = false
    @State private var didShowStartupSpeech = false
    @State private var previewHeldFamily: Int?
    @State private var previewSolarPhase: SolarPhase = .day
    @State private var showsWeekly = false
    @State private var weeklyProgress: CGFloat = 0
    @GestureState private var pageGestureActive = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.displayScale) private var displayScale
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var walkStart = Date()
    @State private var walkPausedAt: Date?
    @State private var characterSpeech: String?
    @State private var conversation = CharacterConversation()
    @State private var characterFrame: CGRect = .zero
    @State private var playbackPanelTop: CGFloat?
    @State private var speechID = UUID()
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
        return selectedForecastDay?.solarConditions(regionID: region.id, selectedDate: displayedDate, minute: selectedMinute) ?? .unknown
    }
    private var isNight: Bool { sun.lighting == .night }
    private var followsCurrentTime: Bool { playback.followsNow }
    private var selectedMinute: Int { WeatherClock.minute(playback.selection) }
    private var displayedDate: String { WeatherClock.dateKey(playback.selection) }
    private var selectedForecastDay: (any HourlyWeatherDay)? { forecastDay(for: displayedDate) }
    private func forecastDay(for date: String) -> (any HourlyWeatherDay)? {
        if date == live.today?.date { return live.today }
        if date == live.tomorrow?.date { return live.tomorrow }
        return nil
    }
    private var selectedHour: WeatherHour? { selectedForecastDay?.hour(at: selectedMinute) }
    private var selectedForecastError: String? {
        displayedDate == live.date ? live.todayError : live.timelineError
    }
    private var selectedTimeLabel: String {
        "\(displayedDate == live.date ? "오늘" : "내일") · \(String(format: "%02d:%02d", selectedMinute / 60, selectedMinute % 60))"
    }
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
        if homeBackground != .planet && effects.rainFactor > 0 && effects.wind == .calm {
            effects.wind = .light
        }
        return effects
    }
    private var showsSunnySky: Bool {
        displayedEffects.sky == .sunny && displayedEffects.precipitation == "none"
            && displayedEffects.solarPhase == .day
            && (effectPreview ? !developerValues.slotMissing : selectedHour != nil)
    }
    private var backgroundAsset: String {
        homeBackground.artwork(for: sun.lighting, effects: displayedEffects, sunnySky: showsSunnySky)
    }
    private var weeklyPresentation: WeeklyPresentation {
        WeeklyPresentation(day: live.weekly?.daily.first { $0.date == live.date },
                           fallback: live.today?.hour(at: WeatherClock.minute()).map {
                               WeatherEffectConfiguration(skyCode: $0.sky, precipitationType: $0.precipitationType)
                           })
    }
    private var usesStackedHeader: Bool { typeSize >= .xxLarge }
    private var headerHeight: CGFloat { usesStackedHeader ? 100 : 52 }

    private var weatherCanvas: some View {
        GeometryReader { geometry in
            let height = max(0, geometry.size.height)
            Group {
                if typeSize.isAccessibilitySize {
                    accessibleHomeSummary(in: geometry)
                } else {
                    mainPanel(height: height)
                }
            }
            .frame(width: geometry.size.width, height: height, alignment: .top)
            .allowsHitTesting(!showsWeekly)
            .accessibilityHidden(showsWeekly)
            .overlay {
                if homeBackground != .planet || typeSize.isAccessibilitySize {
                    streetCharacter(in: geometry)
                        .offset(x: -weeklyProgress * geometry.size.width)
                        .allowsHitTesting(!showsWeekly)
                        .accessibilityHidden(showsWeekly)
                }
            }
            .contentShape(Rectangle())
            .simultaneousGesture(streetSwipe(width: geometry.size.width))
            .overlay(alignment: .top) {
                WeatherInfoView(live: live, presentation: weeklyPresentation, isPresented: showsWeekly,
                                chooseRegion: openRegionPicker, dragBack: { fraction in
                                    if !reduceMotion { weeklyProgress = 1 - min(1, max(0, fraction)) }
                                }, cancelDrag: { setWeekly(showsWeekly) }, close: closeWeekly)
                    .padding(.top, headerHeight + 12)
                    .padding(.bottom, weeklySidewalkHeight(in: geometry))
                    .offset(x: geometry.size.width * (1 - weeklyProgress))
                    .allowsHitTesting(showsWeekly)
                    .accessibilityHidden(!showsWeekly)
            }
            .clipped()
            .overlay(alignment: .bottom) {
                if showsWeekly {
                    Color.clear
                        .frame(height: weeklySidewalkHeight(in: geometry))
                        .contentShape(Rectangle())
                        .gesture(streetSwipe(width: geometry.size.width))
                        .accessibilityHidden(true)
                }
            }
            .overlay(alignment: .top) {
                header.padding(.horizontal, 24)
            }
        }
        #if DEBUG || WEATHERHOOD_TESTING
        .overlay {
            GeometryReader { geometry in
                let halfWidth = developerButtonSize.width / 2
                let halfHeight = developerButtonSize.height / 2
                let minX = halfWidth + 12
                let maxX = max(minX, geometry.size.width - halfWidth - 12)
                let minY = halfHeight + 8
                let panelTop = playbackPanelTop.map { $0 - geometry.frame(in: .global).minY }
                    ?? (geometry.size.height - 140)
                let maxY = max(minY, min(geometry.size.height, panelTop) - halfHeight - 8)
                let origin = developerPosition ?? CGPoint(x: maxX, y: maxY)
                let center = CGPoint(
                    x: min(maxX, max(minX, origin.x + developerDrag.width)),
                    y: min(maxY, max(minY, origin.y + developerDrag.height))
                )
                developerMenu
                    .frame(width: usesStackedHeader ? 44 : min(116, max(0, geometry.size.width - 24)))
                    .fixedSize(horizontal: false, vertical: true)
                    .onGeometryChange(for: CGSize.self) { $0.size } action: { developerButtonSize = $0 }
                    .position(center)
                    .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .global)
                        .updating($developerDrag) { value, translation, _ in
                            translation = value.translation
                        }
                        .onEnded { value in
                            if abs(value.translation.width) < 8 && abs(value.translation.height) < 8 {
                                showsDeveloperMenu = true
                                return
                            }
                            developerPosition = CGPoint(
                                x: min(maxX, max(minX, origin.x + value.translation.width)),
                                y: min(maxY, max(minY, origin.y + value.translation.height))
                            )
                        })
                    .accessibilityLabel("개발자 모드")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { showsDeveloperMenu = true }
                    .accessibilityHint("드래그하여 위치 이동, 탭하여 개발자 설정 열기")
                    .accessibilityAction(named: "버튼 위치 초기화") { developerPosition = nil }
            }
            .opacity(1 - weeklyProgress)
            .allowsHitTesting(!showsWeekly)
            .accessibilityHidden(showsWeekly)
        }
        #endif
        .overlay(alignment: .bottom) {
            if !showsWeekly {
                timeline
                    .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { playbackPanelTop = $0 }
            }
        }
        .background {
            GeometryReader { backgroundGeometry in
                let fullHeight = backgroundGeometry.size.height
                let fittedHeight = streetPlateHeight(fullHeight: fullHeight, origin: backgroundGeometry.frame(in: .global).minY)
                HStack(spacing: 0) {
                    panoramaPlate(extensionSide: false, fullHeight: fullHeight, plateHeight: fittedHeight)
                        .frame(width: backgroundGeometry.size.width)
                    if homeBackground.sceneLandmarks != nil {
                        panoramaPlate(extensionSide: true, fullHeight: fullHeight, plateHeight: fittedHeight)
                            .frame(width: backgroundGeometry.size.width)
                    }
                }
                .fixedSize(horizontal: true, vertical: false)
                .offset(x: homeBackground.sceneLandmarks == nil ? 0 : -backgroundGeometry.size.width * weeklyProgress)
                .frame(width: backgroundGeometry.size.width, height: fullHeight, alignment: .leading)
                    .overlay { solarWash }
                    .clipped()
                    .overlay {
                        if homeBackground == .planet && showsSunnySky {
                            MainPixelSunnySky(active: scenePhase == .active,
                                              reduceMotion: reduceMotion)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                    }
                    .overlay {
                        if !reduceMotion {
                            RainBackground(active: scenePhase == .active,
                                           rain: effectPreview ? previewRain : .moderate,
                                           wind: effectPreview ? previewWind : .light,
                                           effects: displayedEffects, showsPlanetStars: homeBackground == .planet)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                    }
                    .accessibilityHidden(true)
            }
            .ignoresSafeArea()
        }
        .contentShape(Rectangle())
        .simultaneousGesture(SpatialTapGesture(coordinateSpace: .global).onEnded { value in
            if !characterFrame.contains(value.location) { characterSpeech = nil }
        })
        .foregroundStyle(ink)
        .preferredColorScheme(isNight ? .dark : .light)
        .alert(item: $notice) { item in
            Alert(title: Text(item.title), message: Text(item.message), dismissButton: .default(Text("확인")))
        }
    }

    // A new selection restarts the dwell time. Leaving the home or holding the rail cancels it.
    private var autoplaySelection: Date? {
        guard launchPermissionsResolved, scenePhase == .active, !showsWeekly, weeklyProgress == 0, !profilePresented,
              !showsRegionSearch, !regionManagementPresented, !showsDeveloperSettings,
              !effectPreview, !reduceMotion, !voiceOver, !isScrubbing, notice == nil,
              live.today != nil, playback.selection < playback.end else { return nil }
        #if DEBUG || WEATHERHOOD_TESTING
        if showsDeveloperMenu { return nil }
        #endif
        return playback.selection
    }

    var body: some View {
        weatherCanvas
        .task(id: autoplaySelection) {
            guard let selected = autoplaySelection else { return }
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            guard !Task.isCancelled, autoplaySelection == selected else { return }
            playback.advanceHour()
        }
        .onReceive(clock) { now in
            guard scenePhase == .active else { return }
            live.refreshIfNeeded(now: now)
            if followsCurrentTime && !effectPreview { playback.updateCurrentTime(now) }
        }
        .onReceive(live.$today.combineLatest(live.$tomorrow)) { today, tomorrow in
            rebuildWindow(today: today, tomorrow: tomorrow)
        }
        .onChange(of: playback.start) { _, _ in rebuildWindow(today: live.today, tomorrow: live.tomorrow) }
        .onChange(of: live.date) { _, _ in
            playback.refreshWindow(now: Date())
            resetCharacterSpeech()
        }
        .onChange(of: live.region?.id) { _, _ in
            resetToNow()
            resetCharacterSpeech()
            rebuildWindow(today: live.today, tomorrow: live.tomorrow)
        }
        .onChange(of: pageGestureActive) { _, active in
            if !active, weeklyProgress != (showsWeekly ? 1 : 0) { setWeekly(showsWeekly) }
        }
        .onChange(of: showsWeekly) { _, _ in characterSpeech = nil }
        .task(id: startupSpeechReady) {
            guard startupSpeechReady, !didShowStartupSpeech else { return }
            do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
            guard startupSpeechReady, !didShowStartupSpeech else { return }
            speakCharacter()
        }
        .task(id: speechID) {
            guard characterSpeech != nil else { return }
            do { try await Task.sleep(for: .seconds(6)) } catch { return }
            characterSpeech = nil
        }
        .sheet(isPresented: $showsRegionSearch, onDismiss: {
            if openManagementAfterPicker {
                openManagementAfterPicker = false
                onManageRegions()
            }
        }) {
            WeatherRegionPicker(live: live) { region, usesGPS in
                live.select(region, usingCurrentLocation: usesGPS)
                showsRegionSearch = false
            } manage: {
                openManagementAfterPicker = true
                showsRegionSearch = false
            }
        }
        .onChange(of: regionManagementPresented) { _, presented in
            if !presented, live.region == nil {
                showsRegionSearch = true
            }
        }
        .task(id: launchPermissionsResolved) {
            guard launchPermissionsResolved, !didStart else { return }
            didStart = true
            resetToNow()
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
            if live.region != nil { live.refresh() }
            await restoreLaunchLocation()
            launchLocationRestored = true
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { characterSpeech = nil }
            else {
                playback.refreshWindow(now: Date())
                live.refreshIfNeeded()
                if launchLocationRestored, live.followsCurrentLocation, !showsRegionSearch, !regionManagementPresented { resolveCurrentRegion() }
            }
        }
        .onDisappear { characterSpeech = nil }
        #if DEBUG || WEATHERHOOD_TESTING
        .sheet(isPresented: $showsDeveloperSettings) {
            WeatherDeveloperSettings(values: $developerValues, sky: $previewSky,
                                     enabled: $effectPreview, rain: $previewRain, wind: $previewWind)
        }
        .onChange(of: effectPreview) { resetCharacterSpeech() }
        .task(id: "\(live.today?.date ?? ""):\(live.tomorrow?.date ?? "")") {
            guard ProcessInfo.processInfo.environment["WEATHERHOOD_VERIFY_HOURLY"] == "1",
                  live.today != nil, let tomorrow = live.tomorrow else { return }
            resetToNow()
            let originalDate = displayedDate
            let nextDay = WeatherClock.day(tomorrow.date)!
            selectHourlyForecast(nextDay)
            precondition(displayedDate == tomorrow.date && selectedMinute == 0 && !followsCurrentTime)
            precondition(selectedForecastDay?.date == tomorrow.date)
            precondition(selectedHour?.temperatureC == tomorrow.hour(at: 0)?.temperatureC)
            selectHourlyForecast(nextDay.addingTimeInterval(3600))
            precondition(displayedDate == tomorrow.date && selectedMinute == 60 && !followsCurrentTime)
            resetToNow()
            precondition(displayedDate == originalDate && followsCurrentTime)
            FileHandle.standardOutput.write(Data("PASS: hourly next-day selection and now selection\n".utf8))
        }
        .onAppear {
            if ProcessInfo.processInfo.environment["WEATHERHOOD_SHOW_REGION_SEARCH"] == "1" { showsRegionSearch = true }
            if ProcessInfo.processInfo.environment["WEATHERHOOD_SHOW_WEEKLY"] == "1" { openWeekly() }
            if let value = ProcessInfo.processInfo.environment["WEATHERHOOD_SOLAR_PREVIEW"],
               let phase = SolarPhase(rawValue: value) { previewSolarPhase = phase }
            if ProcessInfo.processInfo.environment["WEATHERHOOD_COLD_CUP_PREVIEW"] == "1" { previewActivity(.cocoa) }
            if let raw = ProcessInfo.processInfo.environment["WEATHERHOOD_NPC_PREVIEW"],
               let sample = ActivityPreview(rawValue: raw) { previewActivity(sample) }
            if let value = ProcessInfo.processInfo.environment["WEATHERHOOD_DESIGN_PRESET"],
               let preset = WeatherDesignPreset(rawValue: value) { selectDesign(preset) }
            if ProcessInfo.processInfo.environment["WEATHERHOOD_CHARACTER_SPEECH"] == "1" { speakCharacter() }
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
            Section("옷차림과 행동") {
                ForEach(ActivityPreview.allCases, id: \.self) { sample in
                    Button(sample.title) { previewActivity(sample) }
                }
            }
            Picker("디자인 조명 · 실제 API와 별개", selection: $previewSolarPhase) {
                ForEach(SolarPhase.allCases) { Text($0.title).tag($0) }
            }
            Button("스펙 전체 설정") {
                showsDeveloperMenu = false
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
        Group {
            if usesStackedHeader {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 19, weight: .bold))
                    .frame(width: 44, height: 44)
                    .overlay(alignment: .topTrailing) {
                        if effectPreview { Rectangle().fill(WeeklyPixel.highlight).frame(width: 5, height: 5).padding(6) }
                    }
                    .background { mainPanelShape }
            } else {
                HStack(spacing: 4) {
                    Image(systemName: "slider.horizontal.3")
                    Text("개발자 모드")
                    if effectPreview { Rectangle().fill(WeeklyPixel.highlight).frame(width: 4, height: 4) }
                }
                .font(.custom(WeatherhoodTypography.pixelBoldName, size: 11, relativeTo: .caption2))
                .padding(6)
                .background { mainPanelShape }
                .frame(minHeight: 44)
            }
        }
            .foregroundStyle(WeeklyPixel.ink)
            .accessibilityElement(children: .ignore)
            .accessibilityValue(effectPreview
                ? "테스트 중. \(previewSolarPhase.title), \(displayedCondition). \(developerValues.manualEffects ? "수동 강도" : "설정 데이터로 배경 연출 중")"
                : "실제 날씨 표시 중")
            .environment(\.colorScheme, .light)
            .contentShape(Rectangle())
            .popover(isPresented: $showsDeveloperMenu) {
                NavigationStack {
                    Form {
                        Section("테스트 알림") { WeatherTestPushButton() }
                        developerMenuContents
                    }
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

    // Keep large weather text above the actor, including on shorter screens with a tall playback bar.
    private func accessibleHomeSummary(in geometry: GeometryProxy) -> some View {
        let topInset = geometry.safeAreaInsets.top
        let fullHeight = geometry.size.height + topInset + geometry.safeAreaInsets.bottom
        let plateHeight = streetPlateHeight(fullHeight: fullHeight, origin: geometry.frame(in: .global).minY - topInset)
        let characterHeight = spriteHeight(min(plateHeight * 0.17, geometry.size.width * 0.34))
        let landmarks = homeBackground.sceneLandmarks
        let feet = landmarks.map { min($0.pavement.feet, $0.doorstep.feet) } ?? 0.79
        let summaryHeight = max(44, plateHeight * feet - characterHeight - topInset - headerHeight - 6)
        return ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 6) {
                forecastSummary
                if let characterSpeech {
                    Text(characterSpeech)
                        .font(WeatherhoodTypography.font(.body))
                        .foregroundStyle(WeeklyPixel.ink)
                        .padding(10)
                        .weeklyPixelPanel(fill: PixelPalette.cream)
                        .accessibilityLabel("캐릭터 말풍선, \(characterSpeech)")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(maxWidth: .infinity)
        .frame(height: summaryHeight)
        .padding(.top, headerHeight)
        .opacity(1 - weeklyProgress)
        .accessibilityAction(named: "주간 날씨 보기", openWeekly)
    }

    private func mainPanel(height: CGFloat) -> some View {
        VStack(spacing: 0) {
            sceneContent(height: max(0, height - 220))
                .opacity(1 - weeklyProgress)
            Spacer(minLength: 0)
        }
        .padding(.top, headerHeight)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, minHeight: height, alignment: .top)
        .contentShape(Rectangle())
    }

    private var weatherSwitcher: some View {
        GeometryReader { geometry in
            let segment = (geometry.size.width - 6) / 2
            let position = segment * weeklyProgress
            ZStack(alignment: .leading) {
                WeeklyPixelPanel().fill(WeeklyPixel.paper.opacity(reduceTransparency ? 1 : 0.58))
                    .overlay { WeeklyPixelPanel().stroke(WeeklyPixel.ink, lineWidth: 2) }
                    .padding(.vertical, 4)
                Rectangle().fill(WeeklyPixel.highlight)
                    .frame(width: segment, height: 34)
                    .offset(x: 3 + position)
                HStack(spacing: 0) {
                    switchLabel("현재 날씨", selected: position < segment / 2)
                    switchLabel("주간 날씨", selected: position >= segment / 2)
                }
                .padding(.horizontal, 3)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .updating($pageGestureActive) { _, active, _ in active = true }
                .onChanged { value in
                    updatePageDrag(value.translation.width / max(1, segment))
                }
                .onEnded { value in
                    let isTap = abs(value.translation.width) < 4 && abs(value.translation.height) < 4
                    let target = isTap
                        ? value.location.x > geometry.size.width / 2
                        : (showsWeekly ? segment : 0) + value.predictedEndTranslation.width > segment / 2
                    setWeekly(target)
                })
        }
        .frame(height: 44)
        .frame(maxWidth: usesStackedHeader ? .infinity : 216)
        .accessibilityRepresentation {
            Picker("날씨 화면 전환", selection: Binding(get: { showsWeekly }, set: { weekly in
                if weekly { openWeekly() } else { closeWeekly() }
            })) {
                Text("현재 날씨").tag(false)
                Text("주간 날씨").tag(true)
            }
            .pickerStyle(.segmented)
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
            .frame(height: 44)
        }
    }

    private func switchLabel(_ title: String, selected: Bool) -> some View {
        ViewThatFits(in: .horizontal) {
            Text(title).fixedSize()
            Text(title == "현재 날씨" ? "현재" : "주간").fixedSize()
        }
        .font(WeatherhoodTypography.font(.footnote, weight: .bold, family: .weeklyPixel))
        .lineLimit(1)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .foregroundStyle(selected ? PixelPalette.ink : PixelPalette.ink.opacity(0.75))
        .frame(maxWidth: .infinity, minHeight: 44)
    }

    private var profileButton: some View {
        Button {
            onProfile(ProfileWeather(scene: scene, temperature: temperature, isPreview: effectPreview,
                                     lighting: sun.lighting, effects: displayedEffects, sunnySky: showsSunnySky))
        } label: {
            PixelIcon(name: "person", size: 22)
                .foregroundStyle(WeeklyPixel.ink)
                .padding(8)
                .weeklyPixelPanel(fill: WeeklyPixel.paper.opacity(reduceTransparency ? 1 : 0.58))
                .frame(width: 52, height: 52)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel("마이 화면")
    }

    private var header: some View {
        GeometryReader { geometry in
            if usesStackedHeader {
                VStack(spacing: 4) {
                    HStack(spacing: 8) {
                        locationButton
                        profileButton
                    }
                    .frame(height: 52)
                    weatherSwitcher
                }
            } else {
                let switchWidth = min(188, geometry.size.width * 0.54)
                let locationWidth = max(44, (geometry.size.width - switchWidth) / 2 - 6)
                ZStack(alignment: .top) {
                    weatherSwitcher.frame(width: switchWidth).padding(.top, 4)
                    HStack(spacing: 0) {
                        locationButton.frame(width: locationWidth)
                        Spacer(minLength: 0)
                        profileButton
                    }
                }
            }
        }
        .frame(height: headerHeight)
    }
    private func openRegionPicker() {
        guard launchPermissionsResolved else { return }
        regionPickerOpened = true
        passiveLocation.cancel()
        showsRegionSearch = true
    }

    // Only a cold launch reads the account default. A later foreground transition
    // follows GPS only if the user is still viewing the current-location mode.
    private func restoreLaunchLocation() async {
        let revision = live.selectionRevision
        var shouldUseGPS = live.region == nil || live.followsCurrentLocation
        if let session = WeatherSession.current(),
           let response = try? await live.api.savedRegions(token: session.accessToken),
           WeatherSession.current()?.accessToken == session.accessToken {
            guard !Task.isCancelled, !regionPickerOpened, live.selectionRevision == revision else { return }
            if response.defaultLocation.type == "saved_region", let region = response.defaultLocation.region {
                live.select(region)
                return
            }
            shouldUseGPS = response.defaultLocation.type == "current_location"
        }

        guard !Task.isCancelled, !regionPickerOpened, live.selectionRevision == revision else { return }
        if shouldUseGPS { resolveCurrentRegion() }
        else if live.region == nil { showsRegionSearch = true }
    }

    private func resolveCurrentRegion() {
        let status = CurrentLocationPermission.shared.status
        guard status == .authorizedAlways || status == .authorizedWhenInUse else {
            if live.region == nil { showsRegionSearch = true }
            return
        }
        let revision = live.selectionRevision
        passiveLocation.start(api: live.api, unavailable: {
            if live.selectionRevision == revision, live.region == nil { showsRegionSearch = true }
        }) { region in
            guard live.selectionRevision == revision, !showsRegionSearch else { return }
            live.select(region, usingCurrentLocation: true)
        }
    }

    private var locationButton: some View {
        Button(action: openRegionPicker) {
            HStack(spacing: 3) {
                Text(live.region?.headerName ?? "지역 선택")
                    .lineLimit(usesStackedHeader ? 1 : 2)
                    .multilineTextAlignment(.center)
                PixelIcon(name: "chevron.down", size: 10)
            }
            .font(WeatherhoodTypography.font(.caption, weight: .bold, family: .weeklyPixel))
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
            .foregroundStyle(.white)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, minHeight: 36)
            .weeklyPixelPanel(fill: WeeklyPixel.ink.opacity(reduceTransparency ? 1 : 0.64))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(live.region?.name ?? "지역 미선택"), 지역 선택")
    }
    private var startupSpeechReady: Bool {
        didStart && live.region != nil && !live.loading && !showsRegionSearch &&
        !showsWeekly && scenePhase == .active
    }

    private func resetCharacterSpeech() {
        characterSpeech = nil
        conversation = CharacterConversation()
    }

    private func speakCharacter() {
        didShowStartupSpeech = true
        if effectPreview {
            let slotAvailable = !developerValues.slotMissing
            let skyCodes: [SkyPreviewLevel: String] = [.sunny: "clear", .partlyCloudy: "partly_cloudy", .overcast: "cloudy"]
            let topics = CharacterDialogue.topics(
                precipitation: slotAvailable ? developerValues.precipitation : nil,
                sky: skyCodes[previewSky], temperature: temperatureValue,
                strongWind: slotAvailable && displayedEffects.wind == .strong, poorAir: hasPoorParticleGrade)
            characterSpeech = "테스트 · " + conversation.next(.init(topics: topics))
        } else {
            let conditions = CharacterDialogue.conditions(today: live.todayError == nil ? live.today : nil,
                                                          regionID: live.region?.id)
            characterSpeech = conversation.next(conditions)
        }
        speechID = UUID()
    }

    private var hasPoorParticleGrade: Bool {
        let grades: [String?]
        if effectPreview {
            let current = developerValues.useCurrentAir
            guard current || !developerValues.slotMissing else { return false }
            let prefix = current ? "current" : "hourly"
            grades = ["PM10", "PM25"].map { developerValues.grades[prefix + $0] }
        } else {
            let air = followsCurrentTime ? live.today?.current.airQuality : selectedHour?.airQuality
            grades = [air?.pm10?.grade, air?.pm25?.grade]
        }
        return grades.contains("bad") || grades.contains("very_bad")
    }

    private var streetNPC: StreetNPC {
        let precipitation: String?
        if effectPreview {
            precipitation = developerValues.slotMissing ? nil : developerValues.displayPrecipitation
        } else {
            precipitation = selectedHour?.precipitationType
        }
        return StreetNPC(temperature: temperatureValue, precipitation: precipitation,
                         sunnyDay: showsSunnySky && sun.lighting == .daylight,
                         windy: displayedEffects.wind == .strong, poorAir: hasPoorParticleGrade,
                         seed: "\(live.region?.id ?? "")|\(displayedDate)",
                         previewHeldFamily: effectPreview ? previewHeldFamily : nil)
    }

    private func panoramaPlate(extensionSide: Bool, fullHeight: CGFloat, plateHeight: CGFloat) -> some View {
        let asset = backgroundAsset + (extensionSide ? "Extension" : "")
        return ZStack(alignment: .top) {
            if plateHeight < fullHeight {
                extendedPavement(asset: asset, fullHeight: fullHeight, streetHeight: plateHeight)
            }
            streetOrPlanetPlate(asset: asset, extensionSide: extensionSide)
                .overlay {
                    if homeBackground != .planet && displayedEffects.rainFactor > 0 {
                        WetStreetReflection(asset: asset)
                    }
                    if !extensionSide && homeBackground == .cornerShop && !reduceMotion {
                        CornerShopDetails(asset: asset, active: scenePhase == .active, windy: displayedEffects.wind != .calm)
                    }
                }
                .frame(height: plateHeight)
                .clipped()
        }
        .frame(height: fullHeight, alignment: .top)
    }

    private func streetOrPlanetPlate(asset: String, extensionSide: Bool) -> some View {
        PlanetBackground(asset: asset)
            .overlay {
                if let artwork = homeBackground.skyArtwork(for: sun.lighting, sky: displayedEffects.sky) {
                    Image(artwork)
                        .resizable()
                        .interpolation(.none)
                        .scaleEffect(x: extensionSide ? -1 : 1, y: 1)
                        .mask {
                            Image(asset + "SkyMask")
                                .resizable()
                                .interpolation(.none)
                        }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private var solarWash: some View {
        let effects = displayedEffects
        let muted = homeBackground == .planet && (effects.sky == .overcast || effects.rainFactor > 0 || effects.snowRate > 0)
        return SkyLightWash(lighting: sun.lighting, muted: muted)
    }

    private func streetPlateHeight(fullHeight: CGFloat, origin: CGFloat) -> CGFloat {
        homeBackground.sceneLandmarks?.displayHeight(fullHeight: fullHeight, panelTop: playbackPanelTop.map { $0 - origin })
            ?? fullHeight
    }

    /// Mirror the bottom of the painted road under the controls, so a taller panel never reveals a blank strip.
    private func extendedPavement(asset: String, fullHeight: CGFloat, streetHeight: CGFloat) -> some View {
        Canvas { ctx, size in
            let extra = fullHeight - streetHeight
            guard extra > 0, streetHeight > 0 else { return }
            ctx.clip(to: Path(CGRect(x: 0, y: streetHeight, width: size.width, height: extra)),
                     style: FillStyle(antialiased: false))
            let strip = min(extra, streetHeight * 0.10)
            ctx.translateBy(x: 0, y: streetHeight)
            ctx.scaleBy(x: 1, y: -extra / strip)
            ctx.draw(ctx.resolve(Image(asset).interpolation(.none)),
                     in: CGRect(x: 0, y: -streetHeight, width: size.width, height: streetHeight))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func weeklySidewalkHeight(in geometry: GeometryProxy) -> CGFloat {
        let h = min(geometry.size.width * 0.34, geometry.size.height * 0.18)
        let propHeadroom = h * CGFloat(StreetUmbrella.headroom) / 36
        return min(geometry.size.height * 0.34, h + propHeadroom + 22)
    }

    @ViewBuilder private func streetCharacter(in geometry: GeometryProxy) -> some View {
        let viewport = geometry.size
        let top = geometry.safeAreaInsets.top
        let fullHeight = viewport.height + top + geometry.safeAreaInsets.bottom
        let plateHeight = streetPlateHeight(fullHeight: fullHeight, origin: geometry.frame(in: .global).minY - top)
        let target = min(plateHeight * 0.17, viewport.width * 0.34)
        if let landmarks = homeBackground.sceneLandmarks {
            let available = effectPreview ? !developerValues.slotMissing && developerValues.displayPrecipitation != "null"
                : WeatherEffectConfiguration.normalizedPrecipitation(selectedHour?.precipitationType) != "null"
            StreetWeatherScene(landmarks: landmarks, npc: streetNPC, signals: ShopSignals(precipitation: available, temperature: temperatureValue != nil),
                            still: reduceMotion || voiceOver || scenePhase != .active || showsRegionSearch || regionManagementPresented,
                            page: weeklyProgress, artwork: backgroundAsset,
                            viewport: viewport, plateHeight: plateHeight, topInset: top, height: spriteHeight(target)) {
                height, items, pose in character(height: height, items: items, pose: pose)
            }
            .id(live.region?.id)
            .id(homeBackground)
        } else {
            roamingCharacter(target: target)
                .position(x: viewport.width / 2, y: plateHeight * 0.79 - top - spriteHeight(target) / 2)
        }
    }

    private func spriteHeight(_ target: CGFloat) -> CGFloat {
        max(1, floor(target * displayScale / 36)) / displayScale * 36
    }

    private func roamingCharacter(target: CGFloat) -> some View {
        let height = spriteHeight(target)
        let pixel = height / 36
        let npc = streetNPC
        let still = reduceMotion || voiceOver
        let paused = still || scenePhase != .active || showsWeekly || showsRegionSearch || regionManagementPresented
        return TimelineView(.animation(minimumInterval: 1 / 12.0, paused: paused)) { tick in
            let elapsed = (walkPausedAt ?? tick.date).timeIntervalSince(walkStart)
            let pose = npc.pose(elapsed: max(0, elapsed), reducedMotion: still)
            character(height: height, items: npc.items, pose: pose)
                .offset(x: CGFloat(pose.offsetPixels) * pixel)
        }
        .onChange(of: paused, initial: true) { _, value in pauseWalking(value) }
        .onDisappear { pauseWalking(true) }
        .onChange(of: npc.items) { _, _ in walkStart = walkPausedAt ?? Date() }
    }

    private func pauseWalking(_ paused: Bool) {
        let now = Date()
        if paused {
            if walkPausedAt == nil { walkPausedAt = now }
        } else if let since = walkPausedAt {
            walkStart = walkStart.addingTimeInterval(now.timeIntervalSince(since))
            walkPausedAt = nil
        }
    }

    private func character(height: CGFloat, items: [WardrobeItem], pose: StreetNPCPose) -> some View {
        Button(action: speakCharacter) {
            Image(pose.bodyAsset)
                .resizable()
                .interpolation(.none)
                .overlay {
                    StreetWardrobeOverlay(bodyAsset: pose.bodyAsset, items: items, front: pose.front, walkFrame: pose.walkFrame,
                                          handLift: pose.handLift, gesture: pose.gesture, subject: pose.subject, turning: pose.turning, reachTarget: pose.reachTarget)
                }
                .frame(width: height, height: height)
                .scaleEffect(x: pose.facesLeft ? -1 : 1, y: 1)
                .scaleEffect(x: 1, y: 1 + pose.breathing / 36, anchor: .bottom)
                .transformEffect(CGAffineTransform(a: 1, b: 0, c: -pose.forwardLean, d: 1,
                                                   tx: height * pose.forwardLean, ty: 0))
                .brightness(isNight ? -0.08 : 0)
                .offset(y: CGFloat(pose.bobPixels) * height / 36)
                .background(alignment: .bottom) {
                    PixelPanel(step: 3).fill(PixelPalette.ink.opacity(isNight ? 0.22 : 0.15))
                        .frame(width: height * 0.43, height: max(2, height * 0.05))
                        .padding(.bottom, height * 0.025)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onGeometryChange(for: CGRect.self) { proxy in proxy.frame(in: .global) } action: { frame in
            characterFrame = frame
        }
        .accessibilityLabel("웨더후드 캐릭터")
        .accessibilityHint("탭하면 오늘 날씨나 짧은 이야기를 들려줘요")
        .accessibilityValue(characterSpeech ?? "")
        .overlay(alignment: .top) {
            if let characterSpeech, !typeSize.isAccessibilitySize {
                Text(characterSpeech)
                    .font(WeatherhoodTypography.font(size: 17, relativeTo: .body))
                    .foregroundStyle(Color(red: 0.26, green: 0.17, blue: 0.37))
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 22)
                    .padding(.top, 16)
                    .padding(.bottom, 28)
                    .frame(width: 200)
                    .frame(maxWidth: 280)
                    .background {
                        CharacterSpeechShape()
                            .fill(PixelPalette.cream)
                            .overlay { CharacterSpeechShape().stroke(PixelPalette.ink, lineWidth: 2) }
                            .shadow(color: PixelPalette.ink.opacity(0.25), radius: 0, x: 0, y: 4)
                    }
                    // Anchor the whole bubble above the image; wrapping grows upward.
                    .visualEffect { content, geometry in
                        content.offset(y: -geometry.size.height - 6)
                    }
                    .allowsHitTesting(false)
            }
        }
    }

    private var mainPanelShape: some View {
        WeeklyPixelPanel().fill(WeeklyPixel.paper)
            .overlay { WeeklyPixelPanel().stroke(WeeklyPixel.ink, lineWidth: 2) }
            .background(WeeklyPixelPanel().fill(WeeklyPixel.ink).offset(x: 1, y: 3))
    }

    private var mainTemperature: some View {
        Text(WeatherClock.temperature(temperatureValue))
            .font(WeatherhoodTypography.scaledFont(size: typeSize.isAccessibilitySize ? min(temperatureSize, 88) : temperatureSize, weight: .bold))
            .lineLimit(1)
            .minimumScaleFactor(0.65)
            .accessibilityLabel("\(effectPreview ? "테스트 기온" : followsCurrentTime ? "최신 기온" : "선택 시간 기온") \(WeatherClock.temperature(temperatureValue))")
    }

    private var mainCondition: some View {
        HStack(spacing: 6) {
            Text(displayedCondition)
                .accessibilityLabel(displayedEffects.sky == .unknown || displayedCondition == displayedEffects.sky.rawValue
                                    ? displayedCondition : "\(displayedCondition), \(displayedEffects.sky.rawValue)")
            if !effectPreview && selectedHour?.lightningExpected == true {
                Label("낙뢰 예상", systemImage: "bolt.fill")
            }
        }
        .font(WeatherhoodTypography.font(typeSize.isAccessibilitySize ? .headline : .title, weight: .bold))
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var feelsLikeLabel: some View {
        if !effectPreview, let value = followsCurrentTime ? live.today?.current.feelsLikeC : selectedHour?.feelsLikeC {
            Text("체감 \(WeatherClock.temperature(value))")
                .font(WeatherhoodTypography.font(.caption, family: .weeklyPixel))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
        }
    }

    private var mainWeatherCard: some View {
        Group {
            if typeSize.isAccessibilitySize {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .center, spacing: 16) {
                        mainTemperature
                        VStack(alignment: .leading, spacing: 0) {
                            mainCondition
                            feelsLikeLabel
                        }
                    }.fixedSize()
                    VStack(alignment: .leading, spacing: 0) {
                        mainTemperature
                        mainCondition
                        feelsLikeLabel
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    mainTemperature
                    mainCondition
                    feelsLikeLabel
                    if !followsCurrentTime && !effectPreview {
                        Text(selectedTimeLabel)
                            .font(WeatherhoodTypography.font(.caption, family: .weeklyPixel))
                            .padding(.top, 6)
                    }
                }
            }
        }
        .foregroundStyle(isNight ? WeeklyPixel.paper : WeeklyPixel.ink)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background {
            if typeSize.isAccessibilitySize {
                WeeklyPixelPanel().fill((isNight ? WeeklyPixel.ink : WeeklyPixel.paper)
                    .opacity(reduceTransparency ? 1 : 0.88))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var forecastSummary: some View {
        VStack(alignment: .leading, spacing: 0) {
            mainWeatherCard.padding(.top, typeSize.isAccessibilitySize ? 6 : 20)
            if !effectPreview && (live.loading || selectedForecastError != nil) {
                VStack(alignment: .leading, spacing: 6) {
                    if live.loading { ProgressView("날씨 불러오는 중") }
                    if let error = selectedForecastError {
                        Text(error)
                        Button("다시 불러오기") { live.refresh() }.disabled(live.loading)
                    }
                }
                .font(WeatherhoodTypography.font(.caption))
                .foregroundStyle(WeatherTheme.ink)
                .padding(10)
                .pixelPanel()
                .padding(.top, 16)
            }
            if effectPreview && showsTestValues {
                Text(developerValues.informationSummary)
                    .font(WeatherhoodTypography.font(.caption2))
                    .foregroundStyle(WeatherTheme.ink)
                    .padding(10)
                    .pixelPanel()
                    .padding(.top, 8)
            }
        }
    }

    private func sceneContent(height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            forecastSummary
            Spacer(minLength: 0)
            Color.clear.frame(height: 1)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, alignment: .leading).frame(height: height, alignment: .top)
        .overlay(alignment: .bottom) {
            if homeBackground == .planet {
                GeometryReader { geometry in
                    let target = min(height * 0.38, geometry.size.width * 0.40)
                    roamingCharacter(target: target)
                        .position(x: geometry.size.width / 2,
                                  y: geometry.size.height - 36 - spriteHeight(target) / 2)
                }
            }
        }
        .contentShape(Rectangle())
        .accessibilityAction(named: "주간 날씨 보기", openWeekly)
    }

    private func updatePageDrag(_ translation: CGFloat) {
        guard !reduceMotion else { return }
        weeklyProgress = min(1, max(0, (showsWeekly ? 1 : 0) + translation))
    }

    private func streetSwipe(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 12, coordinateSpace: .global)
            .updating($pageGestureActive) { _, active, _ in active = true }
            .onChanged { value in
                let dx = value.translation.width
                guard abs(dx) > abs(value.translation.height) * 1.5 else { return }
                updatePageDrag(-dx / max(1, width))
            }
            .onEnded { value in
                let dx = value.translation.width
                if abs(dx) > 45, abs(dx) > abs(value.translation.height) * 1.5 {
                    setWeekly(dx < 0)
                } else {
                    setWeekly(showsWeekly)
                }
            }
    }

    private var timeline: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForecastPlaybackBar(window: forecastWindow, selection: playback.selection,
                                onSeek: selectHourlyForecast,
                                onNow: resetToNow, onScrubbingChanged: { isScrubbing = $0 })
            if let error = live.todayError ?? live.timelineError {
                Text(error).font(WeatherhoodTypography.font(.subheadline))
                Button("다시 불러오기") { live.refresh() }
                    .font(WeatherhoodTypography.font(.caption, family: .weeklyPixel))
                    .disabled(live.loading || (max(live.todayRetryAt ?? .distantPast,
                                                 live.timelineRetryAt ?? .distantPast) > Date()))
            } else if live.loading {
                ProgressView("시간별 날씨 불러오는 중")
            }
        }
        .foregroundStyle(WeeklyPixel.ink)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(WeeklyPixel.paper.opacity(reduceTransparency ? 1 : 0.58))
        .overlay(alignment: .top) { Rectangle().fill(WeeklyPixel.ink).frame(height: 2) }
        .overlay(alignment: .bottom) { Rectangle().fill(WeeklyPixel.ink).frame(height: 2) }
        .padding(.bottom, 6)
    }

    private func rebuildWindow(today: TodayWeather?, tomorrow: WeatherTimeline?) {
        forecastWindow = ForecastPlaybackWindow(start: playback.start, regionID: live.region?.id,
                                                today: today, tomorrow: tomorrow)
    }

    private func selectHourlyForecast(_ instant: Date) {
        effectPreview = false
        previewScene = nil
        characterSpeech = nil
        playback.seek(to: instant)
    }

    private func setWeekly(_ weekly: Bool) {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.32)) {
            showsWeekly = weekly
            weeklyProgress = weekly ? 1 : 0
        }
    }

    private func openWeekly() { setWeekly(true) }
    private func closeWeekly() { setWeekly(false) }

    private func resetToNow() {
        effectPreview = false
        previewScene = nil
        characterSpeech = nil
        playback.follow(now: Date())
    }

    #if DEBUG || WEATHERHOOD_TESTING
    private func scrub(_ minute: Int) {
        guard let midnight = WeatherClock.day(WeatherClock.dateKey(playback.start)) else { return }
        var instant = midnight.addingTimeInterval(Double(minute * 60))
        if instant < playback.start { instant = instant.addingTimeInterval(86400) }
        selectHourlyForecast(instant)
    }
    #endif
    private enum ActivityPreview: String, CaseIterable {
        case cocoa, icedCoffee, handFan, electricFan, rain, particles
        var title: String {
            switch self {
            case .cocoa: "추운 날 · 핫초코"
            case .icedCoffee: "더운 날 · 아이스커피"
            case .handFan: "더운 날 · 부채"
            case .electricFan: "더운 날 · 휴대용 선풍기"
            case .rain: "비 · 우산"
            case .particles: "미세먼지 · 마스크"
            }
        }
    }

    private func previewActivity(_ sample: ActivityPreview) {
        selectDesign(sample == .rain ? .rain : .clear)
        previewSolarPhase = .day
        switch sample {
        case .cocoa:
            developerValues.numbers["temperature"] = 2
            previewHeldFamily = 0
        case .icedCoffee, .handFan, .electricFan:
            developerValues.numbers["temperature"] = 32
            previewHeldFamily = sample == .icedCoffee ? 2 : sample == .handFan ? 4 : 5
        case .rain:
            previewHeldFamily = 6
        case .particles:
            developerValues.grades["hourlyPM25"] = "bad"
        }
        walkStart = Date()
    }

    private func selectDesign(_ preset: WeatherDesignPreset) {
        previewHeldFamily = nil
        previewScene = nil
        previewSky = preset.sky
        developerValues = preset.values
        previewRain = .moderate
        previewWind = .light
        showsTestValues = false
        effectPreview = true
    }
    private func selectPreview(_ selection: WeatherScene) {
        #if DEBUG || WEATHERHOOD_TESTING
        scrub(selection.previewMinute)
        #endif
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

/// A dark glyph edge and a soft light halo separate text from both sky and buildings.
private struct WeatherHeadlineContrast: ViewModifier {
    private let outline = Color(red: 0.16, green: 0.10, blue: 0.25)

    func body(content: Content) -> some View {
        content
            .compositingGroup()
            .shadow(color: outline, radius: 0, x: -0.8, y: 0)
            .shadow(color: outline, radius: 0, x: 0.8, y: 0)
            .shadow(color: outline, radius: 0, x: 0, y: -0.8)
            .shadow(color: outline, radius: 0, x: 0, y: 0.8)
            .shadow(color: outline.opacity(0.6), radius: 0, x: 1, y: 2)
    }
}

/// Shared weather colors for the main temperature and condition label.
private struct WeatherHeadlinePalette {
    let value: Double?
    let effects: WeatherEffectConfiguration
    let isNight: Bool
    private var wet: Bool { effects.precipitation == "rain" || effects.precipitation == "rain_snow" }
    private var snowy: Bool { effects.precipitation == "snow" || effects.precipitation == "rain_snow" }
    private var cold: Bool { (value ?? 10) <= 0 }
    var colors: [Color] {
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
}

/// Decorative numerals only; weather data, layout, and the app's text typography stay unchanged.
private struct CharacterTemperature: View {
    let value: Double?
    let size: CGFloat
    let effects: WeatherEffectConfiguration
    let isNight: Bool

    var body: some View {
        PixelTemperatureDigits(text: WeatherClock.temperature(value), height: size,
                               color: WeatherHeadlinePalette(value: value, effects: effects, isNight: isNight).colors[0])
    }
}


/// A stepped bubble and stepped tail share a single outline.
private struct CharacterSpeechShape: Shape {
    func path(in rect: CGRect) -> Path {
        let b = rect.maxY - 12, s: CGFloat = 5
        let x = rect.minX, r = rect.maxX, y = rect.minY, m = rect.midX
        var p = Path()
        p.addLines([
            CGPoint(x:x+2*s,y:y), CGPoint(x:r-2*s,y:y), CGPoint(x:r-2*s,y:y+s),
            CGPoint(x:r-s,y:y+s), CGPoint(x:r-s,y:y+2*s), CGPoint(x:r,y:y+2*s),
            CGPoint(x:r,y:b-2*s), CGPoint(x:r-s,y:b-2*s), CGPoint(x:r-s,y:b-s),
            CGPoint(x:r-2*s,y:b-s), CGPoint(x:r-2*s,y:b), CGPoint(x:m+10,y:b),
            CGPoint(x:m+10,y:b+6), CGPoint(x:m+5,y:b+6), CGPoint(x:m+5,y:b+12),
            CGPoint(x:m-5,y:b+12), CGPoint(x:m-5,y:b+6), CGPoint(x:m-10,y:b+6),
            CGPoint(x:m-10,y:b), CGPoint(x:x+2*s,y:b), CGPoint(x:x+2*s,y:b-s),
            CGPoint(x:x+s,y:b-s), CGPoint(x:x+s,y:b-2*s), CGPoint(x:x,y:b-2*s),
            CGPoint(x:x,y:y+2*s), CGPoint(x:x+s,y:y+2*s), CGPoint(x:x+s,y:y+s),
            CGPoint(x:x+2*s,y:y+s)
        ])
        p.closeSubpath(); return p
    }
}


/// Gradient stops are in home artwork coordinates, before the weekly sky is cropped.
private struct SkyLightWash: View {
    let lighting: SkyLighting
    let muted: Bool

    var body: some View {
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


/// Main-only sky. The weekly scene and precipitation renderer are independent.
private struct MainPixelSunnySky: UIViewRepresentable {
    let active: Bool
    let reduceMotion: Bool

    func makeUIView(context: Context) -> SKView {
        let view = SKView()
        view.backgroundColor = .clear
        view.allowsTransparency = true
        view.isUserInteractionEnabled = false
        view.preferredFramesPerSecond = 30
        let scene = MainPixelSunnyScene(size: CGSize(width: 390, height: 844))
        scene.scaleMode = .resizeFill
        view.presentScene(scene)
        scene.motionReduced = reduceMotion
        view.isPaused = !active || reduceMotion
        return view
    }

    func updateUIView(_ view: SKView, context: Context) {
        (view.scene as? MainPixelSunnyScene)?.motionReduced = reduceMotion
        view.isPaused = !active || reduceMotion
    }

    static func dismantleUIView(_ view: SKView, coordinator: ()) {
        view.isPaused = true
        view.presentScene(nil)
    }
}

private final class MainPixelSunnyScene: SKScene {
    var motionReduced = false
    private let sunBody = SKNode()
    private let rays = SKNode()
    private var clouds: [SKNode] = []
    private var rayFrame = 0
    private var stepElapsed: TimeInterval = 0
    private var elapsed: TimeInterval = 0
    private var previousTime: TimeInterval?
    private var pixel: CGFloat { max(1, size.width / 224) }

    override init(size: CGSize) {
        super.init(size: size)
        backgroundColor = .clear
        addChild(sunBody)
        addChild(rays)
    }
    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func didMove(to view: SKView) { layoutSky() }
    override func didChangeSize(_ oldSize: CGSize) { layoutSky() }

    private func shape(_ path: CGPath, color: UIColor) -> SKShapeNode {
        let node = SKShapeNode(path: path)
        node.fillColor = color
        node.strokeColor = .clear
        node.lineWidth = 0
        node.isAntialiased = false
        return node
    }

    private func layoutSky() {
        guard size.width > 0 && size.height > 0 else { return }
        sunBody.removeAllChildren()
        clouds.forEach { $0.removeFromParent() }
        clouds.removeAll()
        let position = CGPoint(x: (size.width * 0.77 / pixel).rounded() * pixel,
                               y: (size.height * 0.76 / pixel).rounded() * pixel)
        sunBody.position = position
        rays.position = position
        for (radius, color) in [(12, UIColor(red: 0.95, green: 0.65, blue: 0.20, alpha: 1)),
                                (11, UIColor(red: 1, green: 0.85, blue: 0.40, alpha: 1))] {
            let path = CGMutablePath()
            for y in -radius..<radius {
                for x in -radius..<radius where x*x + y*y <= radius*radius {
                    path.addRect(CGRect(x: CGFloat(x)*pixel, y: CGFloat(y)*pixel, width: pixel, height: pixel))
                }
            }
            sunBody.addChild(shape(path, color: color))
        }
        // Small, sparse stepped clouds; no stationary cloud baked into this plate.
        let points: [CGPoint] = [CGPoint(x:0,y:0),CGPoint(x:60,y:0),CGPoint(x:60,y:4),
            CGPoint(x:48,y:4),CGPoint(x:48,y:9),CGPoint(x:39,y:9),CGPoint(x:39,y:15),
            CGPoint(x:29,y:15),CGPoint(x:29,y:20),CGPoint(x:19,y:20),CGPoint(x:19,y:14),
            CGPoint(x:10,y:14),CGPoint(x:10,y:7),CGPoint(x:0,y:7)]
        for index in 0..<2 {
            let path = CGMutablePath()
            path.addLines(between: points.map { CGPoint(x:$0.x*pixel,y:$0.y*pixel) })
            path.closeSubpath()
            let cloud = shape(path, color: UIColor(red: 1, green: 0.97, blue: 0.89, alpha: 1))
            cloud.setScale(index == 0 ? 0.95 : 0.8)
            clouds.append(cloud)
            addChild(cloud)
        }
        drawRays()
        positionClouds()
    }

    private func drawRays() {
        rays.removeAllChildren()
        // Eight short bars jump between pixel-grid positions; never rotate the disk.
        // One 22.5-degree step every 0.45s, with staggered bright/dim frames.
        for index in 0..<8 {
            let angle = CGFloat(index) * .pi / 4 - CGFloat(rayFrame) * .pi / 8
            let path = CGMutablePath()
            var cells = Set<Int>()
            for radius in 18...22 {
                let x = Int((cos(angle) * CGFloat(radius)).rounded())
                let y = Int((sin(angle) * CGFloat(radius)).rounded())
                for dx in 0..<2 { for dy in 0..<2 { cells.insert((y + dy + 32) * 64 + x + dx + 32) } }
            }
            // Non-overlapping cells avoid holes where adjacent filled paths intersect.
            for cell in cells.sorted() {
                path.addRect(CGRect(x:CGFloat(cell % 64 - 32)*pixel,
                                    y:CGFloat(cell / 64 - 32)*pixel, width:pixel, height:pixel))
            }
            let ray = shape(path, color: UIColor(red:1,green:0.94,blue:0.66,alpha:1))
            ray.alpha = (index + rayFrame) % 3 == 0 ? 0.38 : 1
            rays.addChild(ray)
        }
    }

    private func positionClouds() {
        for (index, cloud) in clouds.enumerated() {
            let start: CGFloat = index == 0 ? -32 : 185
            let drift = CGFloat(elapsed) * (index == 0 ? 0.65 : 0.4)
            let x = (start + 70 + drift).truncatingRemainder(dividingBy: 294) - 70
            cloud.position = CGPoint(x:x.rounded()*pixel, y:size.height*(index == 0 ? 0.58 : 0.42))
        }
    }

    override func update(_ currentTime: TimeInterval) {
        defer { previousTime = currentTime }
        guard !motionReduced, let previousTime else { return }
        // Clamp resumed frames so backgrounding never fast-forwards the scene.
        let delta = min(1.0/15, max(0, currentTime - previousTime))
        elapsed += delta
        stepElapsed += delta
        if stepElapsed >= 0.45 {
            stepElapsed.formTruncatingRemainder(dividingBy: 0.45)
            rayFrame = (rayFrame + 1) % 16
            drawRays()
        }
        positionClouds()
    }
}
