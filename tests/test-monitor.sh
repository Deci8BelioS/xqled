#!/bin/sh
# Test pure monitor decisions with fake netifd and ICMP; no root or hardware.
set -eu
HERE=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
sed '/^\. \/lib\/functions.sh$/d; /^main "\$@"$/d' "$HERE/package/xqled/files/xqled-monitor" > "$TMP/functions.sh"
. "$TMP/functions.sh"
count=0
assert() { [ "$1" = "$2" ] || { printf 'FAIL: %s (%s != %s)\n' "$3" "$1" "$2" >&2; exit 1; }; count=$((count+1)); printf 'PASS: %s\n' "$3"; }
probe() { printf '%s %s %s\n' "$1" "$2" "$3" >> "$TMP/probes"; [ "$3" = "$answer" ]; }
query_links() { ready4=$test4; ready6=$test6; up4=$testup4; up6=$testup6; pending4=$testpending4; pending6=false; dev4=pppoe-wan; dev6=wan; }
wan=wan; wan6=wan6; ipv6=1; timeout=2; failures=1; previous=down; misses=0; event=''; answer=none
systarget() { test4=$1; test6=$2; testup4=$3; testup6=$4; testpending4=$5; }
target4a=1.1.1.1; target4b=8.8.8.8; target6a=2606:4700:4700::1111; target6b=2001:4860:4860::8888
systarget 0 0 false false false; check_state; assert "$state" down 'WAN down'
systarget 0 0 false false true; check_state; assert "$state" discovery 'WAN pending'
systarget 0 0 false false false; event=ifup-failed; check_state; assert "$state" discovery 'Failed WAN connection'
systarget 1 0 true false false; answer=$target4b; check_state; assert "$state" online 'IPv4 fallback works'; assert "$event" '' 'Clear old WAN failure after address available'
assert "$(tail -n1 "$TMP/probes")" '-4 pppoe-wan 8.8.8.8' 'IPv4 probe bound to PPPoE L3 device'
systarget 0 1 false true false; answer=$target6a; check_state; assert "$state" online 'IPv6 only'
assert "$(tail -n1 "$TMP/probes")" '-6 wan 2606:4700:4700::1111' 'IPv6 probe bound to L3 device'
systarget 1 1 true true false; answer=$target6b; check_state; assert "$state" online 'IPv6 fallback when IPv4 fails'
answer=none; check_state; assert "$state" no_internet 'All probes fail'
previous=online; misses=0; failures=2; check_state; assert "$state" online 'Failure threshold delays purple'; check_state; assert "$state" no_internet 'Failure threshold reached'
answer=$target4a; check_state; assert "$state" online 'Recovery resets failure counter'; assert "$misses" 0 'Counter reset'
valid4 1.1.1.1; assert "$(number 15 5 300 60)" 15 'Valid interval'; assert "$(number 9999 5 300 60)" 60 'Reject oversized interval'
if valid4 '1.1.1.999'; then exit 1; fi
if valid4 '--help'; then exit 1; fi
for bad in 1.2.3 1.2.3.4. .1.2.3.4 1..2.3 01.2.3.4 1.2.3.4.5 1.2.3.1000; do if valid4 "$bad"; then echo "accepted $bad" >&2; exit 1; fi; done
valid4 0.0.0.0; valid4 255.255.255.255
if valid6 '2001::1; reboot'; then exit 1; fi
if valid_if '-bad'; then exit 1; fi
assert 'ok' 'ok' 'Reject unsafe input'
# Verify colors with a fake LED writer and global setting.
set_led() { printf '%s %s\n' "$1" "$2" >> "$TMP/leds"; }
uci() { printf '%s\n' "$globaloff"; }
colors() { : > "$TMP/leds"; read_global_off; render_state; assert "$(cat "$TMP/leds")" "$(printf 'amber:net %s\nblue:net %s' "$1" "$2")" "$3"; }
blue=1; globaloff=0; state=online; colors off on 'Online is blue'
state=no_internet; colors on on 'No Internet is purple'
state=discovery; colors blink off 'Discovery blinks amber'
state=connecting; colors on off 'Connection startup is amber'
state=down; colors off off 'Down is dark'
state=online; blue=0; colors off off 'Blue online disabled'
state=no_internet; colors on on 'Blue switch preserves purple'
globaloff=1; colors off off 'Global LEDs off overrides purple'
globaloff=0; read_global_off; blue=1; state=online; render_state; assert "$led_mode" blue 'Report blue mode'
state=no_internet; render_state; assert "$led_mode" purple 'Report purple mode'
state=discovery; render_state; assert "$led_mode" yellow_blink 'Report blinking amber mode'
state=connecting; render_state; assert "$led_mode" yellow 'Report amber mode'
state=down; render_state; assert "$led_mode" off 'Report dark mode'
state=online; blue=0; render_state; assert "$led_mode" off 'Report dark when blue disabled'
blue=1; globaloff=1; read_global_off; render_state; assert "$led_mode" off 'Report dark when global LEDs off'
printf '%s checks passed\n' "$count"
