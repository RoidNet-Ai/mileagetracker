#!/usr/bin/env bash
# Fresh-install RELEASE proof, exact APK that ships to Telegram:
# launcher icon, intro, add vehicle, start/end trip -> save -> interstitial,
# trips native ad, settings rewarded entry + watch, paywall close -> discount
# -> close home, banner above bottom bar, Arabic UI Latin digits, contact
# EN/AR, app-open after 35s background. ADPROOF lines come from logcat;
# a format with no fill fails honestly with its load error in logcat.
set -uo pipefail
APK="$1"; OUT="${2:-release-out}"
PKG=com.roidnet.mileagetracker
mkdir -p "$OUT"
adb shell settings put global anr_show_background 0 || true
adb uninstall "$PKG" >/dev/null 2>&1 || true
echo "== install $APK =="
adb install -r "$APK" 2>&1 | tee "$OUT/install.txt"
adb shell dumpsys package "$PKG" | grep -E 'versionCode|versionName' | head -4 || true
sha256sum "$APK" | tee "$OUT/apk-sha256.txt" || true
read W H <<EOF2
$(adb shell wm size | sed 's/.*: //' | tr 'x' ' ')
EOF2
echo "screen ${W}x${H}"
shot() { local f="$OUT/$1.png"; for i in 1 2; do adb exec-out screencap -p > "$f" 2>/dev/null; [ -s "$f" ] && break; sleep 2; done; [ -s "$f" ] || { echo "::error::screencap wrote nothing for $1 after two attempts; this lane's evidence would be missing that frame"; exit 1; }; echo "captured $1"; }
dump() { adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1 || true; adb pull /sdcard/ui.xml "$OUT/ui-$1.xml" >/dev/null 2>&1 || true; }
tap_text() {
  local needle="$1"
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1 || true
  adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1 || true
  python3 - "$needle" > /tmp/tap.txt <<'PYEOF'
import re,sys
needle=sys.argv[1]
try: xml=open('/tmp/ui.xml',encoding='utf-8',errors='ignore').read()
except OSError: sys.exit(0)
cands=[]
for m in re.finditer(r'<node[^>]*>',xml):
    tag=m.group(0)
    labels=re.findall(r'(?:text|content-desc)="([^"]*)"',tag)
    b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',tag)
    if b and any(needle.lower() in l.lower() for l in labels if l):
        x=(int(b.group(1))+int(b.group(3)))//2; y=(int(b.group(2))+int(b.group(4)))//2
        # Prefer clickable nodes, then the lowest match (buttons sit below
        # their same-named titles); never tap the banner/nav strip unless
        # the needle is a bottom-tab label.
        score=(0 if 'clickable="true"' in tag else 1, -y)
        cands.append((score,x,y))
if cands:
    cands.sort(); print(cands[0][1],cands[0][2])
PYEOF
  local x y; read -r x y < /tmp/tap.txt || true
  if [ -z "${x:-}" ]; then echo "tap not found: $needle"; return 1; fi
  echo "tap $needle at $x $y"; adb shell input tap "$x" "$y"; sleep 4
}
wait_log() {
  local pat="$1" secs="$2" label="$3" i=0
  while [ "$i" -lt "$secs" ]; do
    if adb logcat -d 2>/dev/null | grep -q "$pat"; then echo "ADPROOF $label OK"; return 0; fi
    sleep 3; i=$((i+3))
  done
  echo "ADPROOF $label MISSING (no '$pat' in ${secs}s)"; return 1
}
close_ad() {
  for i in 1 2 3 4 5 6; do
    adb shell input tap $((W*94/100)) $((H*4/100)); sleep 2
    adb shell input tap $((W*6/100)) $((H*4/100)); sleep 2
    adb shell input keyevent KEYCODE_BACK; sleep 2
    adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1 || true
    adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1 || true
    if grep -qE 'Settings|Drive|Trips' /tmp/ui.xml && ! grep -q 'Mileage Tracker' /tmp/ui.xml; then echo "ad closed"; return 0; fi
    if grep -q 'Mileage Tracker' /tmp/ui.xml; then echo "fell out to launcher, relaunching"; adb shell am start -W -n "$PKG/.MainActivity" >/dev/null 2>&1 || true; sleep 6; return 0; fi
  done
  echo "close_ad: could not confirm return to app"; return 1
}

tap_search() {
  # Scroll-search for a label that may sit anywhere in a long list.
  local needle="$1" i
  for i in 1 2 3 4 5 6; do
    if tap_text "$needle"; then return 0; fi
    scroll_down
  done
  for i in 1 2 3 4 5 6 7 8; do scroll_up; done
  for i in 1 2 3 4 5 6; do
    if tap_text "$needle"; then return 0; fi
    scroll_down
  done
  echo "tap_search failed: $needle"; return 1
}
scroll_down() { adb shell input swipe $((W/2)) $((H*75/100)) $((W/2)) $((H*30/100)) 400; sleep 2; }
scroll_up() { adb shell input swipe $((W/2)) $((H*30/100)) $((W/2)) $((H*80/100)) 400; sleep 2; }

# Launcher icon proof
adb shell input keyevent KEYCODE_HOME; sleep 3
adb shell input swipe $((W/2)) $((H*95/100)) $((W/2)) $((H*40/100)) 300; sleep 3
shot 00_launcher_drawer; dump 00
grep -oiE 'Mileage[^<"]*' "$OUT/ui-00.xml" | head -2 || echo "icon label not in drawer dump (see screenshot)"
adb shell input keyevent KEYCODE_HOME; sleep 2

