#!/bin/sh
# Test the temporary override state machine; no real sysfs writes.
set -eu
HERE=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
sed '/^\. \/lib\/functions.sh$/d; /^main "\$@"$/d' "$HERE/package/xqled/files/xqled-monitor" > "$TMP/functions.sh"
. "$TMP/functions.sh"
RUN="$TMP/run"; mkdir "$RUN"
count=0
assert() { [ "$1" = "$2" ] || { printf 'FAIL: %s (%s != %s)\n' "$3" "$1" "$2" >&2; exit 1; }; count=$((count+1)); printf 'PASS: %s\n' "$3"; }
monotonic() { echo "$clock"; }
uci() { echo "$globaloff"; }
set_led() { printf '%s %s\n' "$1" "$2" >> "$TMP/leds"; }
log() { :; }
render_purple_blink() { set_led amber:net blink; set_led blue:net blink; }
request() { printf '%s %s\n' "$1" "$2" > "$RUN/test.request"; }
active() { : > "$TMP/leds"; test_tick || { echo 'Expected active test' >&2; exit 1; }; }
inactive() { : > "$TMP/leds"; if test_tick; then echo 'Expected no active test' >&2; exit 1; fi; }
colors() { assert "$(cat "$TMP/leds")" "$(printf 'amber:net %s\nblue:net %s' "$1" "$2")" "$3"; }
state=online; ready4=1; ready6=1; blue=1; globaloff=0; test_mode=''; test_deadline=0; test_remaining=0; clock=100
for spec in 'blue off on' 'yellow on off' 'purple on on' 'yellow_blink blink off' 'purple_blink blink blink' 'off off off'; do
    set -- $spec; request "$1" "$clock"; active; colors "$2" "$3" "Test $1"; assert "$test_remaining" 10 "Duration $1";
done
assert "$state" online 'Network state unaffected by testing'
clock=109; active; assert "$test_remaining" 1 'One second remaining'
clock=110; inactive; colors off on 'Expiry restores online immediately'; assert "$test_mode" '' 'Override cleared on expiry'
request purple 110; active; request auto 110; inactive; colors off on 'Manual cancellation restores automatic'; assert "$test_remaining" 0 'Cancellation clears countdown'
request yellow 110; active; globaloff=1; clock=111; inactive; colors off off 'Global LEDs-off cancels test'; assert "$test_mode" '' 'Global disable clears override'
request blue 111; inactive; assert "$test_mode" '' 'Global disable blocks new tests'
globaloff=0; clock=145; request yellow 110; inactive; assert "$test_mode" '' 'Stale request ignored'
request nonsense 145; inactive; assert "$test_mode" '' 'Invalid mode ignored'
request blue 146; inactive; assert "$test_mode" '' 'Future timestamp ignored'
request yellow 145; active; clock=148; request purple 148; active; colors on on 'New color replaces previous test'; assert "$test_remaining" 10 'New color refreshes bounded duration'
request auto 148; inactive; state=no_internet; request blue 148; active; clock=158; inactive; colors on on 'Restores underlying purple when offline'
assert "$(cat "$RUN/status.json")" '{"state":"no_internet","ipv4":1,"ipv6":1,"test_mode":"","test_remaining":0,"led_mode":"purple"}' 'Status reports actual underlying state and cleared test'
printf '%s tester checks passed\n' "$count"
