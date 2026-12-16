#!/bin/bash
# Headless checks for the nine-grid duel. Opens no window, edits nothing in the project.
#   tools/checks/run_checks.sh [log dir]      exit 0 = every check passed
# Checks: import, the blocking matrix under each rule, a scripted fight (probe.gd), the combat-feel audit, script-error scan.
# The unit probes (bug report M1-M3), bad flag values (M4), the bout tests and headless --auto all fail the run.
# Both game modes: the rounds bout (4c, 4d) and the health mode, LAST STAND (4f: its rules, the hub round trip, a whole fight).
# Every run names the duel scene ($SCENE): the project's main scene is the hub, not the duel.
cd "$(dirname "$0")/../.." || exit 2
PROJ="$(pwd -W 2>/dev/null || pwd)"     # Git Bash: the Windows form of the path, which Godot needs
G="${GODOT:-$LOCALAPPDATA/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.2-stable_win64_console.exe}"
LOGS="${1:-$(mktemp -d)}"
SCENE=res://grid/grid_duel.tscn     # the duel, named explicitly before "--" (runs with --script load what they need themselves)
GAP=1.45          # the default fighting distance
MAX_MISSES=14     # lines too short to reach a centred opponent at that gap (by design, see the bug report)
BAD='SCRIPT ERROR|Parse Error|Failed to load script|Compile Error'
fails=0
written=()   # the logs of this run (a reused log dir may hold older ones)
mkdir -p "$LOGS"

result() {        # result <ok: 0|1> <name> <detail>
	if [ "$1" = 0 ]; then echo "PASS  $2  $3"; else echo "FAIL  $2  $3"; fails=$((fails + 1)); fi
}

godot() {         # godot <log name> <timeout s> <args...>: runs headless under timeout; returns the exit code
	local log="$LOGS/$1.log" t="$2"; shift 2
	written+=("$log")
	timeout "$t" "$G" --headless --path "$PROJ" "$@" > "$log" 2>&1
}

if [ ! -x "$G" ]; then echo "FAIL  setup  Godot not found at $G (set GODOT=...)"; exit 2; fi

# 1. import: new class_name scripts and assets are registered; a broken script shows up here first
godot import 300 --import; code=$?
n=$(grep -cE "$BAD" "$LOGS/import.log")
[ $code = 0 ] && [ "$n" = 0 ]; result $? "import" "exit=$code script errors=$n"

# 2. blocking matrix, every rule (and every look): 72 lines x 9 wards through the real contact code
for spec in "0" "1" "2" "3" "1 --ink" "1 --sunset"; do      # the last two: the other looks must still load and agree
	set -- $spec; rule=$1; look=$2
	godot "matrix_$rule$look" 120 $SCENE -- --matrix --rule=$rule --gap=$GAP $look; code=$?
	log="$LOGS/matrix_$rule$look.log"
	disagree=$(sed -n 's/.*Disagree with the rule: \([0-9]*\).*/\1/p' "$log")
	open=$(sed -n 's/.*no ward stops: \([0-9]*\).*/\1/p' "$log")
	miss=$(sed -n 's/.*do not reach a centred opponent: \([0-9]*\).*/\1/p' "$log")
	trials=$(sed -n 's/.* \([0-9]*\) trials\..*/\1/p' "$log")
	ok=1
	# a matrix where nothing reaches also prints "0 disagree": the miss count guards against that empty pass
	if [ $code = 0 ] && [ "$trials" = 648 ] && [ "$disagree" = 0 ] && [ "$open" = 0 ] && [ -n "$miss" ] && [ "$miss" -le $MAX_MISSES ]; then ok=0; fi
	result $ok "matrix rule=$rule $look" "exit=$code trials=${trials:-?} disagree=${disagree:-?} unblockable=${open:-?} misses=${miss:-?} (max $MAX_MISSES)"
done

# 3. scripted fight, 12 s against the attacking dummy (the built-in --auto --shot summary never prints headless)
godot fight 180 --fixed-fps 120 --script res://tools/checks/probe.gd -- --auto --mode=2 --probe-time=12; code=$?
summary=$(grep "^probe summary" "$LOGS/fight.log" | cut -c1-110)
events=$(grep -c "^  t=" "$LOGS/fight.log")
[ $code = 0 ] && [ -n "$summary" ] && [ "$events" -ge 5 ]; result $? "scripted fight" "exit=$code events=$events ${summary:-no summary line}"

# 4. rule unit probes (bug report M1-M3, fixed 2026-12-02: a relapse now fails the run)
godot unit 60 --script res://tools/checks/probe.gd -- --probe-unit; code=$?
while read -r line; do
	case "$line" in *STUCK*|*WOUNDS*|*"OFF THE"*) result 1 "unit" "$line" ;; *) result 0 "unit" "$line" ;; esac
