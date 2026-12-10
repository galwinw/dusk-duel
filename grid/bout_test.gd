extends SceneTree
## Unit cases for Bout (grid/bout.gd): synthetic time and wounds, no fight.
##   godot --headless --path . --script res://grid/bout_test.gd      exit 1 on any FAIL

const B := preload("res://grid/bout.gd")
const DT := 1.0 / 120.0

var _fails := 0
var _posture: Array[float] = [1.0, 1.0]
var _pos: Array[Vector3] = [Vector3(0, 0, 1.6), Vector3(0, 0, -1.6)]


func _initialize() -> void:
	_cases()
	print("bout unit: %d failed" % _fails)
	quit(1 if _fails > 0 else 0)


func _ok(cond: bool, what: String, detail := "") -> void:
	print("%s  bout unit: %s%s" % ["PASS" if cond else "FAIL", what, ("  [" + detail + "]") if detail != "" else ""])
	if not cond:
		_fails += 1


func _run(b: B, seconds: float) -> void:
	for n in int(round(seconds / DT)):
		b.step(DT, _posture, _pos)


func _to(b: B, phase: int, limit := 100.0) -> bool:
	var n := 0
	while b.phase != phase and n < int(limit / DT):
		b.step(DT, _posture, _pos)
		n += 1
	return b.phase == phase


func _fresh() -> B:
	_posture = [1.0, 1.0]
	_pos = [Vector3(0, 0, 1.6), Vector3(0, 0, -1.6)]
	var b := B.new()
	_to(b, B.FIGHT)
	return b


## One wound in FIGHT, then the tick that settles it.
func _hit(b: B, victim: int, heavy := false) -> void:
	_to(b, B.FIGHT)
	b.wound(victim, heavy)
	b.step(DT, _posture, _pos)


func _types(b: B) -> Array:
	return b.events.map(func(e: Dictionary) -> String: return e["type"])


