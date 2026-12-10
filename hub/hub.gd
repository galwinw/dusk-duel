extends Node3D
## The home screen: a place, not an overlay. A walled water court in the harbour basin (hub_court.gd) inside the
## duel's own world (Meadow + DuskTown with the anime touch), the player's swordsman to walk about with
## (hub_player.gd), and the menu built into it: walk up to a station and its plate fades in beside it.
##
##   red gate, east     CUT BY CUT   the rounds mode          dark gate, west   LAST STAND   the health mode
##   training post      PRACTICE     no bout, a dummy         stone lantern     SETTINGS
##
## Keys: W A S D move (relative to the camera), SHIFT sprint, CTRL walk, mouse looks, E uses the station you
## stand at, 1 2 3 or LEFT / RIGHT pick the rival there, TAB or ESC opens the compact menu (W S choose, A D rival,
## E go). A fight is started with `Session.start()`; the duel comes back with `Session.to_hub()`.
##
## This is the project's main scene. Command lines written for the duel keep working: any flag that is not the
## hub's (`--hub-*`, `--mute`, `--volume=`, `--music=`) sends the run straight on to res://grid/grid_duel.tscn.
##
## Test hooks (after `--`; all of them skip the title card and never capture the mouse or resize the window):
##   --hub-shot=<prefix> --shots=1.5,3     screenshots at those seconds (prefix_0.png ...), then quit
##   --hub-walk=<script>                    commands split by ';', run in order, then quit:
##        goto:<station>  to:<x>,<z>  dir:<x>,<z>,<seconds>  hold:<x>,<z>,<seconds>  gear:<0|1|2>  wait:<seconds>  key:<name>  level:<0..2>
##        enter  orbit:<yaw>,<pitch>  cam:<yaw>,<pitch>,<dist>|off  free:<x>,<y>,<z>,<yaw>,<pitch>[,<fov>]|off
##        face:<x>,<z>  shot:<name>  print  title  return:<mode>,<level>,<won 0|1>[,practice]  (points are in the court's space)
##   --hub-cam=<yaw,pitch,dist>             watch the figure from outside (degrees round the court's north)
##   --hub-free=<x,y,z,yaw,pitch[,fov]>     a fixed camera in the court's space
##   --hub-title                            keep the title card      --hub-fps   print the frame rate (use --disable-vsync)
##   --hub-return=<mode>,<level>,<won>      arrive as if back from that fight
##   --hub-e2e[=<seconds>[,back]]           after a fight is started, report the scene that is running, then quit;
##                                          with `back`, first leave the fight as the duel does and report the hub again
##   --hub-test                             headless self-test (hub_test.gd): PASS / FAIL lines, `hub test: N failed`

enum {TITLE, PLAY, MENU, SETTINGS, LEAVING}

const STATIONS: Array[String] = ["rounds", "health", "practice", "settings"]
const NAMES := {"rounds": "CUT BY CUT", "health": "LAST STAND", "practice": "PRACTICE", "settings": "SETTINGS"}
const BLURBS := {
	"practice": "The parry school: six short lessons that tell you what happened and why. And free practice. No score.",
	"settings": "Sound, the camera, the window.",
	"quit": "Leave the court.",
}
const NEAR := 2.7                 # metres from a station's standing place at which its plate opens
const LEAVE_TIME := 1.25
const CAM_DIST := 3.5
const AUDIO := "res://assets/audio/"

var state := PLAY
var court: HubCourt
var player: HubPlayer
var ui: HubUi
var active := ""                  # the station the player stands at
var launch_hook := Callable()     # tests: called instead of Session.start(mode, level, practice)
var quit_hook := Callable()
var launched: Array = []          # what was last handed to Session.start (or the hook)
var result := {}                  # the fight we came back from: {station, line, won, detail, left}

