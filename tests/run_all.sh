#!/bin/sh
# Runs every offline test of the addon against the mock client (Lua 5.1).
# Usage: sh tests/run_all.sh        Exit code 0 = everything passed.
T="$(cd "$(dirname "$0")" && pwd)"
A="$(dirname "$T")"
LUA="${LUA:-lua5.1}"
failed=0

# The tests do not depend on each other: they all run at the same time.
W="$(mktemp -d)"
trap 'rm -rf "$W"' EXIT
n=0
run() {
    n=$((n + 1))
    printf '%s\n' "$1" > "$W/$n.name"; shift
    ( "$LUA" "$@" > "$W/$n.out" 2>&1; echo $? > "$W/$n.code" ) &
}

for f in "$A"/*.lua; do
    if command -v luac5.1 >/dev/null 2>&1; then
        luac5.1 -p "$f" || failed=1
    fi
done

for scenario in combatVenom subDeathMark asnMutilate lowLevel noNative instance notRogue french; do
    run "scenario $scenario" "$T/run.lua" "$T" "$A" "$scenario"
done
run "behaviour (native auras)" "$T/behaviour.lua" "$T" "$A" native
run "behaviour (estimated timers)" "$T/behaviour.lua" "$T" "$A" model
run "alerts to ask for" "$T/alerts.lua" "$T" "$A"
run "PvP block (native auras)" "$T/pvp.lua" "$T" "$A" native
run "PvP block (estimated timers)" "$T/pvp.lua" "$T" "$A" model
run "trial of the HUD (native auras)" "$T/demo.lua" "$T" "$A" native
run "trial of the HUD (estimated timers)" "$T/demo.lua" "$T" "$A" model
run "Kick within reach" "$T/kick.lua" "$T" "$A"
run "login in combat" "$T/combatlogin.lua" "$T" "$A"
run "aura fallback" "$T/fallback.lua" "$T" "$A"
run "edit mode, key labels, costs" "$T/edit.lua" "$T" "$A"
run "key labels (game buttons)" "$T/keys.lua" "$T" "$A" buttons
run "key labels (slot numbers)" "$T/keys.lua" "$T" "$A" slots
run "options window" "$T/options.lua" "$T" "$A"
for build in combat subtlety mutilate new; do
    run "pages without scrolling, $build" "$T/pages.lua" "$T" "$A" "$build"
done
run "pages without scrolling, subtlety in French" "$T/pages.lua" "$T" "$A" subtlety frFR
run "bring any ability into a row" "$T/adding.lua" "$T" "$A"
run "level 1 rogue" "$T/newcomer.lua" "$T" "$A"
run "settings as a text" "$T/share.lua" "$T" "$A"
run "poisons and stones" "$T/weapons.lua" "$T" "$A"
run "trinket to change" "$T/trinkets.lua" "$T" "$A"
run "trinkets, detached rows" "$T/rows.lua" "$T" "$A"
run "battleground (entered from the world)" "$T/battleground.lua" "$T" "$A" enter
run "battleground (interface loaded in the match)" "$T/battleground.lua" "$T" "$A" reload

wait
i=0
while [ "$i" -lt "$n" ]; do
    i=$((i + 1))
    if [ "$(cat "$W/$i.code")" = 0 ]; then
        echo "ok    $(cat "$W/$i.name")"
    else
        echo "FAIL  $(cat "$W/$i.name")"
        grep -vE '^ +ok ' "$W/$i.out" | sed 's/^/      /'
        failed=1
    fi
done

if [ "$failed" -eq 0 ]; then echo "All tests passed."; else echo "Some tests FAILED."; fi
exit "$failed"
