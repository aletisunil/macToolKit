#!/bin/zsh
# End-to-end test for the first-run setup (macToolKit/Onboarding), in the real
# app and the real window.
#
# The ways it could fail, written down before the code:
#
#   new-user   macOS asks for Accessibility before the page that explains it,
#              because a tool was turned on; a tool nobody touched is on; a
#              tool that was turned on is not; quitting loses the page or the
#              choices; the permission page shows up when nothing chosen needs
#              it; it names a page macOS does not have, or macToolKit is not
#              offered there; "Not now" is answered with macOS's own alert at
#              the end; closing the window brings the setup back at every
#              launch, or loses what was chosen
#   looks      a page ignores light or dark, or a change of it while the
#              window is open; text leaves its column or runs into the buttons
#   idle       a page left open keeps the Mac busy
#   live       the window opens behind the app in use; Color Temperature
#              shows nothing by day, or stays warm after its preview or after
#              it is turned off; Audio Priority moves the sound when it is
#              turned on, or a click does not put a device first (that needs
#              two output devices: check it by hand); the switcher page does
#              not notice a switch, or cannot be come back to; Rewritely does
#              not work in macToolKit's own window; the end leaves a window
#              behind that takes clicks
#   replay     opened again from Settings it forgets what is on, stops running
#              tools, or its closing turns something off
#
# new-user, looks and idle run a renamed copy of the Debug build with its own
# bundle identifier and settings, so macOS has given it no access. live and
# replay run "macToolKit Debug" itself, which needs Accessibility access; its
# settings are backed up and put back.
#
#   Scripts/e2e/onboarding.sh [-w] [-o output-dir] [new-user] [looks] [idle] [live] [replay]
#
# new-user, looks and idle can run at the same time, as calls of their own:
# each has a copy of the app to itself. live and replay share "macToolKit Debug".
#
# Needs: a Debug build in build/dd or DerivedData, an unlocked screen, and a
# shell with Accessibility and Screen Recording access (`hid trust`). live
# types into the setup window and switches apps for about a minute - leave
# the Mac alone meanwhile. It sends keys only while the app under test is in
# front. With -w it first waits, up to ten minutes, until nobody has used the
# Mac for a minute. It takes pictures of its own windows only. A running release macToolKit stays as it is.
#
# Writes <output-dir>/report.md (one PASS/FAIL line per check) and a picture
# of every page, and exits with the number of failed checks.

set -u
ROOT=${0:A:h:h:h}
OUT=${TMPDIR%/}/mactoolkit-onboarding-$(date +%Y%m%d-%H%M%S)
WAIT=
while [[ ${1:-} == -* ]]; do
  case $1 in
    -o) OUT=$2; shift 2 ;;
    -w) WAIT=yes; shift ;;
    *) echo "Unknown option $1"; exit 100 ;;
  esac
done
PARTS=(${@:-new-user looks idle live replay})
for part in $PARTS; do
  [[ $part == (new-user|looks|idle|live|replay) ]] || { echo "Unknown part $part"; exit 100; }
done
mkdir -p "$OUT/work"; OUT=${OUT:A}; WORK=$OUT/work; REPORT=$OUT/report.md
DEBUG_DOMAIN=com.sunilaleti.mactoolkit.debug
FAILURES=0

APP=$(ls -td "$ROOT"/build/dd/Build/Products/Debug/"macToolKit Debug.app" \
  ~/Library/Developer/Xcode/DerivedData/macToolKit-*/Build/Products/Debug/"macToolKit Debug.app" 2>/dev/null | head -1)
[[ -d $APP ]] || { echo "No Debug build found - build the macToolKit scheme in Debug first."; exit 100; }
ioreg -n Root -d1 -a | grep -A1 IOConsoleLocked | grep -q true && { echo "The screen is locked."; exit 100; }

HID=$WORK/hid; AXUI=$WORK/axui; PAGE=$WORK/settingspage
builds=()
for tool in hid axui settingspage; do
  swiftc -O "$ROOT/Scripts/e2e/$tool.swift" -o "$WORK/$tool" 2>"$WORK/$tool.txt" & builds+=($!)
