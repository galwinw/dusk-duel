extends RefCounted
## --parry-test (headless): the parry on a key, its push, and what both fighters can do after it, through the real
## fight loop of grid_duel.gd (real cuts, the real contact code). Prints PASS / FAIL lines for the rules, then a table:
## for each push direction and each thing the parried fighter might do, the best the parrier can get out of it.
##
##   godot --headless --path . res://grid/grid_duel.tscn -- --parry-test [--parry=freeze|flick|lean] [--table=short|full|none]
##
## Fighter 0 attacks and is parried; fighter 1 wards, parries and counters. Both inputs are written here.

const W := preload("res://grid/grid_swordsman.gd")
const DT := 1.0 / 120.0
const HAND := 12.0              # cells / s: a quick human hand moving a stance or a ward
const FLICK := 18.0             # ... and drawing a cut
const GO := 40                  # the tick the attack is launched at
const REACT := 0.20             # s: the parried fighter starts moving its ward this long after the push
const RANK := ["nothing", "parried back", "clean block", "costly block", "touch", "guard broken", "HIT", "HEAVY HIT"]
const PUSHES := [["none given", Vector2.ZERO], ["left", Vector2(-1, 0)], ["right", Vector2(1, 0)], ["down", Vector2(0, -1)],
	["down-left", Vector2(-1, -1)], ["down-right", Vector2(1, -1)], ["up", Vector2(0, 1)], ["up-left", Vector2(-1, 1)], ["up-right", Vector2(1, 1)]]
const POLICIES := ["frozen", "fights the push", "rides: holds there", "rides: reads the line", "dashes out"]

var _fails := 0
var _d: Node
var _who: Array[GridSwordsman]
var _inp: Array
var _events: Array


func _ok(cond: bool, what: String, detail := "") -> void:
	print("%s  parry: %s%s" % ["PASS" if cond else "FAIL", what, ("  [" + detail + "]") if detail != "" else ""])
	if not cond:
		_fails += 1


func _bout() -> Bout:
	return _d.get("_bout")


func _ticks(n: int) -> void:
	for k in n:
		_d.call("_physics_process", DT)
		_d.set("_stop", 0.0)        # the frozen moment is for the eye and the hand: the rules do not need it


func _clear(i: int) -> void:
	var x: W.Inp = _inp[i]
	x.cut = false
	x.ward = false
	x.thrust = false
	x.parry = false
	x.dash = false
	x.jump = false
	x.stroke = Vector2.ZERO
	x.move = Vector2.ZERO


## Both stood at fighting distance: 0 in `from`, settled; 1 warding `ward`.
func _face(from: Vector2, ward: Vector2) -> void:
	var b := _bout()
	var n := 0
	while b.phase != Bout.FIGHT and n < 3000:
		_ticks(1)
		n += 1
	b.health[0] = 100.0
	b.health[1] = 100.0
	var gap: float = _d.get("_gap")
	_who[0].place(Vector3(0, 0, gap * 0.5), Vector3(0, 0, -1))
	_who[1].place(Vector3(0, 0, -gap * 0.5), Vector3(0, 0, 1))
	_who[0].show(from, 0.0, 0.0, 0.0)
	_who[1].show(ward, 0.0, 0.0, 1.0)
	_who[1].mode = W.WARD
	_clear(0)
	_clear(1)
	(_inp[1] as W.Inp).ward = true
	_d.set("push_script", [null, null])
	_d.set("_parried", {})
	_events.clear()


func _has(i: int, what: String) -> bool:
	for ev: Array in _events:
		if int(ev[0]) == i and String(ev[1]).begins_with(what):
			return true
	return false


## Fighter 0 attacks (a cut HIGH to LOW, or a thrust from MIDDLE) at tick GO; fighter 1, warding the cell it arrives in,
## presses the parry key at tick `f` (-1: never) and pushes `push` (null: whatever its aim gives). Runs until the push is
## made (true) or 90 ticks are over.
func _attack(thrust: bool, f: int, push: Variant = null, ward := Vector2(9, 9)) -> bool:
	var cell := Vector2(0, 0) if thrust else Vector2(0, 1)
	_face(cell, cell if ward.x > 8.0 else ward)
	_d.set("push_script", [null, push])
	var a: W.Inp = _inp[0]
	var p: W.Inp = _inp[1]
	for tick in 130:
		if thrust:
			a.thrust = tick == GO
		else:
			a.cut = tick >= GO and _who[0].mode in [W.READY, W.CUT]
			a.stroke = (Vector2(0, -1) - _who[0].cur).limit_length(FLICK * DT) if a.cut else Vector2.ZERO
		p.parry = tick == f
		_ticks(1)
		if _has(1, "push"):
			_clear(0)
			_clear(1)
			return true
	_clear(0)
	_clear(1)
	return false


