# 검증 보고서

Blender 5.3.1 / 자동 생성(validation.py)

| 항목 | 결과 | 측정값 |
|---|---|---|
| 필수 오브젝트 | **PASS** | 28개 모두 존재 / 메시 71개 |
| 재질 누락 | **PASS** | 재질 26종 |
| 퇴화 면 / 고립 정점 | **PASS** | 퇴화 면 0, 고립 정점 0, 총 삼각형 223,490(서브디비전 전) |
| 비매니폴드 | **PASS** | 의도된 열린 메시만 존재: Eye.L 128모서리(홍채/동공/하이라이트 디스크); Eye.R 128모서리(홍채/동공/하이라이트 디스크); Head 84모서리(눈구멍 안쪽 테두리(안구가 채움)) |
| 노멀 방향(부호 있는 부피) | **PASS** | 닫힌 메시 전부 바깥쪽 |
| 떠 있는 조각(>15mm) | **PASS** | 연결 성분 471개 모두 인접 부품에 밀착 |
| UV | **PASS** | 모든 메시 UV 보유, 면적 0인 UV 면 없음 |
| 텍스처 의존성 | **PASS** | 8개, .blend에 패킹 8개 |
| 본 | **PASS** | 78개 |
| 웨이트 | **PASS** | 미할당 0, 4본 초과 0, 아마추어 없음 [] |
| 표정 셰이프 키 | **PASS** | 뒤집힌 피부 면/최대 이동: Smile 0/11.8mm, Blink 6/19.2mm, Angry 0/12.0mm, Surprised 0/11.5mm, Sad 0/12.0mm, MouthOpen 0/18.9mm, Mouth_A 0/15.4mm, Mouth_I 0/3.8mm, Mouth_U 0/9.8mm, Mouth_E 0/6.9mm, Mouth_O 0/12.8mm, Blink_L 3/19.2mm, Blink_R 3/19.2mm |
| 관절 변형(변 길이 99.5% 신장률) | **PASS** | Jacket 1.15x@Run:1, Sleeve.L 1.57x@Run:11, Sleeve.R 1.57x@Run:1, Trousers 1.42x@Run:1, Cape 1.37x@Run:11, Body 1.54x@Run:1 |
| 발 접지 | **PASS** | 밑창 최저 높이 -5mm(Presentation:37) ~ 52mm(Run:9, 달리기 체공 포함) |
| 루프 연속성(첫 프레임=끝 프레임) | **PASS** | Idle 0.000mm, Blink 0.000mm, Walk 0.000mm, Run 0.000mm, Turn 0.000mm, Presentation 0.000mm |
| 액션 | **PASS** | Idle(72f), Blink(48f), Walk(28f), Run(18f), Turn(72f), Presentation(96f) |
| 실루엣 일치도(IoU) | **PASS** | front 0.891, back 0.876, side 0.867, side_right 0.867 |
| 파일 character_final.blend | **PASS** | 6.91 MB |
| 파일 character_final.fbx | **PASS** | 15.72 MB |
| 파일 character_final.glb | **PASS** | 10.42 MB |
| 파일 preview_front.png | **PASS** | 1.03 MB, 900x1350, 표준편차 54 |
| 파일 preview_side.png | **PASS** | 0.92 MB, 900x1350, 표준편차 38 |
| 파일 preview_back.png | **PASS** | 1.01 MB, 900x1350, 표준편차 48 |
| 파일 preview_beauty.png | **PASS** | 2.11 MB, 1200x1700, 표준편차 57 |
| 파일 preview_wireframe.png | **PASS** | 2.85 MB, 1400x2100, 표준편차 25 |
| 파일 animation_preview.mp4 | **PASS** | 1.77 MB, w,h,길이,프레임=480,720,16.583333,398 |
| 재가져오기 character_final.glb | **PASS** | 메시 71, 본 78, 셰이프 키 14, 액션 6, 이미지 7, 미할당 정점 0, 키 1.759m |
| 재가져오기 character_final.fbx | **PASS** | 메시 71, 본 78, 셰이프 키 14, 액션 12, 이미지 7, 미할당 정점 0, 키 1.760m |

합계: PASS 27, WARN 0, FAIL 0

## 육안 검사와 한계

- 비교판: `compare_reference.png` (레퍼런스 | 렌더, 앞/뒤/왼쪽/오른쪽). 표정 시트: `preview_expressions.png`.
- 레퍼런스의 모순과 누락에 대한 처리는 `character_spec.json`의 `ambiguities`에 기록했습니다.
- 금속 부조, 레이스풍 자수, 원단 주름은 레퍼런스보다 단순합니다.
- 옷과 머리는 물리 시뮬레이션이 아니라 전용 본의 보조 모션으로 움직입니다.
- 관통 검사는 렌더 육안 확인이며, 자동 QA는 변 신장률과 접지만 측정합니다. 극단 포즈는 보정이 필요할 수 있습니다.
- 걷기와 달리기는 제자리(in-place) 클립입니다.
- 웨이트는 Blender의 본 히트가 아니라 모든 레이어가 공유하는 해석적 자동 웨이트 필드로 생성했습니다.
