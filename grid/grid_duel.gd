extends Node3D
## Nine-grid sword prototype (5). The mouse moves a cursor over a 3 x 3 grid of real stances; a cut
## is a drag from one cell to another with the cut button held. See grid/grid_swordsman.gd.
##
##   MOUSE         move between cells = change stance (the grid bottom-right shows cursor and sword).
##                 One step to a neighbouring cell keeps your grip; flailing (two cells at once, back and forth) loses it.
##   LEFT MOUSE    hold, then drag into another cell: CUT along that line. Longer drag = harder cut.
##                 Let go at once = feint. A loose sword only touches. Two cuts flow: one follow-up on a new line
##                 from where the first ended is a full cut; a third in a row, or the same line again, only touches.
##   RIGHT MOUSE   hold: WARD the cell the cursor is in. F as the blow arrives in that cell = parry: its sword is pushed (V: how the push is aimed).
##                 A cut or thrust out of a ward is slower (the guard comes down first), unless you have just blocked.
##   E / MIDDLE    THRUST, from MIDDLE or LOW.
##   WASD move (locked on)   SPACE jump, again in the air   SHIFT dash (once in the air)
##   G  the opponent: holds wards / reads your stance and wards it / THE RIVAL (the bout) / punishes a loose sword
##   1 2 3 (on the title or the pause screen)  the rival: novice (the default), adept, master (grid/rival.gd)
##   R restart   Esc or P pause (shows the controls)   H hide the HUD   B blocking rule (starts on NEAR)
##   ENTER / SPACE  play again, on the end screen
##
## The bout (grid/bout.gd, docs/design/spec_match_structure.md) runs against the attacking opponent: three
## wounds lose a round (a heavy cut is two), three rounds win. The other three dummies are practice, no score.
##
## Two game modes (game/session.gd: Session.mode, Session.level, Session.practice; the hub sets them and starts this scene):
##   "rounds"  CUT BY CUT: the bout above.
##   "health"  LAST STAND: one continuous fight. 100 health each; a cut takes 25, a heavy cut 40, a thrust 12, a touch 5.
##             A real hit knocks the victim back a step and the sword out of line for a moment; a touch is a stumble
##             (slowed, pushed, the grip shaken, 0.10 off the posture bar; the sword stays in hand). Nothing stops or
##             restarts. A guard that breaks leaves its owner open: the next hit in that opening does 1.5 times damage.
##             Against stalling and flailing (all measured, README "Game modes"): posture recovers only with the ward
##             down and 2.5 s after the last block; a cut too weak to wound that meets a guard is turned aside and leaves
##             its owner open; a used-up run of cuts stays used up through a hit. Constants: Bout, GridSwordsman, here.
##   --game=rounds|health sets the mode for a direct launch or a test. Started from the hub (Session.from_hub): no title,
##   the end screen offers ENTER fight again / ESC return, and ESC on the pause screen returns to the grounds.
##
## Self-check: godot --path . -- --auto --mode=0..3 --shot=C:/out/g --shots=2,9   (scripted strokes; prints what happened)
##   headless too: --headless ... -- --auto [--until=12]   prints the same result line and quits (no pictures)
##   --practice (no bout)   --bout (with --auto: play the bout; headless it runs to the end of the match)
##   --bout-test (headless: scripted rounds through the real fight, PASS / FAIL lines)
##   --health-test (headless: the health mode's rules and the hub round trip through the real fight; grid/health_test.gd)
##   --from-hub (test: behave as when the hub started the fight)
##   environment DUEL_LEAVE_AT=<s> (test: a fight the hub started walks out by itself after that long, as ESC, ESC would)
##   --nohud (no text, no through-body blade bars)   --sideview[=<m>] (review camera: both in profile, 5 m)   --orbit=<deg>,<dist>,<height>
##   --hudtest[=lose] (walks the bout's HUD through a match)   --title   --pause-at=<s>   (overlay screenshots)
##   --rival=novice|adept|master|drill (default novice; drill: the old scripted attacker)   --seed=<n>
##   --ai-test [--bouts=<n>] [--mirror-bouts=<n>] [--proxy-bouts=<n>] [--ai-log]  (headless: the rival against the dummies, itself
##     and a simulated person; tells, grace and side fairness measured; grid/rival_test.gd)
##   --ai-test --feel | --strategies  (headless: the combat feel audit; with --strategies also scripted ways of playing, bout by bout)

const W := preload("res://grid/grid_swordsman.gd")
const Rival := preload("res://grid/rival.gd")
const RivalTest := preload("res://grid/rival_test.gd")
const HealthTest := preload("res://grid/health_test.gd")
const ParryTest := preload("res://grid/parry_test.gd")
const DrillTest := preload("res://grid/drill_test.gd")
const SUBSTEPS := 5
const BODY_R := 0.27
const BODY_GAP := 1.15       # the two bodies are pushed apart under this (robes and cloaks must not merge)
const TOUCH := 0.30         # power of a cut (see GridSwordsman.power): a touch, a cut, a heavy cut
const CUT := 0.60
const HEAVY := 1.15
const GUARD_R := 0.24        # a ward meets the blade this far out from the body
const LOOSE := 0.35          # grip below this: the sword is beaten aside
const MOUSE := 0.0075       # cells per pixel of mouse travel
const RULES := ["EXACT", "SIDE", "STANCE", "NEAR"]
const RULE_HELP := [
	"RIGHT (hold) ward: must be on the side the cut comes in from AND at the height it arrives. F in time = parry.",
	"RIGHT (hold) ward: the right side always blocks. Right height too = clean (F in time = parry). Wrong height = costly.",
	"A settled stance guards its own side with no button (right height = clean). RIGHT (hold) wards faster; F out of it parries.",
	"RIGHT (hold) ward: the cell the cut arrives in = clean (F in time = parry: you push their sword). One cell off, sideways or in height = blocked but costly. Further = hit."]
const FREEZE := 0.15         # seconds time stands still on a parry (FREEZE aiming): the push is chosen in it
const HEAVY_COST := 1.7      # posture cost of a block at the wrong height, against a plain block
const GUARD_OPEN := 0.75     # a broken guard leaves its owner open this long
const WEAK_OPEN := 0.70      # health mode: a cut too weak to wound, met by a guard, is turned aside and leaves its owner open this long
const MODES := ["HOLDS WARDS", "READS YOUR STANCE AND WARDS IT", "THE RIVAL: ATTACKS AND DEFENDS", "PUNISHES A LOOSE SWORD"]
const LINES := [[Vector2(0, 1), Vector2(0, -1)], [Vector2(1, 1), Vector2(-1, -1)], [Vector2(-1, 1), Vector2(1, -1)],
	[Vector2(1, 0), Vector2(-1, 0)], [Vector2(-1, 0), Vector2(1, 0)], [Vector2(1, -1), Vector2(-1, 1)], [Vector2(0, 1), Vector2(0, 0)],
	[Vector2(-1, 1), Vector2(1, 1)], [Vector2(1, 1), Vector2(-1, 1)], [Vector2(-1, -1), Vector2(1, -1)], [Vector2(1, -1), Vector2(-1, -1)],
	[Vector2(1, 1), Vector2(0, -1)], [Vector2(-1, 1), Vector2(0, -1)], [Vector2(0, -1), Vector2(0, 1)]]

var who: Array[GridSwordsman] = [GridSwordsman.new(), GridSwordsman.new()]
var inp: Array = [W.Inp.new(), W.Inp.new()]
var _skins: Array[DuelSkin] = []
var _fx: DuelFx
var _world: Meadow
var _orbit := Vector3.ZERO      # test only: view the pair from (angle, distance, height)
var _sideview := 0.0            # test only: view the pair square from the side, this far off
var _serif: SystemFont
var _help := 2               # H: 2 everything, 1 the grid only, 0 a clean picture
var _cam: Camera3D
var _info: Label
var _big: Label
var _ring: Control
var _xrays: Array[MeshInstance3D] = []
var _rule := 3                # which blocking rule is in use (B switches; NEAR is the default since 2026-12-04)
var _bare := false            # test only: nobody guards
var _why: Array[String] = ["", ""]   # why each fighter's guard last failed
var _mode := 0
var _paused := false
var _stop := 0.0
var _shake := 0.0
var _banner_t := 0.0
var _hurt: Array[float] = [0.0, 0.0]
var _t := 0.0
var _ai_t := 0.0
var _ai_phase := 0
var _ai_from := Vector2.ZERO
var _ai_to := Vector2.ZERO
var _ai_want := Vector2.ZERO
var _ai_feint := false
var _touch_cool := 0.0
var _pending := Vector2.ZERO
var _p_log: Array = []
var _best := 0.0
var _last := ""
var _auto := false
var _shot := ""
var _shot_times: Array = [2.0, 4.0]
var _shots_done := 0
var _log := {}
var _rng := RandomNumberGenerator.new()
var parry_test := false
var drill_test := false
var _drill: Drill               # practice: the lesson playing fighter 1 (null: a free dummy, or no practice)
var _drill_id := ""             # ... and its id in Drill.LIST ("" until one is chosen)
var _drill_menu := false        # the practice menu is up: nothing moves
var _drill_sel := 0
var _slow := false              # practice: half speed (T)
var _parrydemo := false
var _pd_cut := false
var _matrix := false
var _gap := 1.45
var _events: Array = []
var _bout: Bout                 # null in practice (and in --auto / --matrix unless --bout)
var _hud2: BoutHud
var _practice := false
var _title := false             # the title overlay is up: nothing moves until a key
var _headless := false
var _beat_was := [0.0, 0.0]
var _parried := {}              # a parry made this tick, its push still to be settled (see _resolve_parry)
var push_script: Array = [null, null]      # tests: the push each fighter gives when it parries (Vector2, own grid; null: its own)
var last_push := {}             # the last push made: {by, dir, given, thrust}
var _scripted := false          # --bout-test: both fighters' inputs are set by the test
var _hudtest := ""              # "", "win", "lose"
var _ht_t := 0.0
var _ht_n := 0
var _pause_at := 0.0
var _until := 0.0               # --auto: print the result line and quit at this time
var _done := false
var _level := 0                 # the rival in mode 2: 0 novice (the default), 1 adept, 2 master; -1 the old scripted attacker
var _p0_level := -1             # --ai-test: a rival plays fighter 0 as well
var _p0_factory := Callable()   # --ai-test: ... or anything else with think() and heard() (the simulated human), made per bout from a seed
var _pilot: Array = [null, null]     # per fighter: a Rival (or the test's stand-in for a player), or null
var _seed := 7
var _starts := 0
var _force_bout := false        # --ai-test: a bout against any dummy
var _game := "rounds"           # the game mode: "rounds" or "health" (Session.MODES)
var _from_hub := false          # the hub started this fight: no title, and leaving it goes back there
var _leave_seam := Callable()   # test only: called instead of Session.to_hub()
var _leave_at := 0.0            # test only (environment DUEL_LEAVE_AT=<s>; a flag would send the hub straight back here): leave for the hub then


