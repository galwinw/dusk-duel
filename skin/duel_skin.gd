class_name DuelSkin
extends Node3D
## A sword fighter's body. It is posed straight from the fight's state (a snapshot of DuelSim's
## fighter), not from an animation player: the same snapshot always gives the same pose, which is
## what lets the opponent be drawn a quarter second late.
##
## Each frame: pick the key poses for the state and blend them (duel_poses.gd), cross-fade from the
## last drawn pose when the state changes, then solve the legs and both arms by IK so the feet stay
## where they are planted and the hands stay on the hilt.

const Poses = preload("res://skin/duel_poses.gd")
const S = preload("res://duel_sim.gd")
const TORSO := ["Hips", "Spine", "Chest", "UpperChest", "Neck", "Head"]
const VECS := ["hips", "rf", "lf", "rt", "lt", "rk", "lk", "hilt", "re", "le"]
const GRIP_R := 0.075      # from the guard back along the handle to the middle of the right fist
const GRIP_L := 0.215
const HIDDEN := 0.09       # every wind-up is the same for this long
const STRIKE := 0.075      # the blade travels from the top of the wind-up to its target in this long

var rival := false
var sword: Katana
var blade_base := Vector3.ZERO     # world, after the last update
var blade_tip := Vector3.ZERO
var strike_w := 0.0                # 0..1: how far into a cut's lunge the body is
var stepped: Array[Vector3] = []   # world points where a foot came down this frame (for dust)
var clamp_total := 0
var clamp_log := {}
var _why := ""
var clamped := 0                   # limbs that could not reach their goal in the last solve (pose check)

var _model: Node3D
var _sk: Skeleton3D
var _face: MeshInstance3D
var _mats: Array[ShaderMaterial] = []
var _idx := {}
var _rest_local := {}
var _rest_global := {}
var _hips_rest := Vector3.ZERO
var _fist := {}                    # bone -> Quaternion: fingers closed round the hilt
var _poses := {}                   # name -> compiled pose
var _clip := ""
var _from := {}
var _fade := 1.0
var _fade_len := 0.08
var _out := {}
var _foot_w: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]   # world ankles: [right, left]
var _step_s: Array[float] = [-1.0, -1.0]
var _step_from: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _step_len := 0.12
var _idle_t := 0.0
var _feet_live := false
var _last_pos := Vector3.ZERO
var _vel := Vector3.ZERO
var _clock := 0.0
var _blink := 2.0
var _shout := 0.0
var _flash := 0.0
var _wash := Color(0, 0, 0, 0)
var _wash_goal := Color(0, 0, 0, 0)
var _jolt := 0.0


func _ready() -> void:
	# our two cel-shaded swordsmen (the earlier realistic figures were removed on 2026-12-09)
	var path := "res://assets/characters/anime/rival.glb" if rival else "res://assets/characters/anime/drifter.glb"
	_model = (load(path) as PackedScene).instantiate()
	add_child(_model)
	_sk = _model.find_child("GeneralSkeleton", true, false)
	_face = _model.find_child("Face", true, false)
	_mats = CharacterLook.dress(_model, "fire", false)
	for i in _sk.get_bone_count():
		var bone := _sk.get_bone_name(i)
		_idx[bone] = i
		_rest_local[bone] = _sk.get_bone_rest(i).basis.get_rotation_quaternion()
		_rest_global[bone] = _sk.get_bone_global_rest(i).basis.get_rotation_quaternion()
	_hips_rest = _sk.get_bone_rest(_idx["Hips"]).origin
	for side: String in ["Left", "Right"]:
		var sgn := -1.0 if side == "Left" else 1.0
		if not _idx.has(side + "IndexProximal"):
			continue          # a figure with mitten hands (no finger bones): the hand stays as sculpted
		for finger: String in ["Index", "Middle", "Ring", "Little"]:
			for joint: Array in [["Proximal", 72.0], ["Intermediate", 92.0], ["Distal", 60.0]]:
				_fist[side + finger + joint[0]] = _euler(side + finger + joint[0], Vector3(0, 0, sgn * float(joint[1])))
		_fist[side + "ThumbMetacarpal"] = _euler(side + "ThumbMetacarpal", Vector3(0, sgn * 28.0, sgn * 22.0))
		_fist[side + "ThumbProximal"] = _euler(side + "ThumbProximal", Vector3(0, sgn * 30.0, sgn * 18.0))
		_fist[side + "ThumbDistal"] = _euler(side + "ThumbDistal", Vector3(0, sgn * 38.0, 0))
	var all := Poses.all()
	for pose_name: String in all:
		_poses[pose_name] = _compile(all[pose_name])
	var accent := Color(0.42, 0.44, 0.55) if rival else Color(0.40, 0.03, 0.025)
	sword = Katana.make(accent)
	add_child(sword)
	var hip := BoneAttachment3D.new()
	_sk.add_child(hip)
	hip.bone_name = "Hips"
	var saya := Katana.scabbard(accent)
	hip.add_child(saya)
	saya.visible = Meadow.anime or not Meadow.dusk      # the adopted figures carry their own sculpted scabbards
	# Worn at the left hip, mouth forward and up, the far end behind.
	var saya_dir := Vector3(0.18, 0.30, 0.93).normalized()
	var saya_x := Vector3.UP.cross(saya_dir).normalized()
	saya.transform = Transform3D(Basis(saya_x, saya_dir.cross(saya_x), saya_dir), Vector3(0.235 if Meadow.anime else 0.17, 0.02, 0.10)) * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	_build_springs()
	_out = _poses["guard"]
	snap()


