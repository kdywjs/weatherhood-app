# 픽셀 디자인 구현과 검증

기획 원본: [날씨 표현](https://github.com/kdywjs/weatherhood-specs/tree/main/specs/weather-presentation), [타이포그래피](https://github.com/kdywjs/weatherhood-specs/blob/main/docs/typography.md).

DY의 주간 예보·시간 탐색 날씨 기호, 프로필·앱 아이콘은 앱 루트에서 Pillow가 설치된 Python으로 `python3 DesignReference/pixel-weather/build_duck_icons.py`를 실행해 생성한다. 캐릭터의 기준 원화는 [duck-study](../character-motion/duck-study)에 있다.

기존 행성 배경 시안 재생성은 `swift DesignReference/pixel-weather/generate-backgrounds.swift Weatherhood/Assets.xcassets`로 실행한다. 스크립트의 출력 경로를 확인한 뒤 사용한다. 224×438 배경은 nearest 확대하며 캐릭터는 별도 투명 PNG다. Galmuri v2.40.4 원본 TTF 및 OFL 라이선스는 Fonts에 포함한다.

검증: 2026-12-05 최신 dev(c67f55a) 기반 Testing 시뮬레이터 빌드와 12개 배경·강수·별 매핑, API·태양 경계·지역 복원, 캐릭터 대화 회귀 검사를 통과했다. 통합본 시뮬레이터에서 온도 상단 여백과 축소된 개발자 버튼을 다시 확인했다(`integrated-main.png`). 통합 전 시뮬레이터에서 밤 별의 프레임 차이, 픽셀 한글, 온도 상단 여백과 축소된 개발자 버튼을 확인했다. 동시에 병합된 주간 픽셀 애니메이션·날짜별 상세 차트, 24시간 예보와 태양 조명을 보존해 통합했다. 충돌 해결 후 Testing 빌드를 재검증했다.

실기기 성능, 큰 글자 전체 조합, 최종 통합본의 전체 제스처, 운영 주간 예보 행과 Figma는 미검증 또는 미반영이다. `ui-pixel-font.png`는 통합 전 글꼴 확인 자료다.

```sh
xcodebuild -quiet -project Weatherhood.xcodeproj -scheme Weatherhood-Testing -configuration Testing -destination 'generic/platform=iOS Simulator' -derivedDataPath /tmp/weatherhood-pixel-derived CODE_SIGNING_ALLOWED=NO build
```
