class_name Drill
extends RefCounted
## PRACTICE: the parry school. One Drill plays fighter 1 through the same input struct as a player or the rival (it is
## installed as GridDuel._pilot[1]) and tells the player, after every repetition, what happened and why: where the F
## key fell against the moment the blow landed, what the push did, what came of the counter.
##
##   cut      the cut from above, on a steady beat; after a parry it stands still
##   counter  the same cut; after a parry it defends: holds its block, slides it across the push, or forces it back
##   lines    cuts from every stance: the block has to be in the cell the cut arrives in first
##   thrust   a thrust from MIDDLE
##   feint    some cuts are feints, and the real cut follows into a parry that caught nothing
##   ride     the player attacks; every cut is parried (on the first tick: no human is that quick) and pushed somewhere,
##            and a counter follows: at once, or after one step to another cell
##
## The LIST entries with "free" are the old practice dummies (GridDuel._mode): no Drill is made for them.

const W := preload("res://grid/grid_swordsman.gd")
const R := preload("res://grid/rival.gd")

const LIST := [
	{"id": "cut", "name": "THE CUT FROM ABOVE", "text": "It cuts straight down on a steady beat. Hold RIGHT MOUSE with your block in HIGH (top middle) and press F just before the cut lands. After a parry it stands still: cut it."},
	{"id": "counter", "name": "PUSH AND COUNTER", "text": "The same cut, but now it defends after your parry: it blocks where you pushed its sword, slides the block, or forces it back. Push one way, then cut where its block is not."},
	{"id": "lines", "name": "ANY LINE", "text": "It cuts from every stance. The stance it shows tells you where the cut will arrive (the bright cell on your grid): put your block there first, then F."},
	{"id": "thrust", "name": "THE THRUST", "text": "It drops its block in MIDDLE and thrusts. Block MIDDLE and press F as the point comes. A parried thrust is pushed far: you get a free cut."},
	{"id": "feint", "name": "FEINTS", "text": "Some of its cuts are feints: it starts and lets go, then cuts for real on another line. A parry that catches nothing locks your block in its cell for a moment, and the real cut goes round it. Learn to wait for the cut that keeps coming."},
	{"id": "ride", "name": "YOU ARE PARRIED", "text": "You attack (LEFT MOUSE, drag across cells). It parries every cut, pushes your sword somewhere and counters. Hold your block and go with the gold arrow to stop the counter."},
	{"id": "free0", "name": "FREE: IT ONLY BLOCKS", "text": "No lesson. It holds one block after another and never attacks. Try cuts, lines and steps.", "free": 0},
	{"id": "free1", "name": "FREE: IT BLOCKS WHAT YOU SHOW", "text": "No lesson. It reads your stance and blocks it. Find the way round.", "free": 1},
	{"id": "free2", "name": "FREE: IT FIGHTS BACK", "text": "No lesson and no score. The rival attacks and defends, at the level set in the hub.", "free": 2},
]

var id := "cut"
var duel: Node
var rng := RandomNumberGenerator.new()
var now := 0.0
var state := 0                 # 0 rest, 1 showing the stance, 2 striking, 3 after  (ride: 0 guard, 1 pushed, 2 step, 3 cut, 4 after)
var t := 0.0                   # seconds in this state
var from := Vector2(0, 1)
var to := Vector2(0, -1)
var thrust := false
var feint := false
var arrive := Vector2(0, 1)    # the cell of the player's grid the blow arrives in
var show_cell := false         # the HUD may light that cell (not in the feint drill's second cut, not in ride)
var eta := -1.0                # seconds until the blow lands, as far as can be foretold (-1: nothing coming)
var last_f := 99.0             # the last repetition: F this long before the blow landed (negative: after; 99: not pressed)
var said := ""                 # what happened, last repetition ...
var said2 := ""                # ... and what came of what followed
var tone := Color(1, 1, 1)
var history: Array = []        # the last repetitions, newest first: [said, said2, tone]
var reps := 0
var parries := 0
var counters := 0              # the player's counters that landed (ride: the drill's counters the player stopped)

