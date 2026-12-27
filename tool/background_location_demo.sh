#!/usr/bin/env bash
# Demonstration video for the Google Play background-location /
# foreground-service declaration, recorded on an emulator with the exact
# release APK, fresh install, English UI.
#
# What the video shows, in order, all through the real UI:
#   1. Settings > Automatic tracking: switch OFF, disclosure text on the
#      switch itself ("Nothing is recorded before you turn this on").
#   2. The switch tapped ON.
#   3. The system permission dialogs (physical activity, location),
#      granted by tapping the real buttons.
#   4. The app-info settings the app itself opens, where "Allow all the
#      time" is chosen for Location and notifications are allowed.
#   5. Back in the app, switch ON: "On. A drive you take is logged
#      without a tap."
#   6. A recording in progress: the persistent foreground-service
#      notification "Recording this drive" in the notification shade.
#   7. Stop tapped on that notification, then the switch turned OFF:
#      "Off. Nothing is recorded until you turn this on."
#
# The one step an emulator cannot produce is the phone recognising that
# a drive has started (activity recognition IN_VEHICLE), so step 6
# starts the same DriveRecordingService the transition receiver starts,
# from the shell. Everything else - switch, disclosure, permissions,
# background-location choice, notification, Stop - is the shipped code
# driven through its real screens.
set -uo pipefail
APK="$1"; OUT="${2:-demo-out}"
PKG=com.roidnet.mileagetracker
mkdir -p "$OUT"
LOG="$OUT/stages.log"
: > "$LOG"
T0=$(date +%s)
stage() { echo "[+$(( $(date +%s) - T0 ))s] $*" | tee -a "$LOG"; }
FAIL=0
missing() { stage "MISSING: $*"; FAIL=1; }

adb shell settings put global anr_show_background 0 || true
# Rootable google_apis image: root lets the shell start the recording
# service the way the activity-transition receiver would. Done before
# recording so the adbd restart never appears in the video.
adb root >/dev/null 2>&1 || true
sleep 3
adb wait-for-device
stage "shell id: $(adb shell id 2>/dev/null | tr -d '\r')"
adb uninstall "$PKG" >/dev/null 2>&1 || true
stage "install $APK"
adb install -r "$APK" 2>&1 | tee "$OUT/install.txt"
adb shell dumpsys package "$PKG" | grep -E 'versionCode|versionName' | head -4 | tee "$OUT/version.txt" || true
sha256sum "$APK" | tee "$OUT/apk-sha256.txt" || true
grep '^version:' pubspec.yaml | tee -a "$OUT/version.txt" || true
read W H <<EOF2
$(adb shell wm size | sed 's/.*: //' | tr 'x' ' ')
EOF2
stage "screen ${W}x${H}"
# A location fix exists before anything asks for one.
adb emu geo fix -122.084 37.422 >/dev/null 2>&1 || true

shot() {
  local f="$OUT/$1.png" i
  for i in 1 2; do
    adb exec-out screencap -p > "$f" 2>/dev/null
    [ -s "$f" ] && break
    sleep 2
  done
  stage "captured $1 ($(stat -c%s "$f" 2>/dev/null || echo 0) bytes)"
}
dump_ui() { # $1 = name to save under, always refreshes /tmp/ui.xml
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1 || true
  adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1 || true
  [ -n "${1:-}" ] && cp /tmp/ui.xml "$OUT/ui-$1.xml" 2>/dev/null || true
}
has_text() { grep -qiF "$1" /tmp/ui.xml 2>/dev/null; }