func _ready() -> void:
	var mode_given := false
	var force_bout := false
	var bout_test := false
	var level_given := false
	var seed_given := false
	var ai_test := false
	var health_test := false
	# what the hub chose (the defaults when launched directly); the flags below overrule it
	_game = Session.mode if Session.mode in Session.MODES else "rounds"
	_level = clampi(Session.level, 0, 2)
	_practice = Session.practice
	_from_hub = Session.from_hub
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--game="):
			var game := arg.trim_prefix("--game=").to_lower()
			if game in Session.MODES:
				_game = game
			else:
				print("warning: %s is not rounds or health; using rounds" % arg)
				_game = "rounds"
		if arg == "--from-hub":
			_from_hub = true
		if arg == "--health-test":
			health_test = true
		if arg == "--anime":
			Meadow.anime = true     # cel-shaded anime-style fighters (the default since 2026-12-02)
		if arg == "--sunset":
			Meadow.dusk = false    # the earlier painted-sunset meadow
		if arg == "--ink":
			Meadow.dusk = false    # the earlier ink-on-paper look
			Meadow.ink = true
		if arg == "--auto":
			_auto = true
		if arg.begins_with("--shot="):
			_shot = arg.trim_prefix("--shot=")
		if arg.begins_with("--shots="):
			_shot_times = Array(arg.trim_prefix("--shots=").split(",")).map(func(x: String) -> float: return float(x))
		if arg.begins_with("--mode="):
			_mode = _int_flag(arg, MODES.size() - 1, 0)
			mode_given = true
		if arg.begins_with("--orbit="):
			var o := arg.trim_prefix("--orbit=").split(",")
			if o.size() == 3 and o[0].is_valid_float() and o[1].is_valid_float() and o[2].is_valid_float():
				_orbit = Vector3(deg_to_rad(float(o[0])), float(o[1]), float(o[2]))
			else:
				print("warning: %s ignored, it needs three numbers: --orbit=<deg>,<dist>,<height>" % arg)
		if arg == "--nohud":
			_help = 0
		if arg == "--sideview" or arg.begins_with("--sideview="):
			var sv := arg.get_slice("=", 1)
			_sideview = float(sv) if (sv.is_valid_float() and float(sv) > 0.5) else 5.0
		if arg == "--matrix":
			_matrix = true
		if arg.begins_with("--rule="):
			_rule = _int_flag(arg, RULES.size() - 1, 3)
		if arg.begins_with("--gap="):
			var g := arg.trim_prefix("--gap=")
			if g.is_valid_float() and float(g) > 0.0:
				_gap = float(g)
			else:
				print("warning: %s ignored, it needs a distance in metres; using %.2f" % [arg, _gap])
		if arg == "--practice":
			_practice = true
		if arg == "--bout":
			force_bout = true
		if arg == "--bout-test":
			bout_test = true
		if arg == "--hudtest" or arg.begins_with("--hudtest="):
			_hudtest = "lose" if arg.ends_with("=lose") else "win"
		if arg == "--title":
			_title = true
		if arg.begins_with("--pause-at="):
			_pause_at = float(arg.trim_prefix("--pause-at="))
		if arg.begins_with("--parry="):
			W.parry_aim = maxi(0, W.AIM_NAMES.find(arg.trim_prefix("--parry=").to_upper()))
		if arg.begins_with("--drill="):
			_drill_id = arg.trim_prefix("--drill=").to_lower()
			_practice = true
		if arg == "--drill-test":
			drill_test = true
		if arg == "--parry-stay":
			W.parry_follow = false      # after a parry that caught, the parrier's blade stays in its cell (to compare; see README)
		if arg == "--parrydemo":
			_parrydemo = true       # (with --auto) your cut is parried and pushed every three seconds: for pictures of the HUD
		if arg == "--parry-test":
			parry_test = true
		if arg.begins_with("--until="):
			_until = float(arg.trim_prefix("--until="))
		if arg.begins_with("--rival="):
			var names := ["drill", "novice", "adept", "master"]
			var text := arg.trim_prefix("--rival=").to_lower()
			if text in names:
				_level = names.find(text) - 1
			elif text in ["0", "1", "2"]:
				_level = int(text)
			else:
				print("warning: %s is not novice, adept, master or drill; using novice" % arg)
				_level = 0
			level_given = true
		if arg.begins_with("--seed="):
			_seed = int(arg.trim_prefix("--seed="))
			seed_given = true
		if arg == "--ai-test":
			ai_test = true
	_headless = DisplayServer.get_name() == "headless"
	_leave_at = float(OS.get_environment("DUEL_LEAVE_AT")) if _from_hub else 0.0
	if _hudtest != "":
		_auto = true
		force_bout = true
	if parry_test:
		health_test = true      # the same footing again, and the health fight: nothing stops for a wound
	if health_test:
		bout_test = true        # the same footing: both inputs written by the test, a bout forced
		_game = "health"
	if bout_test:
		_scripted = true
		force_bout = true
		_auto = false
		_practice = false
	if force_bout:
		_mode = 2
		_practice = false
	elif _auto or _matrix:
		_practice = true        # the scripted checks keep their old output
	elif not mode_given and not _practice:
		_mode = 2               # a plain launch is a bout
	if drill_test:
		_practice = true
		_auto = true
	if not (_auto or _matrix or _scripted or ai_test):
		_title = _wants_title(false, _from_hub) and not _practice
		if _practice:
			_help = 1                   # practice: the lesson's own panel, not the wall of text (H brings it back)
			_drill_menu = _drill_id == ""       # ... and its menu is the first screen
		if not seed_given:
			_seed = int(Time.get_ticks_usec() % 1000000)     # a played game: a different rival each launch
	if not level_given and (_hudtest != "" or (_auto and not force_bout)):
		_level = -1             # the scripted checks keep their old opponent and their old output
	_rng.seed = _seed
	Session.mode = _game            # (so that anything else that asks sees what is being played)
	Session.practice = _practice
	Session.from_hub = _from_hub
	if _level >= 0:
		Session.level = _level
	if OS.get_cmdline_user_args().has("--fxtest"):
		# show the heavy-cut effects on their own, for screenshots
		get_tree().create_timer(1.80).timeout.connect(func() -> void:
			var at := (who[0].pos + who[1].pos) * 0.5 + Vector3(0, 1.3, 0)
			_fx.slash(at, 0.45, Color(0.95, 0.06, 0.05))
			_fx.slash(at, 1.60, Color(0.10, 0.25, 1.0), 7.5, 0.75)
			_fx.shatter(_cam.unproject_position(at) / Vector2(get_viewport().get_visible_rect().size)))
	Engine.physics_ticks_per_second = 120      # a strike lasts about an eighth of a second
	_world = Meadow.new()
	add_child(_world)
	_fx = DuelFx.new()
	add_child(_fx)
	for i in 2:
		var skin := DuelSkin.new()
		skin.rival = i == 1
		add_child(skin)
		_skins.append(skin)
		if Meadow.dusk:
			_fx.add_trail(skin, Color(1.0, 0.90, 0.74) if i == 0 else Color(0.72, 0.88, 1.0))
		else:
			_fx.add_trail(skin, Color(0.03, 0.03, 0.035) if i == 0 else Color(0.80, 0.04, 0.03))
	# Your own blade, drawn through your body: a left-side stance is otherwise hidden behind you.
	for n in 2:
		var xr := MeshInstance3D.new()
		var bar := BoxMesh.new()
		bar.size = Vector3(0.004, 0.010, W.BLADE) if n == 0 else Vector3(0.005, 0.014, W.BLADE)
		xr.mesh = bar
		var xm := StandardMaterial3D.new()
		xm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		xm.no_depth_test = true
		xm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		xm.albedo_color = Color(0.95, 0.93, 0.88, 0.35) if n == 0 else Color(0.85, 0.05, 0.04, 0.70)
		xm.render_priority = 10 + n
		xr.material_override = xm
		xr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(xr)
		_xrays.append(xr)
	_cam = Camera3D.new()
	_cam.fov = 46.0
	add_child(_cam)
	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	_info = _label(layer, 20, Vector2(24, 18))
	_big = _label(layer, 46, Vector2.ZERO)
	_big.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_big.offset_top = 330
	_big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ring = Control.new()
	_ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring.draw.connect(_draw_grid)
	layer.add_child(_ring)
	_hud2 = BoutHud.new()
	_hud2.font = _font()
	layer.add_child(_hud2)
	_start()
	if _matrix:
		_run_matrix()
		return
	if drill_test:
		var wrong: int = DrillTest.new().run(self)
		get_tree().quit(1 if wrong > 0 else 0)
		return
	if parry_test:
		var bad: int = ParryTest.new().run(self)
		get_tree().quit(1 if bad > 0 else 0)
		return
	if health_test:
		_run_health_test.call_deferred()      # (after _ready: its last step changes scene, which cannot be done from in here)
		return
	if bout_test:
		_run_bout_test()
		return
	if ai_test:
		var failed: int = RivalTest.new().run(self)
		get_tree().quit(1 if failed > 0 else 0)
		return
	if _auto and _headless and get_tree().current_scene == self:
		# no renderer and nobody watching: play the scripted fight straight through, print, quit
		if _until <= 0.0:
			_until = 300.0 if _bout != null else float(_shot_times[_shot_times.size() - 1])
		var ticks := 0
		while not _done and ticks < 120 * 600:
			_physics_process(1.0 / 120.0)
			ticks += 1
		return
	if not _auto and not _title:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _run_health_test() -> void:
	var tree := get_tree()      # (the test's last step leaves for the hub for real: this node is then out of the tree)
	var failed: int = HealthTest.new().run(self)
	tree.quit(1 if failed > 0 else 0)


## The title overlay comes up on a direct launch by a person; the hub is the title when it started the fight.
func _wants_title(scripted: bool, from_hub: bool) -> bool:
	return not scripted and not from_hub


## A whole-number flag kept inside 0..top; anything else is replaced, with one line saying so.
func _int_flag(arg: String, top: int, fallback: int) -> int:
	var text := arg.get_slice("=", 1)
	if text.is_valid_int() and int(text) >= 0 and int(text) <= top:
		return int(text)
	var used := clampi(int(text), 0, top) if text.is_valid_int() else fallback
	print("warning: %s is not in 0..%d; using %d" % [arg, top, used])
	return used


## One serif face for all text: quiet, a little old.
func _font() -> Font:
	if _serif == null:
		_serif = SystemFont.new()
		_serif.font_names = PackedStringArray(["Yu Mincho", "Cambria", "Georgia", "Times New Roman"])
	return _serif


func _label(layer: CanvasLayer, size: int, at: Vector2) -> Label:
	var l := Label.new()
	l.position = at
	l.add_theme_font_override("font", _font())
	l.add_theme_color_override("font_color", Color(0.93, 0.88, 0.78))
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.06))
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color(0.1, 0.07, 0.14))
	l.add_theme_constant_override("outline_size", maxi(3, size / 6))
	layer.add_child(l)
	return l


func _reset() -> void:
	who[0].place(Vector3(0, 0, 1.6), Vector3(0, 0, -1))
	who[1].place(Vector3(0, 0, -1.6), Vector3(0, 0, 1))
	for i in 2:
		who[i].wounds = 0
	_place_skins()
	for s in _skins:
		s.snap()
	_fx.clear_trails()
	_best = 0.0
	_last = ""
	_hurt = [0.0, 0.0]
	_ai_phase = 0
	_ai_t = 0.0


## A fresh start: a new bout when the opponent fights back (and this is not practice), else just the reset.
func _start() -> void:
	_bout = Bout.new(_game) if (not _practice and (_mode == 2 or _force_bout)) else null
	_starts += 1
	if _p0_factory.is_valid():
		_pilot[0] = _p0_factory.call(_seed * 7919 + _starts * 2)
	else:
		_pilot[0] = Rival.new(0, _p0_level, _seed * 7919 + _starts * 2) if _p0_level >= 0 else null
	_pilot[1] = Rival.new(1, _level, _seed * 7919 + _starts * 2 + 1) if (_mode == 2 and _level >= 0 and not _scripted) else null
	_drill = null
	if _practice and _drill_id != "" and Drill.index_of(_drill_id) >= 0 and not Drill.LIST[Drill.index_of(_drill_id)].has("free"):
		_drill = Drill.new(_drill_id, _seed * 31 + _starts)
		_drill.duel = self
		_pilot[1] = _drill
		if OS.get_cmdline_user_args().has("--student"):
			var student := DrillTest.Student.new()      # (for pictures: the test's scripted student plays you)
			student.drill = _drill
			student.push = Vector2(1, -1)
			_pilot[0] = student
	for pilot: Variant in _pilot:
		if pilot is Rival:
			(pilot as Rival).health_mode = _bout != null and _bout.is_health()
	for w in who:
		w.tiring = _bout != null and _bout.is_health()      # posture pressure: a guard held up does not recover
		w.keeps_run = w.tiring                              # ... and a knock does not give a used-up run of cuts a fresh start
	_stop = 0.0
	_hud2.clear()
	if _bout != null:
		_bout_events()       # the first "round_start" places the fighters
	else:
		_reset()


## After a wound: both stood back up START_GAP apart on the line they were on (Bout.restart_positions).
func _separate(victims: Array) -> void:
	var at := Bout.restart_positions(who[0].pos, who[1].pos)
	who[0].recover(at[0], at[1] - at[0])
	who[1].recover(at[1], at[0] - at[1])
	for v: int in victims:
		who[v].posture = maxf(who[v].posture, Bout.POSTURE_FLOOR)
	_hurt = [0.0, 0.0]
	_ai_phase = 0
	_ai_t = 0.4
	_place_skins()
	for s in _skins:
		s.snap()
	_fx.clear_trails()


func _bout_events() -> void:
	var evs := _bout.events.duplicate()
	_bout.events.clear()
	for ev: Dictionary in evs:
		match ev["type"]:
			"round_start":
				_reset()
				if _bout.is_health():
					_hud2.announce(Session.MODE_NAMES["health"], "no rounds, no clock: the last one standing", BoutHud.PAPER, 1.1)
				else:
					_hud2.announce("ROUND %d" % ev["round"], "", BoutHud.PAPER, 1.0)
			"begin":
				_hud2.announce("BEGIN", "", BoutHud.GOLD, 0.7)
			"break_end":
				_separate(ev["victims"])
			"sudden":
				_hud2.announce("LAST CUT", "level on wounds and posture: the next wound wins", BoutHud.GOLD, 2.0)
			"round_end":
				var w: int = ev["winner"]
				var sub: String = {"wounds": "", "time": "on time: fewer wounds", "posture": "on time: more posture left",
					"position": "held the centre", "draw": "both fall: the round is fought again"}[ev["why"]]
				if w < 0:
					_hud2.announce("DRAWN", sub, BoutHud.PAPER, Bout.ROUND_END_TIME)
				else:
					_hud2.announce("ROUND TO YOU" if w == 0 else "ROUND LOST", sub, BoutHud.GOLD if w == 0 else BoutHud.RED, Bout.ROUND_END_TIME)
			"match_end":
				_hud2.clear()
				Session.last_result = {"mode": _game, "won": _bout.winner == 0, "level": maxi(_level, 0), "detail": _bout.detail()}


