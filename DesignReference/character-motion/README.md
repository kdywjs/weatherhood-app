# 캐릭터 원화와 모션

## DY 홈 오리너구리

DY 홈은 36×36 픽셀 오리너구리를 사용한다. 정면·옆걸음 기본 프레임은 [StreetPlatypus.pxo](StreetPlatypus.pxo)에서 편집할 수 있다. 앱에서 쓰는 일곱 자세는 `PlatypusIdle`, `PlatypusBlink`, `PlatypusTurning`, `PlatypusWalk0`~`3` 이미지 세트에 있다. 의상과 소품 도안은 `build_wardrobe.py`에서 관리한다.

## Blender 인사 시안

점프 없이 발을 고정하고 팔·손목으로 인사하는 Blender 시안이다. 30fps, 90프레임이며 `Tap_GentleWave_Grounded` 액션을 사용한다. 기존 리그의 미세한 호흡은 유지한다.

앱 터치 동작에 연결하지 않았으며 앱 번들에도 포함하지 않는다. GIF는 미리보기다. 원본은 사용자가 제공한 [캐릭터 Blender 폴더](https://drive.google.com/drive/folders/1L3u0A8ROlkLnqvVipTdhwW0i_cCA0VLW)의 V06 ROUNDED LEGACY 리그다.

검증: Blender에서 파일을 열고 `validate_motion.py`를 실행하거나 다음 명령을 사용한다.

```sh
blender -b weatherhood-gentle-wave.blend --python validate_motion.py
```

90프레임 동안 발 고정, 루트 이동·확대 없음, 작성한 회전의 시작·끝 중립 복귀를 확인한다. 앱 내 렌더링·터치·전환 검증은 후속 작업이다.
