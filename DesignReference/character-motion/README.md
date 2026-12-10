# 캐릭터 원화와 모션

## DY 거리의 보라색 오리

몸 원본은 [Pixelorama 프로젝트](StreetPlatypus.pxo)다. 36×36 격자에서 발, 몸, 날개, 머리를 각 레이어로 편집한다. 타임라인 순서는 기본 사선 정면, 눈 깜빡임, 돌아보기, 오른쪽 걸음 네 프레임이다. 걷는 방향이 바뀌면 앱이 몸과 착용 레이어를 함께 좌우 반전한다.

Pixelorama에서 원본을 저장한 뒤 Pillow가 설치된 Python으로 아래 명령을 실행하면 일곱 PNG를 앱 에셋에 반영한다. 의상과 소품은 같은 발 기준점을 사용하는 `build_wardrobe.py`에서 관리한다.

```sh
python3 DesignReference/character-motion/export_duck_frames.py
```

## Blender 인사 시안

점프 없이 발을 고정하고 팔·손목으로 인사하는 Blender 시안이다. 30fps, 90프레임이며 `Tap_GentleWave_Grounded` 액션을 사용한다. 기존 리그의 미세한 호흡은 유지한다.

앱 터치 동작에 연결하지 않았으며 앱 번들에도 포함하지 않는다. GIF는 미리보기다. 원본은 사용자가 제공한 [캐릭터 Blender 폴더](https://drive.google.com/drive/folders/1L3u0A8ROlkLnqvVipTdhwW0i_cCA0VLW)의 V06 ROUNDED LEGACY 리그다.

검증: Blender에서 파일을 열고 `validate_motion.py`를 실행하거나 다음 명령을 사용한다.

```sh
blender -b weatherhood-gentle-wave.blend --python validate_motion.py
```

90프레임 동안 발 고정, 루트 이동·확대 없음, 작성한 회전의 시작·끝 중립 복귀를 확인한다. 앱 내 렌더링·터치·전환 검증은 후속 작업이다.
