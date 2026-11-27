#!/bin/bash
set -euo pipefail

ROOT="$(dirname "$(dirname "$0")")"
APP="$(xcodebuild -project "$ROOT/RulerOverlay.xcodeproj" -scheme RulerOverlay -configuration Debug -showBuildSettings -json | python3 -c 'import json,sys; s=json.load(sys.stdin)[0]["buildSettings"]; print(s["TARGET_BUILD_DIR"] + "/" + s["FULL_PRODUCT_NAME"])')"
DOMAIN="$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$APP/Contents/Info.plist")"
export DOMAIN
BACKUP="$(mktemp "$ROOT/.smoke-defaults.XXXXXX")"
FAILURES=0
BACKUP_READY=0

cleanup() {
  pkill -x RulerOverlay 2>/dev/null || true
  if [ "$BACKUP_READY" = 1 ]; then
    if [ -s "$BACKUP" ]; then defaults import "$DOMAIN" "$BACKUP"; else defaults delete "$DOMAIN" 2>/dev/null || true; fi
  fi
  rm -f "$BACKUP"
}
trap cleanup EXIT

settings_field() {
python3 - "$1" <<'PY'
import json, os, plistlib, subprocess, sys
raw = subprocess.check_output(["defaults", "export", os.environ["DOMAIN"], "-"])
d = plistlib.loads(raw)
blob = d.get("ruler.settings.v8")
s = json.loads(blob.decode()) if blob else {}
defaults = {"mode": "screenPinned", "sides": ["left", "top"], "theme": "apple", "unit": "px", "alwaysVisible": True, "appearInCapture": False}
k = sys.argv[1]
v = s.get(k, defaults.get(k))
if isinstance(v, list):
    print(",".join(sorted(map(str, v))))
else:
    print(v)
PY
}

assert_field() {
local field="$1" expected="$2" actual
actual=$(settings_field "$field")
if [ "$actual" = "$expected" ]; then
  echo "PASS $field=$actual"
else
  echo "FAIL $field expected=$expected actual=$actual"
  FAILURES=$((FAILURES+1))
fi
}

assert_count() {
local expected="$1" actual
actual=$(python3 - <<'PY'
import json, os, plistlib, subprocess
d = plistlib.loads(subprocess.check_output(["defaults", "export", os.environ["DOMAIN"], "-"]))
blob = d.get("ruler.settings.v8")
s = json.loads(blob.decode()) if blob else {}
print(len(s.get("markers", [])))
PY
)
if [ "$actual" = "$expected" ]; then
  echo "PASS markers=$actual"
else
  echo "FAIL markers expected=$expected actual=$actual"
  FAILURES=$((FAILURES+1))
fi
}

assert_rule() {
local expected_count="$1" side="$2" points="$3"
if python3 - "$expected_count" "$side" "$points" <<'PY'
import json, math, os, plistlib, subprocess, sys
d = plistlib.loads(subprocess.check_output(["defaults", "export", os.environ["DOMAIN"], "-"]))
markers = json.loads(d["ruler.settings.v8"].decode())["markers"]
assert len(markers) == int(sys.argv[1]), markers
assert markers[-1]["side"] == sys.argv[2], markers[-1]
assert math.isclose(markers[-1]["points"], float(sys.argv[3]), abs_tol=0.5), markers[-1]
PY
then
  echo "PASS $side rule count=$expected_count points=$points"
else
  echo "FAIL $side rule count=$expected_count points=$points"
  FAILURES=$((FAILURES+1))
fi
}

menu_click() {
osascript - "$1" "$2" "$3" <<'EOF' >/dev/null 2>&1 || true
on run argv
  set submenu to item 1 of argv
  set itemName to item 2 of argv
  set flag to item 3 of argv
  tell application "System Events" to tell process "RulerOverlay"
    if flag is "" then
      click menu item itemName of menu 1 of menu bar item "Ruler" of menu bar 1
    else
      click menu item itemName of menu 1 of menu item submenu of menu 1 of menu bar item "Ruler" of menu bar 1
    end if
  end tell
end run
EOF
}

mouse_action() {
swift - "$@" <<'SWIFT'
import CoreGraphics
import Foundation
let args = CommandLine.arguments
let mode = args[1]
let x = Double(args[2]) ?? 0
let y = Double(args[3]) ?? 0
let p = CGPoint(x: x, y: y)
func post(_ type: CGEventType, _ state: Int64? = nil) {
  guard let e = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: p, mouseButton: .left) else { return }
  if let state { e.setIntegerValueField(.mouseEventClickState, value: state) }
  e.post(tap: .cghidEventTap)
}
switch mode {
case "move":
  CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: p, mouseButton: .left)?.post(tap: .cghidEventTap)
case "click":
  post(.mouseMoved); usleep(250000); post(.leftMouseDown, 1); usleep(30000); post(.leftMouseUp, 1)
case "drag":
  let end = CGPoint(x: Double(args[4])!, y: Double(args[5])!)
  post(.mouseMoved); usleep(250000); post(.leftMouseDown, 1); usleep(100000)
  CGEvent(mouseEventSource: nil, mouseType: .leftMouseDragged, mouseCursorPosition: end, mouseButton: .left)?.post(tap: .cghidEventTap)
  usleep(100000)
  CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp, mouseCursorPosition: end, mouseButton: .left)?.post(tap: .cghidEventTap)
