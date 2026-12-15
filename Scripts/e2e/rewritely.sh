#!/bin/zsh
# End-to-end test for Rewritely: real key presses into a real text view, read
# back from the file the test editor (textfield.swift) writes on every change.
#
#   Scripts/e2e/rewritely.sh [output-dir] [app]
#
# app defaults to the newest Debug build in build/dd or DerivedData. Needs a
# shell with Accessibility access (`hid trust`), Apple Intelligence available,
# and the Mac left alone for about two minutes: the keys go to the frontmost
# app. Every key is sent only after the test editor is confirmed frontmost.
# The Debug app's defaults and the clipboard are backed up and restored, and a
# running release macToolKit is quit for the run and relaunched after.
#
# Ways Rewritely could fail, each covered below:
#  1. fires on a trigger the field doesn't hold - the typing buffer missed an
#     edit (⌥⌫ deletes a word but removed one character from the buffer), and
#     the clipboard path then deleted and rewrote the user's text
#  2. no longer fires on a normal trigger (the tap moved off the main thread,
#     where key events must still carry their characters)
#  3. a trigger typed in the middle of the text loses the text after the caret
#  4. after ⌥⌫ the buffer is lost for good: retyping the trigger does nothing
#  5. a field that hides its text from Accessibility no longer gets the
#     clipboard path
#  6. the clipboard is not given back after a rewrite
#  7. with ";;fix" and "x;;fix" both saved, typing "x;;fix" runs ";;fix"
#  8. the app crashes
#
# The model's answers vary, so the prompts ask for checkable output
# (uppercase, one fixed word) and the checks look only at what they control.
#
# Writes <output-dir>/report.md (one PASS/FAIL line per check, with the field
# text before and after) plus a screenshot of the editor per scenario, and
# exits with the number of failed checks.

set -u
ROOT=${0:A:h:h:h}
OUT=${1:-${TMPDIR%/}/mactoolkit-rewritely-$(date +%Y%m%d-%H%M%S)}
mkdir -p "$OUT/work"
OUT=${OUT:A}
WORK=$OUT/work
REPORT=$OUT/report.md
DOMAIN=com.sunilaleti.mactoolkit.debug
FIELD_ID=com.sunilaleti.e2e.textfield
TEXT=$WORK/field.txt
STARTED=$(date '+%Y-%m-%d %H:%M:%S')
FAILURES=0

APP=${2:-$(ls -td "$ROOT"/build/dd/Build/Products/Debug/"macToolKit Debug.app" \
  ~/Library/Developer/Xcode/DerivedData/macToolKit-*/Build/Products/Debug/"macToolKit Debug.app" 2>/dev/null | head -1)}
[[ -d $APP ]] || { echo "No Debug build found - build the macToolKit scheme in Debug first."; exit 100; }

HID=$WORK/hid
swiftc -O "$ROOT/Scripts/e2e/hid.swift" -o "$HID" 2>/dev/null || exit 100
[[ $($HID trust) == trusted ]] || { echo "This shell needs Accessibility access to post events."; exit 100; }

mkdir -p "$WORK/TextField.app/Contents/MacOS"
swiftc -O "$ROOT/Scripts/e2e/textfield.swift" -o "$WORK/TextField.app/Contents/MacOS/TextField" \
  2>/dev/null || exit 100
cat > "$WORK/TextField.app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>$FIELD_ID</string>
<key>CFBundleExecutable</key><string>TextField</string>
<key>CFBundleName</key><string>TextField</string>
<key>CFBundlePackageType</key><string>APPL</string>
</dict></plist>
PLIST

{
  echo "# macToolKit Rewritely - E2E report"
  echo
  echo "- Started: $STARTED"
  echo "- Build: \`$APP\`"
  echo "- Commit: $(git -C "$ROOT" rev-parse --short HEAD)$(git -C "$ROOT" diff --quiet || echo ' (uncommitted changes)')"
  echo
} > "$REPORT"

section() { echo; echo "== $1"; printf '\n## %s\n\n' "$1" >> "$REPORT"; }

