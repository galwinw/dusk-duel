extends Node3D
## The test yard: one swordsman against several, to find out what a fight of more than two needs.
##
## Everything inside a locked pair is the duel as it is (GridSwordsman's rules, the NEAR blocking rule, the health
## mode's damage): this file only adds what lies around a duel.
##   LOCK      Q locks onto an enemy, Q again switches to the next, R lets go. An attack always goes at the fighter you
##             are locked onto. Unlocked you run (faster), the mouse turns the view, and the sword does nothing.
##   FLANK     a blow from somebody you are NOT locked onto cannot be guarded. It does FLANK x its damage and only a
##             stumble (the sword stays in your hand, your own duel goes on). Unlocked, it does all of its damage.
##   HOBBLED   a heavy cut from the one you are fighting pins its victim to the spot for HOBBLE s: it can still guard
##             and cut, it cannot move. (Winning an exchange buys the time to turn to the next one, or to leave.)
##   PAPERS    three slips. A written slip is used with its number key, at once (the sword is busy for CAST s). An
##             empty one is written by pressing its number while UNLOCKED: hold the left button and draw the form over
##             the nine cells. Drawing is slow and you are not guarding while you do it.
##   FORMS     WALL (a row, sideways): a wall between you and the enemy you are not fighting. ROOT (a column, up or
##             down): the one you are locked onto (or look at) cannot move. DECOY (a diagonal): a copy stands where you
##             stood; whoever was after you goes for it until they touch it.
##
## Flags (after --):
##   --enemies=1..3   --level=novice|adept|master   --flank=0|1|2 (100 / 50 / 25 %)   --seed=N
##   --p0=novice|adept|master   the computer plays you too (locks the nearest, uses the papers unless --noforms)
##   --cast=wall@2,decoy@5      (with --p0 or --auto) use that form at that second
##   --yard-test                headless checks, must end "yard test: 0 failed"
##   --yard-sim=N               N fights of --p0 against the enemies, prints who won (measurement)
##   --auto --shot=<prefix> --shots=2,4   pictures at those seconds, then quit        --nohud
## Keys: see HELP below.

const W := preload("res://grid/grid_swordsman.gd")
const Rival := preload("res://grid/rival.gd")
const SUBSTEPS := 5
const BODY_R := 0.27
const BODY_GAP := 1.15
const TOUCH := 0.30
const CUT := 0.60
const HEAVY := 1.15
const GUARD_R := 0.24
const LOOSE := 0.35
const MOUSE := 0.0075
const HEAVY_COST := 1.7
const GUARD_OPEN := 0.75
const WEAK_OPEN := 0.70
const RULE := 3                 # NEAR
const HALF := 12.0              # half the side of the yard
const ARENA_R := 11.2
const SPRINT := 2.1             # x GridSwordsman.RUN: unlocked, running (6.3 m/s)
const CHASE := 1.6              # ... an enemy closing a long gap (4.8 m/s: you can get away, slowly)
const CHASE_FROM := 3.6
const HEALTH := 100.0
const FLANK := [1.0, 0.5, 0.25]
const HOBBLE := 3.0
const ROOT := 3.5
const ROOT_RANGE := 10.0
const WALL_LIFE := 7.0
const WALL_LEN := 6.0
const WALL_THICK := 0.30
const WALL_OUT := 1.6           # how far from its maker the wall stands
const DECOY_LIFE := 4.0
const CAST := 0.30              # the sword does nothing for this long when a paper is used
const FORMS := ["wall", "decoy", "root"]
const FORM_HELP := {"wall": "a row", "decoy": "a diagonal", "root": "a column"}
const HELP := "Q lock / next enemy    R let go (run)    1 2 3 use a paper, or write an empty one (unlocked: hold LEFT and draw)\nlocked: MOUSE sword   LEFT cut   RIGHT block   F parry   E thrust      WASD move   SHIFT dash   SPACE jump\nF1 F2 F3 enemies    F5 F6 F7 their level    F9 flank damage    ENTER start again    H hide this    ESC mouse"


class Fighter:
	var w := GridSwordsman.new()
	var inp := W.Inp.new()
	var skin: DuelSkin
	var pilot: Rival
	var team := 0
	var target := -1            # index of the fighter it is locked onto, -1 none
	var hp := 100.0
	var alive := true
	var decoy := false
	var life := 0.0             # (a decoy: seconds left)
	var held := 0.0             # seconds left pinned to the spot
	var held_word := ""
	var mercy := 0.0            # cannot be hit again for this long
	var open_t := 0.0           # guard broken: the next hit does more
	var hurt := 0.0
	var why := ""
	var beat_was := 0.0
	var fooled := 0.0           # seconds left of going for the decoy
	var down := 0.0             # seconds since it fell
	var label := ""
	var facing := Vector3(0, 0, -1)


var F: Array[Fighter] = []
var papers: Array = ["wall", "decoy", "root"]
var walls: Array = []           # {c, n, t, node}
var flank := 1
var result := ""                # "", "won", "lost"
var log := {}
var last_form := ""
var _n_enemies := 2
var _level := 0
var _seed := 7
var _rng := RandomNumberGenerator.new()
var _world: Meadow
var _fx: DuelFx
var _cam: Camera3D
var _ring: Control
var _big: Label
var _serif: SystemFont
var _xray: MeshInstance3D
var _rings: Array[MeshInstance3D] = []
var _t := 0.0
var _stop := 0.0
var _shake := 0.0
var _banner_t := 0.0
var _pending := Vector2.ZERO
var _yaw := 0.0
var _pitch := -0.18
var _parried: Array = []
var _draw_slot := -1
var _ink: Array[Vector2i] = []
var _brush := Vector2.ZERO
var _inking := false
var _help := true
var _nohud := false
var _headless := false
var _auto := false
var _p0 := -1
var _p0_forms := true
var _casts: Array = []          # [second, form]
var _shot := ""
var _shot_times: Array = []
var _shots_done := 0
var _done := false
var _sim_n := 0
var _starts := 0
var _decoy := -1
var _script_free := false


func _ready() -> void:
	_headless = DisplayServer.get_name() == "headless"
	var test := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--enemies="):
			_n_enemies = clampi(int(arg.trim_prefix("--enemies=")), 1, 3)
		if arg.begins_with("--level="):
			_level = maxi(0, ["novice", "adept", "master"].find(arg.trim_prefix("--level=")))
		if arg.begins_with("--flank="):
			flank = clampi(int(arg.trim_prefix("--flank=")), 0, 2)
		if arg.begins_with("--seed="):
			_seed = int(arg.trim_prefix("--seed="))
		if arg.begins_with("--p0="):
			_p0 = maxi(0, ["novice", "adept", "master"].find(arg.trim_prefix("--p0=")))
		if arg == "--noforms":
			_p0_forms = false
		if arg.begins_with("--cast="):
			for part in arg.trim_prefix("--cast=").split(","):
				var bits := part.split("@")
				if bits.size() == 2:
					_casts.append([float(bits[1]), bits[0]])
		if arg == "--auto":
			_auto = true
		if arg == "--nohud":
			_nohud = true
		if arg.begins_with("--shot="):
			_shot = arg.trim_prefix("--shot=")
		if arg.begins_with("--shots="):
			for s in arg.trim_prefix("--shots=").split(","):
				_shot_times.append(float(s))
		if arg == "--yard-test":
			test = true
		if arg.begins_with("--yard-sim="):
			_sim_n = int(arg.trim_prefix("--yard-sim="))
	_rng.seed = _seed
	Engine.physics_ticks_per_second = 120
	Meadow.dusk = true
	Meadow.anime = true
	DuskTown.terrace = HALF
	_world = Meadow.new()
	add_child(_world)
	_fx = DuelFx.new()
	add_child(_fx)
	_cam = Camera3D.new()
	_cam.fov = 50.0
	add_child(_cam)
	_xray = MeshInstance3D.new()
	var bar := BoxMesh.new()
	bar.size = Vector3(0.004, 0.010, W.BLADE)
	_xray.mesh = bar
	var xm := StandardMaterial3D.new()
	xm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	xm.no_depth_test = true
	xm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	xm.albedo_color = Color(0.95, 0.93, 0.88, 0.35)
	xm.render_priority = 10
	_xray.material_override = xm
	_xray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_xray)
	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	_big = Label.new()
	_big.add_theme_font_override("font", _font())
	_big.add_theme_font_size_override("font_size", 42)
	_big.add_theme_color_override("font_outline_color", Color(0.1, 0.07, 0.14))
	_big.add_theme_constant_override("outline_size", 7)
	_big.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_big.offset_top = 150
	_big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layer.add_child(_big)
	_ring = Control.new()
	_ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring.draw.connect(_draw_hud)
	layer.add_child(_ring)
	_build()
	if test:
		var bad: int = (load("res://yard/yard_test.gd").new() as RefCounted).run(self)
		get_tree().quit(1 if bad > 0 else 0)
		return
	if _sim_n > 0:
		_run_sim()
		return
	if not _auto and _p0 < 0:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _font() -> Font:
	if _serif == null:
		_serif = SystemFont.new()
		_serif.font_names = PackedStringArray(["Yu Mincho", "Cambria", "Georgia", "Times New Roman"])
	return _serif