done
for build in $builds; do wait $build || { cat "$WORK"/*.txt; exit 100; }; done
[[ $($HID trust) == trusted ]] || { echo "This shell needs Accessibility access."; exit 100; }

# MARK: Helpers

{
  echo "# macToolKit setup - E2E report"; echo
  echo "- Started: $(date '+%Y-%m-%d %H:%M:%S')"
  echo "- Build: \`$APP\`"
  echo "- Commit: $(git -C "$ROOT" rev-parse --short HEAD)$(git -C "$ROOT" status --porcelain | grep -q . && echo ' (uncommitted changes)')"
  echo "- macOS $(sw_vers -productVersion)"
} > "$REPORT"
section() { echo; echo "== $1"; printf '\n## %s\n\n' "$1" >> "$REPORT"; }
check() { # check <what> <expected> <got>
  if [[ $2 == "$3" ]]; then
    echo "PASS  $1"; echo "- PASS - $1" >> "$REPORT"
  else
    FAILURES=$((FAILURES + 1))
    echo "FAIL  $1 (expected '$2', got '$3')"
    echo "- **FAIL** - $1 (expected \`$2\`, got \`$3\`)" >> "$REPORT"
    shot "fail-$FAILURES" 2>/dev/null
  fi
}
skipped() { echo "SKIP  $1 ($2)"; echo "- SKIP - $1 ($2)" >> "$REPORT"; }

SETUP="Set up macToolKit"; SETTINGS_TITLE=macToolKit
ax() { local command=$1; shift; "$AXUI" $command "$NAME/$SETUP" "$@" 2>>"$WORK/axui.txt"; }
settings() { local command=$1; shift; "$AXUI" $command "$NAME/$SETTINGS_TITLE" "$@" 2>>"$WORK/axui.txt"; }
press() { ax press "$1"; sleep ${2:-0.7}; }
has() { ax texts | grep -qF -- "$1" && echo yes || echo no; }
await() { # await <text> [seconds]
  local n=$(( ${2:-6} * 5 ))
  while (( n-- > 0 )); do [[ $(has "$1") == yes ]] && { echo yes; return; }; sleep 0.2; done
  echo no
}
shot() {
  screencapture -x -o -l "$(ax windowid)" "$OUT/$1.png" && echo "  - ![$1]($1.png)" >> "$REPORT"
}
value() { defaults read $DOMAIN "$1" 2>/dev/null || echo unset; }
pid() { pgrep -x "$NAME" | head -1; }
alive() { [[ -n $(pid) ]] && echo yes || echo no; }
front() { $HID front; }
await_front() { for _ in {1..20}; do [[ $(front) == $1 ]] && break; sleep 0.15; done; front; }

stop_app() {
  [[ -n $NAME ]] || return
  pkill -x "$NAME"
  for _ in {1..30}; do pgrep -x "$NAME" >/dev/null || return; sleep 0.1; done
}
launch() {
  # Right after a quit, macOS may still refuse to open it (error -600).
  for _ in {1..10}; do open -F "$BUNDLE" 2>/dev/null && break; sleep 0.3; done
  for _ in {1..40}; do [[ -n $(pid) ]] && break; sleep 0.1; done
  sleep ${1:-1.2}
}
# fresh <key> <type> <value> ...: a user with exactly these settings.
fresh() {
  stop_app
  defaults delete $DOMAIN >/dev/null 2>&1
  defaults write $DOMAIN SUEnableAutomaticChecks -bool NO
  while (( $# )); do defaults write $DOMAIN "$1" "$2" "$3"; shift 3; done
  launch
}

# A copy with an identifier of its own: macOS and its settings know nothing
# about it.
use_copy() {
  NAME=$1; DOMAIN=com.sunilaleti.mactoolkit.${2}; BUNDLE=$WORK/$NAME.app
  forget_copy
  cp -Rc "$APP" "$BUNDLE"
  mv "$BUNDLE/Contents/MacOS/macToolKit Debug" "$BUNDLE/Contents/MacOS/$NAME"
  for key in CFBundleExecutable CFBundleName CFBundleDisplayName; do
    plutil -replace $key -string "$NAME" "$BUNDLE/Contents/Info.plist"
  done
  plutil -replace CFBundleIdentifier -string $DOMAIN "$BUNDLE/Contents/Info.plist"
  rm -rf "$BUNDLE/Contents/PlugIns"
  codesign --force --sign - "$BUNDLE" 2>/dev/null || { echo "Could not sign the copy."; exit 100; }
  COPIES+=($NAME $DOMAIN "$BUNDLE")
}
forget_copy() {
  stop_app
  defaults delete $DOMAIN >/dev/null 2>&1
  tccutil reset All $DOMAIN >/dev/null 2>&1
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -u "$BUNDLE" 2>/dev/null
  rm -rf "$BUNDLE"
  # macOS leaves an empty settings file behind.
  rm -f ~/Library/Preferences/$DOMAIN.plist
}
use_debug() {
  NAME="macToolKit Debug"; DOMAIN=$DEBUG_DOMAIN; BUNDLE=$APP
  [[ -f $WORK/debug-defaults.plist ]] || defaults export $DOMAIN "$WORK/debug-defaults.plist" || exit 100
}

# Every window that opens comes to the front, and live types into one.
wait_until_idle() {
  local idle
  echo "Waiting until nobody has used the Mac for a minute ..."
  for _ in {1..${IDLE_TRIES:-110}}; do
    idle=$(ioreg -c IOHIDSystem -r -d1 | sed -n 's/.*"HIDIdleTime" = \([0-9]*\).*/\1/p' | head -1)
    (( ${idle:-0} > 60000000000 )) && return
    sleep 5
  done
  echo "The Mac is in use - nothing was tested."; exit 101
}