var _shown := 0.0
var _show_for := 1.1
var _lead := {false: 0.17, true: 0.06}
var _launch_at := -1.0
var _contact_at := -1.0
var _f_at := -9.0
var _f_was := 9.0
var _res := ""                 # my blow: "", "parry", "blocked", "costly", "hit", "touch", "turned"
var _counter := ""             # what followed: "", "hit", "blocked", "costly", "touch"
var _began := false
var _feinted := false
var _drawn := false            # the feint drew a parry
var _variant := 0
var _pushed_to := Vector2.ZERO
var _push_name := ""
var _slide := Vector2.ZERO
var _foe_cell := Vector2i.ZERO
var _hit_cell := Vector2i.ZERO
var _saw_cut := false
var _plan_step := Vector2(9, 9)
var _rest_for := 0.9


func _init(which: String, seed_value: int) -> void:
	id = which
	rng.seed = seed_value
	said = "ready when you are"


func level_name() -> String:
	return "DRILL"


static func index_of(which: String) -> int:
	for k in LIST.size():
		if LIST[k]["id"] == which:
			return k
	return -1


func title() -> String:
	return LIST[index_of(id)]["name"]


func tally() -> String:
	if id == "ride":
		return "its parries %d     counters you stopped %d of %d" % [parries, counters, reps]
	return "parried %d of %d     counters landed %d" % [parries, reps, counters]


static func dir_name(d: Vector2) -> String:
	var v := "UP" if d.y > 0.35 else ("DOWN" if d.y < -0.35 else "")
	var h := "RIGHT" if d.x > 0.35 else ("LEFT" if d.x < -0.35 else "")
	return (v + ("-" if v != "" and h != "" else "") + h) if v + h != "" else "NOWHERE"


static func cell_name(c: Vector2) -> String:
	return W.CELL_NAMES[clampi(roundi(c.y), -1, 1) + 1][clampi(roundi(c.x), -1, 1) + 1]


func _hand(x: W.Inp, me: GridSwordsman, target: Vector2, rate: float, dt: float) -> void:
	x.stroke = (target - me.cur).limit_length(rate * dt)


## The repetition just reported goes into the history (the pause screen shows the last few).
func _keep() -> void:
	history.push_front([said, said2, tone])
	if history.size() > 5:
		history.pop_back()


func _go(s: int) -> void:
	state = s
	t = 0.0


# ---------------------------------------------------------------- the one entry point

func think(me: GridSwordsman, foe: GridSwordsman, x: W.Inp, dt: float, _rule: int, _fight: bool) -> void:
	now += dt
	t += dt
	x.move = Vector2.ZERO
	x.stroke = Vector2.ZERO
	x.cut = false
	x.ward = false
	x.thrust = false
	x.parry = false
	var gap3 := foe.pos - me.pos
	gap3.y = 0.0
	var gap := gap3.length()
	if gap > 1.6:
		x.move.y = 1.0
	elif gap < 1.25:
		x.move.y = -0.6
	_foe_cell = foe.cell
	# the player's parry key, as it is pressed
	if foe.mode == W.PARRY and foe.parry_t < _f_was:
		_f_at = now - foe.parry_t
		if (feint or _feinted) and _res == "":
			_drawn = true
	_f_was = foe.parry_t if foe.mode == W.PARRY else 9.0
	if id == "ride":
		_ride(me, foe, x, dt, gap)
		return
	if me.mode == W.OPEN and me.mom_t <= 0.0 and state in [1, 2]:
		_go(0)                  # cut out of its stance: start over
		eta = -1.0
	match state:
		0:
			x.ward = true
			_hand(x, me, Vector2.ZERO, 9.0, dt)
			eta = -1.0
			if t >= _rest_for and me.mode in [W.READY, W.WARD]:
				_next()
		1:
			_hand(x, me, from, 9.0, dt)
			var set := me.mode == W.READY and me.p.distance_to(from) < 0.1 and me.structure > (0.7 if _feinted else 0.9)
			_shown = _shown + dt if set else 0.0
			eta = maxf(0.0, _show_for - _shown) + float(_lead[thrust]) if not _feinted else -1.0
			if _shown >= _show_for and gap <= 1.75:
				_launch_at = now
				_began = false
				_go(2)
			elif t > 5.0:
				_go(0)
		2:
			if thrust:
				x.thrust = me.mode == W.READY and not _began
			else:
				x.cut = not (feint and me.mode == W.CUT)
				_hand(x, me, to, 18.0, dt)
			eta = maxf(0.0, float(_lead[thrust]) - (now - _launch_at)) if not (feint or _feinted) else -1.0
			if me.mode in [W.CUT, W.THRUST]:
				_began = true
			elif _began or t > 1.0:
				if feint and _res == "":
					# the feint is out: now the real cut from the same stance, as soon as the grip is back
					feint = false
					_feinted = true
					_shown = 0.0
					_show_for = 0.14
					var lines: Array = R.lines_from(from)
					to = lines[rng.randi() % lines.size()]
					arrive = W.threat(from, (to - from).normalized()).round()
					show_cell = false
					_go(1)
				else:
					_go(3)
			if _res != "":
				_go(3)
		3:
			eta = -1.0
			if _res == "parry":
				if id == "counter":
					# it defends: holds where it was pushed, slides across the push, or forces the block back against it
					x.ward = true
					if t <= 0.2:
						_pushed_to = Vector2(me.cell)
						var perp := Vector2(-me.mom.y, me.mom.x).round() * (1.0 if rng.randf() < 0.5 else -1.0)
						if (_pushed_to + perp).clamp(Vector2(-1, -1), Vector2(1, 1)) == _pushed_to:
							perp = -perp
						_slide = (_pushed_to + perp).clamp(Vector2(-1, -1), Vector2(1, 1))
					if t > 0.2 and _variant == 1:
						_hand(x, me, _slide, 12.0, dt)
					elif t > 0.2 and _variant == 2:
						_hand(x, me, (_pushed_to - me.mom * 1.0).clamp(Vector2(-1, -1), Vector2(1, 1)).round(), 12.0, dt)
			else:
				x.ward = true
				_hand(x, me, Vector2.ZERO, 9.0, dt)
			if t > (1.9 if _res == "parry" else 0.7) or (_counter != "" and t > 0.45):
				_report()
				_keep()
				_go(0)