func _set_paused(on: bool) -> void:
	_paused = on
	if not _auto and not _scripted:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if on else Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	var me: W.Inp = inp[0]
	var key_down := event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo
	var click := event is InputEventMouseButton and (event as InputEventMouseButton).pressed
	if (_title or _paused) and key_down and (event as InputEventKey).keycode in [KEY_1, KEY_2, KEY_3]:
		# choose the rival; the duel starts over
		_level = (event as InputEventKey).keycode - KEY_1
		Session.level = _level
		_mode = 2
		_start()
		return
	if _drill_menu:
		_menu_input(event, key_down, click)
		return
	if _title:
		# "press any key": the key only closes the title
		if key_down or click:
			_title = false
			if not _auto:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	if _paused:
		if _practice and key_down and (event as InputEventKey).keycode == KEY_TAB:
			_set_paused(false)
			_open_menu()
			return
		if _from_hub and key_down and (event as InputEventKey).keycode == KEY_ESCAPE:
			_leave()                # "return to the grounds" (P or a click goes back to the duel)
		elif click or (key_down and (event as InputEventKey).keycode in [KEY_ESCAPE, KEY_P]):
			_set_paused(false)
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var rel := (event as InputEventMouseMotion).relative
		_pending += Vector2(rel.x, -rel.y) * MOUSE
	elif click:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif (event as InputEventMouseButton).button_index == MOUSE_BUTTON_MIDDLE:
			me.thrust = true
	elif key_down:
		var over := _bout != null and _bout.phase == Bout.MATCH_END
		if over and _from_hub and (event as InputEventKey).keycode == KEY_ESCAPE:
			_leave()                # the end screen, reached from the hub: ESC goes back there
			return
		match (event as InputEventKey).keycode:
			KEY_SPACE:
				if over:
					_confirm()
				else:
					me.jump = true
			KEY_ENTER, KEY_KP_ENTER:
				if over:
					_confirm()
			KEY_SHIFT: me.dash = true
			KEY_F: me.parry = true
			KEY_E: me.thrust = true
			KEY_V:
				W.parry_aim = (W.parry_aim + 1) % W.AIM_NAMES.size()
				_say("PARRY AIM: " + W.AIM_NAMES[W.parry_aim], Color(1, 1, 1))
			KEY_N:
				W.parry_follow = not W.parry_follow
				_say("AFTER YOUR PARRY THE BLADE " + ("FOLLOWS THE PUSH" if W.parry_follow else "STAYS IN ITS CELL"), Color(1, 1, 1))
			KEY_TAB:
				if _practice:
					_open_menu()
			KEY_T:
				if _practice:
					_slow = not _slow
					_say("SLOW MOTION" if _slow else "FULL SPEED", Color(1, 1, 1))
			KEY_G:
				if _practice and not _scripted and not _auto:
					_open_menu()    # (practice: one menu instead of cycling through opponents)
					return
				_mode = (_mode + 1) % MODES.size()
				if not _practice:
					_start()        # a change of opponent restarts the match
			KEY_B:
				_rule = (_rule + 1) % RULES.size()
				_say("BLOCKING RULE: " + RULES[_rule], Color(1, 1, 1))
			KEY_R: _start()
			KEY_H: _help = (_help + 2) % 3
			KEY_P, KEY_ESCAPE: _set_paused(true)


# ---------------------------------------------------------------- practice: the menu and the lessons

func _open_menu() -> void:
	_drill_menu = true
	_drill_sel = maxi(0, Drill.index_of(_drill_id))


## Start entry `k` of Drill.LIST: a lesson (a Drill plays fighter 1) or one of the free dummies.
func _pick_drill(k: int) -> void:
	var entry: Dictionary = Drill.LIST[clampi(k, 0, Drill.LIST.size() - 1)]
	_drill_id = entry["id"]
	_drill_menu = false
	_practice = true
	_mode = int(entry.get("free", 0))
	if _mode == 2 and _level < 0:
		_level = 0
	_start()
	if not _headless and not _auto:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _menu_input(event: InputEvent, key_down: bool, click: bool) -> void:
	if click:
		_pick_drill(_drill_sel)
	if not key_down:
		return
	var code := (event as InputEventKey).keycode
	if code >= KEY_1 and code <= KEY_9 and code - KEY_1 < Drill.LIST.size():
		_pick_drill(code - KEY_1)
		return
	match code:
		KEY_W, KEY_UP:
			_drill_sel = posmod(_drill_sel - 1, Drill.LIST.size())
		KEY_S, KEY_DOWN:
			_drill_sel = posmod(_drill_sel + 1, Drill.LIST.size())
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_F:
			_pick_drill(_drill_sel)
		KEY_ESCAPE, KEY_TAB:
			if _drill_id != "":
				_drill_menu = false         # back to the lesson that was running
			elif _from_hub:
				_leave()