done < <(grep "^unit" "$LOGS/unit.log")
[ $code = 0 ] && [ "$(grep -c '^unit' "$LOGS/unit.log")" -ge 3 ]; result $? "unit probes ran" "exit=$code"

# 4b. bad flag values (bug report M4): one warning line, no script error, a clean exit
for spec in "--matrix --rule=9" "--matrix --rule=-1" "--matrix --gap=abc" "--auto --mode=9 --until=1" "--auto --orbit=30 --until=1" "--auto --game=sumo --until=1"; do
	name="flag_$(echo "$spec" | tr -c 'a-z0-9' '_')"
	godot "$name" 120 $SCENE -- $spec; code=$?
	warn=$(grep -c "^warning:" "$LOGS/$name.log"); errs=$(grep -cE "ERROR" "$LOGS/$name.log")
	[ $code = 0 ] && [ "$warn" = 1 ] && [ "$errs" = 0 ]; result $? "bad flag: $spec" "exit=$code warnings=$warn errors=$errs"
done

# 4c. the bout: unit cases on Bout, then scripted rounds through the real fight (docs/design/spec_match_structure.md)
for spec in "bout_unit --script res://grid/bout_test.gd" "bout_fight $SCENE -- --bout-test"; do
	set -- $spec; name=$1; shift
	godot "$name" 200 "$@"; code=$?
	pass=$(grep -c "^PASS" "$LOGS/$name.log"); fail=$(grep -c "^FAIL" "$LOGS/$name.log")
	[ $code = 0 ] && [ "$fail" = 0 ] && [ "$pass" -ge 20 ]; result $? "$name" "exit=$code pass=$pass fail=$fail"
	grep "^FAIL" "$LOGS/$name.log"
done

# 4d. --auto without a window: prints its result line and quits (bug report B1); with --bout it plays a match to the end
godot auto_headless 120 $SCENE -- --auto --mode=2 --shot=C:/out/unused --shots=2,6; code=$?
[ $code = 0 ] && grep -q "^grid best=" "$LOGS/auto_headless.log"; result $? "headless --auto" "exit=$code $(grep '^grid best=' "$LOGS/auto_headless.log" | cut -c1-60)"
godot auto_bout 200 $SCENE -- --auto --bout; code=$?
[ $code = 0 ] && grep -q "phase=MATCH_END" "$LOGS/auto_bout.log"; result $? "headless --auto --bout" "exit=$code $(grep -o "bout rounds=.*" "$LOGS/auto_bout.log")"

# 4e. combat feel (2026-12-04): timing out of a ward, grip through one step, two cuts flow, spam capped; measured tick by tick
godot feel 120 $SCENE -- --ai-test --feel; code=$?
pass=$(grep -c "^PASS" "$LOGS/feel.log"); fail=$(grep -c "^FAIL" "$LOGS/feel.log")
[ $code = 0 ] && [ "$fail" = 0 ] && [ "$pass" -ge 20 ] && grep -q "^feel test: 0 failed" "$LOGS/feel.log"; result $? "combat feel" "exit=$code pass=$pass fail=$fail"
grep "^FAIL" "$LOGS/feel.log"

# 4f. the health mode (LAST STAND, 2026-12-04). Its rules on Bout alone are among the bout_unit cases above ("health: ..." lines);
#     here: the same rules and the hub round trip through the real fight, then whole fights played to an empty bar
n=$(grep -c "^PASS  bout unit: health" "$LOGS/bout_unit.log")
[ "$n" -ge 25 ]; result $? "health rules (unit)" "pass=$n of the bout_unit cases"
godot health_fight 200 $SCENE -- --health-test; code=$?
pass=$(grep -c "^PASS" "$LOGS/health_fight.log"); fail=$(grep -c "^FAIL" "$LOGS/health_fight.log")
[ $code = 0 ] && [ "$fail" = 0 ] && [ "$pass" -ge 40 ] && grep -q "^health test: 0 failed" "$LOGS/health_fight.log"; result $? "health rules and hub round trip (through the fight)" "exit=$code pass=$pass fail=$fail"
grep "^FAIL" "$LOGS/health_fight.log"
for rival in novice master; do
	godot "auto_health_$rival" 200 $SCENE -- --auto --bout --game=health --rival=$rival; code=$?
	[ $code = 0 ] && grep -q "bout health=.*phase=MATCH_END winner=[01]" "$LOGS/auto_health_$rival.log"; result $? "headless --auto --bout --game=health --rival=$rival" "exit=$code $(grep -o "bout health=.*" "$LOGS/auto_health_$rival.log")"
