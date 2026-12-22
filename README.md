# OBSIDIAN CRAFT — BY 선돼지

**버전 1.0.0** · [웹에서 바로 플레이](https://obsidian-craft-sundwaeji.netlify.app) · [변경 내역](docs/CHANGELOG.md)

Godot 4.6 (GDScript)로 만든 오리지널 3D 복셀 샌드박스입니다. 웹 브라우저, Android, Windows, Linux에서 실행됩니다.
Minecraft의 코드·텍스처·소리는 들어 있지 않습니다. 텍스처, 아이콘, 생물, 소리는 모두 이 저장소의 코드가 생성합니다.

![메뉴](docs/images/menu.jpg)
![한옥 마을](docs/images/hanok.jpg)

## 바로 실행

```bash
godot --path .                 # 개발 실행 (Godot 4.6.3)
tools/build.sh                 # 웹·Linux·Windows·Android 빌드 → build/
tools/test.sh                  # 게임 테스트
tools/test_net.sh              # 별도 프로세스 멀티플레이 테스트
tools/test_crowd.sh            # 8명 동시 접속 테스트
```

## 문서

| 문서 | 내용 |
|---|---|
| [설치](docs/INSTALL.md) | 플랫폼별 설치와 실행 |
| [사용 설명서](docs/USER_GUIDE.md) | 조작, 제작, 기계, 모험 |
| [서버 운영](docs/SERVER_GUIDE.md) | 방 열기, 전용 서버, 명령어 |
| [애드온 제작](docs/ADDON_GUIDE.md) | 블록·생물·바이옴·구조물·스크립트 |
| [빌드](docs/BUILD.md) | 빌드 환경과 콘텐츠 파이프라인 |
| [테스트 결과](docs/TEST_RESULTS.md) | 실제로 실행한 검사와 결과 |
| [알려진 한계](docs/KNOWN_LIMITATIONS.md) | 미완성·미검증 항목 |
| [배포 점검표](docs/RELEASE_CHECKLIST.md) | 배포 전 확인 |
| [개발 상태](docs/DEV_STATE.md) | 이어서 개발하는 방법 |

글꼴: 나눔스퀘어라운드 (SIL OFL 1.1) · 엔진: Godot Engine (MIT)
이 게임은 독립 제작물이며 Mojang, Microsoft와 관련이 없습니다.