# ---------------------------------------------------------------- poses

func _euler(bone: String, e: Vector3) -> Quaternion:
	var g: Quaternion = _rest_global[bone]
	var r := Quaternion.from_euler(Vector3(deg_to_rad(e.x), deg_to_rad(e.y), deg_to_rad(e.z)))
	return ((_rest_local[bone] as Quaternion) * (g.inverse() * r * g)).normalized()


func _compile(p: Dictionary) -> Dictionary:
	var q := {}
	for bone: String in TORSO:
		q[bone] = _euler(bone, p.get(bone, Vector3.ZERO))
	var blade: Vector3 = (p["@blade"] as Vector3).normalized()
	var edge: Vector3 = p.get("@edge", Vector3.DOWN)
	edge = edge - blade * edge.dot(blade)
	if edge.length() < 0.05:
		edge = Vector3(0, 0, 1) - blade * blade.z
	return {
		"q": q, "hips": p.get("@hips", Vector3.ZERO),
		"rf": p["@rfoot"], "lf": p["@lfoot"], "rt": p.get("@rtoe", Poses.RTOE), "lt": p.get("@ltoe", Poses.LTOE),
		"rk": p.get("@rknee", Vector3(-0.1, 0, 1)), "lk": p.get("@lknee", Vector3(0.5, 0, 0.8)),
		"hilt": p["@hilt"], "blade": blade, "edge": edge.normalized(),
		"re": p.get("@relbow", Vector3(-0.55, -0.8, -0.2)), "le": p.get("@lelbow", Vector3(0.55, -0.8, -0.2)),
		"lw": 0.0 if p.has("@lhand") else 1.0, "lh": p.get("@lhand", Vector3.ZERO),
		"lp": p.get("@lpalm", Vector3.DOWN), "lg": p.get("@lfingers", Vector3(0, 0, 1)),
	}


static func mix(a: Dictionary, b: Dictionary, w: float) -> Dictionary:
	if w <= 0.0:
		return a
	if w >= 1.0:
		return b
	var c := {}
	var q := {}
	var aq: Dictionary = a["q"]
	var bq: Dictionary = b["q"]
	for bone: String in aq:
		q[bone] = (aq[bone] as Quaternion).slerp(bq[bone], w)
	c["q"] = q
	for key: String in VECS:
		c[key] = (a[key] as Vector3).lerp(b[key], w)
	c["blade"] = _dir_mix(a["blade"], b["blade"], w)
	c["edge"] = _dir_mix(a["edge"], b["edge"], w)
	var alw: float = a["lw"]
	var blw: float = b["lw"]
	c["lw"] = lerpf(alw, blw, w)
	var free: Dictionary = b if alw > 0.99 else (a if blw > 0.99 else {})
	if free.is_empty():
		c["lh"] = (a["lh"] as Vector3).lerp(b["lh"], w)
		c["lp"] = _dir_mix(a["lp"], b["lp"], w)
		c["lg"] = _dir_mix(a["lg"], b["lg"], w)
	else:
		c["lh"] = free["lh"]
		c["lp"] = free["lp"]
		c["lg"] = free["lg"]
	return c