## The tick at which the attack of _attack() meets the guard (no parry pressed).
func _contact_tick(thrust: bool) -> int:
	var cell := Vector2(0, 0) if thrust else Vector2(0, 1)
	_face(cell, cell)
	var a: W.Inp = _inp[0]
	for tick in 130:
		if thrust:
			a.thrust = tick == GO
		else:
			a.cut = tick >= GO and _who[0].mode in [W.READY, W.CUT]
			a.stroke = (Vector2(0, -1) - _who[0].cur).limit_length(FLICK * DT) if a.cut else Vector2.ZERO
		_ticks(1)
		if not _events.is_empty():
			_clear(0)
			return tick
	_clear(0)
	return -1


## After the push: the parrier (1) steps its sword to `step` (or not: Vector2(9, 9)) and cuts to `to`; the parried
## fighter (0) follows `policy` (`read`: the cell it wards when it reads the line). Returns {what, t, threat}.
func _exchange(policy: String, step: Vector2, to: Vector2, read := Vector2(9, 9)) -> Dictionary:
	var a: W.Inp = _inp[0]
	var p: W.Inp = _inp[1]
	var me := _who[1]
	var foe := _who[0]
	var pushed_at := foe.cur
	var against := (pushed_at - foe.mom * 1.2).clamp(Vector2(-1, -1), Vector2(1, 1)).round()
	var stepped := step.x > 8.0
	var cut_done := false
	var began := false
	var threat := Vector2(9, 9)
	var out := {"what": "nothing", "t": -1.0, "threat": threat}
	var start := _events.size()
	for tick in 170:
		var t := tick * DT
		# --- the parried fighter
		a.ward = policy != "frozen" and policy != "dashes out"
		a.stroke = Vector2.ZERO
		a.dash = false
		a.move = Vector2.ZERO
		if t >= REACT:
			if policy == "fights the push":
				a.stroke = (against - foe.cur).limit_length(HAND * DT)
			elif policy == "rides: reads the line" and read.x < 8.0:
				a.stroke = (read - foe.cur).limit_length(HAND * DT)
			elif policy == "dashes out":
				a.move = Vector2(0, -1)
				a.dash = tick == int(REACT / DT)
				a.ward = true
		# --- the parrier
		p.stroke = Vector2.ZERO
		p.cut = false
		if not stepped:
			p.stroke = (step - me.cur).limit_length(HAND * DT)
			if me.p.distance_to(step) < 0.12 and me.structure >= 0.69:
				stepped = true
		elif not cut_done:
			p.cut = true
			p.stroke = (to - me.cur).limit_length(FLICK * DT)
			if me.mode == W.CUT:
				began = true
				threat = W.threat(me.cut_from, me.cut_dir)
			elif began:
				cut_done = true
		_ticks(1)
		# --- what came of it
		for k in range(start, _events.size()):
			var who: int = _events[k][0]
			var what: String = _events[k][1]
			var got := ""
			if who == 1:
				if what.begins_with("heavy"):
					got = "HEAVY HIT"
				elif what.begins_with("cut"):
					got = "HIT"
				elif what.begins_with("touch"):
					got = "touch"
				elif what == "ward broken":
					got = "guard broken"
				elif what == "blocked (off height)":
					got = "costly block"
				elif what == "blocked":
					got = "clean block"
			elif what == "parry" or what == "turned a weak cut":
				got = "parried back"
			if got != "" and RANK.find(got) > RANK.find(out["what"]):
				out["what"] = got
				if out["t"] < 0.0:
					out["t"] = t
		start = _events.size()
		if cut_done and tick > 20 and me.mode != W.CUT and out["what"] != "nothing":
			break
		if cut_done and me.mode == W.READY:
			break
	out["threat"] = threat
	_clear(0)
	_clear(1)
	return out


