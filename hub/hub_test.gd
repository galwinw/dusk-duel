extends RefCounted
## The hub's self-test (`-- --hub-test`, headless; use `--fixed-fps 60` so it does not wait on the clock):
##   the scene is built; the figure cannot leave the court (pushed at every wall, corner and gate for seconds);
##   every station can be walked to and hands the right mode / level / practice to the fight (the call to
##   Session.start is intercepted: nothing of grid/ is loaded here); the compact menu reaches the same entries;
##   settings are saved, read back and applied to the audio buses; a returning player stands at the station he
##   used with the result line. Prints PASS / FAIL lines and `hub test: N failed`; exit code 1 if any failed.

var _hub: Node
var _fails := 0
var _got: Array = []
var _quit := false


func _check(ok: bool, what: String, detail := "") -> void:
	print("%s  %s%s" % ["PASS" if ok else "FAIL", what, ("  (" + detail + ")") if detail != "" else ""])
	if not ok:
		_fails += 1


func _local() -> Vector3:
	return _hub.court.to_local(_hub.player.global_position)


func _home() -> void:
	_hub.state = _hub.PLAY
	_hub.player.frozen = false
	_hub.player.place(_hub.court.to_global(HubCourt.CROSS), _hub.court.global_basis * Vector3(0, 0, -1))


## Crosses the court at one gear and measures the foot that carries: how far it moves over the floor while down,
## as a share of the distance travelled; how much of the time a foot is down; the lowest any foot point gets.
func _slide(gear: int) -> Dictionary:
	var floor_y: float = _hub.court.global_position.y
	var rest := [0.139, 0.139, 0.051, 0.051]
	_hub.state = _hub.PLAY
	_hub.player.frozen = false
	_hub.player.place(_hub.court.to_global(Vector3(-11.0, 0, 9.0)), _hub.court.global_basis * Vector3(1, 0, 0))
	_hub._auto_gear = gear
	_hub._auto_wish = _hub.court.global_basis * Vector3(1, 0, 0)
	_hub._auto_wish_t = 30.0
	await _hub.wait(1.0)
	var prev: Array = _hub.player.feet()
	var start: Vector3 = _hub.player.global_position
	var slid := 0.0
	var frames := 0
	var down := 0
	var low := 9.0
	var t := 0.0
	while t < ([6.0, 2.0, 1.2][gear] as float):
		await _hub.get_tree().process_frame
		t += _hub.get_process_delta_time()
		var now: Array = _hub.player.feet()
		frames += 1
		var best := 0.02
		var carry := -1
		for i in 4:
			var h: float = now[i].y - floor_y - float(rest[i])
			low = minf(low, h)
			if h < best and prev[i].y - floor_y - float(rest[i]) < 0.02:
				best = h
				carry = i
		if carry >= 0:
			down += 1
			slid += Vector2(now[carry].x - prev[carry].x, now[carry].z - prev[carry].z).length()
		prev = now
	var gone: float = _hub.player.global_position.distance_to(start)
	_hub._auto_wish_t = 0.0
	return {"slide": slid / maxf(gone, 0.01), "planted": float(down) / maxf(frames, 1), "low": low, "speed": gone / t}


