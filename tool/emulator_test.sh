#!/usr/bin/env bash
# Emulator test: store screenshots, demo video, and an automatic azan.
set -x
APK="$1"
PKG=com.quantumbilling.islamicclock
OUT=screenshots; mkdir -p $OUT
adb root; sleep 3
adb install -r -g "$APK"
adb shell appops set $PKG SCHEDULE_EXACT_ALARM allow
adb shell settings put global auto_time 0
adb shell settings put secure immersive_mode_confirmations confirmed

dump() { adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb exec-out cat /sdcard/ui.xml | tr '>' '\n'; }
noanr() { # close system "isn't responding" dialogs (emulator load), keep waiting
  local x; x=$(dump)
  if echo "$x" | grep -q "isn&apos;t responding\|isn't responding"; then
    b=$(echo "$x" | grep -F 'text="Wait"' | grep -o 'bounds="[^"]*"' | head -1 | grep -o '[0-9]\+')
    [ -n "$b" ] && { set -- $b; adb shell input tap $(( ($1+$3)/2 )) $(( ($2+$4)/2 )); sleep 2; }
  fi; }
tap() { # tap the first node whose text or content-desc contains $1
  noanr
  for i in 1 2 3 4; do
    b=$(dump | grep -F -e "=\"$1\"" -e "=\"$1&#10;" | grep -o 'bounds="[^"]*"' | head -1 | grep -o '[0-9]\+')
    if [ -n "$b" ]; then set -- $b; adb shell input tap $(( ($1+$3)/2 )) $(( ($2+$4)/2 )); return 0; fi
    sleep 2
  done; echo "NOT FOUND: $1"; return 1; }
shot() { adb exec-out screencap -p > $OUT/$1.png; }
tapscroll() { # scroll down until $1 is on screen, then tap it
  for k in 1 2 3 4 5 6 7 8 9 10; do
    if dump | grep -q -F -e "=\"$1\"" -e "=\"$1&#10;"; then tap "$1"; return; fi
    adb shell input swipe 540 1700 540 900 400; sleep 1
  done; echo "NOT FOUND (scrolled): $1"; }
resumed() { adb shell dumpsys activity activities | grep -m1 -E "mResumedActivity|topResumedActivity" ; }

adb shell screenrecord --time-limit 180 --bit-rate 4000000 /sdcard/demo.mp4 &
REC=$!
sleep 2
adb shell am start -n $PKG/com.quantumbilling.islamic_clock.MainActivity
sleep 10
shot 00_welcome
tap "اختيار المدينة"; sleep 3
tap "الرياض"; sleep 4
# exact-alarm dialog is skipped (permission already allowed)
sleep 3
shot 01_clock

# Settings: test the azan
tap "الإعدادات"; sleep 4
shot 03_settings
adb shell input swipe 540 1800 540 700 500; sleep 2
shot 04_settings_azan
tap "الصوت الافتراضي للأذان"; sleep 3
shot 08_sound_picker
# Choose a non-default voice: the automatic azan below must use it.
tap "عبدالناصر حركة"; sleep 3
tap "تجربة الأذان"; sleep 6
adb shell dumpsys activity services $PKG | grep -i "AzanService\|isForeground" | head
adb shell cmd statusbar expand-notifications; sleep 4
shot 06_notification
tap "إيقاف"; sleep 3
adb shell cmd statusbar collapse; sleep 2
adb shell input keyevent KEYCODE_BACK; sleep 3