## Fighter 0 feints HIGH to LOW; fighter 1, blocking HIGH, takes it for a cut and presses the key `late` seconds after
## the feint began (0: at once; REACT: a person's reaction). Then 0 takes the stance `from` and cuts to `to` as soon as
## its grip is back. 1's block is locked in HIGH until the parry lets go; then it stays there, or goes to the cell the
## real cut arrives in (a perfect read, at a hand's speed). Returns what the real cut came to and how long after the
## lock ended it landed (negative: it landed inside the lock).
func _feint(policy: String, from: Vector2, to: Vector2, late: float) -> Dictionary:
	_face(Vector2(0, 1), Vector2(0, 1))
	var a: W.Inp = _inp[0]
	var p: W.Inp = _inp[1]
	var foe := _who[0]
	var me := _who[1]
	var stage := 0
	var feint_at := -1
	var key_at := -1
	var free_at := -1
	var th := W.threat(from, (to - from).normalized())
	var cover := Vector2(clampf(roundf(th.x), -1, 1), clampf(roundf(th.y), -1, 1))
	var out := {"what": "nothing", "t": -1.0, "margin": 0.0, "cover": _name(cover), "moved": false}
	for tick in 360:
		a.stroke = Vector2.ZERO
		a.cut = false
		p.stroke = Vector2.ZERO
		p.parry = false
		p.ward = true
		match stage:
			0:
				if tick >= GO:
					a.cut = foe.mode == W.READY
					a.stroke = (Vector2(0, -1) - foe.cur).limit_length(FLICK * DT)
					if foe.mode == W.CUT:
						stage = 1          # let go on the first tick of the wind-up: a feint
						feint_at = tick
			1:
				a.stroke = (from - foe.cur).limit_length(HAND * DT)
				if foe.mode == W.READY and foe.p.distance_to(from) < 0.12 and foe.structure >= 0.69:
					stage = 2
			2:
				a.cut = true
				a.stroke = (to - foe.cur).limit_length(FLICK * DT)
				if foe.mode == W.REST or foe.mode == W.OPEN:
					stage = 3
		if feint_at >= 0 and key_at < 0 and (tick - feint_at) * DT >= late:
			p.parry = true
			key_at = tick
		if key_at >= 0 and tick > key_at + 2 and me.mode != W.PARRY:
			if free_at < 0:
				free_at = tick
			if policy != "keeps the block where it is":
				p.stroke = (cover - me.cur).limit_length(HAND * DT)
		elif key_at >= 0 and policy != "keeps the block where it is":
			p.stroke = (cover - me.cur).limit_length(HAND * DT)      # (pulling at it inside the lock: nothing may move)
			out["moved"] = out["moved"] or (me.mode == W.PARRY and me.cell != Vector2i(0, 1))
		_ticks(1)
		for ev: Array in _events:
			var what: String = ev[1]
			var got := ""
			if int(ev[0]) == 0:
				got = "HEAVY HIT" if what.begins_with("heavy") else ("HIT" if what.begins_with("cut") else ("touch" if what.begins_with("touch") else (
					"costly block" if what == "blocked (off height)" else ("clean block" if what == "blocked" else ("HIT" if what.begins_with("beat a loose") else "")))))
			if got != "" and RANK.find(got) > RANK.find(out["what"]):
				out["what"] = got
				out["t"] = (tick - feint_at) * DT
				out["margin"] = (tick - free_at) * DT if free_at >= 0 else -1.0
		if stage == 3 and tick > key_at + 30:
			break
	_clear(0)
	_clear(1)
	return out


func _name(c: Vector2) -> String:
	return W.CELL_NAMES[int(c.y) + 1][int(c.x) + 1]


## Every plan of the parrier from the cell its blade ended in: [step or (9, 9), to].
func _plans(from: Vector2) -> Array:
	var out: Array = []
	var starts: Array = [Vector2(9, 9)]
	for d: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		var s := from + d
		if absf(s.x) <= 1.0 and absf(s.y) <= 1.0:
			starts.append(s)
	for s: Vector2 in starts:
		var at := from if s.x > 8.0 else s
		for gy in [1, 0, -1]:
			for gx in [-1, 0, 1]:
				var to := Vector2(gx, gy)
				if to.distance_to(at) < 1.9 or (at.x != 0.0 and to.x == at.x):
					continue        # (too short to wound, or down its own side: it never crosses the body)
				out.append([s, to])
	return out


