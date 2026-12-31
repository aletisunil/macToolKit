#!/bin/zsh
# End-to-end test for the key guard in hid.swift: a synthetic key must never
# land in the Claude app, where Escape stops the command that is running. Real
# key events are posted, and a listener reads back which app each one was
# routed to. Writes a Markdown report with one PASS/FAIL line per check.
#
#   Scripts/e2e/hid-guard.sh [output-dir]
#
# Needs a shell with Accessibility access (`hid trust`), the Claude app, and
# macToolKit running. Takes about 25 seconds, moves the pointer, and puts the
# front app back. The keys are F20 (does nothing) and Down arrow, never Escape
# or Return, so a broken guard cannot stop the session that runs this.
#
# The ways it could fail, each covered below:
#  1. a key reaches Claude, or the refusal is silent (exit 0, no message)
#  2. keys for macToolKit's own open menu are refused, as Claude stays the
#     front app while that menu is open
#  3. a refusal leaves a modifier or a key held down
#  4. Claude comes to the front in the middle of a `hid keys` sequence
#  5. a modified key leaks its modifier, or releases one the caller holds
#  6. --force does not work, or keys to other apps are refused
#
# Exits with the number of failed checks.

set -u
ROOT=${0:A:h:h:h}
CLAUDE=com.anthropic.claudefordesktop
WORK=$(mktemp -d "${TMPDIR:-/tmp}/mactoolkit-hidguard.XXXXXX"); WORK=${WORK:A}
OUT=${1:-$WORK}; mkdir -p "$OUT"; OUT=${OUT:A}
REPORT=$OUT/report.md
HID=$WORK/hid
FAILURES=0

swiftc -O "$ROOT/Scripts/e2e/hid.swift" -o "$HID" || exit 100
[[ $($HID trust) == trusted ]] || { echo "This shell needs Accessibility access to post events."; exit 100; }
[[ -n $(osascript -e "id of application id \"$CLAUDE\"" 2>/dev/null) ]] || { echo "The Claude app is not installed."; exit 100; }
PROCESS=
for name in "macToolKit Debug" macToolKit; do pgrep -x "$name" >/dev/null && { PROCESS=$name; break; }; done
[[ -n $PROCESS ]] || { echo "Start macToolKit first."; exit 100; }

# MARK: Helpers

{
  echo "# hid key guard - E2E report"; echo
  echo "- Started: $(date '+%Y-%m-%d %H:%M:%S')"
  echo "- Commit: $(git -C "$ROOT" rev-parse --short HEAD)$(git -C "$ROOT" diff --quiet || echo ' (uncommitted changes)')"
  echo "- Menu under test: $PROCESS"
} > "$REPORT"
section() { echo; echo "== $1"; printf '\n## %s\n\n' "$1" >> "$REPORT"; }
check() { # check <what> <expected> <got>
  if [[ $2 == "$3" ]]; then
    echo "PASS  $1"; echo "- PASS - $1 (\`$3\`)" >> "$REPORT"
  else
    FAILURES=$((FAILURES + 1))
    echo "FAIL  $1 (expected '$2', got '$3')"
    echo "- **FAIL** - $1 (expected \`$2\`, got \`$3\`)" >> "$REPORT"
  fi
}

activate() {
  osascript -e "tell application id \"$1\" to activate"
  for _ in {1..20}; do [[ $($HID front) == $1 ]] && return; sleep 0.1; done
  echo "$1 did not come to the front."; exit 100
}
# listen <ms> <command...>: runs it, and leaves what it printed in SAID, its
# exit code in CODE, and the keys that arrived, with their app, in GOT.
listen() {
  local ms=$1; shift
  $HID listen $ms > "$WORK/got" & local pid=$!
  sleep 0.4
  SAID=$("$@" 2>&1); CODE=$?
  wait $pid
  GOT=$(paste -sd, "$WORK/got")
}
menu_open() { [[ $($HID menu "$PROCESS") != closed ]]; }

FRONT_BEFORE=$($HID front)
read PX PY <<< "$($HID pointer)"
cleanup() {
  $HID flags
  menu_open && { $HID click $SX $SY; sleep 0.4; }
  $HID move $PX $PY
  [[ $FRONT_BEFORE != - ]] && osascript -e "tell application id \"$FRONT_BEFORE\" to activate" 2>/dev/null
}
read SX SY <<< "$($HID statusitem "$PROCESS")"
trap cleanup EXIT
$HID flags

# MARK: Scenarios

section "Claude in front"
activate $CLAUDE
listen 900 $HID key 90
check "a key is not sent" "" "$GOT"
check "and the command fails" 2 $CODE
check "and says why" yes "$([[ $SAID == *"not sent: the Claude app is in front"* ]] && echo yes || echo "no ($SAID)")"
$HID flags cmd
check "Cmd is held before the next refusal" cmd "$($HID modifiers)"
listen 900 $HID key 90 cmd
check "a refused key is not sent" "" "$GOT"
check "and leaves no modifier held" - "$($HID modifiers)"
listen 1500 $HID keys 90:d 90:u
check "a key sequence is not sent" "" "$GOT"
check "and fails too" 2 $CODE
listen 900 $HID key 90 --force
check "--force sends the key" "90d $CLAUDE,90u $CLAUDE" "$GOT"

section "macToolKit's menu open while Claude is in front"
$HID click $SX $SY; sleep 0.8
check "the menu is open" yes "$(menu_open && echo yes || echo no)"
check "Claude is still the front app" $CLAUDE "$($HID front)"
$HID key 125; CODE=$?; sleep 0.3
check "Down arrow is sent" 0 $CODE
check "and highlights a menu row" 1 "$($HID menuitems "$PROCESS" | grep -c '^\*')"
$HID click $SX $SY; sleep 0.6
check "the menu is closed again" no "$(menu_open && echo yes || echo no)"
listen 900 $HID key 125
check "the same key is refused now" "2 " "$CODE $GOT"

section "Another app in front"
activate com.apple.finder
listen 900 $HID key 90
check "a key goes to that app" "90d com.apple.finder,90u com.apple.finder" "$GOT"
$HID key 90 opt shift
check "a modified key leaves no modifier held" - "$($HID modifiers)"
$HID flags cmd; $HID key 90 cmd shift
check "a modifier the caller holds stays held" cmd "$($HID modifiers)"
$HID flags
check "until the caller releases it" - "$($HID modifiers)"
$HID keys 90+cmd:d 90+cmd:u >/dev/null
check "a key sequence leaves no modifier held" - "$($HID modifiers)"

section "Claude comes to the front in the middle of a sequence"
# F20 stays down around each F13, so the refusal can find a key held.
STEPS=(); for _ in {1..80}; do STEPS+=(90:d 105:d 105:u 90:u); done
($HID listen 5000 > "$WORK/got") & LISTENER=$!
sleep 0.4
$HID keys $STEPS > /dev/null 2>&1 & KEYS=$!
sleep 2; osascript -e "tell application id \"$CLAUDE\" to activate"
wait $KEYS; CODE=$?; wait $LISTENER
check "the sequence stops" 2 $CODE
check "after some keys went to Finder" yes "$(grep -q 'd com.apple.finder' "$WORK/got" && echo yes || echo no)"
check "no key press reached Claude" 0 "$(grep -c "d $CLAUDE" "$WORK/got")"
check "and every key that went down came up" "$(grep -cE '^[0-9]+d' "$WORK/got")" "$(grep -cE '^[0-9]+u' "$WORK/got")"

echo; echo "$FAILURES failed checks. Report: $REPORT"
printf '\n%s failed checks.\n' $FAILURES >> "$REPORT"
exit $FAILURES