COPIES=(); NAME=; OTHER_PID=; SETTINGS_OPENED=;
cleanup() {
  $HID flags 2>/dev/null
  stop_app
  for NAME DOMAIN BUNDLE in $COPIES; do forget_copy; done
  if [[ -f $WORK/debug-defaults.plist ]]; then
    defaults delete $DEBUG_DOMAIN 2>/dev/null
    defaults import $DEBUG_DOMAIN "$WORK/debug-defaults.plist"
  fi
  [[ -n $OTHER_PID ]] && kill $OTHER_PID 2>/dev/null
  [[ -n $SETTINGS_OPENED ]] && osascript -e 'tell application "System Settings" to quit' 2>/dev/null
  [[ $FRONT_BEFORE != - ]] && osascript -e "tell application id \"$FRONT_BEFORE\" to activate" 2>/dev/null
}
[[ -n $WAIT ]] && wait_until_idle
FRONT_BEFORE=$($HID front)
trap cleanup EXIT
trap 'exit 130' INT TERM HUP

# How often macOS asked the user something about the app since then.
asked() {
  /usr/bin/log show --start "$1" --style compact --predicate \
    "process == \"tccd\" AND eventMessage BEGINSWITH \"AUTHREQ_PROMPTING\" AND eventMessage CONTAINS \"$DOMAIN\"" \
    2>/dev/null | grep -c AUTHREQ_PROMPTING
}

WINDOWS="How should windows behave?"; MOUSE="Make the mouse feel right"
FINDER="Two things Finder leaves out"; SYSTEM="Easy on the eyes and ears"
ACCESS="One permission from macOS"; END="macToolKit lives in the menu bar."

# MARK: Parts

