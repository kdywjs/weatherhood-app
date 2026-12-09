# Weatherhood iOS

Swift 6·SwiftUI·SpriteKit 기반 iOS 17+ 앱이다. 외부 패키지는 사용하지 않는다. Galmuri11과 LINE Seed KR Regular/Bold를 역할별로 번들에서 등록하며 시스템 UI와 SF Symbols는 OS 서체를 사용한다.

기능 원본: [날씨 표현](https://github.com/kdywjs/weatherhood-specs/blob/main/specs/weather-presentation/requirements.md), [주간 날씨](https://github.com/kdywjs/weatherhood-specs/blob/main/specs/weather-information/requirements.md). 계약: [오늘 날씨](https://github.com/kdywjs/weatherhood-specs/blob/main/contracts/today-weather-api.md), [주간 날씨](https://github.com/kdywjs/weatherhood-specs/blob/main/contracts/weekly-weather-api.md), [지역](https://github.com/kdywjs/weatherhood-specs/blob/main/contracts/region-api.md).

## 실행과 설정

`Weatherhood.xcodeproj` → Weatherhood scheme → iPhone Simulator → Run. bundle ID는 `co.kr.ansandy.weatherhood`다. 공개 개발 API의 HTTPS 주소는 `WeatherAPI.swift`에 있다. 공급처 인증키·Apple 키는 앱에 넣지 않는다. ATS 예외나 인증서 검증 우회는 없다.

처음 실행하면 현재 위치 또는 직접 검색으로 지역을 선택해야 한다. 선택 전에는 화면을 닫을 수 없다. 마지막 선택 지역의 ID·표시 정보를 로컬에 저장해 재실행 시 복원하고 날씨를 다시 조회한다. GPS 좌표나 날씨 응답을 영구 저장하지 않는다. DY에서 검색 결과를 선택하면 로그인 상태에 따라 계정 또는 기기에 저장한다. GPS로 확인한 현재 위치는 별도로 관리한다.

현재 기온은 current, 시간 탐색 기온·하늘·강수·풍속은 해당 hourly 슬롯을 사용한다. 오늘 날짜·일출·일몰은 서버 응답에서 받는다. 주간은 확보된 날짜와 오전·오후를 표시한다. 누락을 샘플·0으로 채우지 않는다. 선택 시간은 최초/현재 복귀 시 한국 현재 시각이다. DY 홈의 재생바는 지금부터 24시간 뒤까지 이어진다. 변화 아이콘이나 바를 눌러 시각을 고르고, `지금`으로 현재 날씨에 복귀한다. 비가 오는 시간대를 고르면 캐릭터가 해당 장소의 입구로 들어가 우산을 가져온다. 우산 반납과 겉옷 교체에도 같은 출입구를 사용한다.

## 코드 구조

- `WeatherAPI.swift`: 공개 URLSession 클라이언트, 응답 모델, 한국 날짜와 태양 경계 판정.
- `LiveWeatherStore.swift`: 메인 액터의 조회 상태, 부분 실패, 재시도 대기, 지역·날짜 격리. 앱 활성 중 10분 경과나 날짜 변경 시 갱신한다. 프레임마다 요청하지 않는다.
- `MainWeatherView.swift`: 고정 배경과 시간 탐색·주간 전환. `MainWeatherState`의 시간 조작을 재사용하지만 가상 예보를 실서비스 값으로 표시하지 않는다.
- `WeatherRegionSearch.swift`, `CurrentLocationSection.swift`: 공개 검색·페이지 추가 조회와 CoreLocation 단일 위치 확인.
- `WeatherInfoView.swift`: 오전·오후 주간 목록과 결측 대응 기온 막대.
- `WeatherEffectConfiguration.swift`, `RainBackground.swift`: 화면용 강수 분류와 SpriteKit 효과. 눈의 양은 mm로 추정하지 않는다.
- `WeatherDeveloperSettings.swift`: 테스트 데이터와 Debug 설정 화면.

## TestFlight 자동 배포

`dev` push(PR 병합 포함) 시 `Deploy TestFlight`가 실행된다. 테스트 배포는 Release 최적화에 `WEATHERHOOD_TESTING` 컴파일 플래그를 추가하여 개발자 버튼과 상세 설정을 포함한다. 일반 Release 빌드는 플래그가 없으므로 개발자 UI가 제외된다. 인증서·프로비저닝·App Store Connect 키는 GitHub의 `testflight` 환경에서 사용하며 로컬 서명이 필요하지 않다. 업로드 성공 후 Apple 처리와 테스터 이용 가능 상태는 별도로 확인한다.

로컬에서는 `Weatherhood-Testing` scheme의 Testing configuration으로 개발자 도구 포함 빌드를 실행할 수 있다.

로컬 동일 구성 검증: 기존 Release 빌드 명령에 `SWIFT_ACTIVE_COMPILATION_CONDITIONS=WEATHERHOOD_TESTING`을 추가한다.

화면 구성·버튼·차트 구현은 [iOS 픽셀 디자인](design.md)을 따른다.

## 디자인 미리보기

개발자 모드에서 맑음·구름 많음·흐림·비·눈·비/눈 혼합을 선택한다. `디자인 조명`의 낮·밤·정보 없음은 미리보기에만 적용된다. 종료하면 실제 API 판정으로 돌아간다. 수치 패널은 `테스트 수치 표시`로 열 수 있다. 개발자 버튼은 드래그로 이동하고 탭하면 설정 팝오버가 열린다. 위치는 앱 실행 중 유지되며 접근성 동작으로 초기화할 수 있다.

배경은 UrbanSunny를 기준으로 만든 `WeatherPartlyCloudy`, `WeatherOvercast`, `WeatherWet`와 `WeatherNightClear`, `WeatherNightPartlyCloudy`, `WeatherNightOvercast`, `WeatherNightWet`를 사용한다. 구름 레이어는 하늘 영역에서 은은하게 움직인다. 비·눈·튀김은 이미지에 그리지 않고 SpriteKit으로 표시한다. 기존 원화는 보존한다. 밤에는 햇빛 연출을 끄고 달·별을 자동 추가하지 않는다.

실제 낮·밤은 유효한 같은 지역·날짜의 일출 이상~일몰 미만을 낮으로, 나머지를 밤으로 판정한다. 한쪽 누락·파싱 실패·날짜 불일치·역순이면 미정이다. 홈과 주간의 배경 조명 단계는 [날씨 표현 요구사항](../weatherhood-specs/specs/weather-presentation/requirements.md)을 따른다.

Debug 실행 옵션:

- `WEATHERHOOD_REGION_ID`: 시작 시 조회할 내부 행정동 ID. API로 지역을 확인한 뒤 사용한다.
- `WEATHERHOOD_SELECTED_MINUTE`: 0~1439의 검사 시각. 실제 서버의 해당 날짜 일출·일몰과 비교한다.
- `WEATHERHOOD_DESIGN_PRESET`: clear / partlyCloudy / overcast / rain / snow / mixed.
- `WEATHERHOOD_SOLAR_PREVIEW`: day / night / unknown. 디자인 미리보기 전용.
- `WEATHERHOOD_SHOW_WEEKLY=1`: 주간 목록으로 시작한다.
- `WEATHERHOOD_DEVELOPER_SETTINGS=1`: 개발자 설정 열기.

메인 기온은 픽셀 숫자로 표시한다. 제목·짧은 라벨에는 갈무리11, 긴 본문·검색 입력에는 LINE Seed KR를 사용한다. 원본 기준은 [타이포그래피](https://github.com/kdywjs/weatherhood-specs/blob/main/docs/typography.md)다.

## 미연동

지역 선택 시트의 ‘내 지역에 저장’에서 Apple 로그인과 계정별 지역 저장을 시작할 수 있다. 계정 흐름은 [로그인 앱 작업](https://github.com/kdywjs/weatherhood-specs/blob/main/specs/authentication/app-tasks.md)을 참조한다.

캐릭터와 배경은 한 장의 정지 이미지다. 자동 의상·우산·마스크·옷자락은 미연동이다. 마이페이지의 닉네임은 로컬 미리보기다. API의 미세먼지는 모델에 보존하지만 자동 마스크·연무로 바꾸지 않는다.

점프 없는 인사 모션은 [Blender 시안](DesignReference/character-motion/README.md)으로 보관한다. 앱 터치 동작에는 아직 연결하지 않았다.

## 검증

```sh
xcodebuild -quiet -project Weatherhood.xcodeproj -scheme Weatherhood \
  -configuration Debug -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath /tmp/weatherhood-derived-data CODE_SIGNING_ALLOWED=NO build

xcrun swiftc -swift-version 6 Weatherhood/WeatherAPI.swift Weatherhood/LiveWeatherStore.swift \
  Tests/WeatherAPIChecks.swift -o /tmp/weatherhood-api-checks
/tmp/weatherhood-api-checks
# 선택: 공개 개발 서버에서 단일 지역 확인
/tmp/weatherhood-api-checks --live

# 개인 지역 API 요청 형식과 동시 편집 충돌 후 재조회
xcrun swiftc -swift-version 6 Weatherhood/WeatherAPI.swift Tests/SavedRegionContractChecks.swift -o /tmp/weatherhood-saved-region-checks
/tmp/weatherhood-saved-region-checks

xcrun swiftc -swift-version 6 Weatherhood/WeatherAPI.swift Weatherhood/MainWeatherState.swift \
  Weatherhood/WeatherDeveloperSettings.swift Weatherhood/WeatherEffectConfiguration.swift \
  Tests/WeatherEffectMappingChecks.swift -o /tmp/weatherhood-effect-checks
/tmp/weatherhood-effect-checks
```

DY 캐릭터 에셋과 행동 선택 검사는 앱 루트에서 실행한다. 카탈로그 PNG에서 프레임별 픽셀을 직접 읽으므로 작업 디렉터리가 중요하다.

```sh
xcrun swiftc -O -swift-version 6 Weatherhood/WeatherAPI.swift Weatherhood/MainWeatherState.swift \
  Weatherhood/WeatherDeveloperSettings.swift Weatherhood/WeatherEffectConfiguration.swift \
  Weatherhood/StreetWardrobe.swift Weatherhood/StreetNPC.swift Tests/StreetNPCChecks.swift -o /tmp/weatherhood-npc-checks
/tmp/weatherhood-npc-checks
```


DY의 시간 선택, 예보 변화 아이콘, 동네 슈퍼 동작은 시각과 날씨를 고정한 검사로 재현한다.

```sh
xcrun swiftc -swift-version 6 Weatherhood/HomeForecastPlayback.swift Tests/HomeForecastPlaybackChecks.swift \
  -o /tmp/weatherhood-home-playback && /tmp/weatherhood-home-playback

xcrun swiftc -swift-version 6 Weatherhood/WeatherAPI.swift Weatherhood/MainWeatherState.swift \
  Weatherhood/WeatherDeveloperSettings.swift Weatherhood/WeatherEffectConfiguration.swift \
  Weatherhood/ForecastPlaybackWindow.swift Tests/ForecastPlaybackChecks.swift \
  -o /tmp/weatherhood-playback-markers && /tmp/weatherhood-playback-markers

xcrun swiftc -swift-version 6 Weatherhood/WeatherAPI.swift Weatherhood/MainWeatherState.swift \
  Weatherhood/WeatherDeveloperSettings.swift Weatherhood/WeatherEffectConfiguration.swift \
  Weatherhood/StreetWardrobe.swift Weatherhood/StreetNPC.swift Weatherhood/CornerShopScene.swift \
  Weatherhood/WeatherSceneLandmarks.swift \
  Tests/CornerShopChecks.swift -o /tmp/weatherhood-shop-checks && /tmp/weatherhood-shop-checks
```


## 참고 및 검증

2026-11-29: Debug·Release 시뮬레이터 빌드, API·태양 경계·날짜/지역 격리·null·503 대기·강수 매핑 검사 통과. 실제 개발 서버의 명동 표본에서 24개 시간 슬롯·주간 5일·일출 07:26·일몰 17:15를 확인했다. 이는 해당 날짜 단일 지역 검증이며 전국 자료 확보·실기기 성능·Apple 인증 검증을 대신하지 않는다. API 연결 전의 2026-11-15 샘플 검증은 Git 이력에 남아 있다.

상단 지역명 배치, 날씨 상태의 텍스트 표시, 일출·일몰 카드 제거를 시뮬레이터에서 확인했다. 개발자 버튼은 실제 드래그 이동 후 탭하여 설정 팝오버가 열리는 것을 확인했다. 현재 위치 코드는 통합 빌드에 포함되지만 GPS 권한·실기기 전 과정은 이번 검증에서 확인하지 않았다.

2026-11-29 메인 정비: 최신 dev에서 Testing·일반 Release 시뮬레이터 빌드, 지역 복원·손상 데이터·조회 실패 유지 및 기존 API·효과 매핑 검사 통과. Testing 산출물의 암호화 선언도 유지됨을 확인했다. 최초 검색 선택과 앱 종료 후 지역 복원은 앞선 시뮬레이터에서 확인했다. Blender 시안은 90프레임 발 고정·루트 이동 없음·작성 회전의 중립 복귀 검사를 통과했다. GPS 실기기 전 과정과 앱 내 인사 모션은 미검증/미연동이다.


## 행성 배경·캐릭터 대화 통합 검증

기획 원본: [날씨 표현](https://github.com/kdywjs/weatherhood-specs/tree/main/specs/weather-presentation), [날씨 정보](https://github.com/kdywjs/weatherhood-specs/tree/main/specs/weather-information), [캐릭터 대화](https://github.com/kdywjs/weatherhood-specs/tree/main/specs/character-dialogue).

2026-12-01: 최신 dev의 시간별·주간 예보와 태양 조명을 유지하면서 승인된 행성 자산·정지 캐릭터·말풍선·상단 탐색·접힘 타임라인을 통합했다. API·지역 복원·태양 경계, 강수/하늘 매핑, 대화 선택 CLI 검사를 통과했다. 기존 로컬 화면에서 낮밤 × 하늘 상태 6개 지평선 좌표 일치, 머리 위 말풍선과 바깥 탭 닫힘을 확인했다. 실제 서버 예보 말풍선, 실기기, 큰 글자 전체 조합과 최종 패널의 방향별 스와이프는 독립 실행 검증 미완료다.

대화 회귀 검사:

```sh
xcrun swiftc -swift-version 6 Weatherhood/WeatherAPI.swift Weatherhood/CharacterDialogue.swift Tests/CharacterDialogueChecks.swift -o /tmp/weatherhood-dialogue-checks
/tmp/weatherhood-dialogue-checks
```

통합 Testing 및 기기용 Release(WEATHERHOOD_TESTING) 빌드를 통과했다. 추가 요청으로 패널을 48pt 낮추고 `지금으로` 버튼을 제거했으며 닫을 때 열기 전 시각을 복원한다(현재 추적 상태였다면 현재 시각). 추가 변경 후 Testing 빌드도 통과했다.

## 픽셀 디자인 통합 검증

실행 방법과 자산 생성기는 [픽셀 디자인 검증](DesignReference/pixel-weather/README.md)을 참조한다. 기획 원본은 specs의 날씨 표현·캐릭터 대화·타이포그래피 문서다. 최신 dev의 24시간 예보·태양 조명·API 계약은 유지한다.