## A banner event of the fight (GridDuel._note): `mine` if it is credited to this fighter.
func heard(mine: bool, what: String) -> void:
	if id == "ride":
		_ride_heard(mine, what)
		return
	if mine:
		var got := ""
		if what == "blocked":
			got = "blocked"
		elif what == "blocked (off height)":
			got = "costly"
		elif what.begins_with("cut") or what.begins_with("heavy"):
			got = "hit"
		elif what.begins_with("touch"):
			got = "touch"
		elif what == "thrust turned aside":
			got = "turned"
		if got != "" and state == 2 and _res == "":
			_res = got
			_landed()
	else:
		if what == "parry" and _res == "":
			_res = "parry"
			_landed()
		elif what == "push" and duel != null:
			var push: Dictionary = duel.get("last_push")
			var d: Vector2 = push["dir"]
			_push_name = dir_name(d) if push["given"] else ""
		elif _res == "parry" and _counter == "":
			if what.begins_with("cut") or what.begins_with("heavy"):
				_counter = "hit"
			elif what.begins_with("touch"):
				_counter = "touch"
			elif what == "blocked":
				_counter = "blocked"
			elif what == "blocked (off height)":
				_counter = "costly"


func _landed() -> void:
	_contact_at = now
	_hit_cell = _foe_cell
	if _launch_at > 0.0 and not _feinted:
		_lead[thrust] = lerpf(float(_lead[thrust]), now - _launch_at, 0.5)


## The next repetition.
func _next() -> void:
	thrust = id == "thrust"
	feint = id == "feint" and rng.randf() < 0.45
	_feinted = false
	_drawn = false
	_res = ""
	_counter = ""
	_f_at = -9.0
	_launch_at = -1.0
	_contact_at = -1.0
	_shown = 0.0
	_push_name = ""
	_show_for = 1.1
	from = Vector2(0, 1)
	to = Vector2(0, -1)
	if thrust:
		from = Vector2.ZERO
		to = Vector2.ZERO
		_show_for = 1.2
	elif id in ["lines", "feint"]:
		var cells: Array = []
		for gy in [1, 0, -1]:
			for gx in [-1, 0, 1]:
				if not R.lines_from(Vector2(gx, gy)).is_empty():
					cells.append(Vector2(gx, gy))
		from = cells[rng.randi() % cells.size()]
		var lines: Array = R.lines_from(from)
		to = lines[rng.randi() % lines.size()]
		_show_for = rng.randf_range(0.9, 1.4)
	arrive = Vector2.ZERO if thrust else W.threat(from, (to - from).normalized()).round()
	show_cell = true
	_variant = reps % 3
	_go(1)


