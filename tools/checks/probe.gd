extends SceneTree
## QA probe (read-only: touches no game file). Headless stand-in for `--auto --shot=...`, whose summary
## never prints without a renderer. Runs the grid duel's scripted fight and prints what happened.
##
##   godot --headless --fixed-fps 120 --path . --script res://tools/checks/probe.gd -- --auto --mode=2 --probe-seed=3 --probe-time=20
##   godot --headless --path . --script res://tools/checks/probe.gd -- --probe-unit     (rule unit probes only)
##
## Prints one line per fight event (time, who, what, attacker's grip at launch) and a final
## "probe summary" line. `stuck_e` counts ticks a fighter stood READY with the cut pose still held.

const W := preload("res://grid/grid_swordsman.gd")
const DT := 1.0 / 120.0

var _duel: Node
var _time := 20.0
var _seen := {}
var _stuck := [0, 0]
var _max_r := 0.0
var _done := false
var _seed := -1
var _started := false


func _initialize() -> void:
	var seed_value := -1
	var unit := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--probe-seed="):
			seed_value = int(arg.trim_prefix("--probe-seed="))
		if arg.begins_with("--probe-time="):
			_time = float(arg.trim_prefix("--probe-time="))
		if arg == "--probe-unit":
			unit = true
	if unit:
		_unit_hold()
		_unit_loose()
		_unit_arena()
		quit()
		return
	_duel = (load("res://grid/grid_duel.tscn") as PackedScene).instantiate()
	root.add_child(_duel)
	_seed = seed_value


func _physics_process(_delta: float) -> bool:
	if _duel == null or _done:
		return false
	if not _started:
		# the scene's own _ready (which sets its seed to 7) has run by the first tick: only now override it
		_started = true
		var rng: RandomNumberGenerator = _duel.get("_rng")
		if _seed >= 0:
			rng.seed = _seed
		print("probe: mode=%d seed=%d rule=%d time=%.1f ticks/s=%d" % [_duel.get("_mode"), rng.seed, _duel.get("_rule"), _time, Engine.physics_ticks_per_second])
	var who: Array = _duel.get("who")
	var t: float = _duel.get("_t")
	var log: Dictionary = _duel.get("_log")
	for key: String in log:
		if int(log[key]) != int(_seen.get(key, 0)):
			_seen[key] = log[key]
			var i := 0 if key.begins_with("you ") else 1
			print("  t=%6.2f %-34s grip0=%.2f len=%.2f gap=%.2f" % [t, key, who[i].grip0, who[i].cut_len, (who[0].pos - who[1].pos).length()])
	for i in 2:
		if who[i].mode == W.READY and who[i].hold > 0.0 and who[i].e > 0.5:
			_stuck[i] += 1
		_max_r = maxf(_max_r, Vector2(who[i].pos.x, who[i].pos.z).length())
	if t >= _time:
		_done = true
		var skins: Array = _duel.get("_skins")
		print("probe summary: t=%.2f best=%.2f wounds you=%d dummy=%d stuck_e=%s max_r=%.2f reach=%d/%d log=%s" % [t, _duel.get("_best"),
			who[0].wounds, who[1].wounds, str(_stuck), _max_r, skins[0].clamp_total, skins[1].clamp_total, str(log)])
		quit()
	return false


## A fighter knocked open during the 0.08 s "finish held" window of a completed cut: does `e` ever relax?
func _unit_hold() -> void:
	var a := GridSwordsman.new()
	a.place(Vector3(0, 0, 0.8), Vector3(0, 0, -1))
	a.show(Vector2(0, 1), 0.0, 0.0, 0.0)
	var x := W.Inp.new()
	var hit_at := -1
	for tick in 200:
		x.cut = tick > 4
		x.stroke = (Vector2(0, -1) - a.cur).limit_length(18.0 * DT) if tick > 4 else Vector2.ZERO
		a.step(x, Vector3(0, 0, -1), DT)
		if a.mode == W.REST and a.hold > 0.0:
			hit_at = tick
			break
	a.knocked(Vector3(1, 0, 0), 6.0, 0.35)        # what GridDuel._body_hit does to a wounded fighter
	x.cut = false
	x.stroke = Vector2.ZERO
	for tick in 600:
		a.step(x, Vector3(0, 0, -1), DT)
	print("unit hold: knocked at tick %d; 5 s later mode=%s e=%.2f hold=%.3f  -> %s" % [hit_at, W.MODE_NAMES[a.mode], a.e, a.hold,
		"STUCK in the cut pose" if a.e > 0.5 else "ok"])


## README: "A cut launched loose is only a touch". Flick across the grid, press cut while the sword is in transit.
func _unit_loose() -> void:
	for line: Array in [[Vector2(1, 1), Vector2(-1, -1)], [Vector2(-1, 1), Vector2(1, -1)], [Vector2(0, 1), Vector2(0, -1)], [Vector2(1, 0), Vector2(-1, 0)]]:
		var a := GridSwordsman.new()
		a.place(Vector3(0, 0, 0.8), Vector3(0, 0, -1))
		a.show(line[0], 0.0, 0.0, 0.0)
		var x := W.Inp.new()
		var crossings := 0
		var stand := 0.0
		var walk := 0.0
		for tick in 120:
			var before := a.cell
			x.cut = crossings >= 1                 # cut is pressed only after the first cell change: the sword is already loose
			x.stroke = ((line[1] as Vector2) - a.cur).limit_length(18.0 * DT)
			a.step(x, Vector3(0, 0, -1), DT)
			if a.cell != before:
				crossings += 1
			if a.live():
				stand = maxf(stand, a.power(0.7, 0.5))       # outer blade; standing: what is left of the lunge at contact
				walk = maxf(walk, a.power(0.7, W.RUN))       # outer blade; walking forward at run speed
		print("unit loose: flick %s>%s grip0=%.2f len=%.2f power standing=%.2f (%s) walking in=%.2f (%s)  [CUT threshold 0.60]" % [str(line[0]), str(line[1]),
			a.grip0, a.cut_len, stand, "WOUNDS" if stand >= 0.60 else "touch", walk, "WOUNDS" if walk >= 0.60 else "touch"])


## The dusk terrace is 15 x 15 m (edge at 7.5, parapet at 7.55); how far can a fighter back up?
func _unit_arena() -> void:
	var a := GridSwordsman.new()
	a.place(Vector3(0, 0, 1.6), Vector3(0, 0, -1))
	var x := W.Inp.new()
	x.move = Vector2(0, -1)
	for tick in 1200:
		a.step(x, Vector3(0, 0, -1), DT)
	print("unit arena: backing straight up for 10 s ends at z=%.2f (terrace edge 7.50) -> %s" % [a.pos.z, "OFF THE TERRACE" if a.pos.z > 7.5 else "ok"])