static func _dir_mix(a: Vector3, b: Vector3, w: float) -> Vector3:
	a = a.normalized()
	b = b.normalized()
	if a.dot(b) < -0.98:
		return (a.lerp(b, w) + Vector3(0.01, 0.02, 0.0)).normalized()
	return a.slerp(b, w)


static func _ease(w: float, kind: String) -> float:
	w = clampf(w, 0.0, 1.0)
	match kind:
		"in": return w * w
		"out": return 1.0 - (1.0 - w) * (1.0 - w)
		"io": return w * w * (3.0 - 2.0 * w)
	return w


## keys: [[time, pose name, ease into this key], ...]
func _keys(keys: Array, t: float) -> Dictionary:
	if t <= float(keys[0][0]):
		return _poses[keys[0][1]]
	for i in range(1, keys.size()):
		var t1: float = keys[i][0]
		if t < t1:
			var t0: float = keys[i - 1][0]
			var w := _ease((t - t0) / maxf(t1 - t0, 0.0001), keys[i][2] if (keys[i] as Array).size() > 2 else "io")
			return mix(_poses[keys[i - 1][1]], _poses[keys[i][1]], w)
	return _poses[keys[-1][1]]


## The pose a fight state asks for: [clip id, pose, seconds to fade into it when the clip changes].
func _target(s: Dictionary) -> Array:
	var st: int = s["st"]
	var t: float = s["t"]
	var tag: String = s.get("tag", "")
	strike_w = 0.0
	if tag == "kneel":
		return ["kneel", _poses["kneel"], 0.45]
	if tag == "win":
		return ["win", _poses["win"], 0.5]
	match st:
		S.WINDUP:
			var cut: int = s["cut"]
			var names: Array = Poses.CUTS[cut]
			var total: float = maxf(float(s["total"]), HIDDEN + STRIKE + 0.02)
			var start := total - STRIKE
			if bool(s.get("hold", false)):
				t = minf(t, start)        # a held cut stays at the top of its wind-up
			var keys := [[0.0, "guard"], [HIDDEN, "coil", "out"], [start, names[0], "out"]]
			if names[1] != "":
				keys.append([start + STRIKE * 0.5, names[1], "in"])
				keys.append([total, names[2], "lin"])
			else:
				keys.append([total, names[2], "in"])
			strike_w = _ease((t - start) / STRIKE, "in")
			return ["w%d" % cut, _keys(keys, t), 0.07]
		S.RECOVER:
			var cut: int = s["cut"]
			var names: Array = Poses.CUTS[cut]
			var dur: float = maxf(float(s["dur"]), 0.05)
			match tag:
				"hit", "whiff":
					strike_w = 1.0 - _ease((t - dur * 0.45) / (dur * 0.55), "io")
					return ["r%d" % cut, _keys([[0.0, names[2]], [0.06, names[3], "out"], [maxf(0.10, dur - 0.20), names[3]], [dur, "guard", "io"]], t), 0.03]
				"blocked", "clash":
					strike_w = 1.0 - _ease(t / dur, "io")
					return ["b%d" % cut, _keys([[0.0, names[2]], [0.07, names[4], "out"], [dur, "guard", "io"]], t), 0.03]
				"parried":
					strike_w = 1.0 - _ease(t / dur, "out")
					return ["p%d" % cut, _keys([[0.0, names[2]], [0.09, "parried", "out"], [maxf(0.12, dur - 0.12), "parried"], [dur, "guard", "io"]], t), 0.03]
			return ["guard", _poses["guard"], 0.10]
		S.PARRY:
			return ["parry", _keys([[0.0, "parry_ready"], [0.045, "parry", "out"], [0.20, "parry"], [0.40, "guard", "io"]], t), 0.03]
		S.EVADE:
			var kind: int = s.get("evade", S.EV_LEFT)
			var pose_name: String = "ev_back" if kind == S.EV_BACK else ("ev_right" if kind == S.EV_RIGHT else "ev_left")
			return [pose_name, _poses[pose_name], 0.07]
		S.STUN:
			var dur: float = maxf(float(s["dur"]), 0.1)
			if tag == "guard_break":
				return ["broken", _keys([[0.0, "block_hit"], [0.10, "broken", "out"], [dur * 0.55, "stun_b", "io"], [dur, "guard", "io"]], t), 0.04]
			return ["stun", _keys([[0.0, "stun_a"], [0.22, "stun_a"], [dur * 0.7, "stun_b", "io"], [dur, "guard", "io"]], t), 0.05]
	if bool(s["blocking"]):
		if _jolt > 0.0:
			return ["block", mix(_poses["block"], _poses["block_hit"], _jolt), 0.06]
		return ["block", _poses["block"], 0.07]
	return ["guard", _poses["guard"], 0.13]


