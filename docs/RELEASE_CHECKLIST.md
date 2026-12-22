# 배포 점검표

- [ ] `python3 tools/build_content.py --check` 오류 0
- [ ] `tools/test.sh` 전부 통과, `tools/test_net.sh` 전부 통과
- [ ] 버전 올리기: `project.godot`, `src/addons/addons.gd`의 `GAME_VERSION`, `export_presets.cfg`의 `version/code`·`version/name`
- [ ] 통신 메시지를 바꿨다면 `src/net/net.gd`의 `PROTO` 올리기
- [ ] 지형 생성을 바꿨다면 `WorldGenerator.VERSION`을 올리고 이전 생성기를 남겨 기존 월드 보존, 추천 시드 다시 뽑기
- [ ] `tools/build.sh` 후 `node tools/test_web.js build/web_test` (desktop, mobile)
- [ ] **실제 Android 기기**에서 설치, 터치, 뒤로 가기, 앱 전환 후 저장, 30분 플레이
- [ ] **실제 Windows**, Safari, Firefox에서 실행
- [ ] 배포용 키로 서명, 키 백업, 저장소에 키가 없는지 확인
- [ ] 웹 서버에서 `.wasm` MIME(application/wasm)과 압축 확인
- [ ] 이전 버전 월드를 열어 보기
