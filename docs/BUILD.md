# 빌드

필요한 것: Godot 4.6.3 + 내보내기 템플릿, Python 3(numpy, Pillow). Android는 JDK 17 이상과 Android SDK(build-tools 35 이상).

```bash
python3 tools/build_content.py            # 블록·아이템·조합법·생물·구조물·텍스처·아이콘 생성 + 검사
python3 tools/build_content.py --sounds   # 효과음과 음악까지 다시 생성
python3 tools/build_examples.py           # 예제 애드온·리소스팩
godot --headless res://src/tests/make_example_world.tscn   # 예제 월드
tools/build.sh [web|linux|windows|android]
```

## Android 서명
키스토어를 지정하지 않으면 `build/test.keystore`를 만들어 테스트 서명을 합니다. 배포용은 직접 만든 키를 쓰고, 키를 저장소에 올리지 마세요.
```bash
export ANDROID_HOME=... JAVA_HOME=...
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH=/안전한/곳/release.keystore
export GODOT_ANDROID_KEYSTORE_RELEASE_USER=별칭 GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD=비밀번호
tools/build.sh android
```
Play 스토어에는 AAB가 필요합니다. `export_presets.cfg`에서 `use_gradle_build=true`, `export_format=1`로 바꾸고 Gradle 템플릿을 설치하세요(검증하지 않음).

## 콘텐츠 파이프라인
정의는 `tools/content/*.py`, 결과는 `data/*.json`과 `assets/textures`입니다. **data/를 직접 고치지 마세요.** 검사기는 중복 id, 없는 텍스처, 풀 수 없는 조합법, 조합법 충돌, 이름 누락, 전리품 오류를 찾아 `reports/content_validation.json`에 기록하고, 전체 목록을 `docs/content_registry.csv`로 내보냅니다.