# ---------------------------------------------------------------- driving

## Pose the body for a fight snapshot. `dt` is fight time (it runs slow while time is borrowed).
func drive(s: Dictionary, dt: float) -> void:
	_clock += dt
	stepped.clear()
	_jolt = move_toward(_jolt, 0.0, dt * 7.0)
	var target := _target(s)
	if target[0] != _clip:
		_clip = target[0]
		_from = _out
		_fade = 0.0
		_fade_len = target[2]
	_fade = minf(1.0, _fade + dt / maxf(_fade_len, 0.001))
	var c: Dictionary = mix(_from, target[1], _ease(_fade, "out")) if _fade < 1.0 else target[1]
	c = c.duplicate()
	var st: int = s["st"]
	# Breathing and a living guard: nothing is ever perfectly still.
	var breath := sin(_clock * 2.4)
	c["hips"] = (c["hips"] as Vector3) + Vector3(0, breath * 0.006, 0)
	c["hilt"] = (c["hilt"] as Vector3) + Vector3(sin(_clock * 1.7) * 0.004, breath * 0.008, 0)
	# Feet: planted in the world while walking and circling; carried by the pose in everything else.
	_vel = (global_position - _last_pos) / maxf(dt, 0.0001) if dt > 0.0 else Vector3.ZERO
	_last_pos = global_position
	var walking: bool = st == S.IDLE and not String(s.get("tag", "")) in ["kneel", "win"]
	if walking and _feet_live:
		_walk(c, dt)
	else:
		var settle := 1.0 if not _feet_live else clampf(dt * 22.0, 0.0, 1.0)
		for i in 2:
			var home: Vector3 = global_transform * (c["rf" if i == 0 else "lf"] as Vector3)
			_foot_w[i] = _foot_w[i].lerp(home, settle) if st != S.EVADE else home
			_step_s[i] = -1.0
		_feet_live = true
		c["rf"] = global_transform.affine_inverse() * _foot_w[0]
		c["lf"] = global_transform.affine_inverse() * _foot_w[1]
	_out = c
	_apply(c)
	_face_update(dt, st)


## Free-sword mode: the sword is wherever the player holds it; the body follows it.
## o: hilt, blade, edge (model space), side (-1..1, sword to my right = +), high (-1..1), extend (0..1),
##    air (bool), glide (bool: dashing), braced (bool), hurt (bool)
func drive_free(o: Dictionary, dt: float) -> void:
	_clock += dt
	stepped.clear()
	var side: float = o["side"]
	var high: float = o["high"]
	var extend: float = o["extend"]
	var air: bool = o["air"]
	var glide: bool = o["glide"]
	# upright: the knees are soft, not sat into (a deep wide crouch is the cartoon tell)
	var drop := 0.035 + (0.04 if bool(o["braced"]) else 0.0) + extend * 0.045
	var pose: Dictionary
	if air:
		pose = Poses.body(Vector3(0, -0.02, 0.0), 14 - side * 14, -4 + extend * 14, -side * 26,
			Vector3(-0.13, 0.34, 0.20), Vector3(0.15, 0.22, -0.16), Poses.RTOE, Poses.LTOE)
	elif glide:
		pose = Poses.body(Vector3(0, -0.26, 0.04), 16, 14, -side * 22, Vector3(-0.12, 0.13, 0.44), Vector3(0.16, 0.15, -0.30))
	else:
		# the trunk stays tall and turns as one piece: a little from the hips, a little more through the chest
		pose = Poses.body(Vector3(0, -drop, 0.01 + extend * 0.10), 6 - side * 6, 2 + extend * 6 - high * 3, -3 - side * 15,
			Vector3(Poses.RF.x, Poses.RF.y, Poses.RF.z + extend * 0.20), Poses.LF)
	if bool(o["hurt"]):
		pose["Hips"] = (pose["Hips"] as Vector3) + Vector3(-14, 0, 0)
		pose["Head"] = (pose["Head"] as Vector3) + Vector3(-12, 0, 8)
	var up := clampf(high, 0.0, 1.0)
	var c := _compile(Poses.sword(pose, o["hilt"], o["blade"], {"@edge": o["edge"],
		"@relbow": Vector3(-0.55, -0.8, -0.2).lerp(Vector3(-0.9, 0.1, 0.3), up), "@lelbow": Vector3(0.55, -0.8, -0.2).lerp(Vector3(0.9, 0.1, 0.3), up)}))
	_vel = (global_position - _last_pos) / maxf(dt, 0.0001) if dt > 0.0 else Vector3.ZERO
	_last_pos = global_position
	if not air and not glide and _feet_live:
		_walk(c, dt)
	else:
		var settle := 1.0 if not _feet_live else clampf(dt * 20.0, 0.0, 1.0)
		for i in 2:
			var home: Vector3 = global_transform * (c["rf" if i == 0 else "lf"] as Vector3)
			_foot_w[i] = _foot_w[i].lerp(home, settle) if not glide else home
			_step_s[i] = -1.0
		_feet_live = true
		c["rf"] = global_transform.affine_inverse() * _foot_w[0]
		c["lf"] = global_transform.affine_inverse() * _foot_w[1]
	_out = c
	_apply(c)
	_face_update(dt, S.STUN if bool(o["hurt"]) else S.IDLE)