## The fighters of a fresh start: you, the enemies in an arc in front of you, and a spare body for the decoy.
func _build() -> void:
	for f in F:
		if f.skin != null:
			f.skin.queue_free()
	for wl: Dictionary in walls:
		(wl["node"] as Node).queue_free()
	for r in _rings:
		r.queue_free()
	_rings.clear()
	walls.clear()
	F.clear()
	_parried.clear()
	_starts += 1
	result = ""
	papers = ["wall", "decoy", "root"]
	_draw_slot = -1
	_decoy = -1
	_script_free = false
	_stop = 0.0
	for i in _n_enemies + 2:
		var f := Fighter.new()
		var enemy := i >= 1 and i <= _n_enemies
		f.team = 1 if enemy else 0
		f.decoy = i == _n_enemies + 1
		f.alive = not f.decoy
		f.label = "YOU" if i == 0 else ("DECOY" if f.decoy else ["FIRST", "SECOND", "THIRD"][i - 1])
		f.w.arena = ARENA_R
		f.w.tiring = true
		f.w.keeps_run = true
		if enemy:
			var ang := (float(i - 1) - float(_n_enemies - 1) * 0.5) * 0.7
			f.w.place(Vector3(sin(ang) * 6.0, 0, -cos(ang) * 6.0 + 2.0), Vector3(-sin(ang), 0, cos(ang)))
			f.pilot = Rival.new(1, _level, _seed * 7919 + _starts * 13 + i)
			f.target = 0
		else:
			f.w.place(Vector3(0, 0, 3.0), Vector3(0, 0, -1))
			if i == 0 and _p0 >= 0:
				f.pilot = Rival.new(0, _p0, _seed * 104729 + _starts * 7)
		if f.pilot != null:
			f.pilot.health_mode = true
			f.pilot.edge = ARENA_R - 1.4
		f.hp = HEALTH
		f.skin = DuelSkin.new()
		f.skin.rival = enemy
		add_child(f.skin)
		_fx.add_trail(f.skin, Color(0.72, 0.88, 1.0) if enemy else Color(1.0, 0.90, 0.74))
		f.skin.visible = f.alive
		F.append(f)
		var ring := MeshInstance3D.new()
		var disc := CylinderMesh.new()
		disc.top_radius = 0.62
		disc.bottom_radius = 0.62
		disc.height = 0.02
		ring.mesh = disc
		var rm := StandardMaterial3D.new()
		rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rm.albedo_color = Color(0.02, 0.02, 0.05, 0.8)
		ring.material_override = rm
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.visible = false
		add_child(ring)
		_rings.append(ring)
	F[0].target = 1
	_yaw = 0.0
	_place_skins()
	for f in F:
		f.skin.snap()
	_fx.clear_trails()
	_say("TWO AGAINST ONE" if _n_enemies == 2 else ("ONE AGAINST ONE" if _n_enemies == 1 else "THREE AGAINST ONE"), Color(0.95, 0.9, 0.8))


func enemies_alive() -> Array[int]:
	var out: Array[int] = []
	for i in F.size():
		if F[i].alive and F[i].team == 1:
			out.append(i)
	return out


# ---------------------------------------------------------------- input

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var rel := (event as InputEventMouseMotion).relative
		if _draw_slot >= 0:
			_brush = (_brush + Vector2(rel.x, -rel.y) * MOUSE * 1.2).clamp(Vector2(-1.49, -1.49), Vector2(1.49, 1.49))
		elif F[0].target >= 0:
			_pending += Vector2(rel.x, -rel.y) * MOUSE
		else:
			_yaw -= rel.x * 0.0032
			_pitch = clampf(_pitch - rel.y * 0.0022, -0.7, 0.25)
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not _auto:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			return
		if _draw_slot >= 0:
			if mb.button_index == MOUSE_BUTTON_LEFT:
				if mb.pressed:
					_inking = true
					_ink.clear()
				elif _inking:
					_inking = false
					_written()
			elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
				_draw_slot = -1
				_say("PAPER PUT AWAY", Color(0.8, 0.8, 0.8))
		elif mb.button_index == MOUSE_BUTTON_MIDDLE and mb.pressed:
			F[0].inp.thrust = true
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		var me := F[0]
		match (event as InputEventKey).keycode:
			KEY_ESCAPE:
				if _draw_slot >= 0:
					_draw_slot = -1
				else:
					Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			KEY_Q: lock_next()
			KEY_R: unlock()
			KEY_1: paper_key(0)
			KEY_2: paper_key(1)
			KEY_3: paper_key(2)
			KEY_SPACE: me.inp.jump = true
			KEY_SHIFT: me.inp.dash = true
			KEY_F: me.inp.parry = true
			KEY_E: me.inp.thrust = true
			KEY_H: _help = not _help
			KEY_ENTER, KEY_KP_ENTER: _build()
			KEY_F1, KEY_F2, KEY_F3:
				_n_enemies = int((event as InputEventKey).keycode - KEY_F1) + 1
				_build()
			KEY_F5, KEY_F6, KEY_F7:
				_level = int((event as InputEventKey).keycode - KEY_F5)
				_build()
				_say("ENEMIES: " + Rival.LEVEL_NAMES[_level], Color(0.95, 0.9, 0.8))
			KEY_F9:
				flank = (flank + 1) % FLANK.size()
				_say("A BLOW FROM THE SIDE DOES %d %%" % int(FLANK[flank] * 100.0), Color(0.95, 0.9, 0.8))


## Q: lock onto the enemy nearest to where you look; locked already, the next one round.
func lock_next() -> void:
	var me := F[0]
	var list := enemies_alive()
	if not me.alive or list.is_empty():
		return
	_draw_slot = -1
	var fwd := _view_dir()
	var best := -1
	if me.target >= 0:
		var from := _bearing(F[me.target].w.pos - me.w.pos)
		var least := 99.0
		for i in list:
			if i == me.target:
				continue
			var turn := fposmod(_bearing(F[i].w.pos - me.w.pos) - from, TAU)
			if turn < least:
				least = turn
				best = i
	else:
		var most := -9.0
		for i in list:
			var to := F[i].w.pos - me.w.pos
			to.y = 0.0
			var score := to.normalized().dot(fwd) - to.length() * 0.04
			if score > most:
				most = score
				best = i
	if best >= 0:
		me.target = best
		_say("LOCKED: " + F[best].label, Color(1.0, 0.85, 0.5))


func unlock() -> void:
	var me := F[0]
	if me.target < 0:
		return
	var to := F[me.target].w.pos - me.w.pos
	_yaw = atan2(-to.x, -to.z)
	me.target = -1
	me.facing = _view_dir()
	_say("FREE", Color(0.8, 0.9, 1.0))


func _bearing(v: Vector3) -> float:
	return atan2(v.x, v.z)


func _view_dir() -> Vector3:
	var me := F[0]
	if me.target >= 0:
		var to := F[me.target].w.pos - me.w.pos
		to.y = 0.0
		return to.normalized() if to.length() > 0.01 else me.w.basis.z
	return Vector3(-sin(_yaw), 0, -cos(_yaw))


# ---------------------------------------------------------------- papers and forms

func paper_key(k: int) -> void:
	var me := F[0]
	if not me.alive or result != "":
		return
	if String(papers[k]) != "":
		if cast(0, String(papers[k])):
			papers[k] = ""
		return
	if me.target >= 0:
		_say("EMPTY PAPER: LET GO (R) TO WRITE", Color(1.0, 0.6, 0.5))
		return
	_draw_slot = k
	_ink.clear()
	_inking = false
	_brush = Vector2.ZERO


## The cells a stroke went through, in order -> the form it writes ("" = none).
static func read_form(cells: Array) -> String:
	if cells.size() != 3:
		return ""
	var a: Vector2i = cells[0]
	var b: Vector2i = cells[1]
	var c: Vector2i = cells[2]
	var step := b - a
	if c - b != step or step == Vector2i.ZERO or absi(step.x) > 1 or absi(step.y) > 1:
		return ""
	if step.y == 0:
		return "wall"
	if step.x == 0:
		return "root"
	return "decoy"


func _written() -> void:
	var form := read_form(_ink)
	if form == "":
		_say("NO FORM: a row, a column or a diagonal of three", Color(1.0, 0.6, 0.5))
		_ink.clear()
		return
	papers[_draw_slot] = form
	_draw_slot = -1
	_say("WRITTEN: " + form.to_upper(), Color(0.8, 0.95, 1.0))