# check <name> <expected> <actual>
check() {
  if [[ $2 == "$3" ]]; then
    echo "PASS  $1"; echo "- PASS - $1" >> "$REPORT"
  else
    FAILURES=$((FAILURES + 1))
    echo "FAIL  $1 (expected '$2', got '$3')"
    echo "- **FAIL** - $1 (expected \`$2\`, got \`$3\`)" >> "$REPORT"
  fi
}
note() { echo "  $1"; echo "- $1" >> "$REPORT"; }

alive() { pgrep -f "macToolKit Debug.app/Contents/MacOS" >/dev/null && echo yes || echo no; }
field() { cat "$TEXT" 2>/dev/null; }

# MARK: Keys

typeset -A KC=(a 0 s 1 d 2 f 3 h 4 g 5 z 6 x 7 c 8 v 9 b 11 q 12 w 13 e 14 r 15
  y 16 t 17 o 31 u 32 i 34 p 35 l 37 j 38 k 40 n 45 m 46 ';' 41 '.' 47 ' ' 49)

# Keys go to whatever app is in front; under the Claude app a stray key can
# land in its message box. So every key first checks the editor is in front.
in_front() { [[ $($HID front) == $FIELD_ID ]]; }
key() {
  in_front || { echo "  editor lost focus - key not sent"; return 1; }
  $HID key "$@"
  sleep 0.03
}
type_text() {
  local text=$1 i ch
  for (( i=1; i<=${#text}; i++ )); do
    ch=${text[i]}
    [[ -n ${KC[$ch]-} ]] || { echo "no keycode for '$ch'"; return 1; }
    key ${KC[$ch]} || return 1
  done
  sleep 0.2
}
# ⌥⌫ the way a keyboard sends it: the ⌥ press, the key, the ⌥ release.
# Without the release the system keeps ⌥ down and the next key types "≈".
option_delete() {
  in_front || return 1
  $HID flags opt; sleep 0.05
  $HID key 51 opt; sleep 0.05
  $HID flags; sleep 0.2
}

# MARK: Editor

# open_field [--opaque]: a fresh editor, empty, in front.
open_field() {
  pkill -f "$WORK/TextField.app" 2>/dev/null; sleep 0.5
  rm -f "$TEXT"
  open -n "$WORK/TextField.app" --args --out "$TEXT" "$@"
  for _ in {1..30}; do [[ -f $TEXT ]] && break; sleep 0.1; done
  # A background launch doesn't take focus by itself.
  osascript -e 'tell application "System Events" to set frontmost of process "TextField" to true'
  for _ in {1..20}; do in_front && break; sleep 0.1; done
  sleep 0.3
  in_front
}

# settle <seconds>: wait until the field stops changing, at most <seconds>.
# A rewrite takes a few seconds; the field holds still while the model runs.
settle() {
  local last="" now stable=0
  for _ in $(seq 1 $(( $1 * 4 ))); do
    sleep 0.25
    now=$(field)
    if [[ $now == "$last" ]]; then
      stable=$((stable + 1)); (( stable >= 12 )) && return
    else
      stable=0; last=$now
    fi
  done
}

# wait_change <seconds>: wait for the field to leave its current text, then
# for it to settle.
wait_change() {
  local before=$(field)
  for _ in $(seq 1 $(( $1 * 4 ))); do
    sleep 0.25
    [[ $(field) != "$before" ]] && break
  done
  settle 6
}

shot() {
  local f=($($HID frame $FIELD_ID 2>/dev/null))
  [[ ${#f} == 4 ]] && screencapture -x -R${f[1]},${f[2]},${f[3]},${f[4]} "$OUT/$1.png"
}

# MARK: Setup

RELEASE_WAS_RUNNING=$(pgrep -f "/Applications/macToolKit.app/Contents/MacOS" >/dev/null && echo yes || echo no)
[[ $RELEASE_WAS_RUNNING == yes ]] && { osascript -e 'tell application "macToolKit" to quit'; sleep 1.5; }
pkill -f "macToolKit Debug.app/Contents/MacOS" 2>/dev/null; sleep 0.5
defaults export $DOMAIN "$WORK/defaults-backup.plist" 2>/dev/null || true
CLIPBOARD_BEFORE=$(pbpaste)

cleanup() {
  pkill -f "$WORK/TextField.app" 2>/dev/null
  pkill -f "macToolKit Debug.app/Contents/MacOS" 2>/dev/null; sleep 0.5
  defaults delete $DOMAIN 2>/dev/null
  [[ -f $WORK/defaults-backup.plist ]] && defaults import $DOMAIN "$WORK/defaults-backup.plist"
  printf '%s' "$CLIPBOARD_BEFORE" | pbcopy
  [[ $RELEASE_WAS_RUNNING == yes ]] && open -g /Applications/macToolKit.app
}
trap cleanup EXIT

# Rewritely alone, with triggers whose output can be checked.
defaults delete $DOMAIN 2>/dev/null
defaults write $DOMAIN hasCompletedOnboarding -bool true
defaults write $DOMAIN rewritelyEnabled -bool true
TRIGGERS=$(python3 - <<'PY'
import json, uuid
triggers = [
    (";;fix", "Fix all spelling, typo and grammar mistakes in the following text. Output only the corrected text.\n\n{{text}}"),
    ("x;;fix", "Reply with the single word ZEBRA and nothing else."),
    (";;up", "Repeat the following text in uppercase letters. Output only that text, with no other words and no punctuation added.\n\n{{text}}"),
]
data = json.dumps([{"id": str(uuid.uuid4()).upper(), "word": w, "prompt": p} for w, p in triggers])
print(data.encode().hex())
PY
)
defaults write $DOMAIN rewriteTriggers -data "$TRIGGERS"
open -g "$APP"; sleep 3
check "app running" yes "$(alive)"

# MARK: Scenarios

section "1. A trigger the field doesn't hold does nothing"
# The field ends "a;;ix", but a buffer that removed one character for ⌥⌫
# ends ";;fix".
if open_field; then
  type_text "keep this text. a;;fi"
  option_delete
  type_text "ix"
  note "typed: \`$(field)\`"
  settle 8
  note "after: \`$(field)\`"
  check "field untouched" "keep this text. a;;ix" "$(field)"
else
  check "editor in front" yes no
fi
shot 1-desync

section "2-4. After ⌥⌫ a retyped trigger still fires, mid-text, tail kept"
if open_field; then
  type_text "alpha tw"
  option_delete
  type_text "beta gamma"
  # Caret back before " gamma": the arrows also empty the buffer.
  for _ in {1..6}; do key 123 || break; done
  sleep 0.2
  printf 'CLIP-SENTINEL' | pbcopy
  type_text ";;up"
  note "typed: \`$(field)\`"
  wait_change 25
  note "after: \`$(field)\`"
  result=$(field)
  check "trigger gone" "" "$(grep -o ';;up' <<< "$result")"
  check "text after the caret kept" " gamma" "${result: -6}"
  check "text before the caret rewritten" "ALPHA BETA" "${result%% gamma}"
  sleep 1
  check "clipboard given back" "CLIP-SENTINEL" "$(pbpaste)"
else
  check "editor in front" yes no
fi
shot 2-midtext

section "5-6. A field hiding its text from Accessibility: clipboard path"
if open_field --opaque; then
  printf 'CLIP-SENTINEL' | pbcopy
  type_text "quiet words;;up"
  note "typed: \`$(field)\`"
  wait_change 25
  note "after: \`$(field)\`"
  check "rewritten" "QUIET WORDS" "$(field | tr -d '.')"
  sleep 1
  check "clipboard given back" "CLIP-SENTINEL" "$(pbpaste)"
else
  check "editor in front" yes no
fi
shot 5-opaque

section "7. The longest matching trigger runs"
if open_field; then
  type_text "hello x;;fix"
  note "typed: \`$(field)\`"
  wait_change 25
  note "after: \`$(field)\`"
  check "x;;fix ran, not ;;fix" "ZEBRA" "$(field | tr -d '. ')"
else
  check "editor in front" yes no
fi
shot 7-longest

section "8. End"
check "app alive" yes "$(alive)"

{
  echo
  echo "Result: $FAILURES failed check(s)."
} >> "$REPORT"

echo; echo "Report: $REPORT"; echo "$FAILURES failed check(s)."
exit $FAILURES