new_user() {
  section "A new user"
  use_copy macToolKitNew newuser
  local since=$(date '+%Y-%m-%d %H:%M:%S')
  fresh
  check "the setup opens on its first page" yes "$(await "Eleven small tools")"
  press "Set up macToolKit"
  check "windows come first" yes "$(await "$WINDOWS")"
  check "the switcher is suggested, the rest is off" "on off off" \
    "$(ax switch "Window Switcher") $(ax switch "Quit on Close") $(ax switch "Maximize Windows")"
  press Back; press "Set up macToolKit"
  ax toggle "Window Switcher"; sleep 0.3; press Continue; press Back
  check "a switcher turned off stays off when coming back" off "$(ax switch "Window Switcher")"
  ax toggle "Window Switcher"; sleep 0.3
  press Continue; check "then the mouse" yes "$(await "$MOUSE")"
  check "  nothing is on" "off off off off" \
    "$(ax switch "Smooth Scrolling") $(ax switch "Scroll Reverser") $(ax switch "Side Buttons") $(ax switch Rewritely)"
  ax toggle "Scroll Reverser"; sleep 0.5; ax press Trackpad; sleep 0.3
  check "  a tool turned on is stored" 1 "$(value scrollReverserEnabled)"
  check "  and so is the device it is for" "0 1" "$(value scrollReverseMouse) $(value scrollReverseTrackpad)"

  stop_app; launch
  check "quit and opened again: the same page" yes "$(await "$MOUSE")"
  check "  with the same choice" "on off" "$(ax switch "Scroll Reverser") $(ax switch "Side Buttons")"
  press Continue; check "then Finder" yes "$(await "$FINDER")"
  press Continue; check "then the screen and the sound" yes "$(await "$SYSTEM")"
  press Continue; check "then the permission" yes "$(await "$ACCESS")"
  check "  for the tools that were chosen" yes "$(has "Window Switcher and Scroll Reverser need it")"
  check "  and macOS has asked for nothing so far" 0 "$(asked "$since")"
  if pgrep -x "System Settings" >/dev/null; then
    skipped "the page in System Settings" "System Settings is in use"
  else
    SETTINGS_OPENED=yes
    press "Open Settings" 4
    check "  it names the page that macOS opens" yes "$(has "$($PAGE title)")"
    check "  and macToolKit can be chosen there" yes "$($PAGE offers $NAME)"
    osascript -e 'tell application "System Settings" to quit'; sleep 1
  fi

  since=$(date '+%Y-%m-%d %H:%M:%S')
  press "Not now"
  check "Not now: the last page" yes "$(await "$END")"
  check "  says what still needs the permission" yes "$(has "start once you allow")"
  shot not-now
  press "Start using macToolKit" 2
  check "the setup is over" "1 unset 0" "$(value hasCompletedOnboarding) $(value onboardingStep) $("$AXUI" covers $NAME)"
  check "  and macOS did not ask either" 0 "$(asked "$since")"
  stop_app; launch 2
  check "the next launch opens no window" "yes 0" "$(alive) $("$AXUI" covers $NAME)"

  section "Nothing that needs the permission"
  fresh onboardingStep -string windows windowSwitcherEnabled -bool NO
  check "an earlier choice is not overruled" off "$(ax switch "Window Switcher")"
  press Continue; press Continue; press Continue; press Continue
  check "the permission page is left out" yes "$(await "$END")"
  press Back; check "  on the way back too" yes "$(await "$SYSTEM")"

  section "Closing the window"
  fresh onboardingStep -string windows
  ax toggle "Maximize Windows"; sleep 0.4; ax close; sleep 1
  check "it ends the setup and keeps what was chosen" "1 1 1" \
    "$(value hasCompletedOnboarding) $(value maximizeWindowsEnabled) $(value windowSwitcherEnabled)"
  check "  macToolKit goes on" yes "$(alive)"
  stop_app; launch 2
  check "  and the setup does not come back" "yes 0" "$(alive) $("$AXUI" covers $NAME)"
}

# paper: the color of the page. stage: the right half, the same in both.
brightness() { $HID pixel "$OUT/$1.png" $2 $3 | awk '{ s = $1 + $2 + $3; print (s > 600) ? "light" : (s < 150) ? "dark" : "slate" }'; }

looks() {
  section "Every page in dark, then in light"
  use_copy macToolKitLooks looks
  # As a replay, so that Settings is there to change the appearance in.
  fresh hasCompletedOnboarding -bool YES appearanceMode -string dark sideButtonsEnabled -bool YES \
    quitOnCloseEnabled -bool YES windowSwitcherEnabled -bool YES scrollReverserEnabled -bool YES \
    rewritelyEnabled -bool YES colorTemperatureEnabled -bool YES colorTempKelvin -float 6500 \
    audioPriorityEnabled -bool YES maximizeWindowsEnabled -bool YES smoothScrollingEnabled -bool YES
  open "$BUNDLE"; sleep 1.5
  settings press "Open Setup…"; sleep 3.4
  local pages=(welcome windows mouse finder system access done) page
  look() { # look <mode> <page>
    shot "$1-$2"
    local stage=slate; [[ $2 == welcome ]] && stage=$1
    check "$1: $2" "$1 $stage" "$(brightness "$1-$2" 0.02 0.94) $(brightness "$1-$2" 0.97 0.6)"
    [[ $2 == welcome ]] || check "  everything stays in its column" "" "$(ax astray || echo "no window")"
  }
  for page in $pages; do
    look dark $page
    case $page in
      welcome) press "Set up macToolKit" 1.8 ;;
      access) press "Not now" 1.8 ;;
      done) ;;
      *) press Continue 1.8 ;;
    esac
  done
  settings press Light; sleep 1
  for page in ${(Oa)pages}; do
    look light $page
    [[ $page == welcome ]] || press Back $([[ $page == windows ]] && echo 3 || echo 1.8)
  done
}

