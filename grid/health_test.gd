extends RefCounted
## --health-test (headless): the health mode (LAST STAND, Bout.mode "health") and the hub round trip, through the
## real fight loop of grid_duel.gd: real cuts, the real contact code, the real key handler. Prints PASS / FAIL lines;
## run() returns the number of failures.
##
##   godot --headless --path . res://grid/grid_duel.tscn -- --health-test
##
## The duel is on the bout test's footing (both fighters' inputs are written here, no rival thinks). The rules on
## Bout alone (damage by kind, the multiplier, the end) are in grid/bout_test.gd.

const W := preload("res://grid/grid_swordsman.gd")
const DT := 1.0 / 120.0

var _fails := 0
var _d: Node
var _who: Array[GridSwordsman]
var _inp: Array
var _left := 0                  # times the duel asked to go back to the hub


func _ok(cond: bool, what: String, detail := "") -> void:
	print("%s  health: %s%s" % ["PASS" if cond else "FAIL", what, ("  [" + detail + "]") if detail != "" else ""])
	if not cond:
		_fails += 1


func _bout() -> Bout:
	return _d.get("_bout")


func _ticks(n: int) -> void:
	for k in n:
		_d.call("_physics_process", DT)
		_d.set("_stop", 0.0)        # hit-stop is for the eye only


func _until(phase: int, limit := 3000) -> bool:
	var n := 0
	while _bout().phase != phase and n < limit:
		_ticks(1)
		n += 1
	return _bout().phase == phase


