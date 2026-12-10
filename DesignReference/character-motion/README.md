# 캐릭터 원화와 모션

## DY 거리의 보라색 오리

보행과 회전은 [Pixelorama 프로젝트](StreetPlatypus.pxo)의 36×36 동작 격자에서 편집한다. 정면과 눈 깜빡임은 [100×100 정면 원화](duck-study/Idle100.png)를 사용한다. 모든 자세와 착용 레이어를 100×100 PNG로 내보내며 발·어깨·손의 위치는 동작 격자를 기준으로 맞춘다. 타임라인 순서는 기본 사선 정면, 눈 깜빡임, 돌아보기, 오른쪽 걸음 네 프레임이다. 걷는 방향이 바뀌면 앱이 몸과 착용 레이어를 함께 좌우 반전한다.

앱 루트에서 Pillow와 NumPy가 설치된 Python으로 아래 명령을 실행한다. 첫 명령은 몸 일곱 자세를, 두 번째 명령은 의류·소품 여섯 자세와 미리보기용 스트립을 만든다. 색 경계가 만나는 모서리를 더 작은 도트로 나누고, 봉제선·렌즈 반사·지퍼는 최종 격자 위에 그린다.

```sh
python3 DesignReference/character-motion/export_duck_frames.py
python3 DesignReference/character-motion/build_wardrobe.py
```

## Blender 인사 시안

점프 없이 발을 고정하고 팔·손목으로 인사하는 Blender 시안이다. 30fps, 90프레임이며 `Tap_GentleWave_Grounded` 액션을 사용한다. 기존 리그의 미세한 호흡은 유지한다.

앱 터치 동작에 연결하지 않았으며 앱 번들에도 포함하지 않는다. GIF는 미리보기다. 원본은 사용자가 제공한 [캐릭터 Blender 폴더](https://drive.google.com/drive/folders/1L3u0A8ROlkLnqvVipTdhwW0i_cCA0VLW)의 V06 ROUNDED LEGACY 리그다.

검증: Blender에서 파일을 열고 `validate_motion.py`를 실행하거나 다음 명령을 사용한다.

```sh
blender -b weatherhood-gentle-wave.blend --python validate_motion.py
```

90프레임 동안 발 고정, 루트 이동·확대 없음, 작성한 회전의 시작·끝 중립 복귀를 확인한다. 앱 내 렌더링·터치·전환 검증은 후속 작업이다.
