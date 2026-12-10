extends SceneTree
## Builds assets/characters/anim/hub_anims.res: the hub's locomotion clips, fitted to the sleek swordsman.
##   godot --headless --path . --script res://tools/hub/build_hub_anims.gd [-- --src=<fire_anims.res>]
## Source: the earlier project's animation library (Avatar_game/assets/characters/fire/fire_anims.res), of which
## ONLY these are taken: "walk" and "jog" (Quaternius Universal Animation Library, CC0: Walk, Jog_Fwd) and "idle"
## (that project's own keyed pose). The motion-capture clips in that library are CC BY and are left out. Clips there are in place, on Godot's humanoid bone names, and tuned on a figure with shorter legs:
##   1. the hips' travel needs no scaling (Godot's `Skeleton3D.motion_scale` does it for retargeted clips)
##   2. each clip is then raised or lowered so its lowest ankle stands at the rest ankle height (feet on the floor)
##   3. the ground speed each gait covers on THIS skeleton is measured from the planted foot and stored as meta "speed"
## Prints one line per clip.

const SRC := "C:/Users/galwi/Projects/Avatar_game/assets/characters/fire/fire_anims.res"
const OUT := "res://assets/characters/anim/hub_anims.res"
const MODEL := "res://assets/characters/anime/drifter.glb"
## our name: [source clip, a gait?]
const CLIPS := {"idle": ["idle", false], "walk": ["walk", true], "jog": ["jog", true]}
const N := 96

var _sk: Skeleton3D
var _ap: AnimationPlayer
var _feet: Array[int] = []
var _toes: Array[int] = []


func _initialize() -> void:
	var src_path := SRC
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--src="):
			src_path = arg.trim_prefix("--src=")
	var src: AnimationLibrary = ResourceLoader.load(src_path)
	if src == null:
		print("FAIL cannot load ", src_path)
		quit(1)
		return
	var model: Node3D = (load(MODEL) as PackedScene).instantiate()
	root.add_child(model)
	_sk = model.find_child("GeneralSkeleton", true, false)
	_feet = [_sk.find_bone("LeftFoot"), _sk.find_bone("RightFoot")]
	_toes = [_sk.find_bone("LeftToes"), _sk.find_bone("RightToes")]
	var ankle_rest := _sk.get_bone_global_rest(_feet[0]).origin.y
	var toe_rest := _sk.get_bone_global_rest(_toes[0]).origin.y
	_ap = AnimationPlayer.new()
	model.add_child(_ap)
	_ap.root_node = _ap.get_path_to(model)
	var lib := AnimationLibrary.new()
	for name: String in CLIPS:
		var a: Animation = src.get_animation(CLIPS[name][0]).duplicate(true)
		a.loop_mode = Animation.LOOP_LINEAR
		lib.add_animation(name, a)
	_ap.add_animation_library("", lib)
	# 1. the hips' travel: position tracks of a retargeted clip are stored per unit of hip height and Godot's
	#    player multiplies them by the skeleton's `motion_scale` (1.148 on this figure), so leg length is already
	#    accounted for. Whoever samples the track by hand (hub_player.gd does) must multiply by it too.
	var hips_track := func(a: Animation) -> int: return a.find_track(NodePath("%GeneralSkeleton:Hips"), Animation.TYPE_POSITION_3D)
	var ms := _sk.motion_scale
	print("motion scale %.4f" % ms)
	for name: String in CLIPS:
		var a := lib.get_animation(name)
		var tr: int = hips_track.call(a)
		# 2. lowest ankle on the floor line, and toes no deeper than a centimetre into it
		var low := 9.0
		var low_toe := 9.0
		for i in N:
			_pose(name, a.length * i / N)
			low = minf(low, minf(_g(_feet[0]).y, _g(_feet[1]).y))
			low_toe = minf(low_toe, minf(_g(_toes[0]).y, _g(_toes[1]).y))
		var lift := maxf(ankle_rest - low, toe_rest - 0.012 - low_toe)
		for key in a.track_get_key_count(tr):
			a.track_set_key_value(tr, key, (a.track_get_key_value(tr, key) as Vector3) + Vector3(0, lift / ms, 0))
		# 3. ground speed from the planted foot (model faces +z: a planted foot travels toward -z), per phase:
		#    "stance" holds, for N steps of the cycle, the speed the ground must pass under the planted foot there
		var speed := 0.0
		var spread := 0.0
		if CLIPS[name][1]:
			var dt := a.length / N
			var table := PackedFloat32Array()
			table.resize(N)
			var known: Array[float] = []
			for i in N:
				_pose(name, dt * (i - 0.5))
				var p0 := [_g(_feet[0]), _g(_feet[1]), _g(_toes[0]), _g(_toes[1])]
				_pose(name, dt * (i + 0.5))
				var p1 := [_g(_feet[0]), _g(_feet[1]), _g(_toes[0]), _g(_toes[1])]
				_pose(name, dt * i)
				var best := 0.03
				var v := -1.0
				for f in 2:
					var ha := _g(_feet[f]).y + lift - ankle_rest
					var ht := _g(_toes[f]).y + lift - toe_rest
					var j := f if ha < ht else f + 2          # the part of the foot that carries: heel side or toe
					if minf(ha, ht) < best:
						best = minf(ha, ht)
						v = -((p1[j] as Vector3).z - (p0[j] as Vector3).z) / dt
				table[i] = v
				if v > 0.0:
					known.append(v)
			known.sort()
			speed = known[known.size() / 2] if not known.is_empty() else 1.0
			for v in known:
				spread += absf(v - speed)
			spread /= maxf(known.size(), 1) * speed
			# flight (no foot down) and odd samples take the median; then smooth round the cycle
			for i in N:
				table[i] = clampf(table[i] if table[i] > 0.0 else speed, speed * 0.6, speed * 1.6)
			for pass_i in 3:
				var sm := table.duplicate()
				for i in N:
					sm[i] = (table[(i + N - 1) % N] + table[i] * 2.0 + table[(i + 1) % N]) * 0.25
				table = sm
			a.set_meta("speed", speed)
			a.set_meta("stance", table)
		print("%-7s len=%.3f  lift=%+.3f  lowest ankle %.3f (rest %.3f) toe %.3f (rest %.3f)  speed=%.2f m/s (source says %s)  stance spread=%.0f %%" % [
			name, a.length, lift, low + lift, ankle_rest, low_toe + lift, toe_rest, speed, str(src.get_animation(CLIPS[name][0]).get_meta("speed", "-")), spread * 100.0])
	_ap.remove_animation_library("")
	var err := ResourceSaver.save(lib, OUT)
	print("saved %s: %s" % [OUT, "ok" if err == OK else "error %d" % err])
	quit(0 if err == OK else 1)


func _pose(clip: String, t: float) -> void:
	_ap.play(clip)
	_ap.seek(t, true)
	_ap.pause()


## Forward kinematics from the local poses (the skeleton's own global poses only refresh on its deferred update).
func _g(bone: int) -> Vector3:
	var xf := Transform3D.IDENTITY
	var b := bone
	while b >= 0:
		xf = _sk.get_bone_pose(b) * xf
		b = _sk.get_bone_parent(b)
	return xf.origin