done
# ... and the rounds mode is still what an explicit --game=rounds gives
godot auto_rounds 200 $SCENE -- --auto --bout --game=rounds; code=$?
[ $code = 0 ] && [ "$(grep -o "bout rounds=.*" "$LOGS/auto_rounds.log")" = "$(grep -o "bout rounds=.*" "$LOGS/auto_bout.log")" ]; result $? "--game=rounds is the default bout" "exit=$code $(grep -o "bout rounds=.*" "$LOGS/auto_rounds.log")"

# 4h. the parry on a key (2026-12-09): its timing, the push, with and against it, the parry that catches nothing
godot parry 200 $SCENE -- --parry-test --table=none; code=$?
pass=$(grep -c "^PASS" "$LOGS/parry.log"); fail=$(grep -c "^FAIL" "$LOGS/parry.log")
[ $code = 0 ] && [ "$fail" = 0 ] && [ "$pass" -ge 20 ] && grep -q "^parry test: 0 failed" "$LOGS/parry.log"; result $? "parry rules (through the fight)" "exit=$code pass=$pass fail=$fail"
grep "^FAIL" "$LOGS/parry.log"

# 4i. practice: the menu and the six parry lessons, played by a scripted student (2026-12-09)
godot drills 300 $SCENE -- --drill-test; code=$?
pass=$(grep -c "^PASS" "$LOGS/drills.log"); fail=$(grep -c "^FAIL" "$LOGS/drills.log")
[ $code = 0 ] && [ "$fail" = 0 ] && [ "$pass" -ge 18 ] && grep -q "^drill test: 0 failed" "$LOGS/drills.log"; result $? "practice lessons and menu" "exit=$code pass=$pass fail=$fail"
grep "^FAIL" "$LOGS/drills.log"

# 4j. the test yard: one against several (lock, flank, hobble, papers and forms), through its own tick (2026-12-15)
godot yard 300 res://yard/yard.tscn -- --yard-test; code=$?
pass=$(grep -c "^PASS" "$LOGS/yard.log"); fail=$(grep -c "^FAIL" "$LOGS/yard.log")
[ $code = 0 ] && [ "$fail" = 0 ] && [ "$pass" -ge 38 ] && grep -q "^yard test: 0 failed" "$LOGS/yard.log"; result $? "test yard: one against several" "exit=$code pass=$pass fail=$fail"
grep "^FAIL" "$LOGS/yard.log"

# 4g. the round trip with both real scenes: the hub starts a health fight (its own test hooks walk the figure to the dark gate
#     and enter), the duel walks out by itself (DUEL_LEAVE_AT: an environment variable, since any flag of the duel's makes the hub
#     send the run straight on to the duel), and three seconds later the hub's reporter says which scene is running. It must be
#     the hub again, with from_hub cleared. (The reporter's own "the duel is running" line fails here by design: exit code ignored.)
DUEL_LEAVE_AT=2.5 godot round_trip 120 res://hub/hub.tscn -- --mute "--hub-walk=goto:health;level:2;enter" --hub-e2e=6
grep -q "^hub: start mode=health level=2" "$LOGS/round_trip.log" && grep -q "^e2e: scene=res://hub/hub.tscn mode=health level=2 practice=false from_hub=false" "$LOGS/round_trip.log"
result $? "hub -> health duel -> hub (the duel leaves by itself)" "$(grep -o "^e2e: scene=.*" "$LOGS/round_trip.log" | head -1)"

# 5. script-error scan over everything the runs above printed
n=$(cat "${written[@]}" | grep -cE "$BAD")
[ "$n" = 0 ]; result $? "script-error scan" "$n hit(s) in $LOGS"
[ "$n" != 0 ] && grep -hE -A2 "$BAD" "${written[@]}" | sort | uniq -c | sort -rn | head -8

# 6. the hub (2026-12-04; hub/hub_test.gd): the main scene builds, the figure cannot leave the court, feet do not slide,
#    every station and the Tab menu hand the right mode / level to the fight, settings persist, the return shows its result.
#    The last block of checks so it stays one piece: it scans its own log for script errors.
godot hub 200 --fixed-fps 60 res://hub/hub.tscn -- --hub-test; code=$?
pass=$(grep -c "^PASS" "$LOGS/hub.log"); fail=$(grep -c "^FAIL" "$LOGS/hub.log"); bad=$(grep -cE "$BAD" "$LOGS/hub.log")
[ $code = 0 ] && [ "$fail" = 0 ] && [ "$bad" = 0 ] && [ "$pass" -ge 50 ] && grep -q "^hub test: 0 failed" "$LOGS/hub.log"; result $? "hub self-test" "exit=$code pass=$pass fail=$fail script errors=$bad"
grep "^FAIL" "$LOGS/hub.log"

echo "----"
if [ $fails = 0 ]; then echo "ALL CHECKS PASSED (logs: $LOGS)"; else echo "$fails CHECK(S) FAILED (logs: $LOGS)"; fi
exit $((fails > 0))