# Tap the centre of the best node whose text/content-desc matches.
# mode exact: whole label equal (case-insensitive); mode contains:
# substring. Clickable nodes win, then the lowest match (buttons sit
# below same-named titles).
tap_label() {
  local mode="$1" needle="$2"
  # "cached" reuses the dump the caller just took: each fresh dump costs
  # a second or two, and the settings trip must stay brisk (returning
  # to the app after 30s away would raise the app-open ad over the demo).
  [ "${3:-}" = "cached" ] || dump_ui ""
  python3 - "$mode" "$needle" > /tmp/tap.txt <<'PYEOF'
import re, sys
mode, needle = sys.argv[1], sys.argv[2].lower()
try:
    xml = open('/tmp/ui.xml', encoding='utf-8', errors='ignore').read()
except OSError:
    sys.exit(0)
cands = []
for m in re.finditer(r'<node[^>]*>', xml):
    tag = m.group(0)
    labels = [l for l in re.findall(r'(?:text|content-desc)="([^"]*)"', tag) if l]
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', tag)
    if not b:
        continue
    hit = any(l.lower() == needle for l in labels) if mode == 'exact' \
        else any(needle in l.lower() for l in labels)
    if hit:
        x = (int(b.group(1)) + int(b.group(3))) // 2
        y = (int(b.group(2)) + int(b.group(4))) // 2
        score = (0 if 'clickable="true"' in tag else 1, -y)
        cands.append((score, x, y))
if cands:
    cands.sort()
    print(cands[0][1], cands[0][2])
PYEOF
  local x y
  read -r x y < /tmp/tap.txt || true
  if [ -z "${x:-}" ]; then stage "tap not found ($mode): $needle"; return 1; fi
  stage "tap ($mode) '$needle' at $x $y"
  adb shell input tap "$x" "$y"
}
tap_exact() { tap_label exact "$1" "${2:-}"; }
tap_contains() { tap_label contains "$1" "${2:-}"; }

# Poll the UI until a label appears (substring, case-insensitive).
wait_text() {
  local needle="$1" secs="${2:-20}" i=0
  while [ "$i" -lt "$secs" ]; do
    dump_ui ""
    if has_text "$needle"; then stage "seen: $needle"; return 0; fi
    sleep 1; i=$((i + 1))
  done
  stage "not seen in ${secs}s: $needle"
  return 1
}
scroll_down() { adb shell input swipe $((W/2)) $((H*72/100)) $((W/2)) $((H*32/100)) 350; sleep 1; }
scroll_up() { adb shell input swipe $((W/2)) $((H*32/100)) $((W/2)) $((H*78/100)) 350; sleep 1; }

# ---------- setup, before recording ----------
adb logcat -c || true
stage "cold launch"
adb shell am start -S -W -n "$PKG/.MainActivity" 2>&1 | tee "$OUT/launch.txt" || true
sleep 10
# UMP consent form if it appears: decline, so the demo is not about ads.
for i in 1 2 3; do
  dump_ui ""
  if has_text "Do not consent"; then tap_exact "Do not consent" || true; sleep 3; break; fi
  if has_text "Consent" && ! has_text "Skip"; then tap_exact "Consent" || true; sleep 3; break; fi
  sleep 2
done
shot 00_intro_or_home; dump_ui 00
tap_exact "Skip" || true
sleep 4
shot 01_home; dump_ui 01
# A vehicle makes Settings look like a real log; not required for the
# tracking switch, so a failure here does not stop the demo.
if tap_contains "Add a vehicle"; then
  sleep 3
  shot 02_add_vehicle; dump_ui 02
  tap_exact "Save" || true
  sleep 4
fi
shot 03_home_ready; dump_ui 03
tap_exact "Settings" || missing "Settings tab"
sleep 3
# Bring the Automatic tracking card fully on screen.
for i in 1 2 3 4 5 6; do
  dump_ui ""
  if has_text "Record drives by itself" && has_text "Nothing is recorded before you turn this on"; then break; fi
  scroll_down
done
# One small scroll so the whole card, switch and status line, is visible
# with margin, then settle.
adb shell input swipe $((W/2)) $((H*60/100)) $((W/2)) $((H*48/100)) 300
sleep 2
shot 04_tracking_off; dump_ui 04
if has_text "cannot detect a drive"; then
  missing "activity recognition unsupported on this emulator image"
  shot 04_unsupported
  ls -la "$OUT"; exit 5
fi
has_text "Record drives by itself" || missing "tracking switch before recording"
has_text "Nothing is recorded before you turn this on" || missing "disclosure text before recording"
has_text "Off. Nothing is recorded until you turn this on" || stage "note: off-status line not in dump (may be below fold)"
adb shell dumpsys package "$PKG" | grep -A2 -E 'ACCESS_BACKGROUND_LOCATION|ACTIVITY_RECOGNITION|ACCESS_FINE_LOCATION|POST_NOTIFICATIONS' \
  | head -30 | tee "$OUT/permissions-before.txt" || true