## Forget where the feet were (after a restart or a jump in position).
func snap() -> void:
	_feet_live = false
	_last_pos = global_position
	_clip = ""
	_fade = 1.0


func _walk(c: Dictionary, dt: float) -> void:
	var inv := global_transform.affine_inverse()
	var speed := Vector3(_vel.x, 0, _vel.z).length()
	_idle_t = 0.0 if speed > 0.4 else _idle_t + dt
	var errs: Array[float] = [0.0, 0.0]
	var homes: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	for i in 2:
		homes[i] = global_transform * (c["rf" if i == 0 else "lf"] as Vector3)
		errs[i] = Vector2(homes[i].x - _foot_w[i].x, homes[i].z - _foot_w[i].z).length()
	var limit := 0.05 if _idle_t > 0.25 else lerpf(0.13, 0.26, clampf(speed / 4.5, 0.0, 1.0))
	for i in 2:
		var other := 1 - i
		if _step_s[i] < 0.0:
			var free := _step_s[other] < 0.0 or _step_s[other] > 0.55
			if errs[i] > limit and (free and errs[i] >= errs[other] or errs[i] > 0.5):
				_step_s[i] = 0.0
				_step_from[i] = _foot_w[i]
				_step_len = lerpf(0.15, 0.10, clampf(speed / 4.5, 0.0, 1.0))
		if _step_s[i] >= 0.0:
			_step_s[i] += dt / _step_len
			var k := minf(_step_s[i], 1.0)
			# Land ahead of the body, so the foot is under it for the time it stays down.
			var lead := Vector3(_vel.x, 0, _vel.z).limit_length(4.5) * 0.055
			var to := homes[i] + lead
			_foot_w[i] = _step_from[i].lerp(to, _ease(k, "io")) + Vector3(0, sin(k * PI) * (0.05 + speed * 0.012), 0)
			if _step_s[i] >= 1.0:
				_step_s[i] = -1.0
				_foot_w[i].y = homes[i].y
				stepped.append(_foot_w[i])
		else:
			_foot_w[i].y = homes[i].y
	c["rf"] = inv * _foot_w[0]
	c["lf"] = inv * _foot_w[1]
	# The pelvis rides between the feet and dips as they spread.
	var mid := ((c["rf"] as Vector3) + (c["lf"] as Vector3)) * 0.5
	var want_mid := (((_poses["guard"] as Dictionary)["rf"] as Vector3) + ((_poses["guard"] as Dictionary)["lf"] as Vector3)) * 0.5
	var drift := Vector3(mid.x - want_mid.x, 0, mid.z - want_mid.z)
	c["hips"] = (c["hips"] as Vector3) + drift * 0.35 - Vector3(0, minf(drift.length() * 0.25, 0.06), 0)
	# Lean into the travel.
	var lv := inv.basis * _vel
	var q: Dictionary = (c["q"] as Dictionary).duplicate()
	q["Spine"] = (q["Spine"] as Quaternion) * Quaternion.from_euler(Vector3(clampf(lv.z, -4.5, 4.5) * 0.018, 0, clampf(lv.x, -4.5, 4.5) * -0.02))
	c["q"] = q


