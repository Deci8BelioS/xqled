#!/bin/sh
# Fake sysfs and monotonic clock; never write physical LEDs.
set -eu
HERE=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
sed '/^\. \/lib\/functions.sh$/d; /^main "\$@"$/d' "$HERE/package/xqled/files/xqled-monitor" > "$TMP/functions.sh"
. "$TMP/functions.sh"
SYS="$TMP/leds"
for led in amber:net blue:net; do
 mkdir -p "$SYS/$led"
 printf '[timer] none\n' > "$SYS/$led/trigger"
 printf '0\n' > "$SYS/$led/brightness"
 printf '1\n' > "$SYS/$led/max_brightness"
done
count=0
assert() { [ "$1" = "$2" ] || { printf 'FAIL: %s (%s != %s)\n' "$3" "$1" "$2" >&2; exit 1; }; count=$((count+1)); printf 'PASS: %s\n' "$3"; }
monotonic_cs() { printf '%s\n' "$clock"; }
levels() { printf '%s %s' "$(cat "$SYS/blue:net/brightness")" "$(cat "$SYS/amber:net/brightness")"; }
blink_start_cs=''; clock=10000; render_purple_blink
assert "$(levels)" '1 1' 'Both LEDs on at shared start'
assert "$(cat "$SYS/blue:net/trigger") $(cat "$SYS/amber:net/trigger")" 'none none' 'Independent timers disabled'
assert "$blink_delay" 0.30 'Initial half-period 300 ms'
clock=10029; render_purple_blink; assert "$(levels)" '1 1' 'Both remain on before edge'; assert "$blink_delay" 0.01 'Next edge in 10 ms'
clock=10030; render_purple_blink; assert "$(levels)" '0 0' 'Both off at first edge'
clock=10060; render_purple_blink; assert "$(levels)" '1 1' 'Both on at second edge'
clock=10137; render_purple_blink; assert "$(levels)" '1 1' 'Delayed wake catches up to common phase'; assert "$blink_delay" 0.13 'No accumulated phase drift'
printf '0\n' > "$SYS/amber:net/brightness"; render_purple_blink; assert "$(levels)" '1 1' 'Repairs one LED overwritten externally'
clock=10150; render_purple_blink; assert "$(levels)" '0 0' 'Both off at next absolute edge'
blink_start_cs=''; clock=10151; render_purple_blink; assert "$(levels)" '1 1' 'New test resets shared phase'
printf '%s purple blink checks passed\n' "$count"