## Fighter i uses a form. False if it could not (knocked open, nobody to root).
func cast(i: int, form: String) -> bool:
	var f := F[i]
	if not f.alive or f.w.mode == W.OPEN:
		return false
	var at := f.w.pos
	var fwd := _view_dir() if i == 0 else f.w.basis.z
	match form:
		"wall":
			var n := fwd
			var other := -1
			for j in F.size():
				if F[j].alive and F[j].team != f.team and j != f.target:
					if other < 0 or F[j].w.pos.distance_to(at) < F[other].w.pos.distance_to(at):
						other = j
			if f.target >= 0 and other >= 0:
				n = F[other].w.pos - at        # between you and the one you are not fighting
			n.y = 0.0
			var gap := n.length()
			n = n.normalized() if gap > 0.01 else fwd
			var out := minf(WALL_OUT, maxf(0.7, gap * 0.5))
			var c := at + n * out
			if f.target >= 0 and other >= 0:
				# ... and never across the line to the one you ARE fighting: it is slid along itself until it ends short of it
				var t := n.cross(Vector3.UP).normalized()
				var to := F[f.target].w.pos - at
				to.y = 0.0
				var ahead := to.dot(n)
				if ahead > 0.05:
					var along := to.dot(t) * out / ahead
					if absf(along) < WALL_LEN * 0.5 + 0.6:
						var s := 1.0 if along >= 0.0 else -1.0
						c += t * (along - s * (WALL_LEN * 0.5 + 0.6))
			_add_wall(c, n)
		"root":
			var o := f.target
			if o < 0:
				var most := 0.3
				for j in F.size():
					var to := F[j].w.pos - at
					to.y = 0.0
					if F[j].alive and F[j].team != f.team and to.length() < ROOT_RANGE and to.normalized().dot(fwd) > most:
						most = to.normalized().dot(fwd)
						o = j
			if o < 0 or F[o].w.pos.distance_to(at) > ROOT_RANGE:
				if i == 0:
					_say("ROOT: NOBODY IN FRONT OF YOU", Color(1.0, 0.6, 0.5))
				return false
			F[o].held = maxf(F[o].held, ROOT)
			F[o].held_word = "ROOTED"
			_fx.flare(F[o].w.pos + Vector3(0, 0.3, 0), 1, Color(0.5, 0.6, 1.0), 1.6, 0.3)
		"decoy":
			var d := F[F.size() - 1]
			d.alive = true
			d.life = DECOY_LIFE
			d.hp = 1.0
			d.target = -1
			d.w.place(at, f.w.basis.z)
			d.w.cur = f.w.cur
			d.skin.visible = true
			d.skin.global_transform = Transform3D(d.w.basis, d.w.pos)
			d.skin.snap()
			_decoy = F.size() - 1
			for e in F:
				if e.alive and e.team != f.team and e.target == i:
					e.fooled = DECOY_LIFE
			f.w.vel += -f.w.basis.z * 7.5 + f.w.basis.x * 3.0        # you slip out behind it
			_fx.flare(at + Vector3(0, 1.0, 0), 1, Color(0.8, 0.9, 1.0), 1.4, 0.25)
		_:
			return false
	if f.w.mode in [W.READY, W.WARD, W.REST]:
		f.w.stop(maxf(CAST, f.w.mode_t if f.w.mode == W.REST else 0.0))
	last_form = form
	log["form " + form] = int(log.get("form " + form, 0)) + 1
	if i == 0:
		_say(form.to_upper(), Color(0.8, 0.95, 1.0))
	return true


func _add_wall(c: Vector3, n: Vector3) -> void:
	var node := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(WALL_LEN, 2.4, WALL_THICK)
	node.mesh = box
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED      # a sheet of wet ink: near black, the yard just showing through
	m.albedo_color = Color(0.03, 0.03, 0.07, 0.86)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	node.material_override = m
	add_child(node)
	var t := n.cross(Vector3.UP).normalized()
	node.global_transform = Transform3D(Basis(t, Vector3.UP, n), c + Vector3(0, 1.2, 0))
	walls.append({"c": c, "n": n, "t": WALL_LIFE, "node": node})
	_fx.dust(c, 9)


## Does a wall stand between a and b (on the ground)?
func wall_between(a: Vector3, b: Vector3) -> bool:
	for wl: Dictionary in walls:
		var c: Vector3 = wl["c"]
		var n: Vector3 = wl["n"]
		var t := n.cross(Vector3.UP).normalized()
		var p0 := c - t * WALL_LEN * 0.5
		var p1 := c + t * WALL_LEN * 0.5
		if Geometry2D.segment_intersects_segment(Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(p0.x, p0.z), Vector2(p1.x, p1.z)) != null:
			return true
	return false


func _wall_push() -> void:
	for wl: Dictionary in walls:
		var c: Vector3 = wl["c"]
		var n: Vector3 = wl["n"]
		var t := n.cross(Vector3.UP).normalized()
		for f in F:
			if not f.alive:
				continue
			var rel := f.w.pos - c
			var along := rel.dot(t)
			var depth := rel.dot(n)
			var reach := WALL_THICK * 0.5 + BODY_R
			if absf(along) < WALL_LEN * 0.5 + BODY_R and absf(depth) < reach:
				var side := 1.0 if depth >= 0.0 else -1.0
				f.w.pos += n * (side * reach - depth)
				var into := f.w.vel.dot(n)
				if into * side < 0.0:
					f.w.vel -= n * into


# ---------------------------------------------------------------- the tick

func _physics_process(delta: float) -> void:
	_t += delta
	var dt := delta
	if _stop > 0.0:
		_stop -= delta
		dt = 0.0
	if dt > 0.0:
		sim(dt)
	_present(delta, dt)
	if _done:
		return
	if _shot != "" and not _headless and _shots_done < _shot_times.size() and _t > float(_shot_times[_shots_done]):
		_save_shot()


func sim(dt: float) -> void:
	for pr: Dictionary in _parried:
		_resolve_parry(pr)
	_parried.clear()
	var me := F[0]
	for c: Array in _casts:
		if _t >= float(c[0]) and float(c[0]) >= 0.0:
			c[0] = -1.0
			match String(c[1]):
				"free":
					unlock()
					_script_free = true
				"lock":
					_script_free = false
					lock_next()
				"write":
					# (for a picture of the sheet being written: paper 1, emptied, two cells inked)
					unlock()
					_script_free = true
					papers[0] = ""
					paper_key(0)
					_inking = true
					_ink.assign([Vector2i(-1, 0), Vector2i(0, 0)])
					_brush = Vector2(0.4, 0.05)
				_:
					if cast(0, String(c[1])) and papers.has(String(c[1])):
						papers[papers.find(String(c[1]))] = ""
	# --- you
	if me.alive and me.pilot == null and not _auto:
		var x := me.inp
		var keys := Vector2(float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)),
			float(Input.is_key_pressed(KEY_W)) - float(Input.is_key_pressed(KEY_S)))
		if me.target >= 0:
			x.move = keys
			x.cut = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
			x.ward = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
			x.stroke = _pending
		else:
			_free_input(me, keys)
		if _draw_slot >= 0 and _inking:
			var cell := Vector2i(roundi(_brush.x), roundi(_brush.y))
			if _ink.is_empty() or _ink[_ink.size() - 1] != cell:
				_ink.append(cell)
	elif me.alive and _script_free:
		_free_input(me, Vector2(0.35, 1.0) if _draw_slot < 0 else Vector2.ZERO)
		_yaw += 0.5 * dt
	elif me.alive and me.pilot != null:
		_p0_think(me, dt)
	_pending = Vector2.ZERO
	# --- the enemies
	for i in F.size():
		var f := F[i]
		if not f.alive or f.team != 1:
			continue
		f.fooled = maxf(0.0, f.fooled - dt)
		var decoy_up := _decoy >= 0 and F[_decoy].alive
		f.target = (_decoy if (f.fooled > 0.0 and decoy_up) else 0) if me.alive or (f.fooled > 0.0 and decoy_up) else -1
		f.w.run_mul = 1.0
		if f.target < 0:
			f.inp.move = Vector2.ZERO
			f.inp.cut = false
			f.inp.ward = true
			f.inp.stroke = Vector2.ZERO
			continue
		var foe := F[f.target]
		if f.pilot != null:       # (a test takes the pilot away and writes the input itself)
			f.pilot.think(f.w, foe.w, f.inp, dt, RULE, true)
			_steer(f, foe)
	# --- nobody pinned to the spot moves
	for f in F:
		f.held = maxf(0.0, f.held - dt)
		f.mercy = maxf(0.0, f.mercy - dt)
		f.open_t = maxf(0.0, f.open_t - dt)
		f.hurt = maxf(0.0, f.hurt - dt)
		if f.held > 0.0:
			f.inp.move = Vector2.ZERO
			f.inp.dash = false
			f.inp.jump = false
			f.w.vel.x = 0.0
			f.w.vel.z = 0.0
	# --- everybody steps, looking at where the one it is locked onto stood
	var toward: Array = []
	for f in F:
		if f.target >= 0 and F[f.target].alive:
			toward.append(F[f.target].w.pos - f.w.pos)
		else:
			toward.append(f.facing)
	for i in F.size():
		var f := F[i]
		if not f.alive:
			f.down += dt
			continue
		if f.decoy:
			f.inp.ward = true
			f.life -= dt
			if f.life <= 0.0:
				_pop_decoy()
				continue
		f.w.step(f.inp, toward[i], dt)
		f.facing = f.w.basis.z
		f.inp.jump = false
		f.inp.dash = false
		f.inp.thrust = false
		f.inp.parry = false
	# --- bodies do not pass through each other, nor through a wall
	for i in F.size():
		for j in range(i + 1, F.size()):
			if not F[i].alive or not F[j].alive:
				continue
			var gap := F[j].w.pos - F[i].w.pos
			gap.y = 0.0
			if gap.length() < BODY_GAP and absf(F[j].w.pos.y - F[i].w.pos.y) < 1.2:
				var push := (gap.normalized() if gap.length() > 0.001 else Vector3(1, 0, 0)) * (BODY_GAP - gap.length()) * 0.5
				if F[i].held <= 0.0:
					F[i].w.pos -= push
				if F[j].held <= 0.0:
					F[j].w.pos += push
	for k in range(walls.size() - 1, -1, -1):
		var wl: Dictionary = walls[k]
		wl["t"] = float(wl["t"]) - dt
		if float(wl["t"]) <= 0.0:
			(wl["node"] as Node).queue_free()
			walls.remove_at(k)
	_wall_push()
	_contacts(dt)
	# --- who is left
	if result == "":
		if not me.alive:
			result = "lost"
			_say("YOU FELL          ENTER: again", Color(1.0, 0.4, 0.3))
		elif enemies_alive().is_empty():
			result = "won"
			_say("THE YARD IS YOURS          ENTER: again", Color(1.0, 0.85, 0.5))
	if me.alive and me.target >= 0 and not F[me.target].alive:
		me.target = -1
		var left := enemies_alive()
		if not left.is_empty():
			lock_next()