func _cases() -> void:
	var b := B.new()
	_ok(b.phase == B.INTRO and _types(b) == ["round_start"], "starts in INTRO with a round_start event")
	_ok(not b.may("cut") and not b.may("move") and not b.may("thrust") and b.may("ward") and b.may("cursor") and not b.blades_live(), "INTRO: cursor and ward only, blades dead")
	_run(b, 1.5)
	_ok(b.phase == B.INTRO, "INTRO lasts 1.6 s")
	_run(b, 0.2)
	_ok(b.phase == B.FIGHT and b.may("cut") and b.blades_live() and "begin" in _types(b), "then FIGHT: everything allowed, begin event")

	b = _fresh()
	_hit(b, 1)
	_ok(b.phase == B.BREAK and b.wounds == [0, 1] and not b.blades_live() and not b.may("cut") and b.may("cursor") and not b.may("ward"), "a wound: BREAK, blades dead, cursor only")
	b.wound(1, false)
	_ok(b.wounds == [0, 1] and b.ignored == 1, "wound() during BREAK is ignored")
	_run(b, 1.0)
	_ok(b.phase == B.BREAK, "BREAK lasts 1.1 s")
	b.events.clear()
	_run(b, 0.2)
	_ok(b.phase == B.FIGHT and _types(b) == ["break_end"] and b.events[0]["victims"] == [1], "then FIGHT again, break_end names the victim")
	_hit(b, 1)
	_hit(b, 1)
	_ok(b.phase == B.ROUND_END and b.rounds == [1, 0] and b.wounds == [0, 3], "three plain wounds end a round")
	_ok(not b.may("cut") and not b.blades_live(), "ROUND_END: cursor only")
	_run(b, 2.3)
	_ok(b.phase == B.ROUND_END, "ROUND_END lasts 2.4 s")
	_run(b, 0.2)
	_ok(b.phase == B.INTRO and b.round_no == 2 and b.wounds == [0, 0] and b.clock == B.ROUND_TIME, "then round 2, wounds cleared, clock full")

	b = _fresh()
	_hit(b, 0, true)
	_ok(b.wounds == [2, 0] and b.phase == B.BREAK, "a heavy cut is two wounds")
	_hit(b, 0)
	_ok(b.phase == B.ROUND_END and b.rounds == [0, 1], "heavy then plain ends the round")

	b = _fresh()
	_hit(b, 0, true)
	_hit(b, 0, true)
	_ok(b.wounds == [3, 0] and b.rounds == [0, 1], "heavy at two wounds ends it, capped at three")
	_to(b, B.INTRO)
	_ok(b.wounds == [0, 0], "... and the extra wound is not carried over")

	b = _fresh()
	b.wound(0, false)
	b.wound(1, false)
	b.step(DT, _posture, _pos)
	_ok(b.wounds == [1, 1] and b.phase == B.BREAK and b.ignored == 0, "both wounded in one tick: both count")
	_hit(b, 0)
	_hit(b, 1)
	_to(b, B.FIGHT)
	b.wound(0, false)
	b.wound(1, false)
	b.step(DT, _posture, _pos)
	_ok(b.phase == B.ROUND_END and b.rounds == [0, 0] and b.last_round == -1, "double wound to three: drawn, nobody scores")
	_to(b, B.INTRO)
	_ok(b.round_no == 1, "a drawn round is replayed under the same number")

	b = _fresh()
	_hit(b, 1)
	_to(b, B.FIGHT)
	var before := b.clock
	_hit(b, 1)
	_run(b, 0.5)
	_ok(b.clock == before, "the clock stops in BREAK")
	_ok(_to(b, B.ROUND_END, 70.0) and b.rounds == [1, 0] and b.events[-1]["why"] == "time", "time out with 0 - 2 wounds: fewer wounds wins")

	b = _fresh()
	_posture = [0.8, 0.5]
	_ok(_to(b, B.ROUND_END, 70.0) and b.rounds == [1, 0] and b.events[-1]["why"] == "posture", "time out level on wounds, posture 0.8 against 0.5")

	b = _fresh()
	_posture = [0.8, 0.75]
	_run(b, 61.0)
	_ok(b.phase == B.FIGHT and b.sudden and "sudden" in _types(b), "time out fully level: sudden death, the fight goes on")
	_hit(b, 0)
	_ok(b.phase == B.ROUND_END and b.rounds == [0, 1] and b.wounds == [1, 0], "sudden death ends on the next wound")

	b = _fresh()
	_run(b, 61.0)
	_pos = [Vector3(0, 0, 3.0), Vector3(0, 0, 1.0)]
	_run(b, 29.0)
	_ok(b.phase == B.FIGHT and b.sudden, "sudden death lasts 30 s")
	_run(b, 1.5)
	_ok(b.phase == B.ROUND_END and b.rounds == [0, 1] and b.events[-1]["why"] == "position", "then the fighter nearer the centre takes the round")

	b = _fresh()
	b.clock = DT * 0.5
	b.wound(1, false)
	b.step(DT, _posture, _pos)
	_ok(b.phase == B.BREAK and b.wounds == [0, 1], "a wound on the clock's last tick is taken first")

	b = _fresh()
	for r in 3:
		for n in 3:
			_hit(b, 1)
		_ok(b.rounds[0] == r + 1, "rounds accumulate: %d" % (r + 1))
	_ok(b.phase == B.ROUND_END, "the last round is shown before the match ends")
	_ok(_to(b, B.MATCH_END) and b.winner == 0 and b.events[-1]["type"] == "match_end", "three rounds end the match")
	_ok(not b.may("cut") and not b.may("move") and not b.blades_live(), "MATCH_END: nothing but the cursor")
	b.wound(0, false)
	_run(b, 10.0)
	_ok(b.phase == B.MATCH_END and b.wounds[0] == 0, "MATCH_END waits; wounds are ignored")
	b.confirm()
	_ok(b.phase == B.INTRO and b.round_no == 1 and b.rounds == [0, 0] and b.wounds == [0, 0] and b.winner == -1 and b.clock == B.ROUND_TIME, "confirm(): round 1, scores cleared")

	b = _fresh()
	b.confirm()
	_ok(b.phase == B.FIGHT, "confirm() outside MATCH_END does nothing")
	_hit(b, 1)
	b.restart()
	_ok(b.phase == B.INTRO and b.wounds == [0, 0] and b.round_no == 1, "restart() mid-round clears the round")

	b = _fresh()
	_run(b, 3.0)
	b.step(0.0, _posture, _pos)
	var c := b.clock
	for n in 100:
		b.step(0.0, _posture, _pos)
	_ok(b.clock == c, "a paused tick (dt 0) moves nothing")

	var inside := B.ARENA - B.EDGE_MARGIN + 0.001
	var worst := 0.0
	var gap_ok := true
	for pair: Array in [[Vector3(0, 0, B.ARENA), Vector3(0, 0, B.ARENA - 1.0)], [Vector3(B.ARENA, 0, 0), Vector3(B.ARENA - 0.5, 0, 0.5)],
			[Vector3(-4.8, 0, -4.8), Vector3(-4.0, 0, -4.2)], [Vector3(0, 0, 0.5), Vector3(0, 0, -0.5)], [Vector3(2, 1.4, 2), Vector3(2, 0, 2)]]:
		var at := B.restart_positions(pair[0], pair[1])
		worst = maxf(worst, maxf(at[0].length(), at[1].length()))
		gap_ok = gap_ok and absf(at[0].distance_to(at[1]) - B.START_GAP) < 0.001 and at[0].y == 0.0 and at[1].y == 0.0
	_ok(worst <= inside and gap_ok, "restart positions: 3.2 m apart, on the ground, inside ARENA - EDGE_MARGIN", "furthest %.2f of %.2f" % [worst, B.ARENA - B.EDGE_MARGIN])
	_health_cases()


