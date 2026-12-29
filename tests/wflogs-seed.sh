#!/bin/sh
# Checks that quant-wflogs-seed refreshes the rule files of the copy, and nothing else.
set -u
SEED="${1:-.docker/quant/scripts/quant-wflogs-seed}"
T=$(mktemp -d); L="$T/local"; B="$T/copy"; FAILS=0
trap 'kill "$PID"; wait "$PID" 2>/dev/null; rm -rf "$T"' EXIT
is() { if [ "$2" = "$3" ]; then echo "PASS: $1"; else echo "FAIL: $1 (expected '$3', got '$2')"; FAILS=$((FAILS + 1)); fi; }

mkdir -p "$L" "$B"
echo new > "$L/rules.php"; echo new > "$L/config-livewaf.php"; echo new > "$L/attack-data.php"; : > "$L/ips.php"
echo old > "$B/rules.php"; echo old > "$B/attack-data.php"; echo old > "$B/ips.php"
QUANT_WF_SEED_DELAY=0 QUANT_WF_SEED_INTERVAL=1 bash "$SEED" "$L" "$B" & PID=$!
sleep 1
is "old rules are replaced" "$(cat "$B/rules.php")" new
is "a missing file is added" "$(cat "$B/config-livewaf.php")" new
is "the attack log is not copied" "$(cat "$B/attack-data.php")" old
is "an empty file does not replace a good one" "$(cat "$B/ips.php")" old
is "no part files stay behind" "$(find "$B" -name '*.new' | wc -l | tr -d ' ')" 0
echo newer > "$L/rules.php"; sleep 3
is "a later change is copied too" "$(cat "$B/rules.php")" newer
[ "$FAILS" -eq 0 ] || exit 1