idle() {
  section "A page left open"
  use_copy macToolKitIdle idle
  fresh onboardingStep -string windows; sleep 26
  local before=$(ps -o cputime= -p $(pid)); sleep 4
  local after=$(ps -o cputime= -p $(pid))
  local used=$(awk -F: -v a="$before" -v b="$after" 'function s(t,  p) { split(t, p, ":"); return p[1] * 60 + p[2] } BEGIN { printf "%.2f", s(b) - s(a) }')
  echo "  - CPU time in 4 s at rest: $used s" >> "$REPORT"
  check "rests after it has shown its tools" yes "$(awk "BEGIN { print ($used <= 0.12) ? \"yes\" : \"$used s in 4 s\" }")"
}

# The setup is in front, so keys land in it.
in_front() { [[ $(await_front $DOMAIN) == $DOMAIN ]]; }

live() {
  use_debug
  # The day lasts all day long, so that warm light is the preview's.
  local day=(colorTempSunrise -int 0 colorTempSunset -int 1439)
  section "Color Temperature and Audio Priority"
  fresh onboardingStep -string system $day
  local neutral=$("$AXUI" warmth) sound=$("$AXUI" sound)
  ax toggle "Color Temperature"; sleep 1.2
  local warm=$("$AXUI" warmth)
  check "by day, the display shows what warm looks like" yes "$(awk "BEGIN { print ($warm < $neutral - 0.1) ? \"yes\" : \"$warm\" }")"
  sleep 3.2
  check "  and goes back, as it is day" $neutral "$("$AXUI" warmth)"
  check "  as it is set for the evening" auto "$(value colorTempMode)"
  ax slide 0; sleep 0.8
  local warmest=$("$AXUI" warmth)
  check "the slider is felt at once" yes "$(awk "BEGIN { print ($warmest < $warm) ? \"yes\" : \"$warmest\" }")"
  ax toggle "Color Temperature"; sleep 0.8
  check "turned off in the middle of it: neutral at once" $neutral "$("$AXUI" warmth)"
  ax toggle "Audio Priority"; sleep 1.5
  check "Audio Priority leaves the sound where it is" "$sound" "$("$AXUI" sound)"
  check "  and starts with a ranking" yes "$([[ $(value audioPriorityOutputs) != unset ]] && echo yes || echo no)"
  shot live-system

  section "Trying the switcher"
  mkdir -p "$WORK/Notes.app/Contents/MacOS"
  swiftc -O "$ROOT/Scripts/e2e/testwindow.swift" -o "$WORK/Notes.app/Contents/MacOS/SetupOther" 2>/dev/null
  plutil -create xml1 "$WORK/Notes.app/Contents/Info.plist"
  for pair in CFBundleIdentifier=$OTHER CFBundleExecutable=SetupOther CFBundleName=SetupOther CFBundlePackageType=APPL; do
    plutil -insert ${pair%%=*} -string ${pair#*=} "$WORK/Notes.app/Contents/Info.plist"
  done
  open "$WORK/Notes.app"; sleep 1.5; OTHER_PID=$(pgrep -x SetupOther)
  # With "Show in Dock" off, which leaves an app out of the switcher.
  # A chord of its own, next to one the release build may have.
  local slot='[{"id":"6B1D0C9E-0000-4000-8000-000000000001","key":"backtick","holdModifier":"control","style":"thumbnails","activeSpaceOnly":false,"currentScreenOnly":false,"sameAppOnly":false}]'
  local words='[{"id":"6B1D0C9E-0000-4000-8000-000000000002","word":";;zap","prompt":"Fix all spelling, typo and grammar mistakes in the following text. Output only the corrected text.\n\n{{text}}"}]'
  fresh onboardingStep -string trySwitcher showInDock -bool NO windowSwitcherEnabled -bool YES \
    switcherShortcuts -data $(printf %s $slot | xxd -p | tr -d '\n') rewritelyEnabled -bool YES \
    rewriteTriggers -data $(printf %s $words | xxd -p | tr -d '\n')
  check "the page names the shortcut as it is set" yes "$(await 'Hold ⌃ and press `')"
  check "it opened in front of the app in use" $DOMAIN "$(await_front $DOMAIN)"
  sleep 0.8
  if in_front; then
    $HID flags ctrl; $HID key 50 ctrl; sleep 0.6
    check "open: it says how to go on" yes "$(has "Let go of ⌃ to switch")"
    shot live-switcher-open
    $HID key 53 ctrl; $HID flags; sleep 1.4
    check "cancelled: it says so" yes "$(has "That stayed on this window")"
    in_front && $HID key 50 ctrl
    check "let go: the other window is in front" $OTHER "$(await_front $OTHER)"
    check "  the page has noticed" yes "$(await "Now come back the same way")"
    shot live-switcher-away; sleep 0.8
    [[ $(front) == $OTHER ]] && $HID key 50 ctrl
    check "and back again" $DOMAIN "$(await_front $DOMAIN)"
    check "  the page has noticed" yes "$(await "There and back again")"
    shot live-switcher-done
  else
    check "the setup is still in front" $DOMAIN "$(front)"
  fi

  section "Trying Rewritely"
  press Continue 1.2
  check "the page names the trigger as it is set" yes "$(await "Type ;;zap at the end")"
  local draft=$(ax value)
  if in_front; then
    $HID keys 41:d 41:u 41:d 41:u 6:d 6:u 0:d 0:u 35:d 35:u > /dev/null
    check "typed: the text is corrected in place" yes "$(await "Fixed, right where it was" 45)"
    local fixed=$(ax value)
    echo "  - \"$draft\" became \"$fixed\"" >> "$REPORT"
    check "  the trigger is gone and the words are right" yes "$([[ $fixed != *zap* && $fixed == *the*Friday* ]] && echo yes || echo "$fixed")"
    sleep 1; shot live-rewritely
  else
    check "the setup is in front" $DOMAIN "$(front)"
  fi

  section "The end"
  press Continue 1.5; shot live-done
  press "Start using macToolKit" 0.35
  screencapture -x -o -l "$("$AXUI" coverid "$NAME")" "$OUT/live-flight.png"; echo "  - ![flight](live-flight.png)" >> "$REPORT"
  sleep 1.6
  check "macToolKit goes on without a window in the way" "yes 0" "$(alive) $("$AXUI" covers "$NAME")"
  check "  and its tools keep running" yes "$(switches_apps)"
}
OTHER=com.sunilaleti.e2e.setup-other
# The switcher works: the chord moves the front from one app to another.
switches_apps() {
  osascript -e 'tell application "Finder" to activate'; sleep 0.6
  osascript -e "tell application id \"$OTHER\" to activate"; sleep 1.4
  [[ $(front) == $OTHER ]] || { echo "$(front) is in front"; return; }
  $HID key 50 ctrl; sleep 0.8
  [[ $(front) != $OTHER ]] && echo yes || echo no
}

replay() {
  use_debug
  section "Opened again from Settings"
  fresh hasCompletedOnboarding -bool YES showInDock -bool NO windowSwitcherEnabled -bool NO \
    sideButtonsEnabled -bool YES colorTemperatureEnabled -bool YES colorTempMode -string manual colorTempKelvin -float 5000
  local warm=$("$AXUI" warmth)
  tools() { defaults read $DOMAIN | grep -E 'Enabled|colorTemp|hasCompleted|onboardingStep|showInDock'; }
  local before=$(tools)
  open "$BUNDLE"; sleep 1.5; settings press "Open Setup…"
  check "the setup starts at its first page" yes "$(await "Eleven small tools")"
  press "Set up macToolKit"
  check "a switcher that is off is not turned on" off "$(ax switch "Window Switcher")"
  press Continue; check "what is on is shown as on" "off on" "$(ax switch "Smooth Scrolling") $(ax switch "Side Buttons")"
  check "  and keeps running" $warm "$("$AXUI" warmth)"
  press Continue; press Continue; press Continue
  check "no permission page, as it is given" yes "$(await "$END")"
  ax close; sleep 1
  check "closing it changes nothing" "$before" "$(tools)"
  check "  macToolKit goes on" "yes $warm" "$(alive) $("$AXUI" warmth)"
  check "  Settings is still open" yes "$(settings texts | grep -qx General && echo yes || echo no)"
}

for part in $PARTS; do ${part//-/_}; stop_app; done

echo; echo "$FAILURES failed checks. Report: $REPORT"
printf '\n%s failed checks.\n' $FAILURES >> "$REPORT"
exit $FAILURES