var _cam: Camera3D
var _cam_yaw := 0.0               # world yaw of the play camera
var _cam_pitch := -0.12
var _north := 0.0                 # the world yaw that looks at the sun across the court
var _pivot := Vector3.ZERO
var _labels := {}
var _panel_a := 0.0
var _panel_id := ""
var _title_a := 0.0
var _title_t := 0.0
var _hint_t := 0.0
var _leave_t := 0.0
var _leave_id := ""
var _leave_from := Transform3D.IDENTITY
var _leave_push := false
var _menu_sel := 0
var _settings_sel := 0
var _settings_back := PLAY
var _auto := {}                   # scripted walking: {target: Vector3, left: float}
var _auto_wish := Vector3.ZERO
var _auto_wish_t := 0.0
var _auto_gear := 1
var _debug_cam := []              # [yaw, pitch, dist]
var _free_cam := []               # [x, y, z, yaw, pitch, fov]
var _testing := false
var _keep_title := false
var _shot_prefix := ""
var _shot_times: Array[float] = []
var _clock := 0.0
var _fps := false
var _muted := false
var _e2e := -1.0
var _e2e_back := false
var _ambience: AudioStreamPlayer
var _music: AudioStreamPlayer
var _music_in := 3.0
var _flat: Array[AudioStreamPlayer] = []
var _streams := {}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var script := ""
	var self_test := false
	var ret := ""
	for arg in args:
		if not (arg.begins_with("--hub") or arg == "--mute" or arg.begins_with("--volume=") or arg.begins_with("--music=")):
			# a command line for the duel (tests, --auto, --matrix ...): it runs as it always did
			get_tree().change_scene_to_file.call_deferred(Session.DUEL)
			return
	for arg in args:
		if arg == "--mute":
			_muted = true
		elif arg.begins_with("--hub-shot="):
			_shot_prefix = arg.trim_prefix("--hub-shot=")
		elif arg.begins_with("--hub-walk="):
			script = arg.trim_prefix("--hub-walk=")
		elif arg.begins_with("--hub-cam="):
			_debug_cam = _floats(arg.trim_prefix("--hub-cam="))
		elif arg.begins_with("--hub-free="):
			_free_cam = _floats(arg.trim_prefix("--hub-free="))
		elif arg == "--hub-title":
			_keep_title = true
		elif arg == "--hub-fps":
			_fps = true
		elif arg.begins_with("--hub-return="):
			ret = arg.trim_prefix("--hub-return=")
		elif arg.begins_with("--hub-e2e"):
			_e2e = float(arg.get_slice("=", 1).get_slice(",", 0)) if arg.contains("=") else 6.0
			_e2e_back = arg.ends_with(",back")
		elif arg == "--hub-test":
			self_test = true
	for arg in args:
		if arg.begins_with("--shots="):          # only read once we know the run is the hub's
			for t in arg.trim_prefix("--shots=").split(",", false):
				_shot_times.append(float(t))
	if HubSettings.visits > 0:
		# back from a fight in the same run: a scripted walk, a faked return and the end-to-end watcher happen once
		_testing = script != "" or ret != "" or _e2e >= 0.0
		script = ""
		ret = ""
		_e2e = -1.0
		_shot_times.clear()
	HubSettings.visits += 1
	_testing = _testing or self_test or script != "" or _shot_prefix != "" or not _debug_cam.is_empty() or not _free_cam.is_empty() or _fps or ret != "" or _e2e >= 0.0
	if _testing:
		HubSettings.window_changes = false
	if self_test:
		HubSettings.path = "user://hub_settings_test.cfg"
		DirAccess.remove_absolute(ProjectSettings.globalize_path(HubSettings.path))
		HubSettings.defaults()
	_rng.randomize()
	Engine.time_scale = 1.0
	get_tree().paused = false
	HubSettings.load_file()
	HubSettings.apply()
	if _muted:
		AudioServer.set_bus_mute(0, true)
	# the world: the duel's own, with the anime touch
	Meadow.dusk = true
	Meadow.anime = true
	Meadow.ink = false
	add_child(Meadow.new())
	court = HubCourt.new()
	add_child(court)
	_north = court.global_basis.get_euler().y
	player = HubPlayer.new()
	add_child(player)
	player.stepped.connect(_on_step)
	_cam = Camera3D.new()
	_cam.fov = 55.0
	_cam.near = 0.08
	_cam.far = 4000.0
	add_child(_cam)
	_cam.make_current()
	for id in STATIONS:
		_label(id)
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	ui = HubUi.new()
	layer.add_child(ui)
	_audio()
	if ret != "":
		_fake_return(ret)
	arrive()
	if not HubSettings.title_seen and (not _testing or _keep_title):
		state = TITLE
		_title_a = 1.0
	HubSettings.title_seen = true
	_hint_t = 9.0
	_update_camera(0.0, true)
	if self_test:
		var test: RefCounted = load("res://hub/hub_test.gd").new()
		test.call("run", self)
	elif script != "":
		_run_script(script)


