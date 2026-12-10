extends Node3D
## Composition shots of the town without the duel:
##   godot --path . res://tools/world/town_view.tscn -- --cam=x,y,z,yaw,pitch[,fov] --out=C:/out/env/x.png [--wait=1.5] [--fps]
## Several views in one run: --cam=...;... writes x_0.png, x_1.png. Yaw 0 looks toward -z, positive turns left.
## --fps prints the average frame rate over two seconds per view (run with --disable-vsync).

var _cams: Array = []
var _out := "C:/out/env/town.png"
var _wait := 1.5
var _fps := false
var _cam: Camera3D


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--cam="):
			for one in arg.trim_prefix("--cam=").split(";"):
				_cams.append(Array(one.split(",")).map(func(x: String) -> float: return float(x)))
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		if arg.begins_with("--wait="):
			_wait = float(arg.trim_prefix("--wait="))
		if arg == "--fps":
			_fps = true
	if _cams.is_empty():
		_cams.append([0.0, 2.2, 6.0, 0.0, -4.0])
	Meadow.dusk = true
	var t0 := Time.get_ticks_msec()
	add_child(Meadow.new())
	print("town built in %d ms" % (Time.get_ticks_msec() - t0))
	_cam = Camera3D.new()
	_cam.far = 4000.0
	add_child(_cam)
	_run()


func _run() -> void:
	for i in _cams.size():
		var c: Array = _cams[i]
		_cam.position = Vector3(c[0], c[1], c[2])
		_cam.rotation = Vector3(deg_to_rad(c[4]), deg_to_rad(c[3]), 0)
		_cam.fov = c[5] if c.size() > 5 else 46.0
		await get_tree().create_timer(_wait).timeout
		if _fps:
			var f0 := Engine.get_frames_drawn()
			var t0 := Time.get_ticks_usec()
			await get_tree().create_timer(2.0).timeout
			print("view %d fps=%.1f" % [i, (Engine.get_frames_drawn() - f0) * 1000000.0 / (Time.get_ticks_usec() - t0)])
		await RenderingServer.frame_post_draw
		var path := _out if _cams.size() == 1 else _out.replace(".png", "_%d.png" % i)
		get_viewport().get_texture().get_image().save_png(path)
		print("saved ", path)
	print("objects=%d prims=%d draws=%d vram=%.0fMB" % [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0])
	get_tree().quit()
