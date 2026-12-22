# ANIME 3D FORGE

레퍼런스 시트(`reference/character_sheet.png`)를 실측해 Blender Python만으로 만든, 편집 가능한 애니메이션풍 3D 캐릭터입니다. 외부 모델링 API나 서드파티 에셋은 쓰지 않았고, 평면 이미지로 형상을 대신한 곳도 없습니다.

## 실행

```bash
python3.13 -m venv .venv && . .venv/bin/activate
pip install -r requirements.txt        # bpy 5.3.1 (Blender 모듈), numpy, Pillow
# 화면이 없는 리눅스에서 EEVEE를 쓰려면: apt-get install libegl1 libgl1-mesa-dri mesa-vulkan-drivers / 영상 인코딩: ffmpeg
python main.py all                     # 또는 build | stills | inspect | animate | export | validate
```

## 구성

| 모듈 | 역할 |
|---|---|
| `config.py` | 실측 비율, 팔레트, 머리 가닥 정의(폭/두께/경로/비틀림), 표정 파라미터 |
| `meshlib.py` | 로프트, 시트(두께), 리본(트림/자수), 보석 프리미티브, 몸통/코트 표면 함수 |
| `reference_setup.py` | 레퍼런스 분석, `character_spec.json`, 레퍼런스 보드 |
| `body_generator.py` | 하나로 이어진 쿼드 인체(손가락 분리) |
| `face_generator.py` / `eye_generator.py` | 눈꺼풀/입술이 엣지 루프인 얼굴, 분리된 안구/홍채/동공/하이라이트 |
| `hair_generator.py` | 두피 볼륨 + 가닥별 테이퍼 메시 + 숨겨진 편집용 가이드 커브 |
| `clothing_generator.py` / `accessory_generator.py` | 분리된 의상 부품 / 금속, 크리스털 장식 |
| `material_generator.py` | EEVEE 툰 출력 + Cycles PBR 출력, 자체 제작 텍스처 |
| `uv_generator.py` / `rig_generator.py` / `animation_generator.py` | UV 점검, 78본 리그와 웨이트, 루프 클립 6종 |
| `render_generator.py` / `validation.py` | 렌더 / 자동 QA |

## 사용법

- **.blend**: `Character_Rig`의 액션 `Idle, Blink, Walk, Run, Turn, Presentation`과 짝이 되는 `*_Face` 액션(셰이프 키)이 있습니다. NLA 트랙은 음소거 상태입니다.
- **표정**: `Head`의 셰이프 키 `Smile, Blink, Angry, Surprised, Sad, MouthOpen, Mouth_A/I/U/E/O, Blink_L/R`.
- **머리 수정**: `config.HAIR`의 키포인트(방위각, 높이, 돌출)를 바꾸고 `python main.py build`.
- **옷 아래 몸**: `Body`의 `HideUnderClothes` 마스크 모디파이어를 끄면 전신이 보입니다.
- **외곽선**: 각 메시의 `Outline` 모디파이어입니다. FBX/GLB에는 외곽선과 툰 셰이더 대신 PBR 재질이 들어갑니다.
