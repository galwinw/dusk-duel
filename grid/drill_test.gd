extends RefCounted
## --drill-test (headless): the practice lessons (grid/drill.gd) and their menu, through the real fight loop. A scripted
## student plays fighter 0: it blocks the cell the lesson says the blow arrives in, presses the parry key on the first
## tick of the blow, and cuts back after a parry; in "you are parried" it cuts HIGH to LOW and then holds its block.
## Prints what the lessons said, then PASS / FAIL lines; run() returns the number of failures.
##
##   godot --headless --path . res://grid/grid_duel.tscn -- --drill-test

const W := preload("res://grid/grid_swordsman.gd")
const R := preload("res://grid/rival.gd")
const DT := 1.0 / 120.0


class Student extends RefCounted:
	const S := preload("res://grid/grid_swordsman.gd")
	const L := preload("res://grid/rival.gd")
	var drill: Drill
	var _saw := false
	var _t := 0.0
	var _to := Vector2(9, 9)
	var push := Vector2.ZERO      # (pictures: the mouse during the parry)

	func level_name() -> String:
		return "STUDENT"

	func heard(_mine: bool, _what: String) -> void:
		pass

	func think(me: GridSwordsman, foe: GridSwordsman, x: S.Inp, dt: float, _rule: int, _fight: bool) -> void:
		_t += dt
		x.move = Vector2.ZERO
		x.stroke = Vector2.ZERO
		x.cut = false
		x.ward = false
		x.thrust = false
		x.parry = false
		if drill.id == "ride":
			var phase := fmod(_t, 2.6)
			if me.pushed_t < 1.3:
				x.ward = true
			elif phase < 1.0:
				x.stroke = (Vector2(0, 1) - me.cur).limit_length(9.0 * dt)
			elif phase < 1.5:
				x.cut = true
				x.stroke = (Vector2(0, -1) - me.cur).limit_length(18.0 * dt)
			else:
				x.ward = true
				x.stroke = (Vector2(0, 1) - me.cur).limit_length(9.0 * dt)
			return
		var coming := foe.mode in [S.CUT, S.THRUST]
		if drill.state == 3 and drill.get("_res") == "parry" and me.mode in [S.READY, S.WARD, S.CUT, S.REST]:
			# the counter: the first line there is from where the blade ended
			if _to.x > 8.0:
				var lines: Array = L.lines_from(Vector2(me.cell))
				_to = lines[0] if not lines.is_empty() else Vector2(1, 1)
			x.cut = me.mode != S.REST
			x.stroke = (_to - me.cur).limit_length(18.0 * dt)
			return
		_to = Vector2(9, 9)
		x.ward = true
		x.stroke = (drill.arrive - me.cur).limit_length(12.0 * dt)
		x.parry = coming and not _saw and me.mode == S.WARD
		if me.mode == S.PARRY:
			x.stroke = push * 0.05
		_saw = coming


var _fails := 0
var _d: Node


func _ok(cond: bool, what: String, detail := "") -> void:
	print("%s  drill: %s%s" % ["PASS" if cond else "FAIL", what, ("  [" + detail + "]") if detail != "" else ""])
	if not cond:
		_fails += 1


func _ticks(n: int) -> void:
	for k in n:
		_d.call("_physics_process", DT)
		_d.set("_stop", 0.0)