## A blocked cut lands on this fighter's guard.
func jolt() -> void:
	_jolt = 1.0


func flash(amount := 1.0) -> void:
	_flash = amount


func shout() -> void:
	_shout = 1.0


## Pull a colour over the whole body (borrowing: gold; blind: dark). Alpha 0 clears it.
func wash(color: Color) -> void:
	_wash_goal = color


## Viewer / ghost: put the body in one named pose, or part-way through a cut.
func show_pose(pose_name: String) -> void:
	var c: Dictionary = (_poses[pose_name] as Dictionary).duplicate()
	_out = c
	_apply(c)


func show_state(s: Dictionary) -> void:
	var c: Dictionary = (_target(s)[1] as Dictionary).duplicate()
	_out = c
	_apply(c)


## The sword of a cut at the end of its wind-up, without moving this body: [guard point, tip] in world space.
func blade_of(cut: int, k: float) -> Array:
	var names: Array = Poses.CUTS[cut]
	var keys := [[0.0, names[0]], [1.0, names[2], "lin"]]
	if names[1] != "":
		keys = [[0.0, names[0]], [0.5, names[1], "lin"], [1.0, names[2], "lin"]]
	var c := _keys(keys, k)
	var xf := _sword_xf(c)
	return [global_transform * xf.origin, global_transform * (xf * Katana.spine_at(1.0)), global_transform.basis * xf.basis]


func pose_names() -> Array:
	return _poses.keys()


# ---------------------------------------------------------------- solving

func _xf(bone: String, local: Dictionary) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var b: int = _idx[bone]
	while b >= 0:
		var bone_name := _sk.get_bone_name(b)
		var rest := _sk.get_bone_rest(b)
		xf = Transform3D(Basis(local[bone_name] as Quaternion) if local.has(bone_name) else rest.basis.orthonormalized(),
			local["@hips"] if bone_name == "Hips" else rest.origin) * xf
		b = _sk.get_bone_parent(b)
	return xf


func _parent(bone: String) -> String:
	return _sk.get_bone_name(_sk.get_bone_parent(_idx[bone]))


func _point(bone: String, child: String, at: Vector3, local: Dictionary) -> void:
	var g := _xf(bone, local)
	var cur := (_xf(child, local).origin - g.origin).normalized()
	var want := (at - g.origin).normalized()
	if cur.dot(want) < -0.999:
		return
	var new_basis := Basis(Quaternion(cur, want)) * g.basis.orthonormalized()
	var parent := _xf(_parent(bone), local)
	local[bone] = (parent.basis.orthonormalized().inverse() * new_basis).get_rotation_quaternion()


func _ik(upper: String, lower: String, end: String, target: Vector3, pole: Vector3, local: Dictionary) -> void:
	var l1 := _sk.get_bone_rest(_idx[lower]).origin.length()
	var l2 := _sk.get_bone_rest(_idx[end]).origin.length()
	var gu := _xf(upper, local)
	var to := target - gu.origin
	if to.length() > (l1 + l2) * 1.02:
		clamped += 1
		_why = ":" + end
	var d := clampf(to.length(), absf(l1 - l2) + 0.01, (l1 + l2) * 0.995)
	var n := to.normalized()
	var cos_a := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var pp := pole - n * pole.dot(n)
	pp = pp.normalized() if pp.length() > 0.001 else Vector3(0, -1, 0)
	var mid := gu.origin + n * (l1 * cos_a) + pp * (l1 * sqrt(1.0 - cos_a * cos_a))
	_point(upper, lower, mid, local)
	_point(lower, end, gu.origin + n * d, local)


func _orient(bone: String, want: Basis, local: Dictionary) -> void:
	var parent := _xf(_parent(bone), local)
	local[bone] = (parent.basis.orthonormalized().inverse() * want.orthonormalized()).get_rotation_quaternion()


func _leg(side: String, ankle: Vector3, knee: Vector3, toe: Vector3, local: Dictionary) -> void:
	_ik(side + "UpperLeg", side + "LowerLeg", side + "Foot", ankle, knee, local)
	var up := Vector3.UP
	if toe.y < -0.3:     # kneeling: the foot stands on its toes
		up = Vector3(0, 0.6, -0.8)
	toe = (toe - up * toe.dot(up)).normalized()
	var rest_g := Basis(_rest_global[side + "Foot"] as Quaternion)
	var want := Basis(toe.cross(up), up, toe).orthonormalized() * Basis(Vector3(0, 0, 1).cross(Vector3.UP), Vector3.UP, Vector3(0, 0, 1)).inverse() * rest_g
	_orient(side + "Foot", want, local)


