#!/bin/bash
# Builds every target into build/: tools/build.sh [web] [linux] [windows] [android] [aab]
# Android needs ANDROID_HOME, JAVA_HOME (JDK 17+) and a keystore (see docs/BUILD.md).
cd "$(dirname "$0")/.." || exit 1
G=${GODOT:-godot}; T=("$@"); [ ${#T[@]} -eq 0 ] && T=(web linux windows android)
mkdir -p build/{web,linux,windows,android}; touch build/.gdignore
# the editor settings hold the SDK paths; create or patch them without touching other values
if [[ " ${T[*]} " == *" a"* ]]; then
  : "${ANDROID_HOME:=/opt/android}"; : "${JAVA_HOME:=$(dirname "$(dirname "$(readlink -f "$(command -v javac)")")")}"
  D=${XDG_CONFIG_HOME:-$HOME/.config}/godot; F=$(ls "$D"/editor_settings-4*.tres 2>/dev/null | tail -1); mkdir -p "$D"
  [ -z "$F" ] && F=$D/editor_settings-4.6.tres && printf '[gd_resource type="EditorSettings" format=3]\n\n[resource]\n' > "$F"
  sed -i '/^export\/android\/\(android_sdk_path\|java_sdk_path\)/d' "$F"
  printf 'export/android/android_sdk_path = "%s"\nexport/android/java_sdk_path = "%s"\n' "$ANDROID_HOME" "$JAVA_HOME" >> "$F"
  if [ -z "$GODOT_ANDROID_KEYSTORE_RELEASE_PATH" ]; then      # local test key, never committed; NOT for store releases
    K=$PWD/build/test.keystore
    [ -f "$K" ] || "$JAVA_HOME/bin/keytool" -genkeypair -keystore "$K" -storepass android -keypass android -alias test -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Obsidian Craft Test" 2>/dev/null
    export GODOT_ANDROID_KEYSTORE_RELEASE_PATH=$K GODOT_ANDROID_KEYSTORE_RELEASE_USER=test GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD=android
  fi
fi
$G --headless --path . --import > build/import.log 2>&1
declare -A P=([web]=Web [linux]=Linux [windows]=Windows [android]=Android [aab]="Android AAB") O=([web]=build/web/index.html [linux]=build/linux/obsidian-craft.x86_64 [windows]=build/windows/ObsidianCraft.exe [android]=build/android/obsidian-craft.apk [aab]=build/android/obsidian-craft.aab)
R=0
for t in "${T[@]}"; do
  X=(); [ $t = aab ] && X=(--install-android-build-template)       # Gradle project for store bundles, git-ignored android/
  rm -f "${O[$t]}"; $G --headless --path . "${X[@]}" --export-release "${P[$t]}" "${O[$t]}" > "build/$t.log" 2>&1
  if [ -s "${O[$t]}" ]; then echo "OK   $t $(du -h "${O[$t]}" | cut -f1)"; else echo "FAIL $t (build/$t.log)"; grep -A12 -m1 "What went wrong" "build/$t.log"; tail -15 "build/$t.log"; R=1; fi
done
exit $R