# ---------------------------------------------------------------- arriving, leaving

## Stands the figure where it belongs: at the back wall on launch, at the station it used when back from a fight.
func arrive() -> void:
	result = {}
	var id := ""
	if not Session.last_result.is_empty():
		var r: Dictionary = Session.last_result
		Session.last_result = {}
		id = "practice" if Session.practice else String(r.get("mode", Session.mode))
		if not court.stations.has(id):
			id = "rounds"
		var lvl := clampi(int(r.get("level", Session.level)), 0, 2)
		HubSettings.level = lvl                 # the rival just fought stays chosen
		var won: bool = r.get("won", false)
		var line := "%s  ·  %s  ·  %s" % [NAMES[id], HubSettings.LEVELS[lvl], "WON" if won else "LOST"]
		if id == "practice":
			line = "PRACTICE  ·  DONE"
		result = {"station": id, "line": line, "won": won, "detail": String(r.get("detail", "")), "left": 14.0}
	elif HubSettings.last_station != "" and court.stations.has(HubSettings.last_station):
		id = HubSettings.last_station           # left the fight before it was decided
	if id == "":
		player.place(court.to_global(HubCourt.SPAWN), court.global_basis * Vector3(0, 0, -1))
		_cam_yaw = _north
	else:
		var st: Dictionary = court.stations[id]
		# back out of the gate: he faces the court, and the camera looks at him with the station behind him
		var out: Vector3 = -(st["face"] as Vector3)
		player.place(court.to_global(st["stand"]), court.global_basis * out)
		var toward := court.global_basis * (st["face"] as Vector3)
		_cam_yaw = atan2(-toward.x, -toward.z) + 0.42
	_cam_pitch = -0.10
	_pivot = player.chest()
	if state != TITLE:
		state = PLAY
	player.frozen = false


func _fake_return(spec: String) -> void:
	var p := spec.split(",")
	Session.mode = p[0] if p[0] in Session.MODES else "rounds"
	Session.level = clampi(int(p[1]) if p.size() > 1 else 0, 0, 2)
	Session.practice = p.size() > 3 and p[3] == "practice"
	Session.last_result = {"mode": Session.mode, "level": Session.level, "won": p.size() > 2 and p[2] == "1", "detail": "3 rounds to 1" if Session.mode == "rounds" else "62 health left"}


func level() -> int:
	return HubSettings.level


func set_level(n: int) -> void:
	n = clampi(n, 0, 2)
	if n != HubSettings.level:
		HubSettings.level = n
		_sound("ui_tick")


## Starts the walk through a station's gate (or the fade, when chosen from the menu far from it).
func begin(id: String) -> void:
	if state == LEAVING or not court.stations.has(id):
		return
	if id == "settings":
		open_settings()
		return
	_sound("ui_confirm")
	state = LEAVING
	_leave_t = 0.0
	_leave_id = id
	_leave_from = _cam.global_transform
	var stand: Vector3 = court.to_global(court.stations[id]["stand"])
	_leave_push = player.global_position.distance_to(stand) < 5.0
	player.frozen = true
	player.wish = Vector3.ZERO
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _launch() -> void:
	var practice := _leave_id == "practice"
	var mode: String = Session.mode if practice else _leave_id
	if not mode in Session.MODES:
		mode = "rounds"
	launched = [mode, HubSettings.level, practice]
	HubSettings.last_station = _leave_id
	HubSettings.save()
	print("hub: start mode=%s level=%d practice=%s" % [mode, HubSettings.level, practice])
	if launch_hook.is_valid():
		launch_hook.call(mode, HubSettings.level, practice)
		_reset_doors()
		ui.fade = 0.0
		state = PLAY
		player.frozen = false
		return
	if _e2e >= 0.0:
		var watch: Node = load("res://hub/hub_e2e.gd").new()
		watch.set("seconds", _e2e)
		watch.set("prefix", _shot_prefix)
		watch.set("back", _e2e_back)
		get_tree().root.add_child(watch)
	Session.start(get_tree(), mode, HubSettings.level, practice)


func _reset_doors() -> void:
	for id: String in court.doors:
		for hinge: Node3D in court.doors[id]:
			hinge.rotation.y = hinge.get_meta("yaw")


# ---------------------------------------------------------------- menus