## Unlocked: you run where you steer (the view's forward), turn to face it, and the sword does nothing.
func _free_input(me: Fighter, keys: Vector2) -> void:
	var x := me.inp
	var fwd := Vector3(-sin(_yaw), 0, -cos(_yaw))
	var right := fwd.cross(Vector3.UP)
	var wish := fwd * keys.y + right * keys.x
	x.cut = false
	x.ward = false
	x.thrust = false
	x.parry = false
	x.stroke = Vector2.ZERO
	if wish.length() > 0.1:
		me.facing = wish.normalized()
		x.move = Vector2(0, 1)
	else:
		x.move = Vector2.ZERO
	me.w.run_mul = 1.0 if _draw_slot >= 0 else SPRINT


## An enemy's feet: the rival fights as it does in a duel; from far off it runs in, and it walks round a wall.
func _steer(f: Fighter, foe: Fighter) -> void:
	var to := foe.w.pos - f.w.pos
	to.y = 0.0
	var gap := to.length()
	if gap < 0.01:
		return
	var dir := to / gap
	var goal := Vector3.ZERO
	var around := false
	for wl: Dictionary in walls:
		var c: Vector3 = wl["c"]
		var n: Vector3 = wl["n"]
		var t := n.cross(Vector3.UP).normalized()
		var p0 := c - t * WALL_LEN * 0.5
		var p1 := c + t * WALL_LEN * 0.5
		if Geometry2D.segment_intersects_segment(Vector2(f.w.pos.x, f.w.pos.z), Vector2(foe.w.pos.x, foe.w.pos.z), Vector2(p0.x, p0.z), Vector2(p1.x, p1.z)) != null:
			var e0 := p0 - t * 1.1
			var e1 := p1 + t * 1.1
			var end := e0 if (f.w.pos.distance_to(e0) + e0.distance_to(foe.w.pos)) < (f.w.pos.distance_to(e1) + e1.distance_to(foe.w.pos)) else e1
			# stand off the wall's face on the way round, so the body does not rub along it
			var side := 1.0 if (f.w.pos - c).dot(n) >= 0.0 else -1.0
			goal = end + n * side * 0.5
			around = true
			break
	if around:
		var g := goal - f.w.pos
		g.y = 0.0
		g = g.normalized()
		var left := Vector3.UP.cross(dir)
		f.inp.move = Vector2(-g.dot(left), g.dot(dir))
		f.inp.cut = false
		f.inp.thrust = false
		f.w.run_mul = CHASE
	elif gap > CHASE_FROM:
		f.inp.move = Vector2(0, 1)
		f.w.run_mul = CHASE


## --p0: the computer plays you. A rival's sword against whoever it is locked onto; it locks the nearest, turns to the
## one that is pinned, and uses its papers when they are worth it (unless --noforms).
func _p0_think(me: Fighter, dt: float) -> void:
	var list := enemies_alive()
	if list.is_empty():
		me.inp.move = Vector2.ZERO
		me.inp.cut = false
		return
	var near := list[0]
	for i in list:
		if F[i].w.pos.distance_to(me.w.pos) < F[near].w.pos.distance_to(me.w.pos):
			near = i
	if me.target < 0 or not F[me.target].alive:
		me.target = near
	elif me.target != near and F[near].w.pos.distance_to(me.w.pos) + 1.0 < F[me.target].w.pos.distance_to(me.w.pos) and me.w.mode in [W.READY, W.WARD]:
		me.target = near
	me.w.run_mul = 1.0
	me.pilot.think(me.w, F[me.target].w, me.inp, dt, RULE, true)
	if not _p0_forms or list.size() < 2 or me.w.mode == W.OPEN:
		return
	var other := list[0] if list[0] != me.target else list[1]
	var d_other := F[other].w.pos.distance_to(me.w.pos)
	for k in 3:
		var form := String(papers[k])
		var use := false
		if form == "wall":
			use = d_other < 3.2 and not wall_between(me.w.pos, F[other].w.pos)
		elif form == "root":
			use = d_other > 2.6 and d_other < 6.0 and F[other].held <= 0.0 and walls.is_empty()
			if use:
				# (the form roots the one it is locked onto: it turns to the other for the moment of the cast)
				var keep := me.target
				me.target = other
				if cast(0, form):
					papers[k] = ""
				me.target = keep
				return
		elif form == "decoy":
			use = me.hp < 55.0 and d_other < 3.0
		if use and cast(0, form):
			papers[k] = ""
			return


func _pop_decoy() -> void:
	if _decoy < 0:
		return
	var d := F[_decoy]
	if d.alive:
		_fx.sparks(d.w.pos + Vector3(0, 1.1, 0), Vector3.UP, Color(0.7, 0.8, 1.0), 30, 1.2)
		_fx.dust(d.w.pos, 8)
	d.alive = false
	d.skin.visible = false
	for e in F:
		e.fooled = 0.0


# ---------------------------------------------------------------- what the blades meet

func _closing(i: int, o: int) -> float:
	var toward := (F[o].w.pos - F[i].w.pos).normalized()
	return (F[i].w.vel - F[o].w.vel).dot(toward)


func _contacts(dt: float) -> void:
	for step in SUBSTEPS:
		var k := float(step + 1) / SUBSTEPS
		var blades: Array = []
		for f in F:
			blades.append(f.w.blade_at(k))
		var reach: Array = []
		for i in F.size():
			reach.append(_reach(i, blades, dt))
		var done := {}
		for i in F.size():
			var r: Dictionary = reach[i]
			if r.is_empty() or done.has(i):
				continue
			var o: int = F[i].target
			var d := F[o]
			if d.decoy:
				F[i].w.landed = true
				F[i].w.stop(0.30)
				_pop_decoy()
				continue
			var facing := d.target == i
			if facing and not (reach[o] as Dictionary).is_empty() and not done.has(o):
				_meet(i, o, reach)
				done[i] = true
				done[o] = true
				continue
			if facing and _guarded(i, o, r["at"], r["power"], r["travel"]):
				continue
			_land(i, o, r, facing)


## Attacker i's live blade against the body of the one it is locked onto: {} if it has not reached it.
func _reach(i: int, blades: Array, dt: float) -> Dictionary:
	var a := F[i]
	if not a.alive or a.decoy or a.target < 0:
		return {}
	var d := F[a.target]
	if not d.alive or not a.w.live() or a.w.landed:
		return {}
	if wall_between(a.w.pos, d.w.pos):
		return {}
	var blade: Array = blades[i]
	var pts := Geometry3D.get_closest_points_between_segments(blade[0], blade[1], d.w.pos + Vector3(0, 0.25, 0), d.w.pos + Vector3(0, 1.55, 0))
	var dist: float = pts[0].distance_to(pts[1])
	if dist > BODY_R + GUARD_R:
		return {}
	var u := (pts[0] as Vector3).distance_to(blade[0]) / W.BLADE
	var other: Array = blades[a.target]
	var meet := Geometry3D.get_closest_points_between_segments(blade[0], blade[1], other[0], other[1])
	return {"dist": dist, "u": u, "power": a.w.power(u, _closing(i, a.target)), "travel": a.w.speed_at(u, dt), "hit": pts[0], "weak": a.w.weak(),
		"at": ((meet[0] as Vector3) + (meet[1] as Vector3)) * 0.5}