## How a hand closed round the handle sits: [wrist position, hand basis].
func _grip(side: String, at: Vector3, blade: Vector3, local: Dictionary) -> Array:
	var right := side == "Right"
	var shoulder := _xf(side + "UpperArm", local).origin
	var reach := (at - shoulder).normalized()
	var across := reach - blade * reach.dot(blade)
	if across.length() < 0.15:
		across = Vector3.DOWN - blade * Vector3.DOWN.dot(blade)
	across = across.normalized()
	# Fingers mostly square to the handle, turned part-way along the forearm so the wrist is not broken.
	var fingers := (across * 0.62 + reach * 0.38).normalized()
	var palm := (blade.cross(fingers) if right else fingers.cross(blade)).normalized()
	fingers = (fingers - palm * fingers.dot(palm)).normalized()
	var f0 := Vector3(-1.0 if right else 1.0, 0, 0)
	var p0 := Vector3(0, -1, 0)
	var basis := Basis(fingers, palm, fingers.cross(palm)) * Basis(f0, p0, f0.cross(p0)).inverse() * Basis(_rest_global[side + "Hand"] as Quaternion)
	return [at - fingers * 0.070 - palm * 0.026, basis]


func _sword_xf(c: Dictionary) -> Transform3D:
	var blade: Vector3 = (c["blade"] as Vector3).normalized()
	var edge: Vector3 = c["edge"]
	edge = edge - blade * edge.dot(blade)
	edge = edge.normalized() if edge.length() > 0.01 else Vector3.DOWN
	var y := -edge
	return Transform3D(Basis(y.cross(blade), y, blade), c["hilt"])


func _apply(c: Dictionary) -> void:
	clamped = 0
	var local := _fist.duplicate()
	var q: Dictionary = c["q"]
	for bone: String in q:
		local[bone] = q[bone]
	local["@hips"] = _hips_rest + (c["hips"] as Vector3)
	_leg("Right", c["rf"], c["rk"], c["rt"], local)
	_leg("Left", c["lf"], c["lk"], c["lt"], local)
	var blade: Vector3 = (c["blade"] as Vector3).normalized()
	var hilt: Vector3 = c["hilt"]
	var rg := _grip("Right", hilt - blade * GRIP_R, blade, local)
	_ik("RightUpperArm", "RightLowerArm", "RightHand", rg[0], c["re"], local)
	_orient("RightHand", rg[1], local)
	var lg := _grip("Left", hilt - blade * GRIP_L, blade, local)
	var lw: float = c["lw"]
	var wrist: Vector3 = lg[0]
	var hand: Basis = lg[1]
	if lw < 0.999:
		var palm: Vector3 = (c["lp"] as Vector3).normalized()
		var fingers: Vector3 = c["lg"]
		fingers = (fingers - palm * fingers.dot(palm)).normalized()
		var f0 := Vector3(1, 0, 0)
		var p0 := Vector3(0, -1, 0)
		var free := Basis(fingers, palm, fingers.cross(palm)) * Basis(f0, p0, f0.cross(p0)).inverse() * Basis(_rest_global["LeftHand"] as Quaternion)
		wrist = (c["lh"] as Vector3).lerp(wrist, lw)
		hand = Basis(free.get_rotation_quaternion().slerp(hand.get_rotation_quaternion(), lw))
	if lw < 0.5:      # off the sword: an open hand
		for bone: String in _fist:
			if bone.begins_with("Left"):
				local[bone] = _rest_local[bone]
	_ik("LeftUpperArm", "LeftLowerArm", "LeftHand", wrist, c["le"], local)
	_orient("LeftHand", hand, local)
	for bone: String in local:
		if bone == "@hips":
			_sk.set_bone_pose_position(_idx["Hips"], local["@hips"])
		else:
			_sk.set_bone_pose_rotation(_idx[bone], local[bone])
	clamp_total += clamped
	if clamped > 0:
		clamp_log[_clip + _why] = int(clamp_log.get(_clip + _why, 0)) + 1
	var xf := _sword_xf(c)
	sword.transform = xf
	blade_base = global_transform * xf.origin
	blade_tip = global_transform * (xf * Katana.spine_at(1.0))