func open_menu() -> void:
	state = MENU
	_menu_sel = 0
	player.wish = Vector3.ZERO
	_sound("ui_tick")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func open_settings() -> void:
	_settings_back = PLAY
	state = SETTINGS
	_settings_sel = 0
	player.wish = Vector3.ZERO
	_sound("ui_confirm")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close_settings() -> void:
	HubSettings.save()
	HubSettings.apply()
	if _muted:
		AudioServer.set_bus_mute(0, true)
	state = PLAY
	_sound("ui_tick")


func menu_rows() -> Array:
	return [[NAMES["rounds"], Session.MODE_BLURB["rounds"], "rounds"], [NAMES["health"], Session.MODE_BLURB["health"], "health"],
		[NAMES["practice"], BLURBS["practice"], "practice"], [NAMES["settings"], BLURBS["settings"], "settings"], ["QUIT", BLURBS["quit"], "quit"]]


func _change_setting(dir: int) -> void:
	match _settings_sel:
		0:
			HubSettings.volume = clampf(snappedf(HubSettings.volume + 0.1 * dir, 0.1), 0.0, 1.0)
		1:
			HubSettings.music = not HubSettings.music
		2:
			HubSettings.sensitivity = clampf(snappedf(HubSettings.sensitivity + 0.1 * dir, 0.1), 0.2, 2.5)
		3:
			HubSettings.fullscreen = not HubSettings.fullscreen
		_:
			return
	HubSettings.apply()
	if _muted:
		AudioServer.set_bus_mute(0, true)
	_sound("ui_tick")


## One key, by name, in whatever state the hub is in. Real keys and scripted ones both come through here.
func press(key: String) -> void:
	match state:
		TITLE:
			state = PLAY
			_title_t = 0.0
			_sound("ui_confirm")
			if not _testing:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		PLAY:
			match key:
				"tab", "esc":
					open_menu()
				"e", "enter":
					if active != "":
						begin(active)
				"1", "2", "3":
					if active in ["rounds", "health"]:
						set_level(int(key) - 1)
				"left", "right":
					if active in ["rounds", "health"]:
						set_level(HubSettings.level + (1 if key == "right" else -1))
		MENU:
			var rows := menu_rows()
			match key:
				"up", "w":
					_menu_sel = posmod(_menu_sel - 1, rows.size())
					_sound("ui_tick")
				"down", "s":
					_menu_sel = posmod(_menu_sel + 1, rows.size())
					_sound("ui_tick")
				"left", "a":
					set_level(HubSettings.level - 1)
				"right", "d":
					set_level(HubSettings.level + 1)
				"1", "2", "3":
					set_level(int(key) - 1)
				"tab", "esc":
					state = PLAY
					_sound("ui_tick")
				"e", "enter", "space":
					var id: String = rows[_menu_sel][2]
					if id == "quit":
						HubSettings.save()
						if quit_hook.is_valid():
							quit_hook.call()
						else:
							get_tree().quit()
					elif id == "settings":
						open_settings()
						_settings_back = MENU
					else:
						state = PLAY
						begin(id)
		SETTINGS:
			var n := HubUi.SETTING_ROWS.size()
			match key:
				"up", "w":
					_settings_sel = posmod(_settings_sel - 1, n)
					_sound("ui_tick")
				"down", "s":
					_settings_sel = posmod(_settings_sel + 1, n)
					_sound("ui_tick")
				"left", "a":
					_change_setting(-1)
				"right", "d":
					_change_setting(1)
				"e", "enter", "space":
					if _settings_sel == n - 1:
						close_settings()
						state = _settings_back
					else:
						_change_setting(1)
				"tab", "esc":
					close_settings()
					state = _settings_back


func _unhandled_input(event: InputEvent) -> void:
	if court == null:
		return
	if event is InputEventMouseMotion and state == PLAY and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var rel := (event as InputEventMouseMotion).relative
		_cam_yaw -= rel.x * 0.0024 * HubSettings.sensitivity
		_cam_pitch = clampf(_cam_pitch - rel.y * 0.0024 * HubSettings.sensitivity, -1.0, 0.75)
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		if state == TITLE:
			press("any")
		elif state == PLAY and not _testing:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	if not (event is InputEventKey) or not (event as InputEventKey).pressed or (event as InputEventKey).echo:
		return
	var names := {KEY_TAB: "tab", KEY_ESCAPE: "esc", KEY_E: "e", KEY_ENTER: "enter", KEY_KP_ENTER: "enter", KEY_SPACE: "space", KEY_1: "1", KEY_2: "2", KEY_3: "3",
		KEY_LEFT: "left", KEY_RIGHT: "right", KEY_UP: "up", KEY_DOWN: "down", KEY_W: "w", KEY_A: "a", KEY_S: "s", KEY_D: "d"}
	var code := (event as InputEventKey).physical_keycode
	if state == TITLE:
		press("any")
	elif names.has(code):
		press(names[code])
	get_viewport().set_input_as_handled()