# Automatic azan: move the clock to 30 s before the next scheduled azan.
nextof() { # next entry of kind $1 (a = azan, i = iqama)
  local now; now=$(adb shell date +%s | tr -d '\r')  # the emulator's clock, not the host's
  adb shell cat /data/data/$PKG/shared_prefs/azan.xml | NOW=$now python3 -c "
import sys,re,json,html,os
x=html.unescape(sys.stdin.read()); m=re.search(r'<string name=\"list\">(.*?)</string>',x,re.S)
ts=sorted(o['t'] for o in json.loads(m.group(1)) if o['t']>int(os.environ['NOW'])*1000+5000 and o.get('k','a')=='$1'); print(ts[0]//1000)"; }
NEXT=$(nextof a)
echo "next azan epoch: $NEXT"
SET=$(date -u -d @$((NEXT-30)) +%m%d%H%M%Y.%S)
adb shell date -u $SET
sleep 50
adb shell dumpsys activity services $PKG | grep -i "AzanService" && echo "AUTO AZAN PLAYING: YES" || echo "AUTO AZAN PLAYING: NO"
adb logcat -d -s Azan:I | tail -3
adb logcat -d -s Azan:I | tail -1 | grep -q "sound=azan_egypt_harak" && echo "CHOSEN VOICE USED: YES" || echo "CHOSEN VOICE USED: NO"
shot 05_azan_playing
adb shell cmd statusbar expand-notifications; sleep 3
shot 07_azan_notification
adb shell cmd statusbar collapse; sleep 2
tap "إيقاف الصوت"; sleep 3
shot 09_iqama_countdown

# Iqama: move the clock to 20 s before it.
IQ=$(nextof i)
echo "next iqama epoch: $IQ"
adb shell date -u $(date -u -d @$((IQ-20)) +%m%d%H%M%Y.%S)
sleep 40
adb shell dumpsys activity services $PKG | grep -i "AzanService" && echo "AUTO IQAMA PLAYING: YES" || echo "AUTO IQAMA PLAYING: NO"
adb shell cmd statusbar expand-notifications; sleep 3
shot 10_iqama_notification
adb shell cmd statusbar collapse; sleep 2
tap "إيقاف الصوت"; sleep 3

# Landscape wall-clock view
adb shell settings put system accelerometer_rotation 0
adb shell settings put system user_rotation 1; sleep 4
shot 02_landscape
adb shell settings put system user_rotation 0; sleep 2
wait $REC

# Clock-device options: forced landscape (rotation locked in portrait),
# start on boot over the lock screen, reopen after close / crash.
adb shell appops set $PKG SYSTEM_ALERT_WINDOW allow
tap "الإعدادات"; sleep 4
tapscroll "التشغيل تلقائيًا عند تشغيل الجهاز"; sleep 2
tapscroll "إعادة فتح التطبيق تلقائيًا"; sleep 2
adb shell input swipe 540 1200 540 1500 300; sleep 1
shot 11_device_settings
tapscroll "أفقي دائمًا"; sleep 3
adb shell cat /data/data/$PKG/shared_prefs/device.xml
adb shell input keyevent KEYCODE_BACK; sleep 4
shot 12_forced_landscape
adb shell dumpsys window displays | grep -m2 -i "rotation" 
# Closed with Back: should come back by itself.
adb shell input keyevent KEYCODE_BACK; sleep 2; resumed
sleep 10; resumed | grep -q $PKG && echo "REOPEN AFTER CLOSE: YES" || echo "REOPEN AFTER CLOSE: NO"
# Killed (like a crash): the watchdog should reopen it within about a minute.
adb shell input keyevent KEYCODE_HOME; sleep 2
adb shell kill -9 $(adb shell pidof $PKG | tr -d '
'); sleep 2; resumed
sleep 75; resumed | grep -q $PKG && echo "REOPEN AFTER KILL: YES" || echo "REOPEN AFTER KILL: NO"
# Boot: restart the emulator; the clock must open by itself over the lock screen.
adb reboot
adb wait-for-device
for k in $(seq 1 90); do [ "$(adb shell getprop sys.boot_completed | tr -d '')" = 1 ] && break; sleep 2; done
sleep 25; resumed
resumed | grep -q $PKG && echo "START ON BOOT: YES" || echo "START ON BOOT: NO"
adb shell input keyevent KEYCODE_SLEEP; sleep 3
adb shell input keyevent KEYCODE_WAKEUP; sleep 4
resumed
adb shell dumpsys window | grep -m3 -iE "mDreamingLockscreen|isKeyguardShowing|mShowingLockscreen|KeyguardShowing"
shot 13_over_lockscreen
adb pull /sdcard/demo.mp4 $OUT/demo.mp4
ls -la $OUT