func _key(code: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	_d.call("_unhandled_input", ev)


func _on_leave() -> void:
	_left += 1


## The two stood 1.45 m apart, facing, swords settled: `a` in `from`, the other in SIDE (or `ward`, warding).
func _face(a: int, from: Vector2, ward := Vector2(9, 9)) -> void:
	var d := 1 - a
	var gap: float = _d.get("_gap")
	_who[0].recover(Vector3(0, 0, gap * 0.5), Vector3(0, 0, -1))
	_who[1].recover(Vector3(0, 0, -gap * 0.5), Vector3(0, 0, 1))
	_who[a].show(from, 0.0, 0.0, 0.0)
	if ward.x > 8.0:
		_who[d].show(Vector2(1, 0), 0.0, 0.0, 0.0)      # (not MIDDLE: a firm middle stance turns a thrust aside)
	else:
		_who[d].show(ward, 0.0, 0.0, 1.0)
		_who[d].mode = W.WARD
		_who[d].fresh = 9.0
	for i in 2:
		var x: W.Inp = _inp[i]
		x.cut = false
		x.ward = i == d and ward.x < 8.0
		x.thrust = false
		x.stroke = Vector2.ZERO
		x.move = Vector2.ZERO


## One blow by `a` through the real contact code. kind: "cut" (HIGH to LOW, settled), "touch" (the same with a loose
## grip), "thrust" (from MIDDLE). `ward`: the other fighter wards that cell; else nobody guards. Returns what changed.
func _blow(a: int, kind: String, ward := Vector2(9, 9), setup := true) -> Dictionary:
	var d := 1 - a
	_until(Bout.FIGHT)
	if setup:
		_face(a, Vector2.ZERO if kind == "thrust" else Vector2(0, 1), ward)
	_d.set("_bare", ward.x > 8.0)
	var b := _bout()
	var before := b.health[d]
	var posture: float = _who[d].posture
	var events: Array = _d.get("_events")
	events.clear()
	var x: W.Inp = _inp[a]
	var out := {"damage": 0.0, "open_ticks": 0, "pushed": 0.0, "posture": 0.0, "events": [], "phase": b.phase, "open_t": 0.0, "mode": -1, "posture_now": 0.0,
		"stumble_ticks": 0, "grip": 0.0, "a_open_ticks": 0}
	var z0: float = _who[d].pos.z
	var hit_tick := -1
	for tick in 150:
		if kind == "thrust":
			x.thrust = tick == 5
		else:
			if kind == "touch" and _who[a].mode == W.READY:
				_who[a].structure = 0.3        # a loose grip: the cut is capped at a touch
			x.cut = tick > 4 and hit_tick < 0
			x.stroke = (Vector2(0, -1) - _who[a].cur).limit_length(18.0 / 120.0) if (tick > 4 and hit_tick < 0) else Vector2.ZERO
		_ticks(1)
		if hit_tick < 0 and (b.health[d] < before or events.size() > 0):
			hit_tick = tick
			out["phase"] = b.phase
			out["posture"] = posture - _who[d].posture
			out["posture_now"] = _who[d].posture
			out["open_t"] = b.open_t[d]
			out["mode"] = _who[d].mode
		if hit_tick >= 0:
			if _who[d].mode == W.OPEN:
				out["open_ticks"] += 1
			if _who[a].mode == W.OPEN:
				out["a_open_ticks"] += 1
			if _who[d].stumble > 0.0:
				out["stumble_ticks"] += 1
				out["grip"] = maxf(out["grip"], _who[d].structure)
			if tick > hit_tick + 90:
				break
		if b.phase != Bout.FIGHT:
			break
	x.cut = false
	x.stroke = Vector2.ZERO
	_d.set("_bare", false)
	out["damage"] = before - b.health[d]
	out["pushed"] = absf(_who[d].pos.z - z0)
	out["events"] = events.map(func(e: Array) -> String: return "%d %s" % [e[0], e[1]])
	return out


## A blow of a given power put straight on `victim` (for the kinds a standing test cannot make to order: a heavy cut).
func _put(victim: int, power: float, thrust := false) -> float:
	var b := _bout()
	var before := b.health[victim]
	_d.call("_body_hit", 1 - victim, _who[victim].pos + Vector3(0, 1.2, 0), power, _who[1 - victim].basis.z * 4.0, false, "", thrust)
	return before - b.health[victim]


func run(d: Node) -> int:
	_d = d
	_who = d.get("who")
	_inp = d.get("inp")
	d.set("_leave_seam", Callable(self, "_on_leave"))
	var b := _bout()
	_ok(b != null and b.is_health() and b.phase == Bout.INTRO and b.health == [100.0, 100.0], "starts as a health fight: INTRO, 100 health each")
	_ok(Session.mode == "health" and d.get("_game") == "health", "the mode is in Session.mode", Session.mode)
	_ok(absf(_who[0].pos.distance_to(_who[1].pos) - 3.2) < 0.01, "fighters start 3.2 m apart")
	var me: W.Inp = _inp[0]
	var cut_seen := false
	for tick in 60:
		me.cut = true
		me.move = Vector2(0, 1)
		me.stroke = (Vector2(1, 1) - _who[0].cur).limit_length(18.0 / 120.0)
		_ticks(1)
		cut_seen = cut_seen or _who[0].mode == W.CUT
	me.cut = false
	me.move = Vector2.ZERO
	me.stroke = Vector2.ZERO
	_ok(not cut_seen and _who[0].cell == Vector2i(1, 1) and _who[0].pos.distance_to(Vector3(0, 0, 1.6)) < 0.01, "the intro: no cut, no step, the stance cursor moves")
	_ok(_until(Bout.FIGHT), "then the fight")

	# --- a real cut: damage, a step back, a stagger, and no break
	var r := _blow(0, "cut")
	_ok(r["damage"] == 25.0 and b.health == [100.0, 75.0], "a real cut takes 25", "%s %s" % [r["damage"], r["events"]])
	_ok(r["phase"] == Bout.FIGHT and b.phase == Bout.FIGHT and b.wounds == [0, 1] and _who[1].wounds == 1, "... and the fight goes on: no break phase")
	_ok(r["open_ticks"] >= 38 and r["open_ticks"] <= 46, "... the victim staggers for about 0.35 s", "%.3f s" % (r["open_ticks"] * DT))
	_ok(r["pushed"] >= 0.35 and r["pushed"] <= 0.9, "... and is knocked back a step", "%.2f m" % r["pushed"])
	var gap := _who[0].pos.distance_to(_who[1].pos)
	_ticks(180)
	_ok(absf(_who[0].pos.distance_to(_who[1].pos) - gap) < 0.05 and gap < 2.6 and b.phase == Bout.FIGHT, "... nobody is stood back up or moved apart afterwards", "gap %.2f m" % gap)

	# --- reeling: a second blow at once finds nothing; a moment later it lands
	_face(0, Vector2(0, 1))
	var first := _put(1, 0.8)
	var second := _put(1, 0.8)
	var events: Array = d.get("_events")
	var n_events := events.size()
	_ticks(int(round((Bout.STAGGER["cut"] + Bout.MERCY) * 120.0)) - 3)
	var third := _put(1, 0.8)
	_ok(first == 25.0 and second == 0.0 and third == 0.0 and events.size() == n_events, "hit, then hit again while still reeling: nothing (no damage, no event)", "%s %s %s" % [first, second, third])
	_ticks(6)
	_ok(_put(1, 0.8) == 25.0, "... and %.2f s after the first it lands again" % (Bout.STAGGER["cut"] + Bout.MERCY), "health %s" % [b.health])
	_ticks(120)

	# --- the other kinds
	_d.call("_start")
	b = _bout()
	_until(Bout.FIGHT)
	r = _blow(1, "cut")
	_ok(r["damage"] == 25.0 and b.health == [75.0, 100.0], "the rival's cut takes 25 from you")
	r = _blow(0, "thrust")
	_ok(r["damage"] == 12.0, "a thrust takes 12", "%s %s" % [r["damage"], r["events"]])
	_ticks(120)
	_face(0, Vector2(0, 1))
	var heavy := _put(1, 1.2)
	_ok(heavy == 40.0 and _who[1].mode == W.OPEN and absf(_who[1].mode_t - Bout.STAGGER["heavy"]) < 0.01, "a heavy cut takes 40 and staggers longer", "%s, %.2f s" % [heavy, _who[1].mode_t])
	_ticks(120)
	var left := b.health[1]
	r = _blow(0, "touch")
	_ok(r["damage"] == 5.0 and b.health[1] == left - 5.0, "a touch takes 5", "%s %s" % [r["damage"], r["events"]])
	_ok(r["stumble_ticks"] >= 18 and r["stumble_ticks"] <= 24 and r["open_ticks"] == 0 and r["grip"] <= W.SHAKEN + 0.001 and W.SHAKEN < W.SETTLED,
		"... staggers briefly: a stumble of about 0.18 s, the grip shaken (no real cut), the sword still in hand", "%.3f s, grip at most %.2f" % [r["stumble_ticks"] * DT, r["grip"]])
	_ok(r["posture"] >= Bout.TOUCH_POSTURE - 0.005 and r["posture"] <= Bout.TOUCH_POSTURE + 0.005, "... and knocks %.2f off the posture bar" % Bout.TOUCH_POSTURE, "%.3f" % r["posture"])
	_ok(r["pushed"] >= 0.1 and r["pushed"] < 0.45, "... with a small knock back", "%.2f m" % r["pushed"])
	_ok(str(r["events"]).contains("touch"), "... and the fight's log calls it a touch", str(r["events"]))

	# a touch is a stumble, not a sword knocked away: the guard still holds, a cut already coming still comes, and
	# a cut begun while stumbling is no more than a touch itself (so a hail of touches pins nobody)
	_d.call("_start")
	b = _bout()
	_until(Bout.FIGHT)
	_face(0, Vector2(0, 1), Vector2(0, 1))
	_put(1, 0.45)
	r = _blow(0, "cut", Vector2(0, 1), false)
	_ok(str(r["events"]).contains("blocked") and not str(r["events"]).contains("beat") and r["damage"] == 0.0, "touched, and warding: the next cut is blocked (the ward is not beaten aside)", str(r["events"]))
	_ticks(120)
	_face(1, Vector2(0, 1))
	_put(1, 0.45)
	r = _blow(1, "cut", Vector2(9, 9), false)
	_ok(r["damage"] == 5.0, "a cut launched while stumbling is itself only a touch", "%s %s" % [r["damage"], r["events"]])
	_ticks(120)
	_face(1, Vector2(0, 1))
	_d.set("_bare", true)
	var mine := b.health[0]
	var foe_inp: W.Inp = _inp[1]
	var touched := false
	for tick in 90:
		foe_inp.cut = tick > 4
		foe_inp.stroke = (Vector2(0, -1) - _who[1].cur).limit_length(18.0 / 120.0) if tick > 4 else Vector2.ZERO
		_ticks(1)
		if _who[1].mode == W.CUT and not touched:
			touched = true
			_put(1, 0.45)           # touched in the wind-up of its own cut
	foe_inp.cut = false
	foe_inp.stroke = Vector2.ZERO
	_d.set("_bare", false)
	_ok(touched and mine - b.health[0] == 25.0, "a touch does not stop a cut already under way: it still lands, at full strength", "took %s" % (mine - b.health[0]))
	_ticks(120)

	# --- the guard breaks: the next hit in the opening does 1.5 times
	_d.call("_start")
	b = _bout()
	_until(Bout.FIGHT)
	_face(0, Vector2(0, 1), Vector2(0, 1))
	_who[1].posture = 0.03
	r = _blow(0, "cut", Vector2(0, 1))
	_ok(str(r["events"]).contains("ward broken") and r["damage"] == 0.0 and r["open_t"] > 0.7 and r["mode"] == W.OPEN and absf(r["posture_now"] - 0.5) < 0.01,
		"posture empty under a blocked cut: the guard breaks (as in the rounds mode), no damage yet", "%s open %.2f" % [r["events"], r["open_t"]])
	# (the opening is 0.75 s; _blow looked on for a while after the block, so break it again and strike into it)
	_d.call("_start")
	b = _bout()
	_until(Bout.FIGHT)
	_face(0, Vector2(0, 1), Vector2(0, 1))
	_who[1].posture = 0.0
	_d.call("_break_guard", 1, 0, Vector3(0, -1, -1))
	_ticks(30)
	var into := _put(1, 0.8)
	_ok(into == 37.5 and b.health[1] == 62.5, "a cut landed in that opening takes 37.5 (1.5 times)", str(into))
	_ticks(120)
	_ok(_put(1, 0.8) == 25.0, "... and the hit after it is plain again")
	_ticks(120)
	_who[0].posture = 0.0
	_d.call("_break_guard", 0, 1, Vector3(0, -1, 1))
	_ticks(int(round(d.GUARD_OPEN * 120.0)) + 6)
	_ok(_put(0, 0.8) == 25.0 and _who[0].posture >= 0.5, "an opening nobody used closes after %.2f s: a later hit is plain" % d.GUARD_OPEN)
	_ticks(120)
	# a touch empties the posture bar but does not itself break the guard; the next block does
	_face(0, Vector2(0, 1))
	_who[1].posture = 0.04
	var touch := _put(1, 0.45)
	_ok(touch == 5.0 and _who[1].posture == 0.0 and b.open_t[1] == 0.0, "a touch on an almost empty posture bar empties it")
	_ticks(120)
	_who[1].posture = 0.0
	r = _blow(0, "cut", Vector2(0, 1))
	_ok(str(r["events"]).contains("ward broken"), "... and the next blocked cut breaks the guard", str(r["events"]))

	# --- a touch that meets a guard costs the one who threw it
	_d.call("_start")
	b = _bout()
	_until(Bout.FIGHT)
	r = _blow(0, "touch", Vector2(0, 1))
	_ok(str(r["events"]).contains("turned a weak cut") and r["damage"] == 0.0 and absf(r["posture"]) < 0.001 and b.health == [100.0, 100.0],
		"a cut too weak to wound, met by a guard, is turned aside: no damage and no posture lost", "%s posture %.3f" % [r["events"], r["posture"]])
	_ok(r["a_open_ticks"] >= int(d.WEAK_OPEN * 120.0) - 3 and r["a_open_ticks"] <= int(d.WEAK_OPEN * 120.0) + 3, "... and the one who threw it stands open for %.2f s" % d.WEAK_OPEN,
		"%.3f s" % (r["a_open_ticks"] * DT))
	r = _blow(0, "cut", Vector2(0, 1))
	_ok(str(r["events"]).contains("blocked") and not str(r["events"]).contains("turned") and r["posture"] > 0.05 and r["a_open_ticks"] == 0,
		"a real cut into the same guard is an ordinary block: posture lost, nobody opened", "%s posture %.3f" % [r["events"], r["posture"]])

	# --- posture pressure: the guard recovers only when it is down and has been left alone for a while
	_d.call("_start")
	b = _bout()
	_until(Bout.FIGHT)
	_ok(_who[0].tiring and _who[1].tiring and _who[0].keeps_run and _who[1].keeps_run, "the health mode's posture pressure is on for both fighters")
	_face(0, Vector2(0, 1), Vector2(0, 1))
	_who[1].posture = 0.5
	_ticks(360)
	_ok(absf(_who[1].posture - 0.5) < 0.001, "posture does not recover while the ward is held up (3 s)", "%.3f" % _who[1].posture)
	(_inp[1] as W.Inp).ward = false
	_ticks(360)
	_ok(absf(_who[1].posture - 0.62) < 0.01, "... and recovers with the ward down (0.04 a second)", "%.3f" % _who[1].posture)
	r = _blow(0, "cut", Vector2(0, 1))
	(_inp[1] as W.Inp).ward = false
	var after_block: float = _who[1].posture
	_ticks(int(W.POSTURE_REST * 120.0) - 100)       # (_blow looked on for 0.75 s after the block already)
	_ok(absf(_who[1].posture - after_block) < 0.001 and r["posture"] > 0.05, "after a block it does not recover for %.1f s, ward down or not" % W.POSTURE_REST, "%.3f then %.3f" % [after_block, _who[1].posture])
	_ticks(240)
	_ok(_who[1].posture > after_block + 0.04, "... and then it does", "%.3f" % _who[1].posture)
	# a run of cuts that is used up stays used up through a knock; after a single cut the knock gives a fresh start
	_who[0].chain = 2
	_who[0].chain_t = 0.3
	_who[0].knocked(Vector3(1, 0, 0), 6.0, 0.35)
	var kept: int = _who[0].chain
	_ticks(60)
	_ok(kept == 2 and _who[0].chain == 2 and _who[0].next_cut() == "spent", "a used-up run of cuts stays used up when its owner is hit", "%d, next cut %s" % [kept, _who[0].next_cut()])
	_ticks(160)
	_ok(_who[0].next_cut() != "spent", "... until a second after the sword answers again", _who[0].next_cut())
	_who[0].chain = 1
	_who[0].chain_t = 0.3
	_who[0].knocked(Vector3(1, 0, 0), 6.0, 0.35)
	_ok(_who[0].chain == 0, "after a single cut, being hit gives a fresh start")
	_ticks(120)

	# --- the end, the end screen, play again
	_d.call("_start")
	b = _bout()
	_until(Bout.FIGHT)
	Session.last_result = {}
	b.health[1] = 20.0
	b.health[0] = 62.0
	r = _blow(0, "cut")
	_ok(b.phase == Bout.MATCH_END and b.winner == 0 and b.health[1] == 0.0, "the rival's bar is empty: the fight is over, you win", "phase %s" % Bout.PHASE_NAMES[b.phase])
	_ok(Session.last_result == {"mode": "health", "won": true, "level": 0, "detail": "62 health left"}, "Session.last_result is filled", str(Session.last_result))
	_ok(not b.end_shown(), "the end screen waits a moment after the last blow")
	_ticks(int(Bout.END_BEAT * 120.0) + 12)
	_ok(b.end_shown(), "... then it is up")
	_who[0].recover(Vector3(0, 0, 0.7), Vector3(0, 0, -1))
	_who[1].recover(Vector3(0, 0, -0.7), Vector3(0, 0, 1))
	_who[1].show(Vector2(0, 1), 0.0, 0.0, 0.0)
	cut_seen = false
	var foe: W.Inp = _inp[1]
	for tick in 240:
		foe.cut = tick > 4
		foe.stroke = (Vector2(0, -1) - _who[1].cur).limit_length(18.0 / 120.0) if tick > 4 else Vector2.ZERO
		_ticks(1)
		cut_seen = cut_seen or _who[1].mode == W.CUT
	foe.cut = false
	foe.stroke = Vector2.ZERO
	_ok(not cut_seen and b.health == [62.0, 0.0] and b.ignored == 0, "after the end nothing can be cut")
	_key(KEY_ESCAPE)
	_ok(d.get("_paused") and _left == 0, "launched directly: ESC on the end screen pauses, as before (no hub to go to)")
	_key(KEY_ESCAPE)
	_ok(not d.get("_paused"), "... and ESC again resumes")
	_who[0].posture = 0.4
	_key(KEY_ENTER)
	_ok(b.phase == Bout.INTRO and b.health == [100.0, 100.0] and b.hits == [0, 0] and b.winner == -1 and b.open_t == [0.0, 0.0] and b.mercy_t == [0.0, 0.0]
		and _who[0].posture == 1.0 and _who[1].posture == 1.0 and _who[0].wounds == 0 and _who[1].wounds == 0
		and _who[0].pos.distance_to(Vector3(0, 0, 1.6)) < 0.01 and _who[1].pos.distance_to(Vector3(0, 0, -1.6)) < 0.01 and _who[0].mode == W.READY,
		"ENTER fights again: health, posture, openings and places all as at the start")
	_until(Bout.FIGHT)
	r = _blow(1, "cut")
	_d.call("_break_guard", 0, 1, Vector3(0, -1, 1))
	_key(KEY_R)
	b = _bout()
	_ok(b.phase == Bout.INTRO and b.health == [100.0, 100.0] and b.open_t == [0.0, 0.0] and _who[0].posture == 1.0, "R mid-fight starts over, everything cleared")
	_until(Bout.FIGHT)
	_ok(_put(0, 0.8) == 25.0, "... and nothing of the old fight reaches into the new one (no opening left over)")
	# the loser's side: the rival empties your bar
	_d.call("_start")
	b = _bout()
	_until(Bout.FIGHT)
	b.health[0] = 5.0
	r = _blow(1, "touch")
	_ok(b.phase == Bout.MATCH_END and b.winner == 1 and Session.last_result["won"] == false and Session.last_result["detail"] == "100 health left",
		"a touch can be the last blow; the rival wins: DEFEAT", str(Session.last_result))

	# --- from the hub and back (the hub scene is not needed: the call to Session.to_hub is behind a seam here)
	_ok(d.call("_wants_title", false, false) and not d.call("_wants_title", false, true) and not d.call("_wants_title", true, false),
		"the title overlay: on a direct launch only, never when the hub started the fight")
	d.set("_from_hub", true)
	_ticks(int(Bout.END_BEAT * 120.0) + 12)
	_key(KEY_ENTER)
	b = _bout()
	_ok(b.phase == Bout.INTRO and b.health == [100.0, 100.0] and _left == 0, "from the hub, the end screen: ENTER fights again")
	_until(Bout.FIGHT)
	b.health[1] = 10.0
	_blow(0, "cut")
	_ok(b.phase == Bout.MATCH_END and _left == 0, "(a fight won)")
	_key(KEY_ESCAPE)
	_ok(_left == 1 and not d.get("_paused") and Session.last_result["mode"] == "health" and Session.last_result["won"] == true and Session.last_result["level"] == 0
		and Session.last_result.has("detail") and Session.last_result.size() == 4, "from the hub, the end screen: ESC goes back to the hub, the result filled", str(Session.last_result))
	# the pause screen's "return to the grounds"
	_d.call("_start")
	b = _bout()
	_until(Bout.FIGHT)
	_ticks(60)
	_key(KEY_ESCAPE)
	_ok(d.get("_paused") and _left == 1, "from the hub, in the fight: ESC pauses")
	_key(KEY_P)
	_ok(not d.get("_paused") and _left == 1, "... P goes back to the duel")
	_key(KEY_ESCAPE)
	_key(KEY_ESCAPE)
	_ok(_left == 2 and Session.last_result == {"mode": "health", "won": false, "level": 0, "detail": "left the fight"}, "... ESC on the pause screen returns to the grounds; a fight walked out of is not won",
		str(Session.last_result))
	d.set("_paused", false)
	# launched directly, the pause screen is as it was
	d.set("_from_hub", false)
	_key(KEY_ESCAPE)
	_key(KEY_ESCAPE)
	_ok(not d.get("_paused") and _left == 2, "launched directly: ESC pauses and ESC resumes, as before")
	# practice from the hub: no bout, and the way back is there too
	d.set("_from_hub", true)
	d.set("_practice", true)
	_d.call("_start")
	_ok(d.get("_bout") == null, "practice: no bout")
	_key(KEY_ESCAPE)
	_key(KEY_ESCAPE)
	_ok(_left == 3 and Session.last_result["detail"] == "practice" and Session.last_result["won"] == false, "practice from the hub: ESC, ESC returns as well", str(Session.last_result))
	d.set("_paused", false)
	# the real call, with no seam in the way, as the very last step (it takes this scene out of the tree; the run quits
	# straight after, before the hub is built): Session.to_hub() is what _leave() ends in, and it says so by clearing from_hub
	d.set("_leave_seam", Callable())
	d.set("_practice", false)
	Session.from_hub = true
	var tree := d.get_tree()
	tree.paused = true
	_key(KEY_ESCAPE)
	_key(KEY_ESCAPE)
	_ok(_left == 3 and Session.from_hub == false and not tree.paused and Session.last_result["detail"] == "practice" and not d.is_inside_tree(),
		"without the seam: Session.to_hub() is called for real (from_hub cleared, the tree unpaused, this scene left)",
		"from_hub=%s in tree=%s" % [Session.from_hub, d.is_inside_tree()])
	print("health test: %d failed" % _fails)
	return _fails