case "shiftdrag":
  let end = CGPoint(x: Double(args[4])!, y: Double(args[5])!)
  post(.mouseMoved); usleep(250000)
  let down = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown, mouseCursorPosition: p, mouseButton: .left)!
  down.flags.insert(.maskShift); down.setIntegerValueField(.mouseEventClickState, value: 1); down.post(tap: .cghidEventTap)
  usleep(100000)
  let dragged = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDragged, mouseCursorPosition: end, mouseButton: .left)!
  dragged.flags.insert(.maskShift); dragged.post(tap: .cghidEventTap)
  usleep(100000)
  let up = CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp, mouseCursorPosition: end, mouseButton: .left)!
  up.flags.insert(.maskShift); up.setIntegerValueField(.mouseEventClickState, value: 1); up.post(tap: .cghidEventTap)
case "scroll":
  post(.mouseMoved); usleep(250000)
  if let e = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: 100, wheel2: 0, wheel3: 0) {
    e.location = p
    e.post(tap: .cghidEventTap)
  }
default:
  break
}
SWIFT
}

hotkey() {
osascript - "$1" <<'EOF' >/dev/null 2>&1 || true
on run argv
  set code to (item 1 of argv) as integer
  tell application "System Events" to key code code using {option down, shift down}
end run
EOF
}

window_exists() {
osascript -e 'tell application "System Events" to tell process "RulerOverlay" to return exists window 1' 2>/dev/null || echo false
}

echo "SMOKE start"
pkill -x RulerOverlay || true
sleep 1
defaults export "$DOMAIN" "$BACKUP" 2>/dev/null || true
BACKUP_READY=1
for key in ruler.settings.v8 ruler.settings.v7 ruler.settings.v6 ruler.settings.v5 ruler.settings.v4 ruler.settings.v3 ruler.settings.v2; do defaults delete "$DOMAIN" "$key" 2>/dev/null || true; done
for attempt in 1 2 3; do
  open "$APP" >/dev/null 2>&1 && break || sleep 1
done
sleep 2

pgrep -x RulerOverlay >/dev/null && echo "PASS launch" || { echo "FAIL launch"; exit 1; }
assert_field mode screenPinned
assert_field sides left,top
assert_field theme apple
assert_field unit px
assert_field alwaysVisible True
assert_count 0

menu_click "" "Always Visible" ""
assert_field alwaysVisible False
menu_click "" "Always Visible" ""
assert_field alwaysVisible True
assert_field appearInCapture False
menu_click "" "Show in Screenshots and Recordings" ""
assert_field appearInCapture True
menu_click "" "Show in Screenshots and Recordings" ""
assert_field appearInCapture False

for pair in "Cyberpunk:cyberpunk" "Brutalism:brutalism" "Minimal:minimal" "Windows Style:windows" "Cartoon Style:cartoon" "Architect Style:architect" "Invisible:invisible" "Apple:apple"; do
  name="${pair%%:*}"
  value="${pair##*:}"
  menu_click Theme "$name" x
  assert_field theme "$value"
done

for pair in "pt:pt" "mm:mm" "cm:cm" "in:in" "px:px"; do
  name="${pair%%:*}"
  value="${pair##*:}"
  menu_click Units "$name" x
  assert_field unit "$value"
done

menu_click Sides Top x
assert_field sides left
menu_click Sides Top x
assert_field sides left,top
menu_click Sides Bottom x
assert_field sides bottom,left,top
menu_click Sides Right x
assert_field sides bottom,left,right,top
menu_click Sides Left x
assert_field sides bottom,right,top
menu_click Sides Bottom x
menu_click Sides Right x
assert_field sides top

read -r X Y SCALE <<< "$(swift - <<'SWIFT'
import AppKit
let screen = NSScreen.screens[0]
print(Int(screen.visibleFrame.minX + 130), Int(screen.frame.maxY - screen.visibleFrame.maxY + 10), screen.backingScaleFactor)
SWIFT
)"

mouse_action move "$X" "$Y"
sleep 0.4
hotkey 0
assert_field sides top
assert_field mode screenPinned

hotkey 17
sleep 0.3
[ "$(window_exists)" = "false" ] && echo "PASS hide hotkey" || { echo "FAIL hide hotkey"; FAILURES=$((FAILURES+1)); }
hotkey 17
sleep 0.8
[ "$(window_exists)" = "true" ] && echo "PASS show hotkey" || { echo "FAIL show hotkey"; FAILURES=$((FAILURES+1)); }