func _key(code: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	_d.call("_unhandled_input", ev)


## Play lesson `id` for `seconds` with the student; returns the Drill and every different thing it said.
func _play(id: String, seconds: float) -> Dictionary:
	_d.call("_pick_drill", Drill.index_of(id))
	var drill: Drill = _d.get("_drill")
	var student := Student.new()
	student.drill = drill
	var pilots: Array = _d.get("_pilot")
	pilots[0] = student
	var heard := {}
	for k in int(seconds / DT):
		_ticks(1)
		if drill.said != "":
			heard[drill.said] = true
		if drill.said2 != "":
			heard[drill.said2] = true
	print("  %s: %s" % [id, drill.tally()])
	if OS.get_cmdline_user_args().has("--drill-log"):
		print("      log: ", _d.get("_log"))
	for line: String in heard:
		print("      " + line)
	return {"drill": drill, "heard": heard}


func _said(r: Dictionary, part: String) -> bool:
	for line: String in r["heard"]:
		if line.contains(part):
			return true
	return false


func run(d: Node) -> int:
	_d = d
	# ---------------------------------------------------------------- the menu
	_d.call("_open_menu")
	_ok(_d.get("_drill_menu"), "the practice menu opens, and nothing moves while it is up")
	var pos: Vector3 = (_d.get("who") as Array)[1].pos
	_ticks(30)
	_ok((_d.get("who") as Array)[1].pos == pos, "... (nothing moved)")
	_key(KEY_S)
	_key(KEY_ENTER)
	_ok(not _d.get("_drill_menu") and _d.get("_drill_id") == Drill.LIST[1]["id"] and _d.get("_drill") != null, "S then ENTER starts the second lesson", str(_d.get("_drill_id")))
	_key(KEY_TAB)
	_ok(_d.get("_drill_menu"), "TAB brings the menu back")
	_key(KEY_4)
	_ok(not _d.get("_drill_menu") and _d.get("_drill_id") == Drill.LIST[3]["id"], "a number starts that lesson at once", str(_d.get("_drill_id")))
	_ok(_d.get("_bout") == null, "practice has no bout and no score")
	# ---------------------------------------------------------------- the lessons
	var r := _play("cut", 30.0)
	var dr: Drill = r["drill"]
	_ok(dr.reps >= 7 and dr.parries >= dr.reps - 1 and dr.counters >= dr.parries - 2, "the cut from above: a student who presses F in time parries every cut and lands the counters", dr.tally())
	_ok(_said(r, "PARRIED.") and _said(r, "Your counter LANDED"), "... and is told so")
	r = _play("counter", 36.0)
	dr = r["drill"]
	_ok(dr.parries >= 6 and _said(r, "held its block") and _said(r, "slid its block") and _said(r, "forced its block back"), "push and counter: it defends in its three ways", dr.tally())
	_ok(dr.counters < dr.parries, "... and not every counter lands any more", dr.tally())
	r = _play("lines", 30.0)
	dr = r["drill"]
	_ok(dr.reps >= 6 and dr.parries >= dr.reps - 2, "any line: the block in the cell the lesson lights parries the cut", dr.tally())
	r = _play("thrust", 30.0)
	dr = r["drill"]
	_ok(dr.reps >= 6 and dr.parries >= dr.reps - 1 and dr.counters >= dr.parries - 2, "the thrust: parried, and the counter after it lands", dr.tally())
	r = _play("feint", 45.0)
	dr = r["drill"]
	_ok(dr.reps >= 8 and _said(r, "THE FEINT DREW YOUR PARRY") and dr.parries < dr.reps, "feints: a student who presses F at every start is drawn by the feints", dr.tally())
	_ok(dr.parries >= 2, "... and still parries the cuts that are real", dr.tally())
	r = _play("ride", 40.0)
	dr = r["drill"]
	_ok(dr.parries >= 5 and dr.reps >= 5, "you are parried: every cut is parried, pushed, and countered", dr.tally())
	_ok(dr.counters >= 1 and dr.counters < dr.reps, "... a held block stops some counters and not others", dr.tally())
	# ---------------------------------------------------------------- the free dummies
	for k in [6, 7, 8]:
		_d.call("_pick_drill", k)
		_ticks(240)
		_ok(_d.get("_drill") == null and _d.get("_mode") == int(Drill.LIST[k]["free"]) and _d.get("_bout") == null, "%s: the old dummy, no lesson, no bout" % Drill.LIST[k]["name"])
	print("")
	print("drill test: %d failed" % _fails)
	return _fails