# ---------------------------------------------------------------- every frame

func _process(delta: float) -> void:
	if court == null:
		return
	_clock += delta
	_drive(delta)
	player.tick(delta)
	_stations(delta)
	if state == LEAVING:
		_leaving(delta)
		if not is_inside_tree():
			return               # the fight has been started: this scene is on its way out
	_update_camera(delta, false)
	_draw_ui(delta)
	_loops(delta)
	_shots()


func _drive(delta: float) -> void:
	var wish := Vector3.ZERO
	var gear := 1
	if state == PLAY:
		if not _auto.is_empty():
			var to: Vector3 = (_auto["target"] as Vector3) - player.global_position
			to.y = 0.0
			_auto["left"] = float(_auto["left"]) - delta
			if to.length() < 0.25 or float(_auto["left"]) <= 0.0:
				_auto = {}
			else:
				wish = to.normalized() * clampf(to.length() / 0.8, 0.25, 1.0)
			gear = _auto_gear
		elif _auto_wish_t > 0.0:
			_auto_wish_t -= delta
			wish = _auto_wish
			gear = _auto_gear
		elif not _testing or DisplayServer.window_is_focused():
			var ix := float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
			var iy := float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S))
			if _testing:
				ix = 0.0
				iy = 0.0
			var b := Basis(Vector3.UP, _cam_yaw)
			wish = (b.x * ix - b.z * iy).limit_length(1.0)
			gear = 2 if Input.is_physical_key_pressed(KEY_SHIFT) else (0 if Input.is_physical_key_pressed(KEY_CTRL) else 1)
			if not _testing and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and wish.length() > 0.1:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	player.wish = wish
	player.gear = gear


func _stations(delta: float) -> void:
	var here := court.to_local(player.global_position)
	var best := ""
	var best_d := NEAR
	for id in STATIONS:
		var d := Vector2(here.x, here.z).distance_to(Vector2(court.stations[id]["stand"].x, court.stations[id]["stand"].z))
		if d < best_d:
			best_d = d
			best = id
	if best != active:
		active = best
		if best != "" and state == PLAY and _clock > 0.5:
			_sound("ui_tick", -6.0)
	if not result.is_empty():
		result["left"] = float(result["left"]) - delta
		# the line stays while he stands there, and a little longer
		if float(result["left"]) <= 0.0 or (active != result["station"] and float(result["left"]) < 11.0):
			result = {}
	# names: clear from across the court, quieter at the one you stand at (its plate says it)
	for id in STATIONS:
		var l: Label3D = _labels[id]
		var want := 0.0 if (state == TITLE or state == MENU or state == SETTINGS or (id == _panel_id and _panel_a > 0.3)) else 1.0
		l.modulate.a = move_toward(l.modulate.a, want, delta * 3.0)
		l.outline_modulate.a = l.modulate.a


func _leaving(delta: float) -> void:
	_leave_t += delta / LEAVE_TIME
	var t := clampf(_leave_t, 0.0, 1.0)
	var e := t * t * (3.0 - 2.0 * t)
	if court.doors.has(_leave_id):
		for hinge: Node3D in court.doors[_leave_id]:
			hinge.rotation.y = float(hinge.get_meta("yaw")) - float(hinge.get_meta("sx")) * 1.35 * smoothstep(0.0, 0.8, t)
	ui.fade = smoothstep(0.42, 1.0, t)
	if _leave_t >= 1.0:
		_launch()


