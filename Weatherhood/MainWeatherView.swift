import SwiftUI
import Combine
import SpriteKit
import CoreLocation

/// Approved planet backgrounds; weather animation remains in SpriteKit.
struct MainWeatherView: View {
    @Binding var state: MainWeatherState
    var onProfile: (WeatherScene, Int?, Bool, String) -> Void = { _, _, _, _ in }
    @ObservedObject var live: LiveWeatherStore
    var onManageRegions: () -> Void = {}
    var regionManagementPresented = false
    @State private var autoLocateInPicker = false
    @State private var launchLocationRestored = false
    @StateObject private var passiveLocation = CurrentLocationLookup()
    @State private var openManagementAfterPicker = false
    @State private var regionPickerOpened = false
    @State private var showsRegionSearch = false
    @State private var followsCurrentTime = true
    @State private var selectedForecastDate: String?
    @State private var hourlyPage = 0
    @State private var didStart = false
    @State private var didShowStartupSpeech = false
    @State private var previewSolarPhase: SolarPhase = .day
    @State private var showsWeekly = false
    @GestureState(resetTransaction: Transaction(animation: .easeInOut(duration: 0.2)))
    private var switcherDrag: CGFloat = 0
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var characterSpeech: String?
    @State private var characterTapCount = 0
    @State private var characterFrame: CGRect = .zero
    @State private var lastCharacterSpeech: String?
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
        return selectedForecastDay?.solarConditions(regionID: region.id, selectedDate: displayedDate, minute: state.minute) ?? .unknown
    }
    private var isNight: Bool { sun.lighting == .night }
    private var displayedDate: String { selectedForecastDate ?? live.date }
    private var selectedForecastDay: (any HourlyWeatherDay)? { forecastDay(for: displayedDate) }
    private func forecastDay(for date: String) -> (any HourlyWeatherDay)? {
        if date == live.today?.date { return live.today }
        if date == live.tomorrow?.date { return live.tomorrow }
        return nil
    }
    private var selectedHour: WeatherHour? { selectedForecastDay?.hour(at: state.minute) }
    private var selectedForecastError: String? {
        displayedDate == live.date ? live.todayError : live.timelineError
    }
    private var selectedTimeLabel: String {
        "\(displayedDate == live.date ? "오늘" : "내일") · \(state.timeLabel)"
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
        return effects
    }
    private var showsSunnySky: Bool {
        displayedEffects.sky == .sunny && displayedEffects.precipitation == "none"
            && displayedEffects.solarPhase == .day
            && (effectPreview ? !developerValues.slotMissing : selectedHour != nil)
    }
    private var backgroundAsset: String {
        showsSunnySky ? "MainPlanetDayClear" : displayedEffects.artwork(for: sun.lighting)
    }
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

    private var weatherCanvas: some View {
        GeometryReader { geometry in
            let height = max(0, geometry.size.height)
            Group {
                if typeSize.isAccessibilitySize {
                    ScrollView(.vertical) {
                        mainPanel(height: height)
                            .frame(width: geometry.size.width)
                    }
                    .scrollIndicators(.hidden)
                    .scrollBounceBehavior(.basedOnSize)
                    .scrollDisabled(showsWeekly)
                } else {
                    mainPanel(height: height)
                }
            }
            .frame(width: geometry.size.width, height: height, alignment: .top)
            .allowsHitTesting(!showsWeekly)
            .accessibilityHidden(showsWeekly)
            .overlay(alignment: .top) {
                WeatherInfoView(live: live, presentation: weeklyPresentation, isPresented: showsWeekly,
                                chooseRegion: openRegionPicker, close: closeWeekly)
                    .padding(.top, typeSize.isAccessibilitySize ? 116 : 64)
                    .offset(x: geometry.size.width * (1 - weeklyProgress))
                    .allowsHitTesting(showsWeekly && switcherDrag == 0)
                    .accessibilityHidden(!showsWeekly)
            }
            .clipped()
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
                let maxY = max(minY, geometry.size.height - halfHeight - 140)
                let origin = developerPosition ?? CGPoint(x: maxX, y: maxY)
                let center = CGPoint(
                    x: min(maxX, max(minX, origin.x + developerDrag.width)),
                    y: min(maxY, max(minY, origin.y + developerDrag.height))
                )
                developerMenu
                    .frame(width: min(116, max(0, geometry.size.width - 24)))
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
        .overlay(alignment: .bottom) {
            if !showsWeekly { timeline }
        }
        .background {
            GeometryReader { backgroundGeometry in
                // Rain is animated separately; never use a plate with baked-in streaks.
                PlanetBackground(asset: backgroundAsset)
                    .overlay { SkyLightWash(lighting: sun.lighting, effects: displayedEffects) }
                    .frame(width: backgroundGeometry.size.width, height: backgroundGeometry.size.height)
                    .clipped()
                    .overlay {
                        if showsSunnySky {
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
                                           effects: displayedEffects)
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

    var body: some View {
        weatherCanvas
        .onReceive(clock) { now in
            guard scenePhase == .active else { return }
            live.refreshIfNeeded(now: now)
            if followsCurrentTime && !effectPreview { state.scrub(to: Double(WeatherClock.minute(now))) }
            else if !effectPreview { state.advance() }
        }
        .onChange(of: live.date) { _, _ in resetToNow(); resetCharacterSpeech() }
        .onChange(of: live.region?.id) { _, _ in effectPreview = false; resetToNow(); resetCharacterSpeech() }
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
            WeatherRegionPicker(live: live, autoLocate: autoLocateInPicker) { region, usesGPS in
                live.select(region, usingCurrentLocation: usesGPS)
                showsRegionSearch = false
            } manage: {
                openManagementAfterPicker = true
                showsRegionSearch = false
            }
        }
        .onChange(of: regionManagementPresented) { _, presented in
            if !presented, live.region == nil {
                autoLocateInPicker = false
                showsRegionSearch = true
            }
        }
        .task {
            guard !didStart else { return }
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
            if phase != .active { state.pause(); characterSpeech = nil }
            else {
                live.refreshIfNeeded()
                if launchLocationRestored, live.followsCurrentLocation, !showsRegionSearch, !regionManagementPresented { resolveCurrentRegion() }
            }
        }
        .onDisappear { state.pause(); characterSpeech = nil }
        #if DEBUG || WEATHERHOOD_TESTING
        .sheet(isPresented: $showsDeveloperSettings) {
            WeatherDeveloperSettings(values: $developerValues, sky: $previewSky,
                                     enabled: $effectPreview, rain: $previewRain, wind: $previewWind)
        }
        .onChange(of: effectPreview) { _, enabled in
            resetCharacterSpeech()
            if enabled { state.pause() }
        }
        .task(id: "\(live.today?.date ?? ""):\(live.tomorrow?.date ?? "")") {
            guard ProcessInfo.processInfo.environment["WEATHERHOOD_VERIFY_HOURLY"] == "1",
                  live.today != nil, let tomorrow = live.tomorrow else { return }
            resetToNow()
            let originalDate = displayedDate
            let nextDay = WeatherClock.day(tomorrow.date)!
            selectHourlyForecast(nextDay, isNow: false)
            precondition(displayedDate == tomorrow.date && state.minute == 0 && !followsCurrentTime)
            precondition(selectedForecastDay?.date == tomorrow.date)
            precondition(selectedHour?.temperatureC == tomorrow.hour(at: 0)?.temperatureC)
            selectHourlyForecast(nextDay.addingTimeInterval(3600), isNow: false)
            precondition(displayedDate == tomorrow.date && state.minute == 60 && !followsCurrentTime)
            selectHourlyForecast(Date(), isNow: true)
            precondition(displayedDate == originalDate && followsCurrentTime && selectedForecastDate == nil)
            FileHandle.standardOutput.write(Data("PASS: hourly next-day selection and now selection\n".utf8))
        }
        .onAppear {
            if ProcessInfo.processInfo.environment["WEATHERHOOD_SHOW_REGION_SEARCH"] == "1" { showsRegionSearch = true }
            if ProcessInfo.processInfo.environment["WEATHERHOOD_SHOW_WEEKLY"] == "1" { openWeekly() }
            if let value = ProcessInfo.processInfo.environment["WEATHERHOOD_SOLAR_PREVIEW"],
               let phase = SolarPhase(rawValue: value) { previewSolarPhase = phase }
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
            HStack(spacing: 4) {
                Image(systemName: "slider.horizontal.3")
                Text("개발자 모드")
                if effectPreview {
                    Rectangle().fill(WeeklyPixel.highlight).frame(width: 4, height: 4)
                }
            }
            .font(.custom(WeatherhoodTypography.pixelBoldName, size: 11, relativeTo: .caption2))
            .foregroundStyle(WeeklyPixel.ink)
            .padding(.horizontal, 6)
            .padding(.vertical, 6)
            .background { mainPanelShape }
            .frame(minHeight: 44)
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

    private func mainPanel(height: CGFloat) -> some View {
        VStack(spacing: 0) {
            if typeSize.isAccessibilitySize {
                sceneContent(height: temperatureSize * 1.5 + 480)
                    .opacity(1 - weeklyProgress)
                PlanetBackground(asset: backgroundAsset).frame(height: 300)
                    .overlay { SkyLightWash(lighting: sun.lighting, effects: displayedEffects) }
                    .accessibilityLabel("\(scene.title) 하늘과 크레이터가 있는 행성 배경")
                    .padding(.vertical, 16)
                    .opacity(1 - weeklyProgress)
            } else {
                // Keep the header and timeline anchored to the viewport, not scroll content.
                sceneContent(height: max(0, height - 220))
                    .opacity(1 - weeklyProgress)
            }
            Spacer(minLength: 0)
        }
        .padding(.top, typeSize.isAccessibilitySize ? 104 : 52)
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
                .font(WeatherhoodTypography.font(.footnote, weight: .bold, family: .weeklyPixel))
                .foregroundStyle(selected ? PixelPalette.ink : PixelPalette.ink.opacity(0.75))
                .frame(maxWidth: .infinity, minHeight: 44)
    }

    private var header: some View {
        GeometryReader { geometry in
            let switchWidth = min(188, geometry.size.width * 0.54)
            let locationWidth = max(44, (geometry.size.width - switchWidth) / 2 - 6)
            ZStack(alignment: .top) {
                weatherSwitcher
                    .frame(width: typeSize.isAccessibilitySize ? geometry.size.width : switchWidth)
                    .padding(.top, typeSize.isAccessibilitySize ? 56 : 4)
                HStack(spacing: 0) {
                    locationButton
                        .frame(width: typeSize.isAccessibilitySize ? geometry.size.width - 60 : locationWidth,
                               alignment: .center)
                    Spacer(minLength: 0)
                    Button { state.pause(); onProfile(scene, temperature, effectPreview, backgroundAsset) } label: {
                        PixelIcon(name: "person", size: 22)
                            .foregroundStyle(WeeklyPixel.ink)
                            .padding(8)
                            .weeklyPixelPanel(fill: WeeklyPixel.paper.opacity(reduceTransparency ? 1 : 0.58))
                            .frame(width: 52, height: 52)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityLabel("마이 화면")
                }
            }
        }
        .frame(height: typeSize.isAccessibilitySize ? 104 : 52)
    }
    private func openRegionPicker() {
        state.pause()
        regionPickerOpened = true
        autoLocateInPicker = false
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
        if live.region == nil {
            autoLocateInPicker = shouldUseGPS
            showsRegionSearch = true
        } else if shouldUseGPS {
            let status = await CurrentLocationPermission.shared.requestIfNeeded()
            guard !Task.isCancelled, !regionPickerOpened, live.selectionRevision == revision,
                  status == .authorizedAlways || status == .authorizedWhenInUse else { return }
            resolveCurrentRegion()
        }
    }

    private func resolveCurrentRegion() {
        let status = CurrentLocationPermission.shared.status
        guard status == .authorizedAlways || status == .authorizedWhenInUse else { return }
        let revision = live.selectionRevision
        passiveLocation.start(api: live.api) { region in
            guard live.selectionRevision == revision, !showsRegionSearch else { return }
            live.select(region, usingCurrentLocation: true)
        }
    }

    private var locationButton: some View {
        Button(action: openRegionPicker) {
            HStack(spacing: 3) {
                Text(live.region?.headerName ?? "지역 선택")
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                PixelIcon(name: "chevron.down", size: 10)
            }
            .font(WeatherhoodTypography.font(.caption, weight: .bold, family: .weeklyPixel))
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
        characterTapCount = 0
        lastCharacterSpeech = nil
    }

    private func speakCharacter() {
        didShowStartupSpeech = true
        let weather = effectPreview ? [
            "테스트 날씨야. \(displayedCondition).",
            "지금은 \(displayedCondition) 상태를 보고 있어.",
            "\(displayedCondition) 날씨를 테스트 중이야."
        ] : CharacterDialogue.messages(today: live.todayError == nil ? live.today : nil, regionID: live.region?.id)
        let next = CharacterDialogue.next(weather: weather, tapIndex: characterTapCount,
                                          previous: lastCharacterSpeech)
        characterTapCount += 1
        lastCharacterSpeech = next
        characterSpeech = next
        speechID = UUID()
    }

    private func character(height: CGFloat) -> some View {
        Button(action: speakCharacter) {
            Image("PixelPlanetCharacter")
                .resizable()
                .interpolation(.none)
                .scaledToFit()
                .frame(height: height)
                .background(alignment: .bottom) {
                    PixelPanel(step: 3).fill(PixelPalette.ink.opacity(isNight ? 0.22 : 0.15))
                        .frame(width: height * 0.43, height: 12)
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
            if let characterSpeech {
                Text(characterSpeech)
                    .font(WeatherhoodTypography.font(size: 17, relativeTo: .body))
                    .foregroundStyle(Color(red: 0.26, green: 0.17, blue: 0.37))
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 22)
                    .padding(.top, 16)
                    .padding(.bottom, 28)
                    .frame(maxWidth: 280)
                    .background {
                        CharacterSpeechShape()
                            .fill(PixelPalette.cream)
                            .overlay { CharacterSpeechShape().stroke(PixelPalette.ink, lineWidth: 2) }
                            .shadow(color: PixelPalette.ink.opacity(0.25), radius: 0, x: 0, y: 4)
                    }
                    // Anchor the whole bubble above the image; wrapping grows upward.
                    .visualEffect { content, geometry in
                        content.offset(y: -geometry.size.height - 36)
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

    private var mainWeatherCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(WeatherClock.temperature(temperatureValue))
                .font(WeatherhoodTypography.scaledFont(size: temperatureSize, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .accessibilityLabel("\(effectPreview ? "테스트 기온" : followsCurrentTime ? "최신 기온" : "선택 시간 기온") \(WeatherClock.temperature(temperatureValue))")
            HStack(spacing: 6) {
                Text(displayedCondition)
                if !effectPreview && selectedHour?.lightningExpected == true {
                    Label("낙뢰 예상", systemImage: "bolt.fill")
                }
            }
            .font(WeatherhoodTypography.font(.title, weight: .bold))
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            if !followsCurrentTime && !effectPreview {
                Text(selectedTimeLabel)
                    .font(WeatherhoodTypography.font(.caption, family: .weeklyPixel))
                    .padding(.top, 6)
            }
        }
        .foregroundStyle(isNight ? WeeklyPixel.paper : WeeklyPixel.ink)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func sceneContent(height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            mainWeatherCard.padding(.top, 20)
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
            Spacer(minLength: 0)
            Color.clear.frame(height: 1)
                .accessibilityElement()
                .accessibilityLabel("부드러운 크레이터가 있는 행성 지면")
        }
        .frame(maxWidth: .infinity, alignment: .leading).frame(height: height, alignment: .top)
        .overlay(alignment: .bottom) {
            character(height: min(300, max(120, height * 0.49)))
                .padding(.bottom, 36)
        }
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
        VStack(alignment: .leading, spacing: 8) {
            TimelineView(.everyMinute) { context in
                mainHourlyCards(now: context.date)
            }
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

    private func mainHourlyCards(now: Date) -> some View {
        let allHours = WeatherClock.hourlyWindow(from: now)
        let hours = stride(from: 0, to: allHours.count, by: 2).map { allHours[$0] }
        let lastPage = max(0, (hours.count - 1) / 5)
        let page = min(hourlyPage, lastPage)
        // Keep five complete cards on the final page, overlapping the previous page if needed.
        let start = min(page * 5, max(0, hours.count - 5))
        let end = min(start + 5, hours.count)
        return VStack(spacing: 2) {
            HStack(spacing: 4) {
                HStack(spacing: 4) {
                    ForEach(start..<end, id: \.self) { index in
                        mainHourlyCard(at: hours[index], isNow: index == 0, now: now)
                    }
                }
                .frame(maxWidth: .infinity)
                Button {
                    selectHourlyForecast(Date(), isNow: true)
                    hourlyPage = 0
                } label: {
                    MainHourlyReturnIcon()
                        .fill(WeeklyPixel.ink, style: FillStyle(antialiased: false))
                        .frame(width: 22, height: 22)
                        .accessibilityHidden(true)
                }
                .buttonStyle(MainHourlyReturnButtonStyle())
                .accessibilityLabel("현재 시간 날씨로 돌아가기")
            }
            .padding(.horizontal, 6)
            .contentShape(Rectangle())
            .simultaneousGesture(DragGesture(minimumDistance: 24).onEnded { value in
                guard abs(value.translation.width) > abs(value.translation.height) * 1.25 else { return }
                if value.translation.width < -30 { hourlyPage = min(lastPage, page + 1) }
                else if value.translation.width > 30 { hourlyPage = max(0, page - 1) }
            })
        }
    }

    private func mainHourlyCard(at instant: Date, isNow: Bool, now: Date) -> some View {
        let date = WeatherClock.dateKey(instant)
        let minute = WeatherClock.minute(instant)
        let day = forecastDay(for: date)
        let entry = day?.hour(at: minute)
        let phase = day?.solarPhase(regionID: live.region?.id ?? "", selectedDate: date,
                                   minute: isNow ? WeatherClock.minute(now) : minute) ?? .unknown
        let effects = WeatherEffectConfiguration(skyCode: entry?.sky,
                                                precipitationType: entry?.precipitationType, solarPhase: phase)
        let selected = !effectPreview && (followsCurrentTime ? isNow : (displayedDate == date && state.minute / 60 == minute / 60))
        let label = isNow ? "지금" : (minute == 0 && date != live.date ? "내일 0시" : "\(minute / 60)시")
        return Button { selectHourlyForecast(instant, isNow: isNow) } label: {
            VStack(spacing: 5) {
                Text(label)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .font(WeatherhoodTypography.font(.caption, weight: selected ? .bold : .regular, family: .weeklyPixel))
                MainHourlySprite(effects: effects)
                Text(WeatherClock.temperature(entry?.temperatureC))
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .font(WeatherhoodTypography.font(.callout, weight: .bold, family: .weeklyPixel))
            }
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .foregroundStyle(WeeklyPixel.ink)
            .background(selected ? WeeklyPixel.highlight : WeeklyPixel.tile.opacity(reduceTransparency ? 1 : 0.30))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(date == live.date ? "오늘" : "내일") \(label), \(entry == nil ? "정보 없음" : effects.title), \(WeatherClock.temperature(entry?.temperatureC))")
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private func selectHourlyForecast(_ instant: Date, isNow: Bool) {
        state.pause()
        effectPreview = false
        previewScene = nil
        characterSpeech = nil
        if isNow { resetToNow() }
        else {
            followsCurrentTime = false
            selectedForecastDate = WeatherClock.dateKey(instant)
            state.scrub(to: Double(WeatherClock.minute(instant)))
        }
    }

    private func openWeekly() {
        state.pause()
        withAnimation(.easeInOut(duration: 0.2)) {
            showsWeekly = true
        }
    }

    private func closeWeekly() {
        withAnimation(.easeInOut(duration: 0.2)) { showsWeekly = false }
    }

    private func scrub(_ minute: Int) {
        selectedForecastDate = nil
        followsCurrentTime = false
        effectPreview = false
        previewScene = nil
        state.scrub(to: Double(minute))
    }
    private func resetToNow() {
        hourlyPage = 0
        selectedForecastDate = nil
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


private struct MainHourlySprite: View {
    let effects: WeatherEffectConfiguration
    private var row: Int {
        switch effects.precipitation {
        case "rain": return 5
        case "snow": return 6
        case "rain_snow": return 7
        default:
            switch effects.sky {
            case .sunny: return effects.solarPhase == .night ? 1 : 0
            case .partlyCloudy: return effects.solarPhase == .night ? 3 : 2
            case .overcast: return 4
            case .unknown: return 8
            }
        }
    }
    var body: some View {
        Image("WeeklyForecastSprites")
            .resizable().interpolation(.none)
            .frame(width: 8 * 32, height: 9 * 32)
            .offset(x: 0, y: CGFloat(-row * 32))
            .frame(width: 32, height: 32, alignment: .topLeading)
            .clipped().accessibilityHidden(true)
    }
}

private struct MainHourlyReturnIcon: Shape {
    enum Kind { case back, arrow }
    var kind: Kind = .back
    func path(in rect: CGRect) -> Path {
        let rows: [String]
        switch kind {
        case .arrow:
            rows = ["00000110000", "00000111000", "00000011100", "11111111110", "11111111111", "11111111111", "11111111110", "00000011100", "00000111000", "00000110000", "00000000000"]
        case .back:
            rows = [
            "00010000000",
            "00110000000",
            "01111111000",
            "11111111100",
            "01110001110",
            "00110000110",
            "00010000110",
            "00000000110",
            "00000001110",
            "00111111100",
            "00111111000"
        ]
        }
        let unit = floor(min(rect.width, rect.height) / 11)
        let x0 = rect.midX - unit * 5.5
        let y0 = rect.midY - unit * 5.5
        var path = Path()
        for (y, row) in rows.enumerated() {
            for (x, cell) in row.enumerated() where cell == "1" {
                path.addRect(CGRect(x: x0 + CGFloat(x) * unit, y: y0 + CGFloat(y) * unit,
                                    width: unit, height: unit))
            }
        }
        return path
    }
}

private struct MainHourlyReturnButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(width: 36, height: 32)
            .background(WeeklyPixelPanel().fill(configuration.isPressed ? WeeklyPixel.highlight : WeeklyPixel.tile))
            .overlay(WeeklyPixelPanel().stroke(WeeklyPixel.ink, lineWidth: 2))
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }
}