func _land(i: int, o: int, r: Dictionary, facing: bool) -> void:
	var a := F[i]
	if r["dist"] > BODY_R or r["power"] < TOUCH:
		return
	if F[o].mercy > 0.0:
		return
	var thrust := a.w.mode == W.THRUST
	a.w.landed = true
	a.w.stop(0.26)
	body_hit(i, o, r["hit"], r["power"], r["travel"], thrust, facing)


func _meet(i: int, o: int, reach: Array) -> void:
	var p0: float = reach[i]["power"]
	var p1: float = reach[o]["power"]
	var at: Vector3 = ((reach[i]["at"] as Vector3) + (reach[o]["at"] as Vector3)) * 0.5
	if absf(p0 - p1) < 0.2:
		for k: int in [i, o]:
			F[k].w.landed = true
			F[k].w.stop(0.30)
		_tell(i, o, "CLASH", "CLASH", Color(1, 1, 1))
		_note(i if p0 >= p1 else o, "clash", o if p0 >= p1 else i)
	else:
		var h := i if p0 > p1 else o
		var l := o if p0 > p1 else i
		F[l].w.knocked(reach[h]["travel"], 10.0, 0.45)
		_tell(h, l, "YOU CUT THROUGH THEIR CUT", "THEIR CUT BEATS YOURS", Color(1.0, 0.8, 0.3))
		_note(h, "clash", l)
		_land(h, l, reach[h], true)
	_fx.flare(at, 0, Color(1.0, 0.9, 0.6), 1.1, 0.16, _rng.randf() * 1.5)
	_fx.sparks(at, Vector3.UP, Color(1.0, 0.85, 0.5), 26, 1.2)
	_feel(i, o, 0.07, 0.35)


## The NEAR rule: how many cells is the ward from where the blow arrives?
func _answer(d: GridSwordsman, a: GridSwordsman) -> String:
	if not d.warding():
		return "NO WARD"
	if d.p.distance_to(Vector2(d.cell)) > 0.6:
		return "TOO LATE"
	var dx := 0
	var dy := 0.0
	if a.mode == W.THRUST:
		dx = absi(d.cell.x)
		dy = 0.0 if d.cell.y <= 0 else 1.0
	else:
		var tn := W.threat(a.cut_from, a.cut_dir)
		dx = absi(d.cell.x - int(tn.x))
		dy = absf(d.cell.y - tn.y)
	if dx == 0 and dy <= 0.6:
		return "clean"
	if (dx == 0 and dy <= 1.6) or (dx == 1 and dy <= 0.6):
		return "heavy"
	return "TOO FAR"


## Attacker i's live blade is at the guard of o, who is locked onto i. True if it was stopped. (GridDuel._guarded, the
## health mode's branches, for any pair.)
func _guarded(i: int, o: int, at: Vector3, power: float, travel: Vector3) -> bool:
	var a := F[i].w
	var d := F[o].w
	var thrust := a.mode == W.THRUST
	var loud := 0.0
	var stopped := false
	var ans := _answer(d, a)
	var holds := ans in ["clean", "block", "heavy"]
	F[o].why = "" if holds else ans
	var reeling := F[o].mercy > 0.0
	if holds:
		if d.structure < LOOSE and reeling:
			return false
		elif d.structure < LOOSE:
			d.knocked(travel, 11.0, 0.50)
			F[o].why = "LOOSE GRIP"
			_note(i, "beat a loose ward", o)
			_tell(i, o, "THEIR LOOSE WARD IS BEATEN ASIDE", "YOUR WARD WAS LOOSE: BEATEN ASIDE", Color(1.0, 0.8, 0.3))
			loud = 0.8
		elif d.parrying() and ans != "heavy":
			a.landed = true
			a.stop(0.30)
			_parried.append({"d": o, "a": i, "thrust": thrust, "line": a.cut_dir})
			_note(o, "parry", i)
			_tell(o, i, "PARRY", "THEY PARRIED YOU", Color(0.6, 0.9, 1.0))
			_fx.flare(at, 1, Color(0.6, 0.9, 1.0), 1.8, 0.28)
			_fx.sparks(at, Vector3.UP, Color(0.7, 0.9, 1.0), 30, 1.3)
			_feel(i, o, 0.07, 0.4)
			return true
		elif power < CUT:
			a.landed = true
			a.knocked(-travel, 8.0, WEAK_OPEN)
			d.guarded()
			_note(o, "turned a weak cut", i)
			_tell(i, o, "THEY TURN YOUR WEAK CUT: you are open", "WEAK CUT TURNED: they are open", Color(0.6, 0.9, 1.0))
			_fx.flare(at, 1, Color(0.6, 0.9, 1.0), 1.2, 0.2)
			loud = 0.9
			stopped = true
		else:
			var cost := 0.14 if thrust else (0.26 if power < HEAVY else 0.52)
			cost *= 0.4 if ans == "clean" else (HEAVY_COST if ans == "heavy" else 1.0)
			d.posture -= cost
			d.guarded()
			a.landed = true
			a.stop(0.32)
			a.shove(-travel, 6.0)
			F[o].skin.jolt()
			_note(i, "blocked" + (" (off height)" if ans == "heavy" else ""), o)
			stopped = true
			if ans == "heavy":
				var back := Vector3(travel.x, 0.0, travel.z)
				d.vel += (back.normalized() if back.length() > 0.1 else -d.basis.z) * 2.6
			if d.posture <= 0.0:
				d.posture = 0.5
				d.knocked(travel, 12.0, GUARD_OPEN)
				F[o].open_t = GUARD_OPEN
				_note(i, "ward broken", o)
				_tell(i, o, "THEIR GUARD BREAKS: STRIKE NOW", "YOUR GUARD BREAKS", Color(1.0, 0.8, 0.3))
				loud = 1.3
			else:
				var word := "CLEAN BLOCK" if ans == "clean" else ("BLOCKED ONE CELL OFF: IT COSTS" if ans == "heavy" else "BLOCKED")
				_tell(i, o, "THEY: " + word, "YOU: " + word, Color(0.75, 0.85, 1.0) if ans != "heavy" else Color(1.0, 0.75, 0.45))
				loud = 0.5 + power * 0.4 + (0.3 if ans == "heavy" else 0.0)
	elif thrust and d.mode == W.READY and d.cell == Vector2i.ZERO and d.structure > 0.6:
		a.landed = true
		a.stop(0.36)
		a.shove(Vector3(0, 2, 0) - travel, 5.0)
		_note(i, "thrust turned aside", o)
		_tell(i, o, "THEIR MIDDLE STANCE TURNS THE THRUST", "YOUR MIDDLE STANCE TURNS THE THRUST", Color(0.75, 0.85, 1.0))
		loud = 0.5
		stopped = true
	elif d.live() and not d.landed:
		var theirs := d.power(0.7, _closing(o, i))
		if absf(power - theirs) < 0.2:
			a.landed = true
			d.landed = true
			a.stop(0.30)
			d.stop(0.30)
			stopped = true
		elif power > theirs:
			d.knocked(travel, 10.0, 0.45)
		else:
			return false
		_note(i, "clash", o)
		loud = 1.0
	elif d.mode in [W.READY, W.REST] and d.structure < LOOSE and power >= TOUCH and not reeling:
		d.knocked(travel, 11.0, 0.55)
		_note(i, "beat a loose sword", o)
		_tell(i, o, "YOU BEAT THEIR LOOSE SWORD ASIDE", "YOUR SWORD WAS LOOSE: BEATEN ASIDE", Color(1.0, 0.8, 0.3))
		loud = 0.6
	if loud > 0.0:
		_fx.flare(at, 0, Color(1.0, 0.9, 0.6), 0.5 + loud * 0.6, 0.16, _rng.randf() * 1.5)
		_fx.sparks(at, Vector3.UP, Color(1.0, 0.85, 0.5), int(10 + loud * 16.0), 0.6 + loud * 0.6)
		_feel(i, o, clampf(loud * 0.07, 0.02, 0.10), clampf(loud * 0.35, 0.1, 0.5))
	return stopped