adb logcat -c || true
echo "== cold launch =="
adb shell am start -S -W -n "$PKG/.MainActivity" 2>&1 | tee "$OUT/launch.txt" || true
sleep 12
tap_text "Consent" || tap_text "Do not consent" || true
shot 01_intro; dump 01
tap_text "Skip" || true
sleep 4
shot 02_home_no_vehicle; dump 02

# Add first vehicle (free), start and end a trip, save -> interstitial break
tap_text "Add a vehicle" || true; sleep 3
shot 03_add_vehicle; dump 03
tap_text "Save" || true; sleep 4
shot 04_home_vehicle; dump 04
wait_log "AdsInit: banner loaded" 90 "banner" || true
shot 05_home_banner_above_nav; dump 05
tap_text "Start a trip" || true; sleep 5
shot 06_trip_running; dump 06
tap_text "End the trip" || true; sleep 4
shot 07_save_trip; dump 07
scroll_down
tap_text "Save" || true; sleep 4
wait_log "AdsInit: interstitial showing" 60 "interstitial" || true
shot 08_interstitial; dump 08
close_ad || true
sleep 3
shot 09_home_after_trip; dump 09

# Trips list native ad (labelled)
tap_text "Trips" || true; sleep 4
wait_log "AdsInit: native loaded" 90 "native" || true
scroll_down
shot 10_trips_native; dump 10
scroll_up

# App-open on return after real absence (cooldown 30s after fullscreen)
echo "waiting out fullscreen cooldown"
sleep 35
adb shell input keyevent KEYCODE_HOME; sleep 35
adb shell am start -W -n "$PKG/.MainActivity" || true
wait_log "AdsInit: appOpen showing" 60 "appOpen" || true
sleep 3
shot 23_app_open; dump 23
close_ad || true
sleep 3
shot 24_home_final; dump 24


# Settings: rewarded entry visible, watch it
tap_text "Settings" || true; sleep 4
shot 11_settings_rewarded_entry; dump 11
tap_text "Watch an ad" || true; sleep 8
wait_log "AdsInit: rewarded loaded" 90 "rewarded-loaded" || true
shot 12_rewarded_ad; dump 12
sleep 20
shot 13_rewarded_ad_late
close_ad || true
sleep 3
shot 14_after_rewarded; dump 14

# Paywall from settings unlock row, close -> discount, close -> back
for i in 1 2 3; do scroll_down; done
shot 15_settings_unlock_row; dump 15
tap_search "Unlock the whole log" || true; sleep 6
shot 16_paywall; dump 16
adb shell input keyevent KEYCODE_BACK; sleep 5
shot 17_discount_offer; dump 17
adb shell input keyevent KEYCODE_BACK; sleep 4
shot 18_after_discount_close; dump 18

# Contact EN (email first) at settings bottom
for i in 1 2 3 4 5 6; do scroll_down; done
shot 19_settings_contact_en; dump 19

# Arabic UI + Latin digits + WhatsApp contact
for i in 1 2 3 4; do scroll_up; done
tap_search "العربية" || true; sleep 5
shot 20_home_arabic; dump 20
tap_text "الإعدادات" || adb shell input tap 108 2253; sleep 4; sleep 4
for i in 1 2 3 4 5 6; do scroll_down; done
shot 21_settings_contact_ar; dump 21
for i in 1 2 3 4; do scroll_up; done
tap_search "English" || true; sleep 5
shot 22_home_english_again; dump 22

PID=$(adb shell pidof "$PKG" 2>/dev/null | tr -d '\r' || true)
echo "PID after walk: ${PID:-DEAD}"
adb logcat -d > "$OUT/logcat.txt" 2>&1 || true
echo "== fatal / ads lines =="
grep -nE 'FATAL EXCEPTION|Process: com.roidnet.mileagetracker' "$OUT/logcat.txt" | head -20 || true
grep -iE 'AdsInit' "$OUT/logcat.txt" | tail -60 || true
ls -la "$OUT"
fail=0
grep -q "Skip" "$OUT/ui-01.xml" || { echo "MISSING intro"; fail=1; }
grep -q "Add a vehicle" "$OUT/ui-02.xml" || { echo "MISSING add vehicle home"; fail=1; }
grep -q "Start a trip" "$OUT/ui-04.xml" || grep -q "Start a trip" "$OUT/ui-05.xml" || { echo "MISSING start trip"; fail=1; }
grep -q "Watch an ad" "$OUT/ui-11.xml" || { echo "MISSING rewarded entry"; fail=1; }
grep -q "Unlock the whole log" "$OUT/ui-16.xml" || { echo "MISSING paywall"; fail=1; }
grep -q "One lower amount" "$OUT/ui-17.xml" || { echo "MISSING discount offer"; fail=1; }
grep -q "Email support" "$OUT/ui-19.xml" || { echo "MISSING english email contact"; fail=1; }
grep -q "تواصل معنا على واتساب" "$OUT/ui-21.xml" || { echo "MISSING arabic whatsapp contact"; fail=1; }
if grep -qP '[\x{660}-\x{669}]' "$OUT/ui-20.xml" "$OUT/ui-21.xml"; then echo "ARABIC-INDIC DIGITS FOUND"; fail=1; fi
for pat in "banner loaded" "native loaded" "rewarded loaded" "interstitial showing" "appOpen showing"; do
  grep -q "AdsInit: $pat" "$OUT/logcat.txt" || { echo "ADPROOF MISSING $pat"; fail=1; }
done
if [ "$fail" != "0" ]; then echo "RESULT INCOMPLETE"; exit 4; fi
if [ -z "$PID" ]; then echo "RESULT CRASH process-dead"; exit 2; fi
if grep -q 'FATAL EXCEPTION' "$OUT/logcat.txt"; then echo "RESULT CRASH fatal-exception"; exit 3; fi
echo "RESULT ALIVE pid=$PID"