## The repetition is over: say what happened.
func _report() -> void:
	reps += 1
	var window := W.PARRY_WINDOW
	var pressed := _f_at > -1.0
	var before := (_contact_at - _f_at) if (pressed and _contact_at > 0.0) else 99.0
	last_f = before if pressed else 99.0
	said2 = ""
	var what := "thrust" if thrust else "cut"
	match _res:
		"parry":
			parries += 1
			tone = Color(0.6, 0.9, 1.0)
			said = "PARRIED.  F came %.2f s before the %s landed (the window is the last %.2f s)." % [maxf(before, 0.0), what, window]
			var pushed := ("You pushed its sword %s. " % _push_name) if _push_name != "" else "You gave the push no direction: it went straight back. "
			match _counter:
				"hit":
					counters += 1
					said2 = pushed + "Your counter LANDED."
				"touch":
					said2 = pushed + "Your counter only touched: loose grip, or the cut was too short."
				"blocked":
					said2 = pushed + "Your counter was BLOCKED cleanly: its block was in that very cell."
				"costly":
					said2 = pushed + "Your counter was blocked one cell off: it cost them guard."
				_:
					said2 = pushed + "No counter came from you in time."
			if id == "counter":
				said2 += "  (It %s.)" % ["held its block where you pushed it", "slid its block across the push", "forced its block back against the push"][_variant]
		"blocked", "costly":
			tone = Color(1.0, 0.8, 0.45)
			if _drawn:
				said = "THE FEINT DREW YOUR PARRY.  You still got a block to the real cut%s." % (", but one cell off: it cost guard" if _res == "costly" else "")
				said2 = "A parry that catches nothing locks your block in its cell for %.2f s. Wait for the cut that keeps coming." % W.PARRY_BEAT
			elif not pressed:
				said = "BLOCKED, NO PARRY.  Press F just before the %s lands." % what
			elif before < 0.0:
				said = "TOO LATE.  The block had already taken it: F came %.2f s after." % -before
			elif before > window:
				said = "TOO EARLY.  F came %.2f s before the %s landed; only the last %.2f s count." % [before, what, window]
			else:
				said = "RIGHT TIME, WRONG CELL.  It arrived in %s; your block was in %s." % [cell_name(arrive), cell_name(Vector2(_hit_cell))]
			if _res == "costly" and not _drawn and (not pressed or before < 0.0 or before > window):
				said2 = "(And the block was one cell off: it arrived in %s. That costs guard.)" % cell_name(arrive)
		"hit", "touch":
			tone = Color(1.0, 0.45, 0.35)
			if _drawn:
				said = "THE FEINT DREW YOUR PARRY, and the real cut came into it."
				said2 = "Your block was locked in its cell (%.2f s from the key) and the real cut went round it. Wait for the real cut to parry." % W.PARRY_BEAT
			elif pressed and before > window:
				said = "CUT.  Your parry came %.2f s too early." % (before - window)
			else:
				said = "CUT.  It arrived in %s; your block was %s." % [cell_name(arrive), ("in " + cell_name(Vector2(_hit_cell))) if _hit_cell != Vector2i(arrive) else "not up"]
		"turned":
			tone = Color(0.8, 0.85, 1.0)
			said = "Your MIDDLE stance turned the thrust by itself (no block held). Hold RIGHT MOUSE and press F to parry it."
		_:
			tone = Color(0.85, 0.85, 0.85)
			said = "The %s did not reach you: stay closer." % what
			if _drawn:
				said = "THE FEINT DREW YOUR PARRY, but the real cut did not reach."
	if _feinted and _res in ["blocked", "costly", "parry"] and not _drawn:
		said2 = (said2 + "  " if said2 != "" else "") + "(That one began with a feint, and you did not bite.)"


# ---------------------------------------------------------------- "you are parried"

