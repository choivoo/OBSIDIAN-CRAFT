# 설치

빌드 파일은 저장소에 넣지 않습니다. `tools/build.sh`로 만들거나 GitHub Actions 실행 결과의 `obsidian-craft` 묶음을 받으세요.

## Android
1. `obsidian-craft.apk`를 휴대전화로 옮겨 엽니다. (Android 7.0 이상, arm64 또는 armv7)
2. "출처를 알 수 없는 앱 설치"를 허용합니다.
3. 기본 빌드는 **테스트 서명**입니다. 다른 컴퓨터에서 만든 APK로는 덮어 설치할 수 없으니, 먼저 월드를 내보내고 앱을 지운 뒤 설치하세요.

## 웹
`build/web` 폴더를 HTTPS 웹 서버에 올립니다. 파일을 더블클릭해서 열면 실행되지 않습니다.
```bash
cd build/web && python3 -m http.server 8000    # http://localhost:8000
```
- 처음에 약 43 MB를 받습니다(서버 압축을 켜면 줄어듭니다).
- 월드는 브라우저 저장소(IndexedDB)에 저장됩니다. **방문 기록을 지우면 월드도 사라지므로** 월드 관리에서 내보내 두세요.
- HTTPS 페이지에서는 `wss://` 서버에만 접속할 수 있습니다.
- 초대 링크: `https://주소/index.html?join=wss://서버주소`

## Windows / Linux
`ObsidianCraft.exe` 또는 `obsidian-craft.x86_64`를 실행합니다. OpenGL 3.3 그래픽이 필요합니다. 서명하지 않은 파일이라 Windows에서 경고가 나올 수 있습니다.

## 저장 위치
Windows `%APPDATA%\Godot\app_userdata\Obsidian Craft`, Linux `~/.local/share/godot/app_userdata/Obsidian Craft` (`worlds`, `backups`, `addons`, `resourcepacks`)