func _fresh_health() -> B:
	_posture = [1.0, 1.0]
	var b := B.new("health")
	_to(b, B.FIGHT)
	return b


## One hit in FIGHT, then enough time for the stagger and the mercy after it to pass.
func _blow(b: B, victim: int, kind: String) -> Dictionary:
	var r := b.hit(victim, kind)
	_run(b, 1.0)
	return r


## The health mode (LAST STAND): the same class, built with "health".
func _health_cases() -> void:
	var b := B.new("health")
	_ok(b.is_health() and b.phase == B.INTRO and b.health == [100.0, 100.0] and _types(b) == ["round_start"], "health: starts in INTRO, 100 health each")
	_ok(not B.new().is_health() and not B.new("nonsense").is_health(), "health: the default (and anything unknown) is the rounds mode")
	_ok(not b.may("cut") and b.may("ward") and not b.blades_live(), "health: INTRO as in the rounds mode: cursor and ward only")
	_ok(b.hit(1, "cut").is_empty() and b.health[1] == 100.0 and b.ignored == 1, "health: a hit outside FIGHT does nothing")
	_ok(_to(b, B.FIGHT) and b.blades_live() and b.may("cut") and "begin" in _types(b), "health: then FIGHT")

	b = _fresh_health()
	var r := _blow(b, 1, "cut")
	_ok(r["damage"] == 25.0 and b.health == [100.0, 75.0] and b.phase == B.FIGHT and b.blades_live() and b.may("cut"), "health: a cut takes 25 and the fight goes on (no break)")
	r = _blow(b, 0, "heavy")
	_ok(r["damage"] == 40.0 and b.health == [60.0, 75.0], "health: a heavy cut takes 40")
	r = _blow(b, 0, "thrust")
	_ok(r["damage"] == 12.0 and b.health == [48.0, 75.0], "health: a thrust takes 12")
	r = _blow(b, 1, "touch")
	_ok(r["damage"] == 5.0 and b.health == [48.0, 70.0] and b.hits == [2, 2] and b.wounds == [2, 1], "health: a touch takes 5; hits and real cuts are counted")
	_ok(b.phase == B.FIGHT and b.clock == B.ROUND_TIME and not b.sudden, "health: no clock runs")
	_run(b, 200.0)
	_ok(b.phase == B.FIGHT and b.health == [48.0, 70.0] and absf(b.fight_time - 204.0) < 0.1, "health: nothing ends the fight but an empty bar (200 s of nothing)")
	b.wound(1, true)
	_ok(b.health == [48.0, 70.0] and b.phase == B.FIGHT, "health: wound() (the rounds mode's entry) does nothing here")

	# mercy: no second hit while the first still staggers
	b = _fresh_health()
	b.hit(1, "cut")
	b.step(DT, _posture, _pos)
	_ok(not b.can_be_hit(1) and b.hit(1, "heavy").is_empty() and b.health[1] == 75.0 and b.can_be_hit(0), "health: just hit: cannot be hit again at once (the other can)")
	_run(b, B.STAGGER["cut"] + B.MERCY - 0.03)
	_ok(not b.can_be_hit(1), "health: ... for the stagger and %.2f s more" % B.MERCY)
	_run(b, 0.05)
	_ok(b.can_be_hit(1) and b.hit(1, "cut")["damage"] == 25.0, "health: ... then again")
	b = _fresh_health()
	b.hit(1, "touch")
	_run(b, B.STAGGER["touch"] + B.MERCY + 0.02)
	_ok(b.can_be_hit(1) and B.STAGGER["touch"] > 0.1 and B.STAGGER["touch"] < B.STAGGER["cut"], "health: a touch staggers too, more briefly")

	# the broken guard
	b = _fresh_health()
	b.guard_broken(1, 0.75)
	r = b.hit(1, "cut")
	_ok(r["damage"] == 37.5 and r["broken"] and b.health[1] == 62.5, "health: a cut into a broken guard takes 1.5 times: 37.5")
	_run(b, 1.0)
	r = b.hit(1, "cut")
	_ok(r["damage"] == 25.0 and not r["broken"], "health: only the next hit: the one after is plain")
	b = _fresh_health()
	b.guard_broken(0, 0.75)
	_run(b, 0.8)
	_ok(b.hit(0, "cut")["damage"] == 25.0, "health: the opening closes after its time: a later hit is plain")
	b = _fresh_health()
	b.guard_broken(0, 0.75)
	_ok(b.hit(0, "heavy")["damage"] == 60.0 and B.new("health").hit(0, "cut").is_empty(), "health: a heavy cut into a broken guard takes 60")
	b = _fresh_health()
	b.guard_broken(1, 0.75)
	_ok(b.hit(1, "touch")["damage"] == 7.5 and b.hit(0, "touch")["damage"] == 5.0, "health: a touch into a broken guard takes 7.5 (and uses the opening up)")

	# the end
	b = _fresh_health()
	for n in 3:
		_blow(b, 1, "cut")
	_ok(b.phase == B.FIGHT and b.health[1] == 25.0 and b.winner == -1, "health: three cuts: 25 left, still fighting")
	b.events.clear()
	b.hit(1, "cut")
	b.step(DT, _posture, _pos)
	_ok(b.phase == B.MATCH_END and b.winner == 0 and b.health[1] == 0.0 and _types(b) == ["hit", "match_end"] and b.events[-1]["winner"] == 0, "health: the bar is empty: MATCH_END, you win")
	_ok(not b.blades_live() and not b.may("cut") and not b.may("move") and b.may("cursor"), "health: MATCH_END: nothing but the cursor")
	_ok(not b.end_shown(), "health: the end screen waits for the last blow to be seen")
	_run(b, B.END_BEAT + 0.05)
	_ok(b.end_shown() and b.detail() == "100 health left", "health: ... then comes up; the result line", b.detail())
	_ok(b.hit(0, "cut").is_empty() and b.health[0] == 100.0, "health: hits after the end do nothing")
	b.confirm()
	_ok(b.phase == B.INTRO and b.health == [100.0, 100.0] and b.hits == [0, 0] and b.wounds == [0, 0] and b.winner == -1 and b.fight_time == 0.0
		and b.open_t == [0.0, 0.0] and b.mercy_t == [0.0, 0.0] and b.is_health(), "health: confirm(): a new fight, everything cleared")
	b = _fresh_health()
	b.guard_broken(0, 0.75)
	b.hit(0, "heavy")
	b.hit(1, "cut")
	b.restart()
	_ok(b.phase == B.INTRO and b.health == [100.0, 100.0] and b.open_t == [0.0, 0.0] and b.mercy_t == [0.0, 0.0] and b.hits == [0, 0], "health: restart() mid-fight clears everything")
	_to(b, B.FIGHT)
	_ok(b.can_be_hit(0) and b.hit(0, "cut")["damage"] == 25.0, "health: ... and nothing of the old fight reaches into the new one")

	# the last blow overkills, the loser's bar stops at zero; the other fighter's blow in the same tick counts
	b = _fresh_health()
	b.health = [20.0, 3.0]
	b.hit(1, "heavy")
	b.step(DT, _posture, _pos)
	_ok(b.health[1] == 0.0 and b.winner == 0 and b.detail() == "20 health left", "health: the bar stops at zero")
	b = _fresh_health()
	b.health = [20.0, 20.0]
	b.hit(0, "cut")
	b.hit(1, "cut")
	b.step(DT, _posture, _pos)
	_ok(b.phase == B.MATCH_END and b.winner == -1 and b.detail() == "both fell", "health: both bars emptied in one tick: nobody wins")
	b = _fresh_health()
	_run(b, 3.0)
	var ft := b.fight_time
	for n in 100:
		b.step(0.0, _posture, _pos)
	_ok(b.fight_time == ft, "health: a paused tick (dt 0) moves nothing")