mouse_action move "$X" "$Y"
sleep 0.4
measurement_x=$((X - 59))
mouse_action shiftdrag "$measurement_x" "$Y" "$((measurement_x + 27))" "$Y"
sleep 0.5
if python3 - "$SCALE" <<'PY'
import json, math, os, plistlib, subprocess, sys
d = plistlib.loads(subprocess.check_output(["defaults", "export", os.environ["DOMAIN"], "-"]))
measurements = json.loads(d["ruler.settings.v8"].decode())["measurements"]
assert float(sys.argv[1]) == 2
assert len(measurements) == 1
measurement = measurements[0]
delta = abs(measurement["endPoints"] - measurement["startPoints"])
assert measurement["side"] == "top"
assert math.isclose(measurement["startPoints"], 51, abs_tol=1e-6)
assert math.isclose(measurement["endPoints"], 78, abs_tol=1e-6)
assert math.isclose(delta, 27, abs_tol=1e-6)
assert f"{delta * float(sys.argv[1]):.0f} px" == "54 px"
PY
then
  echo "PASS measurement drag 102->156 px, delta=54 px"
else
  echo "FAIL measurement drag"
  FAILURES=$((FAILURES+1))
fi
assert_count 0
menu_click "" "Clear Measurements" ""
if python3 - <<'PY'
import json, os, plistlib, subprocess
d = plistlib.loads(subprocess.check_output(["defaults", "export", os.environ["DOMAIN"], "-"]))
assert json.loads(d["ruler.settings.v8"].decode())["measurements"] == []
PY
then
  echo "PASS clear measurements"
else
  echo "FAIL clear measurements"
  FAILURES=$((FAILURES+1))
fi
mouse_action move "$X" "$Y"
sleep 0.4
mouse_action click "$X" "$Y"
sleep 0.7
assert_count 1
mouse_action click "$((X + 80))" "$Y"
sleep 0.5
assert_count 2
original=$(python3 -c 'import json,os,plistlib,subprocess; d=plistlib.loads(subprocess.check_output(["defaults","export",os.environ["DOMAIN"],"-"])); print(json.loads(d["ruler.settings.v8"].decode())["markers"][0]["points"])')
remaining=$(python3 -c 'import json,os,plistlib,subprocess; d=plistlib.loads(subprocess.check_output(["defaults","export",os.environ["DOMAIN"],"-"])); print(json.loads(d["ruler.settings.v8"].decode())["markers"][1]["id"])')
mouse_action drag "$X" "$Y" "$((X + 30))" "$Y"
sleep 0.5
before=$(python3 -c 'import json,os,plistlib,subprocess; d=plistlib.loads(subprocess.check_output(["defaults","export",os.environ["DOMAIN"],"-"])); print(json.loads(d["ruler.settings.v8"].decode())["markers"][0]["points"])')
[ "$before" != "$original" ] && echo "PASS marker drag $original->$before" || { echo "FAIL marker drag"; FAILURES=$((FAILURES+1)); }
mouse_action scroll "$((X + 30))" "$Y"
sleep 0.5
after=$(python3 -c 'import json,os,plistlib,subprocess; d=plistlib.loads(subprocess.check_output(["defaults","export",os.environ["DOMAIN"],"-"])); print(json.loads(d["ruler.settings.v8"].decode())["markers"][0]["points"])')
[ "$after" != "$before" ] && echo "PASS marker scroll $before->$after" || { echo "FAIL marker scroll $before->$after"; FAILURES=$((FAILURES+1)); }
osascript -e 'tell application "System Events" to key code 51'
sleep 0.4
assert_count 1
actual=$(python3 -c 'import json,os,plistlib,subprocess; d=plistlib.loads(subprocess.check_output(["defaults","export",os.environ["DOMAIN"],"-"])); print(json.loads(d["ruler.settings.v8"].decode())["markers"][0]["id"])')
[ "$actual" = "$remaining" ] && echo "PASS delete selected marker only" || { echo "FAIL delete selected marker"; FAILURES=$((FAILURES+1)); }

mouse_action move "$X" "$Y"
sleep 0.8
hotkey 4
sleep 0.4
assert_rule 2 top 110
menu_click Sides Left x
assert_field sides left,top
sleep 0.5
mouse_action move "$((X - 120))" "$((Y + 130))"
sleep 0.8
hotkey 9
sleep 0.4
assert_rule 3 left 120
osascript -e 'tell application "System Events" to key code 51'
sleep 0.4
assert_count 2
menu_click Sides Left x
assert_field sides top

menu_click Mode "Floating Panel" x
assert_field mode floating
mouse_action move 800 500
sleep 0.4
target=$(osascript -e 'tell application "System Events" to get name of first application process whose frontmost is true' 2>/dev/null || echo unknown)
[ "$target" != "RulerOverlay" ] && echo "PASS floating click-through frontmost=$target" || { echo "FAIL floating click-through"; FAILURES=$((FAILURES+1)); }

menu_click Mode "Full Screen" x
assert_field mode screenPinned
pkill -x RulerOverlay || true
sleep 1
for attempt in 1 2 3; do
  open "$APP" >/dev/null 2>&1 && break || sleep 1
done
sleep 2
pgrep -x RulerOverlay >/dev/null && echo "PASS relaunch" || { echo "FAIL relaunch"; FAILURES=$((FAILURES+1)); }
assert_field mode screenPinned
assert_field sides top
assert_field theme apple

echo "SMOKE failures=$FAILURES"
[ "$FAILURES" -eq 0 ]