func _table(thrust: bool, f: int, mode: String) -> void:
	print("")
	print("=== after a parried %s (parry aim %s): the best the parrier gets, by push and by what the parried fighter does" % [
		"THRUST (warded MIDDLE)" if thrust else "CUT (HIGH to LOW, warded HIGH)", W.AIM_NAMES[W.parry_aim]])
	print("    the parried fighter's ward moves at %.0f cells/s from %.2f s after the push; 'reads the line' = it wards the very cell the counter arrives in" % [HAND, REACT])
	for push: Array in PUSHES:
		var dir: Variant = null if (push[1] as Vector2) == Vector2.ZERO else push[1]
		if not _attack(thrust, f, dir):
			print("  push %-11s the parry did not happen" % push[0])
			continue
		var mine := Vector2(_who[1].cell)
		var theirs := Vector2(_who[0].cell)
		var plans := _plans(mine)
		var rows := {}
		for policy: String in POLICIES:
			rows[policy] = {"now": {"what": "nothing", "t": -1.0, "plan": ""}, "step": {"what": "nothing", "t": -1.0, "plan": ""}, "guaranteed": 0, "n": 0}
		for plan: Array in plans:
			var step: Vector2 = plan[0]
			var to: Vector2 = plan[1]
			var kind := "now" if step.x > 8.0 else "step"
			var text := ("" if step.x > 8.0 else "step to %s, " % _name(step)) + "cut to %s" % _name(to)
			var read := Vector2(9, 9)
			for policy: String in POLICIES:
				_attack(thrust, f, dir)
				var r := _exchange(policy, step, to, read)
				if policy == "frozen":
					var th: Vector2 = r["threat"]
					read = Vector2(clampf(roundf(th.x), -1, 1), clampf(roundf(th.y), -1, 1)) if th.x < 8.0 else Vector2(9, 9)
				var best: Dictionary = rows[policy][kind]
				if RANK.find(r["what"]) > RANK.find(best["what"]) or (r["what"] == best["what"] and r["t"] >= 0.0 and r["t"] < float(best["t"])):
					best["what"] = r["what"]
					best["t"] = r["t"]
					best["plan"] = text
				if mode == "full":
					print("      %-11s %-22s %-34s %-13s %s" % [push[0], policy, text, r["what"], ("%.2f s" % r["t"]) if r["t"] >= 0.0 else ""])
		print("  push %-11s parrier's blade ends %-11s their sword ends %-11s (%d plans tried)" % [push[0], _name(mine), _name(theirs), plans.size()])
		for policy: String in POLICIES:
			var now: Dictionary = rows[policy]["now"]
			var st: Dictionary = rows[policy]["step"]
			print("      %-22s cut at once: %-13s %-7s %-30s step, then cut: %-13s %-7s %s" % [policy,
				now["what"], ("%.2f s" % now["t"]) if now["t"] >= 0.0 else "", now["plan"] if now["what"] != "nothing" else "",
				st["what"], ("%.2f s" % st["t"]) if st["t"] >= 0.0 else "", st["plan"] if st["what"] != "nothing" else ""])