func _resolve_parry(pr: Dictionary) -> void:
	var o: int = pr["d"]
	var i: int = pr["a"]
	var d := F[o].w
	var a := F[i].w
	var thrust: bool = pr["thrust"]
	var line: Vector2 = pr["line"]
	var dir := d.aim_dir()
	if F[o].pilot != null:
		dir = F[o].pilot.push_dir(d, a, thrust, Vector2(line.x, -line.y))
	var given := dir != Vector2.ZERO
	if not given:
		dir = Vector2.UP if (thrust or line == Vector2.ZERO) else Vector2(line.x, -line.y).normalized()
	a.pushed(Vector2(-dir.x, dir.y), W.PUSH_THRUST if thrust else W.PUSH, W.PUSH_STUN_THRUST if thrust else W.PUSH_STUN)
	d.pushing(dir)
	_note(o, "push", i)
	_tell(o, i, "PUSHED: CUT WHERE THEY ARE NOT" if given else "PARRIED (no push chosen: straight back)", "PARRIED: GO WITH THE PUSH", Color(0.6, 0.9, 1.0))


## Attacker i's blow lands on o. `facing`: o was locked onto i (a duel's hit); otherwise it came from the side (FLANK
## x the damage, a stumble only) or, on somebody locked onto nobody, in the back (all of it).
func body_hit(i: int, o: int, at: Vector3, power: float, travel: Vector3, thrust: bool, facing: bool) -> void:
	var a := F[i]
	var d := F[o]
	if d.mercy > 0.0 or not d.alive:
		return
	var kind := "touch" if power < CUT else ("thrust" if thrust else ("cut" if power < HEAVY else "heavy"))
	var side := not facing and d.target >= 0
	var mult: float = float(FLANK[flank]) if side else 1.0
	var broken := d.open_t > 0.0
	var damage: float = float(Bout.DAMAGE[kind]) * (Bout.BREAK_MULT if broken else 1.0) * mult
	var stagger: float = Bout.STAGGER[kind]
	d.open_t = 0.0
	d.hp = maxf(0.0, d.hp - damage)
	d.mercy = stagger + Bout.MERCY
	d.fooled = 0.0
	var what := kind + (" from the side" if side else ("" if facing else " in the back"))
	log[("you " if i == 0 else "they ") + what] = int(log.get(("you " if i == 0 else "they ") + what, 0)) + 1
	_note(i, kind if kind != "thrust" else "cut", o)
	var dir := travel.normalized() if travel.length() > 0.1 else a.w.basis.z
	var angle := atan2(travel.y, travel.dot(_cam.global_basis.x))
	_fx.flare(at, 2, Color(1.0, 0.35, 0.25), 0.7 + power * 0.7, 0.22, angle)
	_fx.sparks(at, dir + Vector3(0, 0.4, 0), Color(1.0, 0.3, 0.2), int(clampf(power * 26.0, 8, 34)), clampf(power, 0.6, 1.5))
	d.skin.flash(clampf(power / HEAVY, 0.4, 1.0))
	var away := d.w.pos - a.w.pos
	away.y = 0.0
	away = away.normalized() if away.length() > 0.01 else a.w.basis.z
	if power >= CUT and not side:
		d.w.knocked(dir, 6.0, stagger)
	else:
		d.w.stumbled(stagger)
		d.w.shove(dir, 3.0)
	d.hurt = stagger
	d.w.vel += away * float(Bout.KNOCK[kind]) * (0.5 if side else 1.0)
	if power < CUT:
		d.w.posture = maxf(0.0, d.w.posture - Bout.TOUCH_POSTURE)
		d.w.rested = 0.0
	if power >= HEAVY and facing and d.hp > 0.0:
		d.held = HOBBLE
		d.held_word = "HOBBLED"
		d.w.vel = Vector3.ZERO
	if power >= CUT:
		_fx.flare(at, 0, Color(1.0, 0.9, 0.8), 1.0, 0.2, 0.4)
		_fx.slash(at, angle, Color(1.0, 0.80, 0.42) if a.team == 0 else Color(0.45, 0.70, 1.0))
	_feel(i, o, (0.07 if power < HEAVY else 0.13) if power >= CUT else 0.03, (0.3 if power < HEAVY else 0.55) if power >= CUT else 0.14)
	var where := " FROM THE SIDE (%d %%)" % int(mult * 100.0) if side else ("" if facing else " IN THE BACK")
	if i == 0:
		_say("%s  %d%s%s" % [kind.to_upper(), int(damage), where, "   HOBBLED" if d.held_word == "HOBBLED" and d.held >= HOBBLE - 0.01 else ""], Color(1.0, 0.8, 0.3))
	elif o == 0:
		_say("YOU ARE %s%s%s" % ["CUT" if power >= CUT else "TOUCHED", where, (": " + d.why) if (facing and d.why != "") else ""], Color(1.0, 0.35, 0.3))
	if d.hp <= 0.0:
		_fell(o, dir)


func _fell(o: int, dir: Vector3) -> void:
	var d := F[o]
	d.alive = false
	d.down = 0.0
	d.held = 0.0
	d.w.knocked(dir, 8.0, 9.0)
	log["fell " + ("you" if o == 0 else "enemy")] = int(log.get("fell " + ("you" if o == 0 else "enemy"), 0)) + 1
	for f in F:
		if f.target == o and f.team == 1:
			f.target = -1


func _note(i: int, what: String, o: int) -> void:
	if F[i].pilot != null:
		F[i].pilot.heard(true, what)
	if F[o].pilot != null:
		F[o].pilot.heard(false, what)


## A banner for you, if you are one of the two: `mine` when fighter i is you, `theirs` when o is.
func _tell(i: int, o: int, mine: String, theirs: String, color: Color) -> void:
	if i == 0:
		_say(mine, color)
	elif o == 0:
		_say(theirs, color)


func _feel(i: int, o: int, stop: float, shake: float) -> void:
	if i == 0 or o == 0:
		_stop = maxf(_stop, stop)
		_shake = maxf(_shake, shake)


func _say(text: String, color: Color) -> void:
	if _big == null:
		return
	_big.text = text
	_big.add_theme_color_override("font_color", color)
	_banner_t = 1.1


# ---------------------------------------------------------------- the picture

func _place_skins() -> void:
	for f in F:
		if f.skin.visible:
			f.skin.global_transform = Transform3D(f.w.basis, f.w.pos)


func _present(delta: float, dt: float) -> void:
	for i in F.size():
		var f := F[i]
		if not f.skin.visible:
			_rings[i].visible = false
			continue
		var w := f.w
		var xf := Transform3D(w.basis, w.pos)
		if not f.alive and not f.decoy:
			# fallen: it goes over backwards and is gone a moment later
			var k := clampf(f.down / 0.5, 0.0, 1.0)
			xf = Transform3D(w.basis * Basis(Vector3.RIGHT, -1.45 * k * k), w.pos + Vector3(0, 0.12 * k, 0))
			if f.down > 2.5:
				f.skin.visible = false
		f.skin.global_transform = xf
		var tip := (0.5 * w.guard_k + 0.3 * sin(w.beat * PI)) * (1.0 if w.p.x <= 0.0 else -1.0)
		f.skin.drive_free({"hilt": w.hilt, "blade": w.blade.rotated(w.basis.z.normalized(), tip) if tip != 0.0 else w.blade, "edge": w.edge,
			"side": clampf(w.p.x * 1.25 + w.cut_dir.x * -0.6 * w.wind_w, -1.4, 1.4), "high": clampf(w.p.y, -1.0, 1.0),
			"extend": maxf(w.e, w.th) - 0.5 * w.wind_w + 0.55 * w.guard_k + 0.25 * sin(w.beat * PI), "air": not w.grounded, "glide": w.dash_t > 0.0 and w.grounded,
			"braced": (w.mode == W.WARD and w.p.y < 0.3) or w.guard_k > 0.3, "hurt": f.hurt > 0.0 or not f.alive or (w.mode == W.OPEN and w.mom_t <= 0.0)}, dt if f.alive else 0.0)
		if w.beat > 0.0 or w.mode == W.PARRY:
			f.skin.sword.set_glow(8.0 + 10.0 * w.beat, Color(0.75, 0.95, 1.0))
		else:
			f.skin.sword.set_glow(0.9 if w.live() else 0.0, Color(1.0, 0.75, 0.45) if f.team == 0 else Color(0.5, 0.8, 1.0))
		if w.beat > 0.0 and f.beat_was <= 0.0:
			_fx._emit_sparks(f.skin.blade_base.lerp(f.skin.blade_tip, 0.45), Vector3.UP * 0.4, Color(0.8, 0.95, 1.0), 16, 0.9)
		f.beat_was = w.beat
		var wash := Color(0, 0, 0, 0)
		if f.decoy:
			wash = Color(0.55, 0.75, 1.0, 0.45)
		elif w.mode == W.OPEN and f.alive:
			wash = Color(0.45, 0.75, 1.0, 0.35) if w.mom_t > 0.0 else Color(0.6, 0.1, 0.06, 0.5)
		elif w.mode == W.PARRY:
			wash = Color(0.9, 0.97, 1.0, 0.18 + 0.4 * w.beat)
		elif f.held > 0.0:
			wash = Color(0.1, 0.1, 0.35, 0.35)
		f.skin.wash(wash)
		_rings[i].visible = f.held > 0.0 and f.alive
		_rings[i].global_position = w.pos + Vector3(0, 0.02, 0)
		if dt > 0.0:
			for at in f.skin.stepped:
				if w.vel.length() > 3.0:
					_fx.dust(at, 3)
	for wl: Dictionary in walls:
		var node := wl["node"] as MeshInstance3D
		var up := clampf((WALL_LIFE - float(wl["t"])) / 0.18, 0.05, 1.0) * clampf(float(wl["t"]) / 0.4, 0.05, 1.0)
		node.scale = Vector3(1, up, 1)
		node.global_position = (wl["c"] as Vector3) + Vector3(0, 1.2 * up, 0)
	var me := F[0]
	var xb := me.skin.blade_base
	var xt := me.skin.blade_tip
	_xray.visible = me.alive and me.target >= 0
	if xb.distance_to(xt) > 0.1:
		var zdir := (xt - xb).normalized()
		var side_dir := zdir.cross(Vector3.UP if absf(zdir.y) < 0.95 else Vector3.RIGHT).normalized()
		_xray.global_transform = Transform3D(Basis(side_dir, zdir.cross(side_dir), zdir), (xb + xt) * 0.5)
	var second := F[me.target].w.pos if me.target >= 0 else me.w.pos
	_world.set_fighters(me.w.pos, second)
	_fx.update(delta, dt)
	_camera(delta)
	_banner_t -= delta
	if _banner_t < 0.0 and result == "":
		_big.text = ""
	_big.visible = not _nohud
	_ring.visible = not _nohud
	_ring.queue_redraw()


