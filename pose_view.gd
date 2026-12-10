extends Node3D
## Contact sheets of the sword fighter's poses, for checking them without playing.
##   godot --path . res://pose_view.tscn -- --poses=guard,coil,block --angles=20,110,200 --out=C:/x.png
##   godot --path . res://pose_view.tscn -- --cut=1 --steps=8 --angles=20,110 --out=C:/x.png   (a whole cut, wind-up to recovery)
## One row per angle (degrees round the fighter; 0 = seen from in front), one column per pose.

const S = preload("res://duel_sim.gd")
const CELL := Vector2i(400, 520)

var _skin: DuelSkin
var _cam: Camera3D


func _ready() -> void:
	var poses: Array = []
	var angles: Array = [20.0, 110.0, 200.0]
	var out := "pose_view.png"
	var cut := -1
	var steps := 8
	var rival := false
	var settle := 2
	var turn := 0.0
	var meadow := false
	var dist := 4.2
	var aim := Vector3(0, 1.0, 0.25)
	var cell := CELL
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--poses="):
			poses = Array(a.trim_prefix("--poses=").split(","))
		if a.begins_with("--angles="):
			angles = Array(a.trim_prefix("--angles=").split(",")).map(func(x: String) -> float: return float(x))
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		if a.begins_with("--cut="):
			cut = int(a.trim_prefix("--cut="))
		if a.begins_with("--steps="):
			steps = int(a.trim_prefix("--steps="))
		if a.begins_with("--settle="):
			settle = int(a.trim_prefix("--settle="))
		if a.begins_with("--dist="):
			dist = float(a.trim_prefix("--dist="))
		if a.begins_with("--aim="):
			var v := a.trim_prefix("--aim=").split(",")
			aim = Vector3(float(v[0]), float(v[1]), float(v[2]))
		if a.begins_with("--cell="):
			var v := a.trim_prefix("--cell=").split(",")
			cell = Vector2i(int(v[0]), int(v[1]))
		if a.begins_with("--turn="):
			turn = float(a.trim_prefix("--turn="))
		if a == "--meadow":
			meadow = true
		if a == "--anime":
			Meadow.anime = true
		if a == "--rival":
			rival = true
	get_window().size = cell
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.42, 0.45, 0.55)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.56, 0.86)
	env.ambient_light_energy = 0.85
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 150, 0)
	sun.light_energy = 0.62
	add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(6, 6)
	floor_mesh.mesh = plane
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.33, 0.36, 0.44)
	floor_mesh.material_override = fm
	add_child(floor_mesh)
	if meadow:
		we.queue_free()
		sun.queue_free()
		floor_mesh.queue_free()
		var world := Meadow.new()
		add_child(world)
		world.set_fighters(Vector3.ZERO, Vector3(0, 0, 40))
	_skin = DuelSkin.new()
	_skin.rival = rival
	add_child(_skin)
	_skin.rotation_degrees.y = turn
	_cam = Camera3D.new()
	_cam.fov = 40.0
	add_child(_cam)
	var states: Array = []
	if cut >= 0:
		var total: float = [0.20, 0.26, 0.42][cut]
		for i in steps:
			var t := total * float(i) / (steps - 1)
			states.append({"st": S.WINDUP, "cut": cut, "t": t, "total": total, "dur": 0.0, "blocking": false})
		for t: float in [0.03, 0.08, 0.2, 0.34]:
			states.append({"st": S.RECOVER, "cut": cut, "t": t, "total": total, "dur": 0.45, "blocking": false, "tag": "hit"})
	else:
		if poses.is_empty():
			poses = _skin.pose_names()
		states = poses
	var sheet := Image.create(cell.x * states.size(), cell.y * angles.size(), false, Image.FORMAT_RGBA8)
	for col in states.size():
		if states[col] is Dictionary:
			_skin.show_state(states[col])
		else:
			_skin.show_pose(states[col])
		if _skin.clamped > 0:
			print("pose %s: %d limb(s) out of reach" % [str(states[col]) if states[col] is String else "state %d" % col, _skin.clamped])
		for row in angles.size():
			var ang := deg_to_rad(float(angles[row]) + turn)
			_cam.position = aim + Vector3(sin(ang) * dist, 0.5 * dist / 4.2, cos(ang) * dist)
			_cam.position = _skin.global_transform * (aim + Vector3(sin(ang - deg_to_rad(turn)) * dist, 0.5 * dist / 4.2, cos(ang - deg_to_rad(turn)) * dist))
			_cam.look_at(_skin.global_transform * aim)
			for f in (settle if row == 0 else 2):
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			img.convert(Image.FORMAT_RGBA8)
			if img.get_size() != cell:
				img.resize(cell.x, cell.y)
			sheet.blit_rect(img, Rect2i(Vector2i.ZERO, cell), Vector2i(col * cell.x, row * cell.y))
	sheet.save_png(out)
	print("saved ", out)
	get_tree().quit()
