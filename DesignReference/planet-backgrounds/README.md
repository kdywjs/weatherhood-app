# 행성 배경 생성 기록

DY의 현재 행성 원화는 [도트 배경 생성기](../street-backgrounds/build_duck_world.py)에서 출력한다. [하늘·지면 원화](../street-backgrounds/duck-world/)를 공통 픽셀 격자에 합성하고 눈·비·혼합일 때 지면의 빛과 색을 조절한다. 아래는 교체 전 행성 시안의 제작 기록이다.

2026-12-01 사용자 승인 비교 시안을 바탕으로 내장 image_gen으로 6개 세로 배경을 생성했다. 자산은 `Weatherhood/Assets.xcassets/Planet*.imageset/background.png`에 있다. 도심 원화는 보존한다.

공통 프롬프트: 승인 비교판의 해당 패널만 9:19.5 세로 배경으로 재구성한다. 낮/밤 × 맑음/구름 많음/흐림의 조명과 구름을 유지한다. 지평선은 약 68% 높이의 완만한 곡면, 중앙은 비우고 다섯 개의 얕은 크레이터를 둔다. 표면은 입자·요철·줄무늬 없는 매끈한 무광 재질. 캐릭터·글자·별·강수·눈 쌓임·달은 넣지 않는다.

원본 패널 선택: PlanetDayClear=좌상, PlanetDayClouds=상중, PlanetDayOvercast=우상, PlanetNightClear=좌하, PlanetNightClouds=하중, PlanetNightOvercast=우하. 원본 생성 이미지에는 지면 위치 차이가 있다. 앱은 원본의 하늘 영역만 사용하고, PlanetGround 공통 지면 레이어를 고정하여 이 차이를 화면에 노출하지 않는다.


## 공통 지면 에셋
- 내장 image_gen으로 PlanetDayClear에서 지면을 추출했다. 저장 위치: `Weatherhood/Assets.xcassets/PlanetGround.imageset/ground.png`.
- 원본 생성 결과: `exec-9f557ee5-a2c9-4b6f-9765-e936d0761ef7.png`.
- 프롬프트: 아래 원문. 원본 이미지의 하늘만 투명하게 제거하고 아래 1/3 지면을 같은 캔버스에 유지한다.

> Precise background extraction for game layering. Edit the supplied portrait background: REMOVE ONLY the entire sky and clouds above the curved planet horizon, make that area genuinely transparent. Preserve the entire cream peach pink smooth planet ground and shallow lavender craters below the horizon EXACTLY as input, including its bright thin curved rim. Keep the original tall portrait canvas aspect ratio and full composition. The horizon stays at approximately 67% of canvas height in center and 69% at left/right edges. The entire upper two thirds of output must be empty alpha transparency. Ground fills bottom third to bottom edge and both side edges, without transparent gaps at the bottom. Do NOT crop to subject, do NOT center ground in frame, do NOT change crater positions, curvature, illumination or colors. No characters, stars, precipitation, typography or added objects. Output is the fixed ground layer for an app; identical geometry will be reused in all weather conditions.

`PlanetBackground.swift`에서 지면 추출 가장자리의 잔여 픽셀을 공통 곡선으로 클리핑한다. 날씨별 지면 이동 없이 colorMultiply만 적용한다. 하늘 프레이밍과 SpriteKit 별의 구름 판별 좌표를 일치시킨다.

검증: Testing 빌드 통과. 낮/밤 × 맑음/구름 많음/흐림 6개 시뮬레이터 화면에서 지평선 경계 동일(1206×2622, x=20에서 y=1805). 크레이터는 동일 이미지·동일 프레임을 공유한다. 원본 PNG 6개는 보존한다.