func _update_camera(delta: float, snap: bool) -> void:
	if not _free_cam.is_empty():
		var f := _free_cam
		_cam.global_position = court.to_global(Vector3(f[0], f[1], f[2]))
		_cam.global_basis = Basis(Vector3.UP, _north + deg_to_rad(f[3])) * Basis(Vector3.RIGHT, deg_to_rad(f[4]))
		_cam.fov = f[5] if f.size() > 5 else 55.0
		return
	var chest := player.chest()
	_pivot = chest if snap else Vector3(chest.x, lerpf(_pivot.y, chest.y, 1.0 - exp(-10.0 * delta)), chest.z)
	if not _debug_cam.is_empty():
		var b := Basis(Vector3.UP, _north + deg_to_rad(_debug_cam[0])) * Basis(Vector3.RIGHT, deg_to_rad(_debug_cam[1]))
		_cam.global_position = _pivot - Vector3(0, 0.45, 0) + b * Vector3(0, 0, _debug_cam[2])
		_cam.global_basis = b
		_cam.fov = 40.0
		return
	var basis := Basis(Vector3.UP, _cam_yaw) * Basis(Vector3.RIGHT, _cam_pitch)
	var want := _pivot + basis * Vector3(0.55, 0.22, CAM_DIST)
	# never through a wall: pull in to whatever stands between the figure and the lens
	var from := _pivot + Vector3(0, 0.1, 0)
	var q := PhysicsRayQueryParameters3D.create(from, want + (want - from).normalized() * 0.25, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		var d := maxf(from.distance_to(hit["position"]) - 0.3, 0.5)
		want = from + (want - from).normalized() * minf(d, from.distance_to(want))
	var play := Transform3D(basis, want)
	var xf := play
	if state == TITLE or _title_t < 1.0:
		# the opening picture: low behind him, the sun road and the tower ahead; it lets go into the play camera
		var eye := court.to_global(Vector3(2.0, 0.72, 11.3))
		var aim := court.to_global(Vector3(0.9, 3.3, -6.0))
		var card := Transform3D(Basis.looking_at(aim - eye, Vector3.UP), eye)
		if state != TITLE:
			_title_t = minf(1.0, _title_t + delta / 1.6)
		var k := _title_t * _title_t * (3.0 - 2.0 * _title_t)
		xf = card.interpolate_with(play, k) if state != TITLE else card
		_cam.fov = lerpf(50.0, 55.0, k)
	elif state == LEAVING and _leave_push:
		# push in on the gate as its leaves open
		var st: Dictionary = court.stations[_leave_id]
		var look: Vector3 = court.to_global(st["look"])
		var eye := court.to_global((st["stand"] as Vector3) - (st["face"] as Vector3) * 1.6 + Vector3(0, 1.55, 0))
		var push := Transform3D(Basis.looking_at(look - eye, Vector3.UP), eye.lerp(look, 0.35))
		var t := clampf(_leave_t, 0.0, 1.0)
		xf = _leave_from.interpolate_with(push, t * t * (3.0 - 2.0 * t))
	else:
		_cam.fov = 55.0
	_cam.global_transform = xf


func _draw_ui(delta: float) -> void:
	ui.clock = _clock
	ui.level = HubSettings.level
	_title_a = move_toward(_title_a, 1.0 if state == TITLE else 0.0, delta * 1.8)
	ui.title_a = _title_a
	if state == PLAY:
		_hint_t = maxf(0.0, _hint_t - delta)
	ui.hint_a = clampf(_hint_t / 1.5, 0.0, 1.0) if state == PLAY else move_toward(ui.hint_a, 0.0, delta * 4.0)
	ui.menu_a = move_toward(ui.menu_a, 1.0 if state == MENU else 0.0, delta * 7.0)
	ui.settings_a = move_toward(ui.settings_a, 1.0 if state == SETTINGS else 0.0, delta * 7.0)
	ui.menu_rows = menu_rows()
	ui.menu_sel = _menu_sel
	ui.settings_sel = _settings_sel
	# the plate beside the station
	var show := active if (state == PLAY or state == LEAVING) else ""
	if show != "" and (_panel_id == show or _panel_a <= 0.01):
		_panel_id = show
		_panel_a = move_toward(_panel_a, 1.0 if state == PLAY else 0.0, delta * (5.0 if state == PLAY else 3.0))
	else:
		_panel_a = move_toward(_panel_a, 0.0, delta * 6.0)
	if _panel_id != "" and _panel_a > 0.0:
		var st: Dictionary = court.stations[_panel_id]
		# beside the thing itself, on the side the camera's right hand is: its left edge clears a gate's post
		var world := court.to_global(st["look"] as Vector3) + Vector3(0, 0.45, 0) + _cam.global_basis.x * float(st.get("clear", 1.0))
		var at := Vector2(ui.size.x * 0.62, ui.size.y * 0.42)
		if not _cam.is_position_behind(world):
			at = _cam.unproject_position(world)
		var p := {"at": at, "a": _panel_a, "name": NAMES[_panel_id], "level": HubSettings.level if _panel_id in ["rounds", "health"] else -1,
			"blurb": Session.MODE_BLURB[_panel_id] if Session.MODE_BLURB.has(_panel_id) else BLURBS[_panel_id],
			"prompt": "open" if _panel_id == "settings" else ("begin" if _panel_id == "practice" else "enter")}
		if not result.is_empty() and result["station"] == _panel_id:
			p["result"] = result["line"]
			p["won"] = result["won"]
			p["detail"] = result["detail"]
		ui.panel = p
	else:
		ui.panel = {}
	ui.queue_redraw()


func _label(id: String) -> void:
	var l := Label3D.new()
	l.text = NAMES[id]
	var f := FontVariation.new()
	var serif := SystemFont.new()
	serif.font_names = PackedStringArray(["Yu Mincho", "Cambria", "Georgia", "Times New Roman"])
	f.base_font = serif
	f.spacing_glyph = 10
	l.font = f
	l.font_size = 96
	l.outline_size = 22
	l.pixel_size = 0.0042
	l.modulate = HubUi.PAPER
	l.outline_modulate = Color(HubUi.INK, 1.0)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.shaded = false
	l.double_sided = true
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	l.position = court.stations[id]["label"]
	court.add_child(l)
	_labels[id] = l


# ---------------------------------------------------------------- sound

func _audio() -> void:
	if DisplayServer.get_name() == "headless":
		return
	for name: String in ["ui_tick", "ui_confirm", "loop_ambience", "loop_music", "far_bell_01"]:
		_streams[name] = load(AUDIO + name + ".wav")
	var steps: Array = []
	for i in 7:
		steps.append(load(AUDIO + "step_%02d.wav" % (i + 1)))
	_streams["step"] = steps
	for name: String in ["loop_ambience", "loop_music"]:
		var s := _streams[name] as AudioStreamWAV
		if s != null:
			s.loop_mode = AudioStreamWAV.LOOP_FORWARD
			s.loop_begin = 0
			s.loop_end = int(round(s.get_length() * s.mix_rate))
	_ambience = _player(&"Ambience")
	_ambience.stream = _streams["loop_ambience"]
	_ambience.volume_db = -40.0
	_music = _player(&"Music")
	_music.stream = _streams["loop_music"]
	_music.volume_db = -40.0
	for i in 5:
		_flat.append(_player(&"SFX"))
	# DuelAudio moves these two buses while a fight runs; put them back where it starts them
	for spec: Array in HubSettings.BUSES:
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index(spec[0]), spec[1])