## The practice panel (top left): the lesson, what just happened, the tally, the few keys. And, while a blow is on
## its way in a lesson that foretells it, the timing bar: the marker runs to the right end, the bright part is F.
func _draw_practice() -> void:
	var font := _font()
	var paper := Color(0.97, 0.93, 0.84)
	var size := _ring.size
	if _drill_menu:
		_ring.draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.03, 0.08, 0.78))
		var w := minf(900.0, size.x - 80.0)
		var x0 := (size.x - w) * 0.5
		var y := size.y * 0.12
		_ring.draw_string(font, Vector2(x0, y), "PRACTICE", HORIZONTAL_ALIGNMENT_LEFT, -1, 44, paper)
		_ring.draw_string(font, Vector2(x0, y + 30), "the parry school, and free practice. No score.", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(paper, 0.7))
		y += 78
		for k in Drill.LIST.size():
			var entry: Dictionary = Drill.LIST[k]
			var on := k == _drill_sel
			if k == 6:
				y += 14
			if on:
				_ring.draw_rect(Rect2(x0 - 12, y - 26, w + 24, 36), Color(1.0, 0.80, 0.36, 0.18))
			_ring.draw_string(font, Vector2(x0, y), "%d   %s" % [k + 1, entry["name"]], HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(1.0, 0.80, 0.36) if on else Color(paper, 0.8))
			y += 38
		y += 18
		_ring.draw_multiline_string(font, Vector2(x0, y), Drill.LIST[_drill_sel]["text"], HORIZONTAL_ALIGNMENT_LEFT, w, 22, 4, paper)
		_ring.draw_string(font, Vector2(x0, size.y - 46), "W / S or the arrows, then ENTER  (or just press the number)      %s" % (
			"ESC: back to the lesson" if _drill_id != "" else ("ESC: back to the grounds" if _from_hub else "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(paper, 0.7))
		return
	if _drill_id == "":
		return
	if _paused:
		# paused in practice: the lesson's feedback stays up, large, with the last few repetitions under it
		_ring.draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.03, 0.08, 0.80))
		var pw := minf(1000.0, size.x - 80.0)
		var px := (size.x - pw) * 0.5
		var py := size.y * 0.11
		_ring.draw_string(font, Vector2(px, py), "PAUSED", HORIZONTAL_ALIGNMENT_LEFT, -1, 44, paper)
		_ring.draw_string(font, Vector2(px, py + 32), "PRACTICE:  " + String(Drill.LIST[Drill.index_of(_drill_id)]["name"]) + (("      " + _drill.tally()) if _drill != null else ""),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(1.0, 0.80, 0.36))
		py += 84
		if _drill != null:
			if _drill.history.is_empty():
				_ring.draw_string(font, Vector2(px, py), "Nothing to report yet: no repetition has finished.", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(paper, 0.8))
			for n in _drill.history.size():
				var h: Array = _drill.history[n]
				var big := n == 0
				_ring.draw_string(font, Vector2(px, py), "THE LAST ONE" if big else ("%d BEFORE" % n), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(paper, 0.55))
				py += 26 if big else 22
				_ring.draw_multiline_string(font, Vector2(px, py), h[0], HORIZONTAL_ALIGNMENT_LEFT, pw, 26 if big else 19, 2, Color(h[2], 1.0 if big else 0.8))
				py += (34 if big else 26) * (2 if font.get_string_size(h[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 26 if big else 19).x > pw else 1)
				if h[1] != "":
					_ring.draw_multiline_string(font, Vector2(px, py), h[1], HORIZONTAL_ALIGNMENT_LEFT, pw, 20 if big else 16, 2, Color(paper, 0.9 if big else 0.7))
					py += (28 if big else 22) * (2 if font.get_string_size(h[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 20 if big else 16).x > pw else 1)
				py += 22 if big else 12
		_ring.draw_string(font, Vector2(px, size.y - 46), "P or a click: carry on      TAB: lessons      %s" % ("ESC: back to the grounds" if _from_hub else "ESC: carry on"),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(paper, 0.7))
		return
	if _help == 0:
		return
	var k := Drill.index_of(_drill_id)
	var w := minf(760.0, size.x * 0.5)
	var lines := 2 if _drill == null else 5
	_ring.draw_rect(Rect2(14, 12, w + 24, 114 + lines * 30), Color(0.1, 0.07, 0.14, 0.72))
	_ring.draw_string(font, Vector2(26, 44), "PRACTICE:  " + String(Drill.LIST[k]["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(1.0, 0.80, 0.36))
	_ring.draw_multiline_string(font, Vector2(26, 70), Drill.LIST[k]["text"], HORIZONTAL_ALIGNMENT_LEFT, w, 17, 3, Color(paper, 0.85))
	var y := 144.0
	if _drill != null:
		_ring.draw_multiline_string(font, Vector2(26, y), _drill.said, HORIZONTAL_ALIGNMENT_LEFT, w, 20, 2, _drill.tone)
		_ring.draw_multiline_string(font, Vector2(26, y + 50), _drill.said2, HORIZONTAL_ALIGNMENT_LEFT, w, 17, 2, Color(paper, 0.9))
		_ring.draw_string(font, Vector2(26, y + 100), _drill.tally(), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, paper)
		y += 122
	_ring.draw_string(font, Vector2(26, y), "TAB lessons    T slow motion%s    V push aim: %s    N parry blade: %s    H all the controls" % [" (ON)" if _slow else "", W.AIM_NAMES[W.parry_aim], "follows" if W.parry_follow else "stays"],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(paper, 0.7))
	if _drill == null:
		return
	# the cell the blow will arrive in, lit on the grid (the lessons that tell)
	if _drill.show_cell and _drill.state in [1, 2]:
		var s := _ring.size.y * 0.15
		var c := Vector2(_ring.size.x - s * 1.5 - 34, _ring.size.y - s * 1.5 - 64)
		var r := Rect2(c + Vector2(_drill.arrive.x - 0.5, -_drill.arrive.y - 0.5) * s + Vector2(2, 2), Vector2(s - 4, s - 4))
		_ring.draw_rect(r, Color(0.6, 0.9, 1.0, 0.22))
		_ring.draw_rect(r, Color(0.6, 0.9, 1.0, 0.9), false, 3.0)
	# the timing bar: the last second before the blow lands
	var span := 1.0
	var bw := 520.0
	var bx := (size.x - bw) * 0.5
	var by := size.y - 92.0
	if _drill.eta >= 0.0 or _drill.last_f < 90.0:
		_ring.draw_rect(Rect2(bx - 14, by - 34, bw + 84, 86), Color(0.1, 0.07, 0.14, 0.72))
		_ring.draw_rect(Rect2(bx, by, bw, 18), Color(0.0, 0.0, 0.0, 0.6))
		var win := bw * W.PARRY_WINDOW / span
		_ring.draw_rect(Rect2(bx + bw - win, by, win, 18), Color(0.6, 0.9, 1.0, 0.85))
		_ring.draw_string(font, Vector2(bx + bw - win, by - 6), "F", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(0.6, 0.9, 1.0))
		_ring.draw_string(font, Vector2(bx + bw + 8, by + 16), "lands", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, paper)
		if _drill.last_f < 90.0:
			# where F fell last time (to the right of the bar: after the blow had landed)
			var fx := bx + bw - bw * clampf(_drill.last_f, -0.12, span) / span
			var good := _drill.last_f >= 0.0 and _drill.last_f <= W.PARRY_WINDOW
			_ring.draw_line(Vector2(fx, by - 4), Vector2(fx, by + 22), Color(0.5, 1.0, 0.6) if good else Color(1.0, 0.45, 0.35), 3.0)
			_ring.draw_string(font, Vector2(fx - 60, by + 42), "your last F", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, paper)
		if _drill.eta >= 0.0 and _drill.eta <= span:
			var mx := bx + bw - bw * _drill.eta / span
			_ring.draw_rect(Rect2(mx - 3, by - 6, 6, 30), Color(1.0, 0.80, 0.36))


## The end screen's "play again".
func _confirm() -> void:
	_bout.confirm()
	_stop = 0.0
	_bout_events()


## Back to the hub (only offered when the hub started this fight). A match that was over has left its result in
## Session.last_result already; one that is walked out of is a loss by leaving.
func _leave() -> void:
	if _bout == null or _bout.phase != Bout.MATCH_END:
		Session.last_result = {"mode": _game, "won": false, "level": maxi(_level, 0), "detail": "practice" if _bout == null else "left the fight"}
	if not _headless:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _leave_seam.is_valid():
		_leave_seam.call()
	else:
		Session.to_hub(get_tree())


func _physics_process(delta: float) -> void:
	_t += delta
	if _pause_at > 0.0 and _t > _pause_at:
		_pause_at = 0.0
		_paused = true
	if _leave_at > 0.0 and _t > _leave_at:
		_leave_at = 0.0
		_leave()
		return
	var dt := delta
	if _paused or _title or _drill_menu:
		dt = 0.0
	elif _stop > 0.0:
		_stop -= delta
		dt = 0.0
	if dt > 0.0 and _slow and _practice:
		dt *= 0.5
	if dt > 0.0:
		_sim(dt)
	_present(delta, dt)
	if _done:
		return
	if _shot != "" and not _headless:
		if _shots_done < _shot_times.size() and _t > float(_shot_times[_shots_done]):
			_save_shot()
	elif _auto and get_tree().current_scene == self:
		# no pictures to wait for: the result line and the quit come straight from the tick
		if (_until > 0.0 and _t > _until) or (_headless and _bout != null and _bout.phase == Bout.MATCH_END):
			_finish()


## One tick of the fight: inputs, both fighters, contacts, the bout.
func _sim(dt: float) -> void:
	var me: W.Inp = inp[0]
	var fight := _bout == null or _bout.phase == Bout.FIGHT
	if not _parried.is_empty():
		_resolve_parry()    # (the frozen moment is over: the push goes where it was sent)
	if _scripted:
		pass                # the test wrote both inputs
	elif _pilot[0] != null:
		_pilot[0].think(who[0], who[1], me, dt, _rule, fight)
	elif _auto:
		_auto_player(me, dt)
	else:
		me.move = Vector2(float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)),
			float(Input.is_key_pressed(KEY_W)) - float(Input.is_key_pressed(KEY_S)))
		me.cut = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		me.ward = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
		me.stroke = _pending
	_pending = Vector2.ZERO
	_touch_cool = maxf(0.0, _touch_cool - dt)
	_p_log.append({"p": who[0].p, "cut": who[0].mode == W.CUT, "from": who[0].cut_from, "dir": who[0].cut_dir})
	if _p_log.size() > 40:
		_p_log.pop_front()
	if _scripted:
		pass
	elif _pilot[1] != null:
		_pilot[1].think(who[1], who[0], inp[1], dt, _rule, fight)     # the same input struct as yours
	else:
		_dummy(inp[1], dt)
	if _parrydemo:
		_parry_demo(dt)
	if _bout != null:
		# outside FIGHT only the stance cursor is live (and the ward, while the round is announced)
		for x: W.Inp in inp:
			if not _bout.may("move"):
				x.move = Vector2.ZERO
				x.dash = false
				x.jump = false
			if not _bout.may("cut"):
				x.cut = false
			if not _bout.may("thrust"):
				x.thrust = false
			if not _bout.may("ward"):
				x.ward = false
			if not _bout.may("cut"):
				x.parry = false
	var facing: Array = [who[1].pos - who[0].pos, who[0].pos - who[1].pos]     # both turn to where the other stood: no first mover
	for i in 2:
		who[i].step(inp[i], facing[i], dt)
		(inp[i] as W.Inp).jump = false
		(inp[i] as W.Inp).dash = false
		(inp[i] as W.Inp).thrust = false
		(inp[i] as W.Inp).parry = false
		if who[i].feinted:
			_note(i, "feint")
			if i == 0:
				_say("FEINT", Color(0.9, 0.9, 0.9))
		_hurt[i] = maxf(0.0, _hurt[i] - dt)
	# bodies do not pass through each other
	var gap := who[1].pos - who[0].pos
	gap.y = 0.0
	if gap.length() < BODY_GAP and absf(who[1].pos.y - who[0].pos.y) < 1.2:
		var push := gap.normalized() * (BODY_GAP - gap.length()) * 0.5
		who[0].pos -= push
		who[1].pos += push
		if _bout != null and _bout.is_health():
			# (a fighter knocked back to the edge and crowded there is not pushed over it; health mode only, so that the
			# rounds mode replays exactly as it did)
			for w in who:
				var flat := Vector2(w.pos.x, w.pos.z)
				if flat.length() > W.ARENA:
					flat = flat.normalized() * W.ARENA
					w.pos.x = flat.x
					w.pos.z = flat.y
	_contacts(dt)
	if _bout != null:
		if _hudtest != "" and _bout.phase == Bout.FIGHT:
			_hudtest_wound(dt)
		_bout.step(dt, [who[0].posture, who[1].posture], [who[0].pos, who[1].pos])
		_bout_events()


## --hudtest: wounds dealt by the clock, to walk the HUD through a whole match (3 - 1) in half a minute.
func _hudtest_wound(dt: float) -> void:
	_ht_t += dt
	if _ht_t < 0.8:
		return
	_ht_t = 0.0
	var lost_round := 2
	var victim := 0 if (_bout.round_no == lost_round) == (_hudtest == "win") else 1
	var heavy := _ht_n % 2 == 0
	_ht_n += 1
	if _bout.is_health():
		# the health HUD walked through a fight: every kind of hit, a broken guard, you win (or, =lose, the rival does)
		var step: Array = [["cut", 1], ["touch", 0], ["heavy", 1], ["thrust", 0], ["touch", 1], ["break", 1], ["cut", 1], ["cut", 0], ["heavy", 1]][(_ht_n - 1) % 9]
		victim = int(step[1]) if _hudtest == "win" else 1 - int(step[1])
		if step[0] == "break":
			who[victim].posture = 0.0
			_break_guard(victim, 1 - victim, who[1 - victim].basis.z)
			_ht_t = 0.45
			return
		var at := who[victim].pos + Vector3(0, 1.25, 0)
		_body_hit(1 - victim, at, {"touch": 0.45, "cut": 0.82, "heavy": 1.2, "thrust": 0.74}[step[0]], who[1 - victim].basis.z * 4.0, false, "", step[0] == "thrust")
		return
	_bout.wound(victim, heavy)
	who[victim].wounds = _bout.wounds[victim]
	_hurt[victim] = 0.4
	_say("HEAVY CUT  1.20" if heavy else "CUT  0.82", Color(1.0, 0.8, 0.3) if victim == 1 else Color(1.0, 0.35, 0.3))


## Everything that is only shown: skins, blade x-rays, effects, camera, HUD.
func _present(delta: float, dt: float) -> void:
	_place_skins()
	for i in 2:
		var w := who[i]
		# the parry key: the blade tips a short way over and back where it stands (the hands do not move)
		# ... and stays there, thrust out at them, the knees bent, for as long as the parry is up: it has to read from
		# across the ring, because a parry that caught nothing is the other side's opening
		var tip := (0.5 * w.guard_k + 0.3 * sin(w.beat * PI)) * (1.0 if w.p.x <= 0.0 else -1.0)
		_skins[i].drive_free({"hilt": w.hilt, "blade": w.blade.rotated(w.basis.z.normalized(), tip) if tip != 0.0 else w.blade, "edge": w.edge, "side": clampf(w.p.x * 1.25 + w.cut_dir.x * -0.6 * w.wind_w, -1.4, 1.4), "high": clampf(w.p.y, -1.0, 1.0),
			"extend": maxf(w.e, w.th) - 0.5 * w.wind_w + 0.55 * w.guard_k + 0.25 * sin(w.beat * PI), "air": not w.grounded, "glide": w.dash_t > 0.0 and w.grounded, "braced": (w.mode == W.WARD and w.p.y < 0.3) or w.guard_k > 0.3,
			"hurt": _hurt[i] > 0.0 or (w.mode == W.OPEN and w.mom_t <= 0.0)}, dt)
		# the parry key: the blade snaps a hand's width out and back where it stands and glints pale; a parry that caught
		# nothing leaves it dull red for as long as the block is locked in its cell (the other side can see that)
		if w.beat > 0.0 or w.mode == W.PARRY:
			_skins[i].sword.set_glow(8.0 + 10.0 * w.beat, Color(0.75, 0.95, 1.0))
		else:
			_skins[i].sword.set_glow(0.9 if w.live() else 0.0, Color(1.0, 0.75, 0.45) if i == 0 else Color(0.5, 0.8, 1.0))
		if w.beat > 0.0 and _beat_was[i] <= 0.0:
			_fx._emit_sparks(_skins[i].blade_base.lerp(_skins[i].blade_tip, 0.45), Vector3.UP * 0.4, Color(0.8, 0.95, 1.0), 16, 0.9)
		if OS.get_environment("BEAT_LOG") != "" and ((w.beat > 0.0 and _beat_was[i] <= 0.0) or w.spent > W.PARRY_SPENT - 0.012):
			print("beat who=%d t=%.2f %s" % [i, _t, "SPENT" if w.spent > 0.0 and w.mode != W.PARRY else "press"])
			_shot_times.insert(_shots_done, _t + (0.5 if w.spent > 0.0 and w.mode != W.PARRY else 0.13))      # (for pictures of it)
		_beat_was[i] = w.beat
		_skins[i].wash((Color(0.45, 0.75, 1.0, 0.35) if w.mom_t > 0.0 else Color(0.6, 0.1, 0.06, 0.5)) if w.mode == W.OPEN else (Color(0.9, 0.97, 1.0, 0.18 + 0.4 * w.beat) if w.mode == W.PARRY else Color(0, 0, 0, 0)))      # (pushed by a parry: pale blue, not the red of a hit)
		if dt > 0.0:
			for at in _skins[i].stepped:
				if w.vel.length() > 3.0:
					_fx.dust(at, 3)
	for n in 2:
		var xb := _skins[n].blade_base
		var xt := _skins[n].blade_tip
		if xb.distance_to(xt) > 0.1:
			var zdir := (xt - xb).normalized()
			var side_dir := zdir.cross(Vector3.UP if absf(zdir.y) < 0.95 else Vector3.RIGHT).normalized()
			_xrays[n].global_transform = Transform3D(Basis(side_dir, zdir.cross(side_dir), zdir), (xb + xt) * 0.5)
	_world.set_fighters(who[0].pos, who[1].pos)
	_fx.update(delta, dt)
	_camera(delta)
	_hud(delta)


func _place_skins() -> void:
	for i in 2:
		_skins[i].global_transform = Transform3D(who[i].basis, who[i].pos)


# ---------------------------------------------------------------- what the blades meet

func _closing(i: int) -> float:
	var toward := (who[1 - i].pos - who[i].pos).normalized()
	return (who[i].vel - who[1 - i].vel).dot(toward)


func _contacts(dt: float) -> void:
	if _bout != null and not _bout.blades_live():
		return          # between exchanges the blades are dead: swords still move, nothing can be met
	if _hudtest != "" and _bout != null and _bout.is_health():
		return          # --hudtest in the health mode: only the hits dealt by the clock, so the pictures repeat
	for step in SUBSTEPS:
		var k := float(step + 1) / SUBSTEPS
		var blades: Array = [who[0].blade_at(k), who[1].blade_at(k)]
		# Both fighters are looked at in the same state, before either blade is answered: neither is "first".
		var reach: Array = [_reach(0, blades, dt), _reach(1, blades, dt)]
		if not reach[0].is_empty() and not reach[1].is_empty():
			_meet(reach)
			continue
		for i in 2:
			var r: Dictionary = reach[i]
			if r.is_empty():
				continue
			if _guarded(i, r["at"], r["power"], r["travel"]):
				continue
			_land(i, r)


## Attacker i's live blade against the other's guard at this instant: {} if it has not reached it, else
## what the contact rules need (nothing is changed here).
func _reach(i: int, blades: Array, dt: float) -> Dictionary:
	var a := who[i]
	var d := who[1 - i]
	if not a.live() or a.landed:
		return {}
	var blade: Array = blades[i]
	var pts := Geometry3D.get_closest_points_between_segments(blade[0], blade[1], d.pos + Vector3(0, 0.25, 0), d.pos + Vector3(0, 1.55, 0))
	var dist: float = pts[0].distance_to(pts[1])
	if dist > BODY_R + GUARD_R:
		return {}
	var u := (pts[0] as Vector3).distance_to(blade[0]) / W.BLADE
	# --- the blade has reached their guard: where the two swords are nearest is where anything that stops it happens
	var other: Array = blades[1 - i]
	var meet := Geometry3D.get_closest_points_between_segments(blade[0], blade[1], other[0], other[1])
	return {"dist": dist, "u": u, "power": a.power(u, _closing(i)), "travel": a.speed_at(u, dt), "hit": pts[0], "weak": a.weak(),
		"at": ((meet[0] as Vector3) + (meet[1] as Vector3)) * 0.5}


## Nothing stopped attacker i's blade: it lands, if it is on the body and more than a brush.
func _land(i: int, r: Dictionary) -> void:
	var a := who[i]
	if r["dist"] > BODY_R or r["power"] < TOUCH:
		return
	if _bout != null and not _bout.can_be_hit(1 - i):
		return              # health mode: hit a moment ago and still reeling: the blade finds nothing
	var thrust := a.mode == W.THRUST
	var too_close: bool = r["u"] < 0.38 and not thrust
	a.landed = true
	a.stop(0.26)
	_body_hit(i, r["hit"], r["power"], r["travel"], too_close, r["weak"], thrust)


## Both blades reach the other's guard in the same instant (both are attacking, so neither wards). The same rule
## as "two cuts meet" in _guarded, but judged once, from the one state, for both: within 0.2 of each other's power
## they clash and both stop; otherwise the heavier knocks the lighter away and carries on. Which fighter is
## "0" plays no part (it used to: fighter 0 was answered first, so its cut landed and cancelled the other's).
func _meet(reach: Array) -> void:
	var p0: float = reach[0]["power"]
	var p1: float = reach[1]["power"]
	var at: Vector3 = ((reach[0]["at"] as Vector3) + (reach[1]["at"] as Vector3)) * 0.5
	if absf(p0 - p1) < 0.2:
		for w in who:
			w.landed = true
			w.stop(0.30)
		_say("CLASH", Color(1, 1, 1))
		_note(0 if p0 >= p1 else 1, "clash")
	else:
		var h := 0 if p0 > p1 else 1
		who[1 - h].knocked(reach[h]["travel"], 10.0, 0.45)
		_say("YOU CUT THROUGH THEIR CUT" if h == 0 else "THEIR CUT BEATS YOURS", Color(1.0, 0.8, 0.3))
		_note(h, "clash")
		_land(h, reach[h])
	_fx.flare(at, 0, Color(1.0, 0.9, 0.6), 1.1, 0.16, _rng.randf() * 1.5)
	_fx.sparks(at, Vector3.UP, Color(1.0, 0.85, 0.5), 26, 1.2)
	_stop = maxf(_stop, 0.07)
	_shake = maxf(_shake, 0.35)


## How defender d's sword answers attacker a's attack under the blocking rule in use. It holds
## ("clean", "block", "heavy") or it does not, and then this is the reason shown to the player.
##   rule 0 EXACT:  ward on the side the cut comes in from AND at the height it arrives.
##   rule 1 SIDE:   ward on the right side always holds; the right height makes it clean, the wrong one costly.
##   rule 2 STANCE: as SIDE, and a settled stance guards its side with no button at all.
func _answer(d: GridSwordsman, a: GridSwordsman) -> String:
	if _bare:
		return "NO WARD"
	var standing := _rule == 2 and d.mode == W.READY
	if not d.warding() and not standing:
		return "NO WARD"
	if standing and d.structure < 0.6:
		return "NOT SETTLED"
	if d.p.distance_to(Vector2(d.cell)) > 0.6:
		return "TOO LATE"
	if _rule == 3:
		# NEAR: side and height count alike. How many cells is the ward from where the blow arrives?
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
	var level := true
	if a.mode == W.THRUST:
		if d.cell.x != 0:
			return "WRONG SIDE"
		level = d.cell.y <= 0
	else:
		var t := W.threat(a.cut_from, a.cut_dir)
		if d.cell.x != int(t.x):
			return "WRONG SIDE"
		level = absf(d.cell.y - t.y) <= 0.6
	if _rule == 0:
		return "block" if level else "WRONG HEIGHT"
	return "clean" if level else "heavy"


## Attacker i's live blade is at the defender's guard. Returns true if it was stopped.
func _guarded(i: int, at: Vector3, power: float, travel: Vector3) -> bool:
	var a := who[i]
	var d := who[1 - i]
	var o := 1 - i
	var thrust := a.mode == W.THRUST
	var loud := 0.0
	var stopped := false
	var ans := _answer(d, a)
	var holds := ans in ["clean", "block", "heavy"]
	_why[o] = "" if holds else ans
	var reeling := _bout != null and not _bout.can_be_hit(o)      # health mode: just hit; a sword not yet gripped again is not beaten aside
	if holds:
		if d.structure < LOOSE and reeling:
			return false
		elif d.structure < LOOSE:
			# a ward thrown up with no grip is knocked away, and the cut carries on
			d.knocked(travel, 11.0, 0.50)
			_why[o] = "LOOSE GRIP"
			_note(i, "beat a loose ward")
			_say("THEIR LOOSE WARD IS BEATEN ASIDE" if i == 0 else "YOUR WARD WAS LOOSE: BEATEN ASIDE", Color(1.0, 0.8, 0.3) if i == 0 else Color(1.0, 0.4, 0.3))
			loud = 0.8
		elif d.parrying() and ans != "heavy":
			# the parry (the key, pressed in time, the ward in the very cell): the blow is caught and its sword pushed.
			# Which way is settled when the frozen moment is over (_resolve_parry); nothing moves until then.
			a.landed = true
			a.stop(0.30)
			_parried = {"d": o, "thrust": thrust, "line": a.cut_dir, "travel": travel}
			_note(o, "parry")
			_say(("PARRY: MOVE THE MOUSE TO PUSH" if W.parry_aim == 0 else "PARRY") if o == 0 else "THEY PARRIED YOU", Color(0.6, 0.9, 1.0))
			_fx.flare(at, 1, Color(0.6, 0.9, 1.0), 1.8, 0.28)
			_fx.sparks(at, Vector3.UP, Color(0.7, 0.9, 1.0), 30, 1.3)
			_stop = FREEZE if W.parry_aim == 0 else 0.07
			_shake = maxf(_shake, 0.4)
			return true
		elif power < CUT and _bout != null and _bout.is_health():
			# health mode: a touch lands for something, so a touch that meets a guard must cost something too. It is turned
			# aside: no posture lost, and the one who threw it stands open (flailing into a guard is how to lose)
			a.landed = true
			a.knocked(-travel, 8.0, WEAK_OPEN)
			d.guarded()
			_note(o, "turned a weak cut")
			_say("THEY TURN YOUR WEAK CUT: you are open" if i == 0 else "WEAK CUT TURNED: they are open", Color(1.0, 0.4, 0.3) if i == 0 else Color(0.6, 0.9, 1.0))
			_fx.flare(at, 1, Color(0.6, 0.9, 1.0), 1.2, 0.2)
			loud = 0.9
			stopped = true
		else:
			var cost := 0.14 if thrust else (0.12 if power < CUT else (0.26 if power < HEAVY else 0.52))
			cost *= 0.4 if ans == "clean" else (HEAVY_COST if ans == "heavy" else 1.0)
			d.posture -= cost
			d.guarded()         # the counter out of this ward is earned (clean or costly alike)
			a.landed = true
			a.stop(0.32)
			a.shove(-travel, 6.0)
			_skins[o].jolt()
			_note(i, "blocked" + (" (off height)" if ans == "heavy" else ""))
			stopped = true
			if ans == "heavy":
				# caught at the wrong height: it holds, but it drives you back
				var back := Vector3(travel.x, 0.0, travel.z)
				d.vel += (back.normalized() if back.length() > 0.1 else -d.basis.z) * 2.6
			if d.posture <= 0.0:
				_break_guard(o, i, travel)
				loud = 1.3
			else:
				var word := "CLEAN BLOCK" if ans == "clean" else (("BLOCKED ONE CELL OFF: IT COSTS" if _rule == 3 else "BLOCKED, WRONG HEIGHT: IT COSTS") if ans == "heavy" else "BLOCKED")
				_say(("THEY: " if i == 0 else "YOU: ") + word, Color(0.75, 0.85, 1.0) if ans != "heavy" else Color(1.0, 0.75, 0.45))
				loud = 0.5 + power * 0.4 + (0.3 if ans == "heavy" else 0.0)
	elif thrust and d.mode == W.READY and d.cell == Vector2i.ZERO and d.structure > 0.6:
		# the middle stance owns the centre line
		a.landed = true
		a.stop(0.36)
		a.shove(Vector3(0, 2, 0) - travel, 5.0)
		_note(i, "thrust turned aside")
		_say("THEIR MIDDLE STANCE TURNS THE THRUST" if i == 0 else "YOUR MIDDLE STANCE TURNS THE THRUST", Color(0.75, 0.85, 1.0))
		loud = 0.5
		stopped = true
	elif d.live() and not d.landed:
		# two cuts meet: the heavier one goes through
		var theirs := d.power(0.7, _closing(o))
		if absf(power - theirs) < 0.2:
			a.landed = true
			d.landed = true
			a.stop(0.30)
			d.stop(0.30)
			_say("CLASH", Color(1, 1, 1))
			stopped = true
		elif power > theirs:
			d.knocked(travel, 10.0, 0.45)
			_say("YOU CUT THROUGH THEIR CUT" if i == 0 else "THEIR CUT BEATS YOURS", Color(1.0, 0.8, 0.3))
		else:
			return false
		_note(i, "clash")
		loud = 1.0
	elif d.mode in [W.READY, W.REST] and d.structure < LOOSE and power >= TOUCH and not reeling:
		# a sword held loosely is beaten out of the way as the cut comes in; the cut carries on
		d.knocked(travel, 11.0, 0.55)
		_note(i, "beat a loose sword")
		_say("YOU BEAT THEIR LOOSE SWORD ASIDE" if i == 0 else "YOUR SWORD WAS LOOSE: BEATEN ASIDE", Color(1.0, 0.8, 0.3) if i == 0 else Color(1.0, 0.4, 0.3))
		loud = 0.6
	if loud > 0.0:
		_fx.flare(at, 0, Color(1.0, 0.9, 0.6), 0.5 + loud * 0.6, 0.16, _rng.randf() * 1.5)
		_fx.sparks(at, Vector3.UP, Color(1.0, 0.85, 0.5), int(10 + loud * 16.0), 0.6 + loud * 0.6)
		_stop = clampf(loud * 0.07, 0.02, 0.10)
		_shake = maxf(_shake, clampf(loud * 0.35, 0.1, 0.5))
	return stopped


## A parry was made a moment ago (_parried): now the push. The parrier's direction, in its own grid: the mouse travel
## of the frozen moment (FREEZE), the flick or the lean already given (FLICK, LEAN), a rival's choice, a test's; none
## given = straight back along the line the blow came on (a thrust: up). The attacker's sword goes that way on its grid
## (mirrored: the two face each other), and the parrier's blade ends where it pushed.
func _resolve_parry() -> void:
	var o: int = _parried["d"]
	var d := who[o]
	var a := who[1 - o]
	var thrust: bool = _parried["thrust"]
	var line: Vector2 = _parried["line"]
	_parried = {}
	if o == 0 and _pilot[0] == null and not _scripted and not _auto and W.parry_aim == 0:
		d.aim += _pending
		_pending = Vector2.ZERO
	var dir := d.aim_dir()
	if push_script[o] != null:
		dir = (push_script[o] as Vector2).normalized()
	elif _pilot[o] != null and _pilot[o].has_method("push_dir"):
		dir = _pilot[o].push_dir(d, a, thrust, Vector2(line.x, -line.y))
	var given := dir != Vector2.ZERO
	if not given:
		dir = Vector2.UP if (thrust or line == Vector2.ZERO) else Vector2(line.x, -line.y).normalized()
	a.pushed(Vector2(-dir.x, dir.y), W.PUSH_THRUST if thrust else W.PUSH, W.PUSH_STUN_THRUST if thrust else W.PUSH_STUN)
	d.pushing(dir)
	last_push = {"by": o, "dir": dir, "given": given, "thrust": thrust}
	_note(o, "push")
	if o == 0:
		_say("PUSHED: CUT WHERE THEY ARE NOT" if given else "PARRIED (no push chosen: straight back)", Color(0.6, 0.9, 1.0))
	else:
		_say("PARRIED: GO WITH THE PUSH", Color(1.0, 0.6, 0.4))


## The posture of fighter o ran out under attacker i's blow: the guard breaks and its owner stands open (in the health
## mode the next hit landed in that opening does Bout.BREAK_MULT times its damage).
func _break_guard(o: int, i: int, travel: Vector3) -> void:
	var d := who[o]
	d.posture = 0.5
	d.knocked(travel, 12.0, GUARD_OPEN)
	_note(i, "ward broken")
	if _bout != null and _bout.is_health():
		_bout.guard_broken(o, GUARD_OPEN)
		_hud2.broke(o, GUARD_OPEN)
		_say("THEIR GUARD BREAKS: STRIKE NOW" if i == 0 else "YOUR GUARD BREAKS", Color(1.0, 0.8, 0.3) if i == 0 else Color(1.0, 0.35, 0.3))
	else:
		_say("THEIR WARD BREAKS" if i == 0 else "YOUR WARD BREAKS", Color(1.0, 0.8, 0.3))


func _body_hit(i: int, at: Vector3, power: float, travel: Vector3, too_close: bool, weak := "", thrust := false) -> void:
	var d := who[1 - i]
	var kind := "TOUCH" if power < CUT else ("CUT" if power < HEAVY else "HEAVY CUT")
	var health := _bout != null and _bout.is_health()
	var res := {}
	if health:
		# every hit counts: its kind's damage (a touch too), half as much again into a broken guard
		res = _bout.hit(1 - i, "touch" if power < CUT else ("thrust" if thrust else ("cut" if power < HEAVY else "heavy")))
		if res.is_empty():
			return
	_note(i, kind.to_lower() + (" (too close)" if too_close else ""))
	var angle := atan2(travel.y, travel.dot(_cam.global_basis.x))
	var dir := travel.normalized() if travel.length() > 0.1 else who[i].basis.z
	_fx.flare(at, 2, Color(1.0, 0.35, 0.25), 0.7 + power * 0.7, 0.22, angle)
	_fx.sparks(at, dir + Vector3(0, 0.4, 0), Color(1.0, 0.3, 0.2), int(clampf(power * 26.0, 8, 34)), clampf(power, 0.6, 1.5))
	_skins[1 - i].flash(clampf(power / HEAVY, 0.4, 1.0))
	if health:
		# knocked back a step and staggered; the fight carries on from where they now stand
		var away := d.pos - who[i].pos
		away.y = 0.0
		away = away.normalized() if away.length() > 0.01 else who[i].basis.z
		d.wounds = _bout.wounds[1 - i]
		if power >= CUT:
			d.knocked(dir, 6.0, res["stagger"])        # a real cut: the sword is knocked away, nothing can be done
		else:
			# a touch: a stumble. Slowed, pushed, the grip shaken, but the sword stays in hand (the guard still holds, a
			# cut already coming still comes): a hail of touches must not pin anybody (measured: --ai-test --strategies)
			d.stumbled(res["stagger"])
			d.shove(dir, 3.0)
		_hurt[1 - i] = res["stagger"]
		d.vel += away * float(Bout.KNOCK[res["kind"]])
		if power < CUT:
			d.posture = maxf(0.0, d.posture - Bout.TOUCH_POSTURE)     # a touch rattles the guard (the next block may break it)
			d.rested = 0.0
			_stop = maxf(_stop, 0.03)
			_shake = maxf(_shake, 0.14)
		_hud2.damage(1 - i, res["damage"], res["broken"])
	if power >= CUT:
		if health:
			pass
		elif _bout != null:
			_bout.wound(1 - i, power >= HEAVY)       # a heavy cut is two wounds
			d.wounds = _bout.wounds[1 - i]
			d.knocked(dir, 6.0, 0.35 if power < HEAVY else 0.6)
			_hurt[1 - i] = d.mode_t
			d.vel += dir * Vector3(1, 0, 1) * (2.5 if power < HEAVY else 5.0)
		else:
			d.wounds += 1
			d.knocked(dir, 6.0, 0.35 if power < HEAVY else 0.6)
			_hurt[1 - i] = d.mode_t
			d.vel += dir * Vector3(1, 0, 1) * (2.5 if power < HEAVY else 5.0)
		_fx.flare(at, 0, Color(1.0, 0.9, 0.8), 1.0, 0.2, 0.4)
		_stop = 0.07 if power < HEAVY else 0.13
		_shake = maxf(_shake, 0.3 if power < HEAVY else 0.55)
		if Meadow.dusk:
			# the cut is written across the sky; a heavy one crosses it with a second stroke and breaks the picture
			var tint := Color(1.0, 0.80, 0.42) if i == 0 else Color(0.45, 0.70, 1.0)      # each fighter's own colour
			_fx.slash(at, angle, tint)
			if power >= HEAVY:
				_fx.slash(at, angle + 1.15, tint, 7.5, 0.75)
				_fx.shatter(_cam.unproject_position(at) / Vector2(get_viewport().get_visible_rect().size))
		elif power >= HEAVY:
			_fx.impact_frame(1.0)
	var why := ""
	if too_close:
		why = "  too close: use the outer blade"
	elif weak != "" and power < CUT:
		why = "  " + String({"loose grip": "loose grip: one step at a time, no flailing", "third cut in a row": "third cut in a row: wait a second",
			"the same line twice": "the same line twice: change the line"}.get(weak, weak))
	if i == 0:
		_best = maxf(_best, power)
		if why == "" and _why[1] not in ["", "NO WARD"]:
			why = "  their ward: " + _why[1]
		_last = "%s  %.2f%s" % ["THRUST" if (thrust and power >= CUT and health) else kind, power, why]
		if health and res["broken"]:
			_last += "  into the broken guard: x%.1f" % Bout.BREAK_MULT
		_say(_last, Color(1.0, 0.8, 0.3) if power >= CUT else Color(0.9, 0.9, 0.9))
	elif power >= CUT:
		_say("YOU ARE CUT: " + _why[0], Color(1.0, 0.35, 0.3))
		_note(1, "past your guard: " + _why[0])
	elif health:
		_say("YOU ARE TOUCHED" + (": " + _why[0] if _why[0] != "" else ""), Color(1.0, 0.6, 0.5))


func _note(i: int, what: String) -> void:
	_events.append([i, what])
	for k in 2:
		if _pilot[k] != null and not what.begins_with("past your guard"):     # (that one is the banner's reason, said only of fighter 1's cuts: no news)
			_pilot[k].heard(i == k, what)
	var key := ("you " if i == 0 else "dummy ") + what
	_log[key] = int(_log.get(key, 0)) + 1


func _say(text: String, color: Color) -> void:
	_big.text = text
	_big.add_theme_color_override("font_color", color)
	_banner_t = 0.9


# ---------------------------------------------------------------- the dummy

## Moves a scripted cursor toward a point of the grid at a human pace (cells per second).
func _hand(x: W.Inp, w: GridSwordsman, target: Vector2, rate: float, dt: float) -> void:
	x.stroke = (target - w.cur).limit_length(rate * dt)


func _dummy(x: W.Inp, dt: float) -> void:
	var me := who[1]
	var you := who[0]
	var gap := you.pos - me.pos
	gap.y = 0.0
	x.move = Vector2.ZERO
	x.cut = false
	x.ward = false
	x.stroke = Vector2.ZERO
	_ai_t -= dt
	match _mode:
		0:
			# one ward after another
			x.ward = true
			if _ai_t <= 0.0:
				_ai_t = 2.4
				_ai_phase = (_ai_phase + 1) % 5
				_ai_want = [Vector2.ZERO, Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1)][_ai_phase]
			_hand(x, me, _ai_want, 8.0, dt)
		1:
			# the turtle: wards the stance it sees, and a fifth of a second after a cut starts, the line it is on
			x.ward = true
			if _p_log.size() > 24:
				var seen: Dictionary = _p_log[_p_log.size() - 25]
				if seen["cut"]:
					var t := W.threat(seen["from"], seen["dir"])
					_ai_want = Vector2(t.x, roundf(t.y))
				else:
					var sp: Vector2 = seen["p"]
					_ai_want = Vector2(-sp.x, sp.y).round()       # your right is its left
			_hand(x, me, _ai_want, 9.0, dt)
		2, 3:
			if gap.length() > 1.55:
				x.move.y = 1.0
			elif gap.length() < 1.2:
				x.move.y = -0.6
			if me.mode == W.OPEN:
				_ai_phase = 0
				_ai_t = maxf(_ai_t, 0.5)
				return
			if _ai_phase == 0:
				# in the middle stance, firm. The punisher waits for a sword with no grip.
				_hand(x, me, Vector2.ZERO, 8.0, dt)
				if _mode == 3 and gap.length() < 1.9 and me.mode == W.READY and me.structure > 0.7 and _ai_t <= 0.0:
					if you.mode == W.OPEN or (you.structure < 0.3 and you.mode in [W.READY, W.REST]):
						x.thrust = true
						_ai_t = 0.9
				elif _mode == 2 and _ai_t <= 0.0 and me.mode == W.READY:
					var line: Array = LINES[_rng.randi() % LINES.size()]
					_ai_from = line[0]
					_ai_to = line[1]
					_ai_feint = _rng.randf() < 0.3
					_ai_phase = 1
					_ai_t = 0.5
			elif _ai_phase == 1:
				# take the stance where you can see it, and settle
				_hand(x, me, _ai_from, 8.0, dt)
				if _ai_t <= 0.0 and me.mode == W.READY and me.structure > 0.9 and gap.length() < 1.7:
					_ai_phase = 2
			elif _ai_phase == 2:
				x.cut = not (_ai_feint and me.mode == W.CUT)
				_hand(x, me, _ai_to, 18.0, dt)
				if me.mode == W.REST:
					if _ai_feint:
						# the feint drew your ward: now the real cut, on another line
						var line: Array = LINES[_rng.randi() % LINES.size()]
						_ai_from = line[0]
						_ai_to = line[1]
						_ai_feint = false
						_ai_phase = 1
						_ai_t = 0.15
					else:
						_ai_phase = 0
						_ai_t = 1.3


func _auto_player(me: W.Inp, dt: float) -> void:
	# three settled cuts on different lines, then cuts thrown from a waved sword (should only touch), then a thrust
	var w := who[0]
	var phase := fmod(_t, 2.0)
	var which := int(_t / 2.0) % 5
	me.move = Vector2(0, 1.0 if (who[1].pos - w.pos).length() > 1.5 else 0.0)
	me.ward = false
	me.cut = false
	me.stroke = Vector2.ZERO
	if which == 3:
		me.cut = true
		_hand(me, w, Vector2(sin(_t * 23.0), cos(_t * 17.0)) * 1.3, 18.0, dt)
		return
	if which == 4:
		_hand(me, w, Vector2.ZERO, 8.0, dt)
		if absf(phase - 1.0) < 0.009:
			me.thrust = true
		return
	var line: Array = [LINES[0], LINES[11], LINES[7]][which]
	if phase < 0.9:
		_hand(me, w, line[0], 8.0, dt)
	elif phase < 1.4:
		me.cut = true
		_hand(me, w, line[1], 18.0, dt)
	else:
		_hand(me, w, Vector2.ZERO, 8.0, dt)
		me.ward = phase > 1.7


## --parrydemo: you cut HIGH to LOW; the other wards HIGH, parries on the wind-up and pushes your sword to your right.
## Then you hold your ward where it was pushed.
func _parry_demo(dt: float) -> void:
	var me: W.Inp = inp[0]
	var it: W.Inp = inp[1]
	var phase := fmod(_t, 3.0)
	push_script = [null, Vector2(-1, 0)]
	me.move = Vector2(0, 1.0 if (who[1].pos - who[0].pos).length() > 1.5 else 0.0)
	me.cut = false
	me.thrust = false
	me.stroke = Vector2.ZERO
	me.ward = who[0].pushed_t < 1.2
	if phase < 1.0:
		_hand(me, who[0], Vector2(0, 1), 8.0, dt)
	elif phase < 1.5 and who[0].pushed_t > 1.2:
		me.cut = true
		_hand(me, who[0], Vector2(0, -1), 18.0, dt)
	it.move = Vector2.ZERO
	it.cut = false
	it.thrust = false
	it.ward = true
	_hand(it, who[1], Vector2(0, 1), 9.0, dt)
	var cutting := who[0].mode == W.CUT
	it.parry = cutting and not _pd_cut
	_pd_cut = cutting


# ---------------------------------------------------------------- camera and HUD

func _camera(delta: float) -> void:
	var p0 := who[0].pos
	var p1 := who[1].pos
	var fwd := p1 - p0
	fwd.y = 0.0
	var gap := fwd.length()
	fwd = fwd.normalized() if gap > 0.01 else Vector3(0, 0, -1)
	var right := fwd.cross(Vector3.UP).normalized()
	# over the shoulder; when the two close in, the camera swings wider so your own back never hides the opponent
	var close := clampf((2.2 - gap) / 1.4, 0.0, 1.0)
	var cam_pos := Vector3(p0.x, p0.y * 0.85, p0.z) - fwd * (2.25 + 0.35 * close) + right * (1.40 + 0.75 * close) + Vector3(0, 1.78 + 0.10 * close, 0)
	var look := Vector3(p0.x, (p0.y + p1.y) * 0.5, p0.z) + fwd * (gap * 0.6) + Vector3(0, 1.22, 0)
	_cam.global_position = cam_pos if _t < 0.1 else _cam.global_position.lerp(cam_pos, 1.0 - exp(-9.0 * delta))
	if _sideview > 0.0:
		# review camera: both fighters in profile, whatever way their line has turned
		var centre := (p0 + p1) * 0.5
		_cam.global_position = centre + right * _sideview + Vector3(0, 1.35, 0)
		_cam.look_at(centre + Vector3(0, 1.0, 0))
		return
	if _orbit.y > 0.0:
		var mid := (p0 + p1) * 0.5
		_cam.global_position = mid + Vector3(sin(_orbit.x), 0, cos(_orbit.x)) * _orbit.y + Vector3(0, _orbit.z, 0)
		_cam.look_at(mid + Vector3(0, 1.05, 0))
		return
	_shake = move_toward(_shake, 0.0, delta * 2.4)
	var jitter := Vector3(sin(_t * 71.0), sin(_t * 93.0 + 1.3), 0.0) * _shake * _shake * 0.2
	_cam.look_at(look + jitter)


func _hud(delta: float) -> void:
	_banner_t -= delta
	if _banner_t <= 0.0:
		_big.text = ""
	var me := who[0]
	var it := who[1]
	_hud2.bout = _bout
	_hud2.posture = [me.posture, it.posture]
	_hud2.names[1] = _pilot[1].level_name() if _pilot[1] != null else "RIVAL"
	_hud2.level = _level if _mode == 2 else -2
	_hud2.from_hub = _from_hub
	_hud2.game = _game
	_hud2.overlay = "title" if _title else ("pause" if (_paused and not (_practice and _drill_id != "")) else "")      # (practice pauses on its own screen: the feedback)
	_hud2.show_hud = _help >= 1
	_hud2.update(delta)
	_ring.queue_redraw()
	_info.visible = _help == 2 and _hud2.overlay == ""
	_ring.visible = (_help >= 1 and _hud2.overlay == "") or _drill_menu or (_paused and _practice and _drill_id != "")
	_big.visible = _hud2.overlay == "" and _help >= 1       # --nohud / H: a clean picture, no banner
	for xr in _xrays:
		xr.visible = _help >= 1                              # ... and no blade drawn through the bodies
	if _bout != null:
		# the bout: score, posture and clock are in the strip at the top; here only what the hands are doing
		_info.position = Vector2(24, _ring.size.y - 112)
		_info.text = "YOU    %-10s %-11s grip %s\nRIVAL  %-10s %-11s grip %s\nlast: %s      blocking rule (B): %s      Esc: controls" % [
			W.MODE_NAMES[me.mode], me.cell_name(), _bar(me.structure),
			W.MODE_NAMES[it.mode], it.cell_name(), _bar(it.structure),
			_last if _last != "" else "-", RULES[_rule]]
		return
	_info.position = Vector2(24, 18)
	_info.text = "YOU    %-10s %-11s grip %s  posture %s   cut them %d\nDUMMY  %-10s %-11s grip %s  posture %s   cut you %d\nlast: %s      best: %.2f      dummy (G): %s\n\n" % [
		W.MODE_NAMES[me.mode], me.cell_name(), _bar(me.structure), _bar(me.posture), it.wounds,
		W.MODE_NAMES[it.mode], it.cell_name(), _bar(it.structure), _bar(it.posture), me.wounds,
		_last if _last != "" else "-", _best, MODES[_mode]] \
		+ "MOUSE over the grid: each cell is a stance. One step to the next cell keeps your grip; flailing loses it.\n" \
		+ "LEFT (hold) + drag into another cell: cut along that line. Short cuts need a step. Let go in the wind-up = feint.\n" \
		+ "Two cuts flow: follow up on a new line from where the first ended. A third in a row, or the same line again, is weak.\n" \
		+ "BLOCKING RULE (B to switch): %s.  %s\n" % [RULES[_rule], RULE_HELP[_rule]] \
		+ "A cut out of a ward is slower (the guard comes down first), unless you have just blocked.\n" \
		+ "F parry, out of a ward, as the blow arrives in that cell (V: how the push is aimed, now %s)\n" % W.AIM_NAMES[W.parry_aim] \
		+ "E / middle mouse: thrust (from MIDDLE or LOW)   WASD move   SPACE jump x2   SHIFT dash   R reset   Esc / P pause\n" \
		+ "power: %.1f a cut, %.2f a heavy cut. Step into it for more." % [CUT, HEAVY]


func _bar(v: float) -> String:
	var n := int(round(clampf(v, 0.0, 1.0) * 8.0))
	return "[" + "#".repeat(n) + "-".repeat(8 - n) + "]"


## Bottom right: the nine cells. Ring = the cursor, filled dot = the sword (bigger = firmer grip); in a cut, its line.
func _draw_grid() -> void:
	if _drill_menu:
		_draw_practice()
		return
	var s := _ring.size.y * 0.15          # the grid is the main instrument: 45 % of the screen height
	var c := Vector2(_ring.size.x - s * 1.5 - 34, _ring.size.y - s * 1.5 - 64)
	var me := who[0]
	var font := _font()
	var paper := Color(0.97, 0.93, 0.84)
	var armed := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not _auto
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
		var from := c + Vector2(me.cut_from.x, -me.cut_from.y) * s
		var to := me.cut_from + me.cut_dir * me.cut_len
		_ring.draw_line(from, c + Vector2(to.x, -to.y) * s, Color(1.0, 0.55, 0.3, 0.7), 6.0)
	if me.mom_t > 0.0:
		# the push the sword is carrying: go with it
		var tip := at + Vector2(me.mom.x, -me.mom.y) * s * 0.7
		var fade := clampf(me.mom_t / W.MOM_FADE, 0.0, 1.0)
		var gold := Color(1.0, 0.80, 0.36, 0.9 * fade)
		_ring.draw_line(at, tip, gold, 5.0)
		var back := (at - tip).normalized() * 16.0
		_ring.draw_line(tip, tip + back.rotated(0.5), gold, 5.0)
		_ring.draw_line(tip, tip + back.rotated(-0.5), gold, 5.0)
	for n in 2:
		# a parry that caught nothing is spent for a while: a draining bar over that fighter's head, for both to see
		var f := who[n]
		if f.spent > 0.0 and _cam != null:
			# (yours sits over your grid, theirs over their head)
			var hp := (c + Vector2(0, -s * 1.5 - 22)) if n == 0 else _cam.unproject_position(f.pos + Vector3(0, 2.05, 0))
			var red := Color(1.0, 0.35, 0.25, 0.95)
			_ring.draw_rect(Rect2(hp + Vector2(-72, -7), Vector2(144, 14)), Color(0.1, 0.07, 0.14, 0.75))
			_ring.draw_rect(Rect2(hp + Vector2(-70, -5), Vector2(140.0 * f.spent / W.PARRY_SPENT, 10)), red)
			_ring.draw_string(font, hp + Vector2(-110, -18), "PARRY SPENT" if n == 0 else "THEIR PARRY IS SPENT", HORIZONTAL_ALIGNMENT_CENTER, 220, 17, red)
	if me.mode == W.PARRY:
		# the parry is up: where their sword will be pushed if it catches (the mouse steers it; none given = straight back)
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
	# what a cut launched now would be (GridSwordsman.next_cut): the warning is red only when it would be a touch
	var next := me.next_cut()
	var state: String = {"firm": "FIRM", "flow": "FOLLOW UP", "spent": "SPENT: WAIT", "loose": "LOOSE"}[next]
	var tone := Color(1.0, 0.4, 0.3) if next in ["loose", "spent"] else (Color(1.0, 0.80, 0.36) if next == "flow" else paper)
	if me.mode == W.WARD or (me.mode == W.READY and me.ward_off < W.WARD_LOWER):
		state = "COUNTER NOW" if me.earned > 0.0 else ("WARD: SLOW TO CUT" if me.parry_lock <= 0.0 else ("WARD: PARRY SPENT %.1f" % me.parry_lock))
		tone = Color(1.0, 0.80, 0.36) if me.earned > 0.0 else Color(0.6, 0.85, 1.0)
	if me.mode == W.PARRY:
		state = "PARRY: MOUSE = PUSH" if me.parrying() else "PARRY MISSED: LOCKED"
		tone = Color(0.6, 0.9, 1.0) if me.parrying() else Color(1.0, 0.4, 0.3)
	elif me.mom_t > 0.0 and me.mode in [W.OPEN, W.READY, W.WARD]:
		state = "PUSHED: GO WITH IT" if me.pushed_t < 1.0 else "CARRIED: GO WITH IT"
		tone = Color(1.0, 0.80, 0.36)
	elif me.earned > 0.0 and me.mode == W.READY:
		state = "COUNTER NOW"
		tone = Color(1.0, 0.80, 0.36)
	_ring.draw_string(font, c + Vector2(-s * 1.5, s * 1.5 + 36), "%s  %s" % [me.cell_name(), state], HORIZONTAL_ALIGNMENT_LEFT, -1, 26, tone)
	if _practice:
		_draw_practice()


func _save_shot() -> void:
	var index := _shots_done
	_shots_done += 1
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s_%d.png" % [_shot, index])
	if index == _shot_times.size() - 1:
		_finish()


## The scripted fight's result line, then quit. Does not wait on the renderer, so it also works headless.
func _finish() -> void:
	if _done:
		return
	_done = true
	print("fps=%d" % Engine.get_frames_per_second())
	var line := "grid best=%.2f wounds you=%d dummy=%d log=%s reach=%d/%d %s" % [_best, who[0].wounds, who[1].wounds, _log,
		_skins[0].clamp_total, _skins[1].clamp_total, str(_skins[0].clamp_log) + str(_skins[1].clamp_log)]
	if _bout != null and _bout.is_health():
		line += " bout health=%d-%d hits=%d-%d fight=%.1f phase=%s winner=%d t=%.1f" % [int(ceil(_bout.health[0])), int(ceil(_bout.health[1])),
			_bout.hits[1], _bout.hits[0], _bout.fight_time, Bout.PHASE_NAMES[_bout.phase], _bout.winner, _t]
	elif _bout != null:
		line += " bout rounds=%d-%d round=%d phase=%s winner=%d t=%.1f" % [_bout.rounds[0], _bout.rounds[1], _bout.round_no,
			Bout.PHASE_NAMES[_bout.phase], _bout.winner, _t]
	print(line)
	get_tree().quit()


# ---------------------------------------------------------------- block test

## Every cut line (all 72 cell pairs) against every ward cell, with the real contact code. For each
## line prints a 3 x 3 block laid out as the DEFENDER sees their own grid: B blocked, H body hit,
## . nothing reached. * marks the wards the rule says should hold.
func _run_matrix() -> void:
	var cells: Array[Vector2] = []
	for gy in [1, 0, -1]:
		for gx in [-1, 0, 1]:
			cells.append(Vector2(gx, gy))
	var wrong: Array = []
	var unblockable: Array = []
	var misses: Array = []
	var total := 0
	var lines := 0
	for a in cells:
		for b in cells:
			if a == b:
				continue
			lines += 1
			_bare = true
			var open_result := _trial(a, b, Vector2.ZERO, false)
			_bare = false
			var rows := ["", "", ""]
			var t := W.threat(a, (b - a).normalized())
			var blockers := 0
			for n in cells.size():
				var c := cells[n]
				var r := _trial(a, b, c, _rule != 2)       # STANCE: tested with no ward button at all
				var should := int(c.x) == int(t.x) and (_rule != 0 or absf(c.y - t.y) <= 0.6)
				if _rule == 3:      # NEAR: the cell itself, or one cell off along one axis
					var mdx := absi(int(c.x) - int(t.x))
					var mdy := absf(c.y - t.y)
					should = (mdx == 0 and mdy <= 1.6) or (mdx == 1 and mdy <= 0.6)
				rows[n / 3] += " " + r + ("*" if should else " ")
				total += 1
				if r == "B":
					blockers += 1
				if open_result == "H" and r != ("B" if should else "H"):
					wrong.append("%s>%s ward %s gave %s" % [_cname(a), _cname(b), _cname(c), r])
			if open_result == "H" and blockers == 0:
				unblockable.append("%s>%s" % [_cname(a), _cname(b)])
			if open_result != "H":
				misses.append("%s>%s" % [_cname(a), _cname(b)])
			print("%-12s > %-12s  unwarded:%s   | %s | %s | %s |" % [_cname(a), _cname(b), open_result, rows[0], rows[1], rows[2]])
	print("matrix rule=%s gap=%.2f: %d lines, %d trials. Disagree with the rule: %d %s" % [RULES[_rule], _gap, lines, total, wrong.size(), str(wrong)])
	print("matrix: lines that hit but no ward stops: %d %s" % [unblockable.size(), str(unblockable)])
	print("matrix: lines that do not reach a centred opponent: %d %s" % [misses.size(), str(misses)])
	get_tree().quit()


func _cname(c: Vector2) -> String:
	return W.CELL_NAMES[int(c.y) + 1][int(c.x) + 1]


func _trial(a: Vector2, b: Vector2, ward: Vector2, warding: bool) -> String:
	who[0].place(Vector3(0, 0, _gap * 0.5), Vector3(0, 0, -1))
	who[1].place(Vector3(0, 0, -_gap * 0.5), Vector3(0, 0, 1))
	who[0].show(a, 0.0, 0.0, 0.0)
	who[1].show(ward, 0.0, 0.0, 1.0 if warding else 0.0)
	if warding:
		who[1].mode = W.WARD
		who[1].fresh = 9.0
	var x0 := W.Inp.new()
	var x1 := W.Inp.new()
	x1.ward = warding
	_events.clear()
	_touch_cool = 0.0
	for tick in 110:
		var dt := 1.0 / 120.0
		x0.cut = tick > 4
		x0.stroke = (b - who[0].cur).limit_length(18.0 * dt) if tick > 4 else Vector2.ZERO
		who[0].step(x0, who[1].pos - who[0].pos, dt)
		who[1].step(x1, who[0].pos - who[1].pos, dt)
		_touch_cool = maxf(0.0, _touch_cool - dt)
		_contacts(dt)
		for ev: Array in _events:
			var what: String = ev[1]
			if what.begins_with("blocked") or what in ["parry", "ward broken", "thrust turned aside"]:
				return "B"
			if what.begins_with("touch") or what.begins_with("cut") or what.begins_with("heavy"):
				return "H"
	return "."


# ---------------------------------------------------------------- bout test (--bout-test, headless)

var _bt_fails := 0


func _bt(ok: bool, what: String, detail := "") -> void:
	print("%s  bout: %s%s" % ["PASS" if ok else "FAIL", what, ("  [" + detail + "]") if detail != "" else ""])
	if not ok:
		_bt_fails += 1


func _bt_key(code: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	_unhandled_input(ev)


func _bt_ticks(n: int) -> void:
	for k in n:
		_physics_process(1.0 / 120.0)


func _bt_until(phase: int, limit := 3000) -> bool:
	var n := 0
	while _bout.phase != phase and n < limit:
		_physics_process(1.0 / 120.0)
		n += 1
	return _bout.phase == phase


## A real cut, HIGH to LOW, from `a` on the other, who does not guard. True if it wounded (one wound).
func _bt_cut(a: int) -> bool:
	if not _bt_until(Bout.FIGHT):
		return false
	var d := 1 - a
	who[0].recover(Vector3(0, 0, _gap * 0.5), Vector3(0, 0, -1))
	who[1].recover(Vector3(0, 0, -_gap * 0.5), Vector3(0, 0, 1))
	who[a].show(Vector2(0, 1), 0.0, 0.0, 0.0)
	who[d].show(Vector2.ZERO, 0.0, 0.0, 0.0)
	_bare = true
	var before := _bout.wounds[d]
	var x: W.Inp = inp[a]
	for tick in 110:
		x.cut = tick > 4
		x.stroke = (Vector2(0, -1) - who[a].cur).limit_length(18.0 / 120.0) if tick > 4 else Vector2.ZERO
		_physics_process(1.0 / 120.0)
		if _bout.phase != Bout.FIGHT:
			break
	x.cut = false
	x.stroke = Vector2.ZERO
	_bare = false
	return _bout.wounds[d] == before + 1


## Scripted rounds through the real fight loop (real cuts, real contact code, the real bout wiring).
func _run_bout_test() -> void:
	var b := _bout
	_bt(b != null and b.phase == Bout.INTRO and b.round_no == 1 and b.rounds == [0, 0] and b.clock == Bout.ROUND_TIME, "starts in INTRO of round 1, clock full")
	_bt(who[0].pos.distance_to(who[1].pos) > 3.19 and who[0].pos.distance_to(who[1].pos) < 3.21, "fighters start 3.2 m apart")
	# INTRO: a cut is refused, the cursor is live
	var me: W.Inp = inp[0]
	var cut_seen := false
	for tick in 60:
		me.cut = true
		me.move = Vector2(0, 1)
		me.stroke = (Vector2(1, 1) - who[0].cur).limit_length(18.0 / 120.0)
		_physics_process(1.0 / 120.0)
		cut_seen = cut_seen or who[0].mode == W.CUT
	_bt(not cut_seen and who[0].cell == Vector2i(1, 1) and who[0].pos.distance_to(Vector3(0, 0, 1.6)) < 0.01, "INTRO: no cut, no step, but the stance cursor moves",
		"cell=%s pos=%s" % [who[0].cell, who[0].pos])
	me.cut = false
	me.move = Vector2.ZERO
	me.stroke = Vector2.ZERO
	_bt(_bt_until(Bout.FIGHT) and b.clock > Bout.ROUND_TIME - 0.02, "FIGHT begins after the intro; the clock did not run before it", "clock=%.3f" % b.clock)

	# one wound: a break, then both stood back up
	var hit := _bt_cut(0)
	_bt(hit and b.phase == Bout.BREAK and b.wounds == [0, 1] and who[1].wounds == 1, "a cut wounds: BREAK, rival has 1 wound", "phase=%s wounds=%s" % [Bout.PHASE_NAMES[b.phase], b.wounds])
	# a second cut during the break must do nothing
	who[0].show(Vector2(0, 1), 0.0, 0.0, 0.0)
	for tick in 60:
		me.cut = tick > 4
		me.stroke = (Vector2(0, -1) - who[0].cur).limit_length(18.0 / 120.0) if tick > 4 else Vector2.ZERO
		_physics_process(1.0 / 120.0)
	me.cut = false
	me.stroke = Vector2.ZERO
	_bt(b.wounds == [0, 1] and b.ignored == 0 and b.phase == Bout.BREAK, "BREAK: blades are dead, no second wound", "wounds=%s ignored=%d" % [b.wounds, b.ignored])
	var cell_before := who[0].cell
	_bt_until(Bout.FIGHT)
	var gap := who[0].pos.distance_to(who[1].pos)
	_bt(absf(gap - Bout.START_GAP) < 0.05 and who[0].mode == W.READY and who[1].mode == W.READY and who[0].cell == cell_before
		and who[0].basis.z.dot((who[1].pos - who[0].pos).normalized()) > 0.99 and who[1].basis.z.dot((who[0].pos - who[1].pos).normalized()) > 0.99,
		"after the break: READY, 3.2 m apart, facing, cursor cell kept", "gap=%.2f" % gap)
	_bt(b.rounds == [0, 0], "one wound does not end the round")

	# two more: the round ends at three wounds
	hit = _bt_cut(0)
	_bt(hit and b.wounds == [0, 2] and b.phase == Bout.BREAK, "second wound: still the same round", "wounds=%s" % [b.wounds])
	hit = _bt_cut(0)
	_bt(hit and b.wounds == [0, 3] and b.phase == Bout.ROUND_END and b.rounds == [1, 0], "third wound ends the round: 1 - 0", "wounds=%s rounds=%s" % [b.wounds, b.rounds])
	_bt_until(Bout.INTRO)
	_bt(b.round_no == 2 and b.wounds == [0, 0] and who[0].wounds == 0 and who[1].wounds == 0 and who[0].posture == 1.0 and who[1].posture == 1.0
		and who[0].pos.distance_to(Vector3(0, 0, 1.6)) < 0.01 and b.clock == Bout.ROUND_TIME, "round 2 starts clean from the centre")

	# rounds accumulate, for either fighter
	for n in 3:
		hit = _bt_cut(1) and hit
	_bt(hit and b.rounds == [1, 1] and b.phase == Bout.ROUND_END, "the rival takes a round: 1 - 1", "rounds=%s" % [b.rounds])
	for n in 3:
		hit = _bt_cut(0) and hit
	_bt(hit and b.rounds == [2, 1], "2 - 1", "rounds=%s" % [b.rounds])
	_bt_until(Bout.INTRO)
	_bt(b.round_no == 4, "round 4 follows")
	for n in 3:
		hit = _bt_cut(0) and hit
	_bt(hit and b.rounds == [3, 1] and b.phase == Bout.ROUND_END, "3 - 1", "rounds=%s" % [b.rounds])
	_bt(_bt_until(Bout.MATCH_END) and b.winner == 0, "the match ends: MATCH_END, you win")
	# nothing more happens at the end, and a cut does nothing
	who[0].recover(Vector3(0, 0, _gap * 0.5), Vector3(0, 0, -1))
	who[1].recover(Vector3(0, 0, -_gap * 0.5), Vector3(0, 0, 1))
	who[0].show(Vector2(0, 1), 0.0, 0.0, 0.0)
	cut_seen = false
	for tick in 600:
		me.cut = tick > 4
		me.stroke = (Vector2(0, -1) - who[0].cur).limit_length(18.0 / 120.0) if tick > 4 else Vector2.ZERO
		_physics_process(1.0 / 120.0)
		cut_seen = cut_seen or who[0].mode == W.CUT
	me.cut = false
	me.stroke = Vector2.ZERO
	_bt(b.phase == Bout.MATCH_END and b.rounds == [3, 1] and not cut_seen and b.ignored == 0, "MATCH_END holds for 5 s; cuts are refused")

	# play again (the end screen's key)
	_confirm()
	_bt(b.phase == Bout.INTRO and b.round_no == 1 and b.rounds == [0, 0] and b.wounds == [0, 0] and b.winner == -1 and b.clock == Bout.ROUND_TIME
		and who[0].wounds == 0 and who[1].wounds == 0 and who[0].pos.distance_to(Vector3(0, 0, 1.6)) < 0.01, "play again clears everything: round 1, 0 - 0")

	# R mid-round
	hit = _bt_cut(0)
	_start()
	b = _bout
	_bt(hit and b.phase == Bout.INTRO and b.round_no == 1 and b.rounds == [0, 0] and b.wounds == [0, 0] and who[1].wounds == 0, "R mid-round restarts the match")

	# the clock: one wound to the rival, then nobody acts for a minute
	hit = _bt_cut(0)
	_bt_until(Bout.FIGHT)
	var left := b.clock
	_bt_ticks(120 * 5)
	_bt(hit and absf((left - b.clock) - 5.0) < 0.02, "the clock runs in FIGHT at one second per second", "%.2f -> %.2f" % [left, b.clock])
	_bt(_bt_until(Bout.ROUND_END, 120 * 70) and b.rounds == [1, 0] and b.clock == 0.0, "time out with 1 wound against 0: the round goes to the fighter with fewer wounds", "rounds=%s" % [b.rounds])

	# the clock, all level: LAST CUT, and the next wound takes the round
	_bt_until(Bout.FIGHT)
	_bt_ticks(120 * 61)
	_bt(b.phase == Bout.FIGHT and b.sudden and b.rounds == [1, 0], "time out all level: LAST CUT (sudden death)", "phase=%s sudden=%s" % [Bout.PHASE_NAMES[b.phase], b.sudden])
	hit = _bt_cut(1)
	_bt(hit and b.phase == Bout.ROUND_END and b.rounds == [1, 1], "LAST CUT: one wound takes the round", "rounds=%s" % [b.rounds])

	# the keys, through the real input handler
	_start()
	b = _bout
	_title = true
	_bt_ticks(240)
	_bt(b.phase == Bout.INTRO and b.t == 0.0, "title up: nothing moves")
	_bt_key(KEY_SPACE)
	_bt(not _title and not inp[0].jump, "any key closes the title (and does nothing else)")
	_bt_until(Bout.FIGHT)
	_bt_ticks(60)
	_bt_key(KEY_ESCAPE)
	var held := b.clock
	_bt_ticks(240)
	_bt(_paused and b.clock == held, "Esc pauses: the clock stands still")
	_bt_key(KEY_R)
	_bt(_paused and _bout == b, "paused: other keys do nothing")
	_bt_key(KEY_ESCAPE)
	_bt_ticks(120)
	_bt(not _paused and absf((held - b.clock) - 1.0) < 0.02, "Esc again resumes")
	b.rounds = [2, 0]
	for n in 3:
		_bt_cut(0)
	_bt_until(Bout.MATCH_END)
	_bt_key(KEY_ENTER)
	_bt(b.phase == Bout.INTRO and b.rounds == [0, 0] and b.round_no == 1, "ENTER on the end screen plays again")
	_bt_key(KEY_G)
	_bt(_mode == 3 and _bout == null, "G: next opponent is a practice dummy, no bout")
	for n in 3:
		_bt_key(KEY_G)
	_bt(_mode == 2 and _bout != null and _bout.phase == Bout.INTRO and _bout.rounds == [0, 0], "G back to the duellist: a new bout")

	# practice: no bout, wounds only count
	_practice = true
	_start()
	_bt(_bout == null, "practice: no bout")
	print("bout test: %d failed" % _bt_fails)
	get_tree().quit(1 if _bt_fails > 0 else 0)