# ---------------------------------------------------------------- face, cloth, colour

func _face_update(dt: float, st: int) -> void:
	_flash = move_toward(_flash, 0.0, dt * 6.0)
	_wash = _wash.lerp(_wash_goal, clampf(dt * 12.0, 0.0, 1.0))
	for m in _mats:
		m.set_shader_parameter("flash", Color(1, 0.95, 0.9) * _flash)
		m.set_shader_parameter("wash", _wash)
	if _face == null or _face.mesh.get_blend_shape_count() == 0:
		return
	_blink -= dt
	if _blink < -0.12:
		_blink = randf_range(1.8, 4.5)
	var hurt := st == S.STUN
	# a level, half-lidded gaze: calm, not a scowl
	_shape("EYE_Close", 1.0 if (_blink < 0.0 or hurt) else 0.26)
	_shout = move_toward(_shout, 0.0, dt * 2.2)
	_shape("BRW_Angry", 0.0 if hurt else 0.38)
	_shape("EYE_Angry", 0.0 if hurt else 0.30)
	_shape("BRW_Sorrow", 1.0 if hurt else 0.0)
	_shape("MTH_A", clampf(maxf(_shout * 1.3, 0.6 if hurt else 0.0), 0.0, 0.8))


func _shape(shape_name: String, value: float) -> void:
	var i := _face.find_blend_shape_by_name(shape_name)
	if i >= 0:
		_face.set_blend_shape_value(i, value)


func _build_springs() -> void:
	var chains := [["HairTail", 5, 2.2, 0.35, 1.2], ["BandL", 3, 0.9, 0.3, 1.6], ["BandR", 3, 0.9, 0.3, 1.6],
		["SashA", 4, 0.8, 0.35, 2.4], ["SashB", 3, 0.8, 0.35, 2.4]]
	for col: String in ["A", "B", "C", "D", "E", "F", "G", "H", "I", "J", "K", "L", "M"]:
		chains.append(["Cloak" + col, 5, 0.55, 0.50, 2.3])        # the coat's skirt: thirteen strands round the hips
	var present := []
	for c: Array in chains:
		if _sk.find_bone("%s1" % c[0]) >= 0:
			present.append(c)
	if present.is_empty():
		return
	var sim := SpringBoneSimulator3D.new()
	_sk.add_child(sim)
	sim.setting_count = present.size()
	for i in present.size():
		var c: Array = present[i]
		sim.set_root_bone_name(i, "%s1" % c[0])
		sim.set_end_bone_name(i, "%s%d" % [c[0], c[1]])
		sim.set_extend_end_bone(i, true)
		sim.set_end_bone_length(i, 0.09)
		sim.set_stiffness(i, c[2])
		sim.set_drag(i, c[3])
		sim.set_gravity(i, c[4])
		sim.set_radius(i, 0.045 if (c[0] as String).begins_with("Cloak") else 0.02)
	# the body the cloak hangs against: back, hips and thighs, so a lunge does not push through it
	for shape: Array in [["Chest", 0.150, 0.34, Vector3(0, 0.02, 0)], ["Spine", 0.150, 0.30, Vector3(0, 0.0, 0)],
			["Hips", 0.165, 0.34, Vector3(0, -0.04, 0)], ["LeftUpperLeg", 0.105, 0.50, Vector3(0, 0.20, 0)],
			["RightUpperLeg", 0.105, 0.50, Vector3(0, 0.20, 0)]]:
		if _sk.find_bone(shape[0]) < 0:
			continue
		var cap := SpringBoneCollisionCapsule3D.new()
		sim.add_child(cap)
		cap.bone_name = shape[0]
		cap.radius = shape[1]
		cap.height = shape[2]
		cap.position_offset = shape[3]
	if Meadow.anime and _sk.find_bone("Hips") >= 0:
		# the scabbard at the left hip: the coat lies over it instead of letting it through
		var sc := SpringBoneCollisionCapsule3D.new()
		sim.add_child(sc)
		sc.bone_name = "Hips"
		sc.radius = 0.05
		sc.height = 0.86
		var axis := Vector3(0.18, 0.30, 0.93).normalized()
		sc.position_offset = Vector3(0.235, 0.02, 0.10) - axis * 0.33
		sc.rotation_offset = Quaternion(Vector3.UP, axis)
