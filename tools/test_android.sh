#!/bin/bash
# Drives an APK built with "-- --uitest" on a connected device or emulator: tools/test_android.sh APK OUT_DIR
# menu -> new world -> play -> touch controls -> leave app -> kill -> restart -> the saved world opens again
APK=$1; OUT=${2:-build/android_test}; PKG=com.sundwaeji.obsidiancraft; mkdir -p "$OUT"; L=$OUT/logcat.txt; F=0
ok() { if [ "$1" = 0 ]; then echo "PASS $2"; else echo "FAIL $2"; F=$((F+1)); fi; }
count() { grep -c -- "$1" "$L"; }
wait_more() { for _ in $(seq "$3"); do [ "$(count "$1")" -gt "$2" ] && return 0; sleep 1; done; return 1; }   # text, old count, seconds
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
size() { python3 -c "import struct;d=open('$OUT/1_menu.png','rb').read(24);print(*struct.unpack('>II',d[16:24]))"; }
tap() { read -r W H < <(size); read -r X Y < <(grep -- "\[OC\] button $1 " "$L" | tail -1 | tr -d '\r' | awk '{print $(NF-1), $NF}'); [ -z "$Y" ] && { ok 1 "button $1"; return; }
  adb shell input tap "$(python3 -c "print(int($X*$W), int($Y*$H))")"; }
launch() { adb shell monkey -p $PKG -c android.intent.category.LAUNCHER 1 > /dev/null 2>&1; }
adb install -r "$APK" | tail -1; ok "${PIPESTATUS[0]}" "install"
adb logcat -c; adb logcat -v brief > "$L" & LP=$!
adb shell settings put secure immersive_mode_confirmations confirmed
launch; wait_more "\[OC\] menu ready" 0 120; ok $? "menu"; sleep 6; shot 1_menu
tap 새로운-월드; wait_more "button 월드-만들기" 0 20; sleep 2; shot 2_new_world
tap 월드-만들기; wait_more "\[OC\] world ready" 0 180; ok $? "world"; sleep 8; shot 3_world
read -r W H < <(size)
pose() { grep -- "\[OC\] pose" "$L" | tail -1 | tr -d '\r' | sed 's/.*pose //'; }
differs() { python3 -c "a='$1'.split();b='$2'.split();import sys;sys.exit(not (len(a)>3 and len(b)>3 and max(abs(float(a[i])-float(b[i])) for i in map(int,'$3'.split(',')))>float('$4')))"; }
A=$(pose); adb shell input swipe $((W*14/100)) $((H*78/100)) $((W*14/100)) $((H*55/100)) 2500; sleep 2; B=$(pose); adb shell input swipe $((W*60/100)) $((H*45/100)) $((W*45/100)) $((H*45/100)) 600; sleep 2; C=$(pose); shot 4_moved
echo "screen ${W}x$H | before: $A | after joystick: $B | after look: $C"
differs "$A" "$B" 0,2 .3; ok $? "joystick moves the player"
differs "$B" "$C" 3 .05; ok $? "dragging turns the camera"
read -r X Y < <(python3 -c "k=720/$H;w=$W*k;print(int((w-50)/k), int(120/k))"); adb shell input tap $X $Y; sleep 3; shot 4_inventory; pose | grep -q "ui=true"; ok $? "inventory button opens"; adb shell input keyevent KEYCODE_BACK; sleep 2; pose | grep -q "ui=false"; ok $? "back closes the inventory"
adb shell input keyevent KEYCODE_HOME; sleep 5; launch; sleep 6; adb shell pidof $PKG > /dev/null; ok $? "survives leaving and returning"; shot 5_returned
adb shell input keyevent KEYCODE_HOME; sleep 4; adb shell am force-stop $PKG; sleep 1
M=$(count "\[OC\] menu ready"); launch; wait_more "\[OC\] menu ready" "$M" 120; ok $? "restart"; sleep 6
P=$(count "button 플레이"); tap 플레이; wait_more "button 플레이" "$P" 20; ok $? "saved world is listed"; sleep 2; shot 6_worlds
R=$(count "\[OC\] world ready"); tap 플레이; wait_more "\[OC\] world ready" "$R" 180; ok $? "saved world opens"; sleep 5; shot 7_reloaded
adb shell dumpsys meminfo $PKG | grep -E "TOTAL PSS|TOTAL:" | head -1
grep -hE "SCRIPT ERROR|Parse Error|FATAL EXCEPTION|Fatal signal|SHADER ERROR" "$L" | head; ! grep -qE "SCRIPT ERROR|Parse Error|FATAL EXCEPTION|Fatal signal|SHADER ERROR" "$L"; ok $? "no script, shader or crash errors"
kill $LP; echo "ANDROID failed=$F"; exit $((F > 0))
