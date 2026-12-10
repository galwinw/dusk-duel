extends Node
## Left on the root by the hub when a fight is started under `--hub-e2e[=<seconds>[,back]]`: it outlives the change
## of scene, says which scene is running a few seconds later and what Session holds, and saves a picture if a prefix
## was given. With `back` it then leaves the fight the way the duel does (a result in `Session.last_result`, then
## `Session.to_hub()`), and reports the hub it lands in. Quits when done; exit code 1 if a step failed.

var seconds := 6.0
var prefix := ""
var back := false
var _t := 0.0
var _step := 0
var _ok := true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(delta: float) -> void:
	_t += delta
	if _step == 0 and _t >= seconds:
		_step = 1
		var path := _scene()
		print("e2e: scene=%s mode=%s level=%d practice=%s from_hub=%s" % [path, Session.mode, Session.level, Session.practice, Session.from_hub])
		_say(path == Session.DUEL, "the duel is running")
		await _picture("_duel")
		if not back:
			get_tree().quit(0 if _ok else 1)
			return
		Session.last_result = {"mode": Session.mode, "level": Session.level, "won": true, "detail": "left by the end-to-end check"}
		Session.to_hub(get_tree())
		_t = 0.0
		_step = 2
	elif _step == 2 and _t >= 3.0:
		_step = 3
		var hub := get_tree().current_scene
		_say(_scene() == Session.HUB, "back in the hub")
		if hub != null and hub.get("result") != null:
			var line := String((hub.get("result") as Dictionary).get("line", ""))
			_say(line != "" and hub.get("active") == Session.mode and hub.get("state") == 1, "he stands at the station he used, no title card, the line reads '%s'" % line)
		await _picture("_back")
		get_tree().quit(0 if _ok else 1)


func _scene() -> String:
	var scene := get_tree().current_scene
	return scene.scene_file_path if scene != null else "(none)"


func _say(ok: bool, what: String) -> void:
	print("e2e: %s %s" % ["PASS" if ok else "FAIL", what])
	_ok = _ok and ok


func _picture(tail: String) -> void:
	if prefix == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(prefix + tail + ".png")
	print("saved ", prefix + tail + ".png")