func _ride(me: GridSwordsman, foe: GridSwordsman, x: W.Inp, dt: float, _gap: float) -> void:
	eta = -1.0
	show_cell = false
	match state:
		0:
			# guard: the block follows the player's sword, and a cut seen starting is parried on that very tick
			x.ward = true
			var target := Vector2(-foe.p.x, foe.p.y).round().clamp(Vector2(-1, -1), Vector2(1, 1))
			if foe.mode == W.CUT:
				target = W.threat(foe.cut_from, foe.cut_dir).round()
			elif foe.mode == W.THRUST:
				target = Vector2.ZERO
			_hand(x, me, target, 16.0, dt)
			var coming := foe.mode in [W.CUT, W.THRUST]
			if coming and not _saw_cut and me.mode == W.WARD and Vector2(me.cell) == target and me.parry_lock <= 0.0:
				x.parry = true
				_saw_cut = true
			if not coming:
				_saw_cut = false
		1:
			# it has pushed: a breath, then the counter. At once from where its blade ended, or after one step.
			if t > 0.12:
				var cell := Vector2(me.cell)
				var lines: Array = R.lines_from(cell)
				_plan_step = Vector2(9, 9)
				if lines.is_empty() or rng.randf() < 0.5:
					var steps: Array = []
					for d: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
						var s := cell + d
						if absf(s.x) <= 1.0 and absf(s.y) <= 1.0 and not R.lines_from(s).is_empty():
							steps.append(s)
					if not steps.is_empty():
						_plan_step = steps[rng.randi() % steps.size()]
						lines = R.lines_from(_plan_step)
				if lines.is_empty():
					_ride_report()
					_keep()
					_go(0)
				else:
					to = lines[rng.randi() % lines.size()]
					_began = false
					_go(2 if _plan_step.x < 8.0 else 3)
		2:
			_hand(x, me, _plan_step, 10.0, dt)
			if me.mode == W.READY and me.p.distance_to(_plan_step) < 0.12 and me.structure >= 0.69:
				_go(3)
			elif t > 1.2:
				_ride_report()
				_keep()
				_go(0)
		3:
			x.cut = true
			_hand(x, me, to, 18.0, dt)
			if me.mode == W.CUT:
				_began = true
				arrive = W.threat(me.cut_from, me.cut_dir).round()
			elif _began or t > 0.8 or _counter != "":
				_go(4)
		4:
			x.ward = true
			_hand(x, me, Vector2.ZERO, 9.0, dt)
			if t > 0.8:
				_ride_report()
				_keep()
				_go(0)


func _ride_heard(mine: bool, what: String) -> void:
	if mine:
		if what == "parry":
			parries += 1
			_counter = ""
			_push_name = ""
			_go(1)
		elif what == "push" and duel != null:
			var push: Dictionary = duel.get("last_push")
			var d: Vector2 = push["dir"]
			_push_name = dir_name(Vector2(-d.x, d.y))       # on the player's grid
		elif state in [3, 4] and _counter == "":
			if what == "blocked":
				_counter = "blocked"
			elif what == "blocked (off height)":
				_counter = "costly"
			elif what.begins_with("cut") or what.begins_with("heavy"):
				_counter = "hit"
			elif what.begins_with("touch"):
				_counter = "touch"
			_hit_cell = _foe_cell
	elif state == 0:
		if what.begins_with("cut") or what.begins_with("heavy"):
			said = "YOUR CUT LANDED: its block did not get there. Cut again; most are parried."
			said2 = ""
			tone = Color(0.85, 0.85, 0.85)
		elif what.begins_with("blocked"):
			said = "Your cut was blocked, not parried (its block was a cell off). Cut again."
			said2 = ""
			tone = Color(0.85, 0.85, 0.85)


func _ride_report() -> void:
	reps += 1
	said = "IT PARRIED and pushed your sword %s.  %s" % [_push_name if _push_name != "" else "somewhere",
		"Its counter came after a step to another cell." if _plan_step.x < 8.0 else "Its counter came at once."]
	match _counter:
		"blocked":
			counters += 1
			tone = Color(0.6, 0.9, 1.0)
			said2 = "YOU STOPPED THE COUNTER, cleanly: your block was in %s, where it arrived." % cell_name(arrive)
		"costly":
			counters += 1
			tone = Color(1.0, 0.8, 0.45)
			said2 = "YOU STOPPED IT ONE CELL OFF (it arrived in %s, your block was in %s): that cost guard." % [cell_name(arrive), cell_name(Vector2(_hit_cell))]
		"hit", "touch":
			tone = Color(1.0, 0.45, 0.35)
			said2 = "THE COUNTER GOT THROUGH: it arrived in %s; your block was in %s, or too loose from forcing it against the push." % [cell_name(arrive), cell_name(Vector2(_hit_cell))]
		_:
			tone = Color(0.85, 0.85, 0.85)
			said2 = "Its counter did not reach you that time."


## Its parry caught a blow: any direction that leads to a cell.
func push_dir(me: GridSwordsman, _foe: GridSwordsman, _thrust: bool, _back: Vector2) -> Vector2:
	var options: Array = []
	for gy in [1, 0, -1]:
		for gx in [-1, 0, 1]:
			if (gx != 0 or gy != 0) and absi(me.cell.x + gx) <= 1 and absi(me.cell.y + gy) <= 1:
				options.append(Vector2(gx, gy).normalized())
	return options[rng.randi() % options.size()]