func run(d: Node) -> int:
	_d = d
	_who = d.get("who")
	_inp = d.get("inp")
	_events = d.get("_events")
	var table := "short"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--table="):
			table = arg.trim_prefix("--table=")
	# ---------------------------------------------------------------- the key and its timing
	var hit: Array = [_contact_tick(false), _contact_tick(true)]
	_ok(hit[0] > GO and hit[1] > GO, "a cut and a thrust reach the ward", "contact %.3f s after the cut is drawn, %.3f s after the thrust is pressed" % [(hit[0] - GO) * DT, (hit[1] - GO) * DT])
	var good: Array = [[], []]
	for kind in 2:
		for f in range(int(hit[kind]) - 45, int(hit[kind]) + 3):
			if _attack(kind == 1, f):
				good[kind].append(f)
	var win: Array = [0.0, 0.0]
	for kind in 2:
		var g: Array = good[kind]
		win[kind] = 0.0 if g.is_empty() else (int(g[-1]) - int(g[0]) + 1) * DT
		_ok(not g.is_empty() and absf(win[kind] - W.PARRY_WINDOW) < 0.03 and int(g[-1]) <= int(hit[kind]),
			"F catches a %s pressed up to %.2f s before it arrives, and not earlier" % ["thrust" if kind == 1 else "cut", W.PARRY_WINDOW],
			"works from %.3f to %.3f s before contact" % [(int(hit[kind]) - int(g[0])) * DT if not g.is_empty() else -1.0, (int(hit[kind]) - int(g[-1])) * DT if not g.is_empty() else -1.0])
	var f_cut: int = int(hit[0]) - 10
	var f_thrust: int = int(hit[1]) - 6
	# a ward that only arrives in time is a block now, not a parry
	_attack(false, -1)
	_ok(not _has(1, "parry") and _has(0, "blocked"), "no key, no parry: the cut is blocked", str(_events))
	# one cell off: an ordinary costly block, key or no key
	_attack(false, f_cut, null, Vector2(0, 0))
	_ok(not _has(1, "parry") and _has(0, "blocked (off height)"), "the key with the ward one cell off: a costly block, no parry", str(_events))
	# ---------------------------------------------------------------- the push
	_ok(_attack(false, f_cut, Vector2(-1, 0)), "a parried cut is pushed where the parrier sends it")
	var a := _who[0]
	var p := _who[1]
	_ok(a.mode == W.OPEN and a.p.x > 0.9 and a.cell.x == 1 and a.mom.x > 0.9, "... on the attacker's grid, mirrored (pushed to the parrier's left = to its own right)", "sword %s cell %s" % [a.p, a.cell])
	var ends := Vector2i(-1, 1) if W.parry_follow else Vector2i(0, 1)
	_ok(p.cell == ends and p.p.distance_to(Vector2(ends)) < 0.05 and p.cur.distance_to(Vector2(ends)) < 0.05 and p.mode in [W.READY, W.WARD] and p.earned > 0.0, "... and the parrier's blade %s, the counter earned" % ("ends where it pushed" if W.parry_follow else "stays in the cell it parried in"), "cell %s" % p.cell)
	var stun := 0
	while a.mode == W.OPEN and stun < 100:
		_ticks(1)
		stun += 1
	_ok(absf(stun * DT - W.PUSH_STUN) < 0.02, "the pushed sword answers nothing for %.2f s" % W.PUSH_STUN, "%.3f s" % (stun * DT))
	_ok(_attack(false, f_cut), "no direction given: the cut is pushed straight back the way it came")
	var d0: Dictionary = d.get("last_push")
	_ok(not d0["given"] and (d0["dir"] as Vector2).y > 0.9, "... (up, for a cut that came down)", str(d0["dir"]))
	_ok(_attack(true, f_thrust, Vector2(1, 0)), "a parried thrust is pushed too")
	var far := absf(a.p.x)
	stun = 0
	while a.mode == W.OPEN and stun < 100:
		_ticks(1)
		stun += 1
	_ok(far > 1.2 and absf(stun * DT - W.PUSH_STUN_THRUST) < 0.02, "... further, and it is out for longer (%.2f s)" % W.PUSH_STUN_THRUST, "%.2f cells, %.3f s" % [far, stun * DT])
	# ---------------------------------------------------------------- with the push and against it
	var times := {}
	for way: String in ["with", "across", "against"]:
		_attack(false, f_cut, Vector2(-1, 0))      # their sword ends in SIDE (1, 0), carrying momentum to its right
		var x: W.Inp = _inp[0]
		var target: Vector2 = {"with": Vector2(1, 0), "across": Vector2(1, -1), "against": Vector2(0, 0)}[way]
		if way == "with":
			a.p = Vector2(0.2, 0.0)                # (as if it had a cell to travel with the push: the same distance as the others)
		var n := 0
		var grip := 1.0
		while n < 200:
			x.ward = true
			x.stroke = (target - a.cur).limit_length(FLICK * DT)
			_ticks(1)
			n += 1
			if a.mode == W.WARD:
				grip = minf(grip, a.structure)
				if a.p.distance_to(target) < 0.15:
					break
		times[way] = [n * DT, grip]
		_clear(0)
	_ok(times["with"][0] < times["across"][0] and times["across"][0] < times["against"][0],
		"the ward gets there sooner with the push than across it, and across than against",
		"one cell: with %.2f s, across %.2f s, against %.2f s (from the push)" % [times["with"][0], times["across"][0], times["against"][0]])
	_ok(times["against"][1] < 0.35 and times["with"][1] >= 0.5, "... and against it the grip is loose enough to be beaten aside (under 0.35)",
		"lowest grip on the way: with %.2f, across %.2f, against %.2f" % [times["with"][1], times["across"][1], times["against"][1]])
	# ---------------------------------------------------------------- the parry that catches nothing
	for aim_mode in 3:
		var keep := W.parry_aim
		W.parry_aim = aim_mode
		_face(Vector2(0, 0), Vector2(1, 1))
		var x: W.Inp = _inp[1]
		x.stroke = Vector2(0.3, 0.0) if aim_mode == 2 else Vector2.ZERO      # LEAN: the cursor leans to the right of its cell
		_ticks(1)
		x.stroke = Vector2.ZERO
		_ticks(20)
		var bare := 0
		var total := 0
		var strayed := false
		x.parry = true
		for tick in 90:
			x.stroke = Vector2(0.0, -0.04) if (tick < 30 and p.mode == W.PARRY) or tick == 0 else Vector2.ZERO      # the mouse pulls down all through it
			_ticks(1)
			x.parry = false
			if p.mode == W.PARRY:
				total += 1
				strayed = strayed or p.cell != Vector2i(1, 1) or p.p.distance_to(Vector2(1, 1)) > 0.2
				if not p.warding():
					bare += 1
		_ok(absf(total * DT - W.PARRY_BEAT) < 0.02 and bare == 0 and p.mode == W.WARD,
			"%s: a parry that catches nothing holds the block for %.2f s, a block all the while, then it is free" % [W.AIM_NAMES[aim_mode], W.PARRY_BEAT],
			"%.3f s, %.3f s bare" % [total * DT, bare * DT])
		_ok(p.cell == Vector2i(1, 1) and p.p.distance_to(Vector2(1, 1)) < 0.1 and not strayed, "%s: ... locked in its cell: the mouse does not move it, and nothing carries it away" % W.AIM_NAMES[aim_mode], "cell %s sword %s" % [p.cell, p.p])
		x.parry = true
		_ticks(1)
		x.parry = false
		_ok(p.mode != W.PARRY or aim_mode < 0, "%s: the key cannot be mashed (no second parry for %.2f s from the first)" % [W.AIM_NAMES[aim_mode], W.PARRY_LOCK])
		W.parry_aim = keep
		_clear(1)
	# ---------------------------------------------------------------- the feint that draws the parry
	print("")
	print("=== a feint draws the parry: the block is locked in HIGH for %.2f s from the key, then the real cut comes" % W.PARRY_BEAT)
	print("    key 'at once' = pressed on the first tick of the feint; 'reaction' = %.2f s after it. 'after the lock' = how long the block had been free when the cut landed" % REACT)
	for late: float in [0.0, REACT]:
		for policy: String in ["keeps the block where it is", "goes to the real cut when free"]:
			for line: Array in [["the same line (HIGH to LOW)", Vector2(0, 1), Vector2(0, -1)], ["the next cell (SHOULDER to L. HIDDEN)", Vector2(1, 1), Vector2(-1, -1)], ["the next cell (L. SHOULDER to HIDDEN)", Vector2(-1, 1), Vector2(1, -1)],
					["two cells off (SIDE to L. SIDE)", Vector2(1, 0), Vector2(-1, 0)], ["two cells off (LOW to HIGH)", Vector2(0, -1), Vector2(0, 1)]]:
				var r := _feint(policy, line[1], line[2], late)
				print("  key %-9s %-31s real cut on %-38s arrives %-9s %-13s %s%s" % ["at once" if late == 0.0 else "reaction", policy, line[0], r["cover"], r["what"],
					("%.2f s after the feint, %.2f s after the lock" % [r["t"], r["margin"]]) if r["t"] >= 0.0 else "", "   MOVED IN THE LOCK" if r["moved"] else ""])
				_ok(not r["moved"], "the locked block did not move (%s, %s)" % [policy, line[0]]) if r["moved"] else null
	# ---------------------------------------------------------------- the table
	if table != "none":
		_table(false, f_cut, table)
		_table(true, f_thrust, table)
	print("")
	print("parry test: %d failed" % _fails)
	return _fails