adb shell cmd statusbar collapse >/dev/null 2>&1 || true

# ---------- recording ----------
stage "screenrecord start"
adb shell rm -f /sdcard/demo.mp4
adb shell "screenrecord --bit-rate 8000000 --time-limit 170 /sdcard/demo.mp4" &
REC_PID=$!
sleep 3

# 1+2. Switch OFF with disclosure, held, then tapped ON.
stage "STEP1 switch off + disclosure held"
sleep 5
shot 10_video_switch_off
stage "STEP2 tap switch on"
tap_contains "Record drives by itself" cached || missing "switch tap on"
sleep 2
shot 11_after_switch_tap; dump_ui 11

# 3. Permission dialogs, in whichever order the system shows them.
stage "STEP3 permission dialogs"
for i in 1 2 3 4 5 6 7 8; do
  dump_ui ""
  if has_text "While using the app"; then
    shot 12_location_dialog; dump_ui 12
    tap_exact "While using the app" cached || missing "location While using the app"
    sleep 2; continue
  fi
  if has_text "physical activity"; then
    shot 13_activity_dialog; dump_ui 13
    tap_exact "Allow" cached || missing "activity Allow"
    sleep 2; continue
  fi
  if has_text "Permissions" && has_text "Notifications"; then
    stage "app-info settings reached"
    break
  fi
  if has_text "Record drives by itself"; then
    stage "back in app without app-info settings (background already granted?)"
    break
  fi
  sleep 2
done
shot 14_after_permissions; dump_ui 14

# 4. App-info settings the app opened: Location -> Allow all the time,
# then notifications allowed. Kept brisk: returning to the app after
# 30s away would raise the app-open ad over the demo.
if has_text "Permissions" && has_text "Notifications"; then
  stage "STEP4 background location in system settings"
  tap_exact "Permissions" cached || missing "Permissions row"
  if wait_text "Location" 15; then
    shot 15_permissions_list; dump_ui 15
    tap_exact "Location" cached || missing "Location row"
    if wait_text "Allow all the time" 15; then
      shot 16_location_options; dump_ui 16
      tap_exact "Allow all the time" cached || missing "Allow all the time"
      sleep 2
      shot 17_allow_all_the_time; dump_ui 17
      has_text "Allow all the time" || missing "Allow all the time not shown after tap"
    else
      missing "Allow all the time option"
    fi
  else
    missing "Location permission row"
  fi
  adb shell input keyevent KEYCODE_BACK; sleep 1
  adb shell input keyevent KEYCODE_BACK; sleep 1
  dump_ui ""
  if has_text "Notifications"; then
    stage "STEP4b notifications allowed in system settings"
    tap_exact "Notifications" cached || true
    sleep 2
    shot 18_notifications_page; dump_ui 18
    # Tap the first unchecked switch on the page, if there is one.
    python3 - > /tmp/tap.txt <<'PYEOF'
import re
try:
    xml = open('/tmp/ui.xml', encoding='utf-8', errors='ignore').read()
except OSError:
    xml = ''