func run(hub: Node) -> void:
	_hub = hub
	hub.launch_hook = func(mode: String, level: int, practice: bool) -> void: _got = [mode, level, practice]
	hub.quit_hook = func() -> void: _quit = true
	await hub.wait(0.3)
	# ---- 1. the scene
	_check(hub.court != null and hub.player != null and hub.court.stations.size() == 4, "scene built", "%d stations" % hub.court.stations.size())
	_check(hub.state == hub.PLAY, "no title card under test")
	await hub.wait(0.5)
	var here := _local()
	_check(absf(here.y) < 0.05 and hub.player.is_on_floor(), "the figure stands on the floor", "y=%.3f" % here.y)
	_check(here.distance_to(HubCourt.SPAWN) < 0.2, "first arrival is at the back wall", str(here))
	# ---- 2. nobody leaves: straight at each wall, into each corner, through each gate, at a sprint
	#         (toward the north-west the garden bed stops him first)
	var hx := HubCourt.HX - 0.25
	var hz := HubCourt.HZ - 0.25
	for dir: Vector3 in [Vector3(0, 0, -1), Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(1, 0, -1), Vector3(-1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1)]:
		_home()
		await hub.push(dir, 5.0, 2)
		here = _local()
		var moved := Vector2(here.x - HubCourt.CROSS.x, here.z - HubCourt.CROSS.z).length()
		_check(absf(here.x) < hx and absf(here.z) < hz and absf(here.y) < 0.05 and moved > (3.0 if dir.x < 0.0 and dir.z < 0.0 else 6.0), "held in at (%+.0f, %+.0f)" % [dir.x, dir.z], "stopped at (%.2f, %.2f, %.2f) after %.1f m" % [here.x, here.y, here.z, moved])
	for id: String in ["rounds", "health"]:
		_home()
		var stand: Vector3 = hub.court.stations[id]["stand"]
		hub.player.place(hub.court.to_global(stand), hub.court.global_basis * Vector3(0, 0, -1))
		await hub.push(hub.court.stations[id]["face"], 3.0, 2)
		here = _local()
		_check(absf(here.x) < hx and absf(here.y) < 0.05, "the %s gate is shut" % id, "stopped at x=%.2f" % here.x)
	# sliding along a wall for a long time must not find a way out either
	_home()
	await hub.push(Vector3(1, 0, -0.3), 4.0, 2)
	await hub.push(Vector3(0.3, 0, 1), 6.0, 2)
	await hub.push(Vector3(-1, 0, 0.3), 7.0, 2)
	await hub.push(Vector3(-0.3, 0, -1), 6.0, 2)
	here = _local()
	_check(absf(here.x) < hx and absf(here.z) < hz and absf(here.y) < 0.05, "a lap along the walls stays inside", "(%.2f, %.2f, %.2f)" % [here.x, here.y, here.z])
	# ---- 2b. the feet: on the floor, and the planted one stays where it is put (walk, run, sprint)
	for gear in 3:
		var m: Dictionary = await _slide(gear)
		_check(float(m["slide"]) < 0.12 and float(m["low"]) > -0.03 and float(m["planted"]) > 0.10, "%s: planted foot slides %.1f %% of the way" % [["walk", "run", "sprint"][gear], float(m["slide"]) * 100.0],
			"%.2f m/s, a foot down %.0f %% of the time, lowest point %.3f m" % [float(m["speed"]), float(m["planted"]) * 100.0, float(m["low"])])
	_home()
	await hub.wait(1.2)
	var still: Array = hub.player.feet()
	_check(absf(still[0].y - hub.court.global_position.y - 0.139) < 0.02 and absf(still[1].y - hub.court.global_position.y - 0.139) < 0.02, "standing: both ankles at their rest height",
		"%.3f, %.3f" % [still[0].y - hub.court.global_position.y, still[1].y - hub.court.global_position.y])
	# ---- 3. every station, on foot
	var want := {"rounds": ["rounds", 2, false], "health": ["health", 1, false], "practice": ["", 0, true]}
	for id: String in hub.STATIONS:
		_home()
		var ok: bool = await hub.walk_to(hub.court.stations[id]["stand"], 14.0, 1)
		await hub.wait(0.2)
		_check(ok and hub.active == id, "walked to %s" % id, "active=%s at %s" % [hub.active, str(_local())])
		if id == "settings":
			hub.press("e")
			await hub.wait(0.2)
			_check(hub.state == hub.SETTINGS, "E at the lantern opens settings")
			hub.press("esc")
			_check(hub.state == hub.PLAY, "Esc closes settings")
			continue
		var w: Array = want[id]
		if id != "practice":
			hub.press(str(int(w[1]) + 1))
			_check(hub.level() == int(w[1]), "%s: key %d picks %s" % [id, int(w[1]) + 1, HubSettings.LEVELS[w[1]]])
			hub.press("left")
			hub.press("right")
			_check(hub.level() == int(w[1]), "%s: left then right comes back" % id)
		_got = []
		var session_mode: String = Session.mode
		hub.press("e")
		_check(hub.state == hub.LEAVING and hub.player.frozen, "%s: E starts the walk through" % id)
		await hub.wait(hub.LEAVE_TIME + 0.4)
		var expect_mode: String = session_mode if id == "practice" else String(w[0])
		_check(_got.size() == 3 and _got[0] == expect_mode and _got[2] == w[2] and (id == "practice" or _got[1] == w[1]), "%s hands the fight %s" % [id, str([expect_mode, _got[1] if id == "practice" and _got.size() == 3 else w[1], w[2]])], "got %s" % str(_got))
	# ---- 4. the keyboard-only path
	_home()
	hub.set_level(0)
	hub.press("tab")
	_check(hub.state == hub.MENU, "Tab opens the menu")
	var rows: Array = hub.menu_rows()
	_check(rows.size() == 5 and rows[4][2] == "quit", "menu lists the four stations and Quit", str(rows.map(func(r: Array) -> String: return r[0])))
	hub.press("s")
	hub.press("d")
	hub.press("d")
	_got = []
	hub.press("e")
	await hub.wait(hub.LEAVE_TIME + 0.4)
	_check(_got == ["health", 2, false], "menu: Tab, S, D, D, E starts LAST STAND against the master", "got %s" % str(_got))
	hub.press("esc")
	_check(hub.state == hub.MENU, "Esc opens the menu too")
	hub.press("3")
	hub.press("a")
	_got = []
	hub.press("enter")
	await hub.wait(hub.LEAVE_TIME + 0.4)
	_check(_got == ["rounds", 1, false], "menu: Esc, 3, A, Enter starts CUT BY CUT against the adept", "got %s" % str(_got))
	hub.press("tab")
	hub.press("w")
	hub.press("e")
	_check(_quit, "menu: Tab, W, E is Quit")
	hub.press("esc")
	hub.press("tab")
	for i in 3:
		hub.press("down")
	hub.press("e")
	_check(hub.state == hub.SETTINGS, "menu: settings opens from the list")
	# ---- 5. settings persist and apply
	hub.press("a")
	hub.press("a")
	hub.press("a")              # volume 1.0 -> 0.7
	hub.press("s")
	hub.press("d")              # music off
	hub.press("s")
	hub.press("d")
	hub.press("d")              # sensitivity 1.0 -> 1.2
	hub.press("s")
	hub.press("e")              # fullscreen on (stored; the window is left alone under test)
	hub.press("esc")
	_check(hub.state == hub.MENU, "Esc in settings goes back to the menu")
	hub.press("esc")
	_check(is_equal_approx(HubSettings.volume, 0.7) and not HubSettings.music and is_equal_approx(HubSettings.sensitivity, 1.2) and HubSettings.fullscreen, "settings changed by keys",
		"volume=%.2f music=%s sensitivity=%.2f fullscreen=%s" % [HubSettings.volume, HubSettings.music, HubSettings.sensitivity, HubSettings.fullscreen])
	_check(FileAccess.file_exists(HubSettings.path), "settings file written", HubSettings.path)
	HubSettings.defaults()
	HubSettings.apply()
	var mi := AudioServer.get_bus_index(&"Music")
	_check(is_equal_approx(HubSettings.master_gain().volume_db, 0.0) and not AudioServer.is_bus_mute(mi), "defaults applied to the buses")
	HubSettings.load_file()
	HubSettings.apply()
	_check(is_equal_approx(HubSettings.volume, 0.7) and not HubSettings.music and is_equal_approx(HubSettings.sensitivity, 1.2) and HubSettings.fullscreen and HubSettings.level == 1, "settings read back from the file",
		"volume=%.2f music=%s sensitivity=%.2f fullscreen=%s level=%d" % [HubSettings.volume, HubSettings.music, HubSettings.sensitivity, HubSettings.fullscreen, HubSettings.level])
	_check(absf(HubSettings.master_gain().volume_db - linear_to_db(0.7)) < 0.01 and AudioServer.is_bus_mute(mi), "and applied: master gain %.1f dB, Music bus muted" % HubSettings.master_gain().volume_db)
	_check(AudioServer.get_bus_index(&"SFX") >= 0 and AudioServer.get_bus_index(&"Ambience") >= 0, "the duel's buses exist")
	# ---- 6. back from a fight
	Session.mode = "health"
	Session.level = 1
	Session.practice = false
	Session.last_result = {"mode": "health", "level": 1, "won": true, "detail": "41 health left"}
	hub.arrive()
	await hub.wait(0.4)
	here = _local()
	var stand: Vector3 = hub.court.stations["health"]["stand"]
	_check(here.distance_to(stand) < 0.3, "back from LAST STAND: he stands at its gate", str(here))
	_check(hub.active == "health" and String(hub.result.get("line", "")) == "LAST STAND  ·  ADEPT  ·  WON", "the result line", String(hub.result.get("line", "")))
	_check(String(hub.ui.panel.get("result", "")) == "LAST STAND  ·  ADEPT  ·  WON" and hub.ui.panel.get("won", false), "is on the gate's plate", str(hub.ui.panel.get("result", "")))
	_check(Session.last_result.is_empty(), "the result is shown once")
	Session.mode = "rounds"
	Session.level = 2
	Session.last_result = {"mode": "rounds", "level": 2, "won": false, "detail": ""}
	hub.arrive()
	await hub.wait(0.4)
	_check(hub.active == "rounds" and String(hub.result.get("line", "")) == "CUT BY CUT  ·  MASTER  ·  LOST", "back from a lost CUT BY CUT", String(hub.result.get("line", "")))
	await hub.walk_to(HubCourt.CROSS, 8.0, 2)
	await hub.wait(3.5)
	_check(hub.result.is_empty(), "the line goes when he walks away")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(HubSettings.path))
	print("hub test: %d failed" % _fails)
	hub.get_tree().quit(1 if _fails > 0 else 0)
