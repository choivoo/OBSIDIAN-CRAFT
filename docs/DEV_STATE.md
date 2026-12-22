# 개발 상태와 이어서 하기

브랜치: `claude/quirky-ritchie-v6j6m0` · 버전 0.2.0 · 통신 규약 2 · 지형 생성기 2세대(1세대 월드는 `generator_v1.gd`로 유지)

## 다시 시작하는 순서
1. Godot 4.6.3과 Python(numpy, Pillow) 준비
2. `godot --headless --import` → `tools/test.sh` → `tools/test_net.sh`
3. 화면 확인: `tools/shots.sh 출력폴더 screens touch gallery@0 b:plains v:hanok s:pyramid`

## 구조
| 위치 | 역할 |
|---|---|
| `tools/content/` | 모든 콘텐츠 정의와 텍스처·아이콘·소리 생성 → `data/`, `assets/` |
| `src/core/` | 레지스트리, 모양, 설정, 소리, 앱 흐름 |
| `src/world/` | 청크, 조명, 메시, 액체, 지형 생성, 저장 |
| `src/sim/` | 서버 권한 게임 규칙 (싱글플레이도 같은 서버를 사용) |
| `src/net/` | WebSocket 통신, LAN 검색 |
| `src/client/`, `src/ui/` | 화면, 입력, HUD, 메뉴 |
| `src/addons/` | 애드온 검증·적용, OCScript 샌드박스, Bedrock 변환 |
| `src/tests/` | 게임·멀티플레이·화면 테스트, 시드 탐색, 예제 월드 생성 |

규칙: 상태 변경은 `GameServer.handle`의 `SIG` 형식 검사를 거친 메시지로만 합니다. 메시지를 바꾸면 `Net.PROTO`를 올립니다.

## 남은 일 (중요한 순)
1. 실제 Android 기기와 Windows에서 실행 확인, 프레임 측정
2. 텍스처 층 수가 적은 기기를 위한 분할 배열
3. 플레이어 토큰을 서버별로 다르게 파생해 도용 방지
4. 8명 동시 접속·지연 테스트
5. 생존 획득 경로가 없는 블록 62건 정리
6. 플레이어 스킨 편집기, 제공 리소스팩 확대, Play 스토어용 AAB