for m in re.finditer(r'<node[^>]*>', xml):
    tag = m.group(0)
    if 'checkable="true"' in tag and 'checked="false"' in tag:
        b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', tag)
        if b:
            print((int(b.group(1)) + int(b.group(3))) // 2,
                  (int(b.group(2)) + int(b.group(4))) // 2)
            break
PYEOF
    read -r x y < /tmp/tap.txt || true
    if [ -n "${x:-}" ]; then
      stage "tap notifications switch at $x $y"
      adb shell input tap "$x" "$y"; sleep 1
      shot 19_notifications_on; dump_ui 19
    else
      stage "no unchecked switch on notifications page (already allowed?)"
    fi
    adb shell input keyevent KEYCODE_BACK; sleep 2
  fi
fi

# Back to the app.
for i in 1 2 3 4 5; do
  dump_ui ""
  has_text "Record drives by itself" && break
  adb shell input keyevent KEYCODE_BACK; sleep 2
done
dump_ui 20
shot 20_back_in_app
if has_text "On. A drive you take is logged without a tap"; then
  stage "STEP5 switch on confirmed in UI"
else
  missing "on-status line after permissions"
  # An app-open ad may be covering the app; close it and look again.
  adb shell input tap $((W*94/100)) $((H*4/100)); sleep 2
  adb shell input keyevent KEYCODE_BACK; sleep 2
  dump_ui 20b; shot 20b_after_ad_close
  has_text "On. A drive you take is logged without a tap" && stage "STEP5 switch on confirmed after ad close" || true
fi
sleep 4

# 6. Recording in progress. The emulator cannot recognise a drive, so
# start the same foreground service the IN_VEHICLE transition starts.
stage "STEP6 start recording service (simulated vehicle entry)"
adb shell am start-foreground-service -n "$PKG/.DriveRecordingService" 2>&1 | tee -a "$LOG" || true
sleep 3
adb shell dumpsys notification --noredact 2>/dev/null | grep -i -B2 -A6 "Recording this drive" | head -30 | tee "$OUT/notification-dump.txt" || true
grep -qi "Recording this drive" "$OUT/notification-dump.txt" \
  && stage "foreground-service notification present" \
  || missing "foreground-service notification in dumpsys"
adb shell cmd statusbar expand-notifications >/dev/null 2>&1 || \
  adb shell input swipe $((W/2)) 0 $((W/2)) $((H*55/100)) 300
sleep 3
shot 21_notification_shade; dump_ui 21
has_text "Recording this drive" || missing "Recording this drive in shade dump"
sleep 4

# 7. Stop from the notification, then switch off in Settings.
stage "STEP7 tap Stop on the notification"
tap_exact "Stop" cached || missing "Stop action on notification"
sleep 3
adb shell cmd statusbar collapse >/dev/null 2>&1 || true
adb shell input keyevent KEYCODE_BACK; sleep 2
dump_ui 22; shot 22_after_stop
for i in 1 2 3; do
  dump_ui ""
  has_text "Record drives by itself" && break
  tap_exact "Settings" || true
  sleep 2
  for j in 1 2 3 4; do
    dump_ui ""
    has_text "Record drives by itself" && break
    scroll_down
  done
done
stage "STEP8 tap switch off"
tap_contains "Record drives by itself" || missing "switch tap off"
sleep 3
shot 23_switch_off_again; dump_ui 23
has_text "Off. Nothing is recorded until you turn this on" \
  && stage "switch off confirmed in UI" \
  || missing "off-status line at end"
sleep 4

# ---------- stop recording, collect ----------
stage "screenrecord stop"
adb shell pkill -INT screenrecord >/dev/null 2>&1 || adb shell killall -INT screenrecord >/dev/null 2>&1 || true
sleep 3
wait "$REC_PID" 2>/dev/null || true
adb pull /sdcard/demo.mp4 "$OUT/mileagetracker-background-location-demo.mp4" 2>&1 | tee -a "$LOG" || true
ls -la "$OUT/mileagetracker-background-location-demo.mp4" | tee -a "$LOG" || missing "video file"
if command -v ffprobe >/dev/null 2>&1; then
  ffprobe -v error -show_entries format=duration,size -show_entries stream=codec_name,width,height,r_frame_rate \
    -of default=noprint_wrappers=1 "$OUT/mileagetracker-background-location-demo.mp4" | tee "$OUT/video-probe.txt" || true
fi
adb shell dumpsys package "$PKG" | grep -A2 -E 'ACCESS_BACKGROUND_LOCATION|ACTIVITY_RECOGNITION|ACCESS_FINE_LOCATION|POST_NOTIFICATIONS' \
  | head -30 | tee "$OUT/permissions-after.txt" || true
PID=$(adb shell pidof "$PKG" 2>/dev/null | tr -d '\r' || true)
stage "PID after demo: ${PID:-DEAD}"
adb logcat -d > "$OUT/logcat.txt" 2>&1 || true
grep -nE 'FATAL EXCEPTION|Process: com.roidnet.mileagetracker' "$OUT/logcat.txt" | head -20 || true
ls -la "$OUT"
if [ "$FAIL" != "0" ]; then stage "RESULT INCOMPLETE (see MISSING lines)"; exit 4; fi
stage "RESULT COMPLETE"