func _player(bus: StringName) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	add_child(p)
	return p


func _sound(name: String, db := -8.0, pitch := 1.0) -> void:
	if _flat.is_empty() or not _streams.has(name):
		return
	var stream: AudioStream = _streams[name][_rng.randi() % (_streams[name] as Array).size()] if _streams[name] is Array else _streams[name]
	for p in _flat:
		if not p.playing:
			p.stream = stream
			p.volume_db = db
			p.pitch_scale = pitch
			p.play()
			return


func _on_step(_at: Vector3, speed: float) -> void:
	_sound("step", lerpf(-15.0, -8.0, clampf(speed / 6.5, 0.0, 1.0)), _rng.randf_range(0.92, 1.08))


func _loops(delta: float) -> void:
	if _ambience == null:
		return
	if not _ambience.playing:
		_ambience.play(_rng.randf() * 30.0)
	_ambience.volume_db = move_toward(_ambience.volume_db, 0.0, delta * 20.0)
	_music_in -= delta
	if _music_in <= 0.0 and not _music.playing:
		_music.play()
	if _music.playing:
		_music.volume_db = move_toward(_music.volume_db, 0.0, delta * 12.0)


func _exit_tree() -> void:
	for p in _flat + ([_ambience, _music] if _ambience != null else []):
		p.stop()
		p.stream = null


# ---------------------------------------------------------------- test hooks

func _floats(text: String) -> Array:
	var out := []
	for part in text.split(",", false):
		out.append(float(part))
	return out