func _camera(delta: float) -> void:
	var me := F[0]
	var p0 := me.w.pos
	var cam_pos: Vector3
	var look: Vector3
	if me.target >= 0:
		var p1 := F[me.target].w.pos
		var fwd := p1 - p0
		fwd.y = 0.0
		var gap := fwd.length()
		fwd = fwd.normalized() if gap > 0.01 else Vector3(0, 0, -1)
		var right := fwd.cross(Vector3.UP).normalized()
		var close := clampf((2.2 - gap) / 1.4, 0.0, 1.0)
		# (a little further back and higher than the duel's camera: the second enemy has to be in the picture)
		cam_pos = Vector3(p0.x, p0.y * 0.85, p0.z) - fwd * (2.9 + 0.35 * close) + right * (1.45 + 0.75 * close) + Vector3(0, 2.0 + 0.10 * close, 0)
		look = Vector3(p0.x, (p0.y + p1.y) * 0.5, p0.z) + fwd * (minf(gap, 6.0) * 0.6) + Vector3(0, 1.22, 0)
	else:
		var fwd := Vector3(-sin(_yaw), 0, -cos(_yaw))
		cam_pos = p0 - fwd * (4.6 * cos(_pitch)) + Vector3(0, 1.9 - 4.6 * sin(_pitch), 0)
		look = p0 + Vector3(0, 1.3, 0) + fwd * 1.5
	_cam.global_position = cam_pos if _t < 0.1 else _cam.global_position.lerp(cam_pos, 1.0 - exp(-9.0 * delta))
	_shake = move_toward(_shake, 0.0, delta * 2.4)
	var jitter := Vector3(sin(_t * 71.0), sin(_t * 93.0 + 1.3), 0.0) * _shake * _shake * 0.2
	_cam.look_at(look + jitter)


func _bar(at: Vector2, width: float, v: float, color: Color, height := 10.0) -> void:
	_ring.draw_rect(Rect2(at - Vector2(2, 2), Vector2(width + 4, height + 4)), Color(0.1, 0.07, 0.14, 0.75))
	_ring.draw_rect(Rect2(at, Vector2(width * clampf(v, 0.0, 1.0), height)), color)


func _draw_hud() -> void:
	if F.is_empty() or _cam == null:
		return
	var font := _font()
	var paper := Color(0.97, 0.93, 0.84)
	var me := F[0]
	var size := _ring.size
	# --- you
	_ring.draw_string(font, Vector2(28, 40), "YOU", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, paper)
	_bar(Vector2(90, 24), 360, me.hp / HEALTH, Color(0.85, 0.25, 0.2), 16)
	_bar(Vector2(90, 48), 360, me.w.posture, Color(0.6, 0.85, 1.0), 6)
	if me.held > 0.0:
		_ring.draw_string(font, Vector2(470, 42), "%s %.1f" % [me.held_word, me.held], HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(0.6, 0.7, 1.0))
	var mode_line := ("LOCKED ON THE %s          Q next   R let go" % F[me.target].label) if me.target >= 0 else "FREE: the sword is down          Q lock on"
	_ring.draw_string(font, Vector2(28, 84), mode_line, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1.0, 0.85, 0.5) if me.target >= 0 else Color(0.8, 0.9, 1.0))
	_ring.draw_string(font, Vector2(28, 110), "a blow from the side does %d %% (F9)      enemies: %s" % [int(FLANK[flank] * 100.0), Rival.LEVEL_NAMES[_level]], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(paper, 0.7))
	# --- the others: a bar over each head, the lock mark on the one you fight
	for i in range(1, F.size()):
		var f := F[i]
		if not f.alive or f.decoy:
			continue
		var head := f.w.pos + Vector3(0, 2.08, 0)
		if _cam.is_position_behind(head):
			continue
		var hp := _cam.unproject_position(head)
		_bar(hp + Vector2(-60, 0), 120, f.hp / HEALTH, Color(0.85, 0.25, 0.2))
		_bar(hp + Vector2(-60, 14), 120, f.w.posture, Color(0.6, 0.85, 1.0), 4)
		if i == me.target:
			var top := hp + Vector2(0, -16)
			_ring.draw_colored_polygon(PackedVector2Array([top + Vector2(-11, -14), top + Vector2(11, -14), top]), Color(1.0, 0.85, 0.5))
		var word := ""
		if f.held > 0.0:
			word = "%s %.1f" % [f.held_word, f.held]
		elif f.fooled > 0.0:
			word = "FOOLED"
		elif f.w.spent > 0.0:
			word = "PARRY SPENT"
		if word != "":
			_ring.draw_string(font, hp + Vector2(-110, -34 if i == me.target else -10), word, HORIZONTAL_ALIGNMENT_CENTER, 220, 18, Color(0.7, 0.8, 1.0) if f.w.spent <= 0.0 or f.held > 0.0 else Color(1.0, 0.4, 0.3))
	# --- the papers
	var s := 96.0
	for k in 3:
		var r := Rect2(Vector2(28 + k * (s + 14), size.y - s * 1.35 - 96), Vector2(s, s * 1.35))
		var form := String(papers[k])
		var writing := _draw_slot == k
		_ring.draw_rect(r, Color(0.97, 0.93, 0.84, 0.92 if form != "" else 0.16))
		_ring.draw_rect(r, Color(0.6, 0.92, 1.0) if writing else Color(0.1, 0.07, 0.14, 0.9), false, 3.0 if writing else 2.0)
		var ink := Color(0.08, 0.06, 0.12) if form != "" else Color(paper, 0.75)
		_ring.draw_string(font, r.position + Vector2(8, 24), str(k + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, ink)
		if form != "":
			_ring.draw_string(font, r.position + Vector2(0, s * 1.35 - 12), form.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, s, 20, ink)
			var mid := r.position + Vector2(s * 0.5, s * 0.58)
			var stroke: Vector2 = {"wall": Vector2(1, 0), "root": Vector2(0, 1), "decoy": Vector2(0.72, -0.72)}[form]
			_ring.draw_line(mid - stroke * 26.0, mid + stroke * 26.0, ink, 7.0)
		else:
			_ring.draw_string(font, r.position + Vector2(0, s * 0.72), "writing" if writing else "empty", HORIZONTAL_ALIGNMENT_CENTER, s, 18, ink)
	if _help and _draw_slot < 0:
		var y := size.y - 70.0
		for line in HELP.split("\n"):
			_ring.draw_string(font, Vector2(28, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(paper, 0.78))
			y += 21.0
	if _draw_slot >= 0:
		_draw_writing(font, paper)
	elif me.target >= 0 and me.alive:
		_draw_grid(font, paper)


## The sheet being written: the nine cells, large, in the middle; the brush; the cells inked so far.
func _draw_writing(font: Font, paper: Color) -> void:
	# (small, low and half clear: you have to see who is coming for you while you write)
	var s := _ring.size.y * 0.105
	var c := Vector2(_ring.size.x * 0.5, _ring.size.y - s * 1.5 - 60)
	_ring.draw_rect(Rect2(c - Vector2(s, s) * 1.5 - Vector2(10, 10), Vector2(s, s) * 3.0 + Vector2(20, 20)), Color(0.97, 0.93, 0.84, 0.55))
	for gy in [1, 0, -1]:
		for gx in [-1, 0, 1]:
			var r := Rect2(c + Vector2(gx - 0.5, -gy - 0.5) * s + Vector2(2, 2), Vector2(s - 4, s - 4))
			if _ink.has(Vector2i(gx, gy)):
				_ring.draw_rect(r, Color(0.08, 0.06, 0.12, 0.85))
			_ring.draw_rect(r, Color(0.1, 0.07, 0.14, 0.5), false, 1.0)
	for k in range(1, _ink.size()):
		_ring.draw_line(c + Vector2(_ink[k - 1].x, -_ink[k - 1].y) * s, c + Vector2(_ink[k].x, -_ink[k].y) * s, Color(0.6, 0.92, 1.0), 6.0)
	_ring.draw_circle(c + Vector2(_brush.x, -_brush.y) * s, 12.0 if _inking else 8.0, Color(0.08, 0.06, 0.12) if not _inking else Color(0.2, 0.3, 0.8))
	_ring.draw_string(font, c + Vector2(-400, -s * 1.5 - 44), "WRITE PAPER %d: hold LEFT and draw through three cells      (RIGHT: put it away)" % (_draw_slot + 1), HORIZONTAL_ALIGNMENT_CENTER, 800, 20, paper)
	_ring.draw_string(font, c + Vector2(-400, -s * 1.5 - 20), "a row = WALL          a column = ROOT          a diagonal = DECOY", HORIZONTAL_ALIGNMENT_CENTER, 800, 20, Color(0.6, 0.92, 1.0))


## Your sword's grid, as in the duel (the cells, where the sword is, the cut drawn, the parry and its push).
func _draw_grid(font: Font, paper: Color) -> void:
	var s := _ring.size.y * 0.15
	var c := Vector2(_ring.size.x - s * 1.5 - 34, _ring.size.y - s * 1.5 - 64)
	var me := F[0].w
	var armed := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	_ring.draw_rect(Rect2(c - Vector2(s, s) * 1.5 - Vector2(6, 6), Vector2(s, s) * 3.0 + Vector2(12, 12)), Color(0.1, 0.07, 0.14, 0.6))
	for gy in [1, 0, -1]:
		for gx in [-1, 0, 1]:
			var r := Rect2(c + Vector2(gx - 0.5, -gy - 0.5) * s + Vector2(2, 2), Vector2(s - 4, s - 4))
			var here := me.cell == Vector2i(gx, gy)
			if here:
				_ring.draw_rect(r, Color(1.0, 0.55, 0.3, 0.30) if armed else Color(0.97, 0.93, 0.84, 0.16))
			_ring.draw_rect(r, Color(paper, 0.9 if here else 0.35), false, 2.0 if here else 1.0)
			_ring.draw_string(font, r.position + Vector2(8, 22), W.CELL_NAMES[gy + 1][gx + 1], HORIZONTAL_ALIGNMENT_LEFT, s - 12, 16, Color(paper, 0.95 if here else 0.5))
	var color := paper
	match me.mode:
		W.CUT, W.THRUST: color = Color(1.0, 0.55, 0.3)
		W.WARD: color = Color(0.6, 0.85, 1.0)
		W.REST: color = Color(0.6, 0.6, 0.65)
		W.OPEN: color = Color(1.0, 0.3, 0.25)
	var at := c + Vector2(me.p.x + me.fling.x * 0.6, -me.p.y - me.fling.y * 0.6) * s
	if me.mode == W.CUT:
		var to := me.cut_from + me.cut_dir * me.cut_len
		_ring.draw_line(c + Vector2(me.cut_from.x, -me.cut_from.y) * s, c + Vector2(to.x, -to.y) * s, Color(1.0, 0.55, 0.3, 0.7), 6.0)
	if me.spent > 0.0:
		var hp := c + Vector2(0, -s * 1.5 - 22)
		var red := Color(1.0, 0.35, 0.25, 0.95)
		_bar(hp + Vector2(-70, -5), 140, me.spent / W.PARRY_SPENT, red)
		_ring.draw_string(font, hp + Vector2(-110, -14), "PARRY SPENT", HORIZONTAL_ALIGNMENT_CENTER, 220, 17, red)
	if me.mode == W.PARRY:
		var live := Color(0.6, 0.92, 1.0, 0.95)
		var mid := c + Vector2(me.cell.x, -me.cell.y) * s
		_ring.draw_rect(Rect2(mid - Vector2(s, s) * 0.5 + Vector2(3, 3), Vector2(s, s) - Vector2(6, 6)), live, false, 4.0)
		var left := 1.0 - clampf(me.parry_t / W.PARRY_BEAT, 0.0, 1.0)
		_ring.draw_rect(Rect2(mid + Vector2(-s * 0.5 + 6, s * 0.5 - 14), Vector2((s - 12) * left, 8)), live)
		var push := me.aim_dir()
		if push == Vector2.ZERO:
			_ring.draw_arc(mid, 30.0, 0, TAU, 28, Color(live, 0.6), 3.0)
		else:
			var tip := mid + Vector2(push.x, -push.y) * s * 0.95
			_ring.draw_line(mid, tip, live, 7.0)
			var back := (mid - tip).normalized() * 24.0
			_ring.draw_line(tip, tip + back.rotated(0.5), live, 7.0)
			_ring.draw_line(tip, tip + back.rotated(-0.5), live, 7.0)
	_ring.draw_circle(at, 8.0 + 13.0 * me.structure, color)
	_ring.draw_arc(c + Vector2(me.cur.x, -me.cur.y) * s, 18, 0, TAU, 28, Color(1, 1, 1, 0.95), 3.0)
	var next := me.next_cut()
	var state: String = {"firm": "FIRM", "flow": "FOLLOW UP", "spent": "SPENT: WAIT", "loose": "LOOSE"}[next]
	var tone := Color(1.0, 0.4, 0.3) if next in ["loose", "spent"] else (Color(1.0, 0.80, 0.36) if next == "flow" else paper)
	if me.mode == W.PARRY:
		state = "PARRY: MOUSE = PUSH"
		tone = Color(0.6, 0.9, 1.0)
	elif me.mode == W.WARD:
		state = "COUNTER NOW" if me.earned > 0.0 else "WARD"
		tone = Color(1.0, 0.80, 0.36) if me.earned > 0.0 else Color(0.6, 0.85, 1.0)
	elif me.earned > 0.0 and me.mode == W.READY:
		state = "COUNTER NOW"
		tone = Color(1.0, 0.80, 0.36)
	_ring.draw_string(font, c + Vector2(-s * 1.5, s * 1.5 + 36), "%s  %s" % [me.cell_name(), state], HORIZONTAL_ALIGNMENT_LEFT, -1, 26, tone)


# ---------------------------------------------------------------- pictures and measurement

func _save_shot() -> void:
	var index := _shots_done
	_shots_done += 1
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s_%d.png" % [_shot, index])
	print("saved %s_%d.png" % [_shot, index])
	if index == _shot_times.size() - 1:
		_done = true
		print(summary())
		get_tree().quit()


func summary() -> String:
	var hps: Array = []
	for i in enemies_alive():
		hps.append(int(ceil(F[i].hp)))
	return "yard t=%.1f result=%s you=%d enemies=%s flank=%d %% log=%s" % [_t, result if result != "" else "-", int(ceil(F[0].hp)), str(hps), int(FLANK[flank] * 100.0), str(log)]


## --yard-sim=N: N whole fights of the computer playing you (--p0) against the enemies, headless, no pictures.
func _run_sim() -> void:
	if _p0 < 0:
		_p0 = 2
	var won := 0
	var lost := 0
	var drawn := 0
	var total_t := 0.0
	var left := 0.0
	var forms := {}
	for n in _sim_n:
		_seed += 1
		_build()
		log.clear()
		var ticks := 0
		while result == "" and ticks < 120 * 240:
			_t += 1.0 / 120.0
			sim(1.0 / 120.0)
			ticks += 1
		total_t += ticks / 120.0
		if result == "won":
			won += 1
			left += F[0].hp
		elif result == "lost":
			lost += 1
		else:
			drawn += 1
		for key: String in log:
			if key.begins_with("form ") or key.find("side") >= 0 or key.find("back") >= 0:
				forms[key] = int(forms.get(key, 0)) + int(log[key])
	print("yard sim: you=%s%s against %d %s, flank %d %%: won %d  lost %d  unfinished %d  of %d   mean fight %.1f s   health left when winning %.0f   %s" % [
		Rival.LEVEL_NAMES[_p0], "" if _p0_forms else " (no papers)", _n_enemies, Rival.LEVEL_NAMES[_level], int(FLANK[flank] * 100.0), won, lost, drawn, _sim_n,
		total_t / maxf(1.0, float(_sim_n)), left / maxf(1.0, float(won)), str(forms)])
	get_tree().quit()