func wait(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += get_process_delta_time()


## Walks to a point in the court's space. Returns true if he got there.
func walk_to(local: Vector3, timeout := 12.0, gear := 1) -> bool:
	_auto_gear = gear
	_auto = {"target": court.to_global(Vector3(local.x, 0, local.z)), "left": timeout}
	while not _auto.is_empty():
		await get_tree().process_frame
	var here := court.to_local(player.global_position)
	return Vector2(here.x - local.x, here.z - local.z).length() < 0.6


## Holds a direction (court space) for some seconds.
func push(dir: Vector3, seconds: float, gear := 2) -> void:
	_auto_gear = gear
	_auto_wish = (court.global_basis * Vector3(dir.x, 0, dir.z)).normalized()
	_auto_wish_t = seconds
	await wait(seconds)
	_auto_wish_t = 0.0


func shot(path: String) -> void:
	if DisplayServer.get_name() == "headless":
		print("hub: no picture without a window (", path, ")")
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("saved ", path)


func _shots() -> void:
	if _shot_prefix == "" or _shot_times.is_empty():
		return
	if _clock >= _shot_times[0]:
		_shot_times.pop_front()
		var n: int = get_meta("shots_done", 0)
		set_meta("shots_done", n + 1)
		await shot("%s_%d.png" % [_shot_prefix, n])
		if _shot_times.is_empty() and not has_meta("script_running"):
			_finish()


func _finish() -> void:
	var here := court.to_local(player.global_position)
	print("hub: at=(%.2f, %.2f, %.2f) speed=%.2f active=%s state=%d level=%d" % [here.x, here.y, here.z, player.ground_speed, active, state, HubSettings.level])
	get_tree().quit()


func _run_script(text: String) -> void:
	set_meta("script_running", true)
	var f0 := 0
	var t0 := 0
	if _fps:
		await wait(2.0)
		f0 = Engine.get_frames_drawn()
		t0 = Time.get_ticks_usec()
	for cmd in text.split(";", false):
		var name := cmd.get_slice(":", 0).strip_edges()
		var arg := cmd.substr(name.length() + 1) if cmd.contains(":") else ""
		match name:
			"goto":
				var st: Dictionary = court.stations[arg]
				var ok := await walk_to(st["stand"], 14.0, _auto_gear)
				print("hub: goto %s %s" % [arg, "reached" if ok else "NOT reached"])
			"to":
				var p := _floats(arg)
				await walk_to(Vector3(p[0], 0, p[1]), 14.0, _auto_gear)
			"dir":
				var p := _floats(arg)
				await push(Vector3(p[0], 0, p[1]), p[2], _auto_gear)
			"hold":             # like dir, but the script goes on while he walks
				var p := _floats(arg)
				_auto_wish = (court.global_basis * Vector3(p[0], 0, p[1])).normalized()
				_auto_wish_t = p[2]
			"gear":
				_auto_gear = int(arg)
			"wait":
				await wait(float(arg))
			"key":
				press(arg)
			"enter":
				press("e")
			"level":
				set_level(int(arg))
			"title":
				state = TITLE
				_title_a = 1.0
				_title_t = 0.0
			"orbit":
				var p := _floats(arg)
				_cam_yaw = _north + deg_to_rad(p[0])
				_cam_pitch = deg_to_rad(p[1])
			"cam":
				_debug_cam = [] if arg == "off" else _floats(arg)
			"free":
				_free_cam = [] if arg == "off" else _floats(arg)
			"face":
				var p := _floats(arg)
				player.place(player.global_position, court.global_basis * Vector3(p[0], 0, p[1]).normalized())
			"return":
				_fake_return(arg)
				arrive()
			"shot":
				await shot("%s_%s.png" % [_shot_prefix if _shot_prefix != "" else "C:/out/hub/walk", arg])
			"print":
				var here := court.to_local(player.global_position)
				print("hub: t=%.2f at=(%.2f, %.2f, %.2f) speed=%.2f active=%s state=%d" % [_clock, here.x, here.y, here.z, player.ground_speed, active, state])
				var ft := player.feet()
				print("hub: feet above the floor: ankles %.3f %.3f  toes %.3f %.3f" % [ft[0].y - court.global_position.y, ft[1].y - court.global_position.y, ft[2].y - court.global_position.y, ft[3].y - court.global_position.y])
			_:
				print("hub: unknown command '", cmd, "'")
	if _fps:
		print("hub fps=%.1f" % ((Engine.get_frames_drawn() - f0) * 1000000.0 / (Time.get_ticks_usec() - t0)))
	if state == LEAVING:
		return               # a fight is being started: the run goes on in the duel (see --hub-e2e)
	_finish()
