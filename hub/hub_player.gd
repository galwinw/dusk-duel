class_name HubPlayer
extends CharacterBody3D
## The swordsman you walk about the hub with: the player's figure from the duel (drifter.glb, cel-shaded by
## CharacterLook the way skin/duel_skin.gd does it), sword sheathed at the left hip, coat on spring bones.
##
## The hub tells it where to go (`wish`, a flat world direction of length 0..1, and `gear`); it accelerates,
## turns toward its travel, leans into speed changes, and plays its own locomotion:
##   clips      assets/characters/anim/hub_anims.res (tools/hub/build_hub_anims.gd): idle, walk, jog
##   mixing     done here, bone by bone (no AnimationTree): weights from the real ground speed, one shared stride
##              phase. The walk alone up to 1.9 m/s, the long-striding run alone from 6.4 (the sprint); the ordinary
##              run in between is the two mixed in step. (A second run clip was tried and dropped: its heels came
##              up through the back of the coat.)
##   no slide   the phase advances by distance, not time: each clip carries the speed its planted foot needs at
##              every point of the stride ("stance" table), so the foot on the floor moves exactly with the ground
## `stepped` fires when a foot comes down (for the sound).

signal stepped(at: Vector3, speed: float)

const MODEL := "res://assets/characters/anime/drifter.glb"
const ANIMS := "res://assets/characters/anim/hub_anims.res"
const SPEEDS: Array[float] = [1.55, 4.3, 6.7]      # walk, run, sprint (m/s)
const ACCEL := 13.0
const DECEL := 12.5
const TURN := 11.0
const GAITS: Array[String] = ["walk", "jog"]
const WALK_TOP := 1.9             # m/s: up to here the walk alone; from JOG_FROM the run alone; between, the two mixed in step
const JOG_FROM := 6.4
const ACCENT := Color(0.40, 0.03, 0.025)

var wish := Vector3.ZERO
var gear := 1
var frozen := false             # the hub holds the figure still (menus, the walk through a gate)
var ground_speed := 0.0
var yaw := PI                   # the way the body faces: 0 looks along +z
var fix: HubPoseFix

var _pivot: Node3D
var _model: Node3D
var _sk: Skeleton3D
var _face: MeshInstance3D
var _springs: SpringBoneSimulator3D
var _clips := {}                # name -> {anim, len, speed, stance, rot: {bone: track}, pos: track}
var _bones: Array[int] = []
var _rest := {}                 # bone -> Quaternion
var _lean_bones := {}            # bone -> its rest orientation in the skeleton's space
var _hips := -1
var _hips_rest := Vector3.ZERO
var _w := {"idle": 1.0, "walk": 0.0, "jog": 0.0}
var _phase := 0.0
var _idle_t := 0.0
var _lean := Vector2.ZERO       # x: forward pitch, y: bank
var _last_vel := Vector3.ZERO
var _last_yaw := PI
var _blink := 2.0
var _reset_springs := 2


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	floor_snap_length = 0.3
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.8
	cs.shape = cap
	cs.position = Vector3(0, 0.9, 0)
	add_child(cs)
	_pivot = Node3D.new()
	add_child(_pivot)
	_model = (load(MODEL) as PackedScene).instantiate()
	_pivot.add_child(_model)
	_sk = _model.find_child("GeneralSkeleton", true, false)
	_face = _model.find_child("Face", true, false)
	CharacterLook.dress(_model, "fire", false)
	_hips = _sk.find_bone("Hips")
	_hips_rest = _sk.get_bone_rest(_hips).origin
	_sheathe()
	fix = HubPoseFix.new()
	_sk.add_child(fix)
	_build_springs()
	_load_clips()
	_pivot.rotation.y = yaw
	_pose(0.0)


## Puts the figure somewhere at once, facing `dir`, with the coat at rest.
func place(at: Vector3, dir: Vector3) -> void:
	global_position = at
	velocity = Vector3.ZERO
	_last_vel = Vector3.ZERO
	yaw = atan2(dir.x, dir.z)
	_last_yaw = yaw
	_pivot.rotation = Vector3(0, yaw, 0)
	_lean = Vector2.ZERO
	_reset_springs = 2


func facing() -> Vector3:
	return Vector3(sin(yaw), 0, cos(yaw))


## World places of [left ankle, right ankle, left toes, right toes], from the pose just set (for the slide check).
func feet() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for bone: String in ["LeftFoot", "RightFoot", "LeftToes", "RightToes"]:
		var xf := Transform3D.IDENTITY
		var b := _sk.find_bone(bone)
		while b >= 0:
			xf = _sk.get_bone_pose(b) * xf
			b = _sk.get_bone_parent(b)
		out.append(_sk.global_transform * xf.origin)
	return out


## A point on the body in world space (the camera aims at the chest).
func chest() -> Vector3:
	return global_position + Vector3(0, 1.42, 0)


# ---------------------------------------------------------------- the body

func _sheathe() -> void:
	var hip := BoneAttachment3D.new()
	_sk.add_child(hip)
	hip.bone_name = "Hips"
	# worn at the left hip, mouth forward and up, the far end behind (the same seat as in the duel)
	var dir := Vector3(0.18, 0.30, 0.93).normalized()
	var x := Vector3.UP.cross(dir).normalized()
	var seat := Transform3D(Basis(x, dir.cross(x), dir), Vector3(0.235, 0.02, 0.10)) * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	var saya := Katana.scabbard(ACCENT)
	saya.transform = seat
	hip.add_child(saya)
	# the sword in it: only the hilt and guard show
	var sword := Katana.make(ACCENT)
	sword.transform = seat
	hip.add_child(sword)
	sword.blade_material = null
	for part in sword.get_children():
		if part is MeshInstance3D and (part as MeshInstance3D).mesh != null and (part as MeshInstance3D).mesh.get_aabb().end.z > 0.2:
			(part as MeshInstance3D).visible = false          # the blade is inside the scabbard


## The coat, hair and sash on spring bones: the same set-up as skin/duel_skin.gd `_build_springs`.
func _build_springs() -> void:
	var chains := [["HairTail", 5, 2.2, 0.35, 1.2], ["BandL", 3, 0.9, 0.3, 1.6], ["BandR", 3, 0.9, 0.3, 1.6],
		["SashA", 4, 0.8, 0.35, 2.4], ["SashB", 3, 0.8, 0.35, 2.4]]
	for col: String in ["A", "B", "C", "D", "E", "F", "G", "H", "I", "J", "K", "L", "M"]:
		chains.append(["Cloak" + col, 5, 0.55, 0.50, 2.3])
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
	for shape: Array in [["Chest", 0.150, 0.34, Vector3(0, 0.02, 0)], ["Spine", 0.150, 0.30, Vector3(0, 0.0, 0)],
			["Hips", 0.165, 0.34, Vector3(0, -0.04, 0)], ["LeftUpperLeg", 0.105, 0.50, Vector3(0, 0.20, 0)],
			["RightUpperLeg", 0.105, 0.50, Vector3(0, 0.20, 0)],
			# beyond the duel's set: in a run the heel comes up behind into the skirt, so calves and feet push it out too
			["LeftLowerLeg", 0.105, 0.56, Vector3(0, 0.24, 0)], ["RightLowerLeg", 0.105, 0.56, Vector3(0, 0.24, 0)],
			["LeftFoot", 0.10, 0.30, Vector3(0, 0.07, 0)], ["RightFoot", 0.10, 0.30, Vector3(0, 0.07, 0)]]:
		if _sk.find_bone(shape[0]) < 0:
			continue
		var capsule := SpringBoneCollisionCapsule3D.new()
		sim.add_child(capsule)
		capsule.bone_name = shape[0]
		capsule.radius = shape[1]
		capsule.height = shape[2]
		capsule.position_offset = shape[3]
	# the scabbard: the coat lies over it
	var sc := SpringBoneCollisionCapsule3D.new()
	sim.add_child(sc)
	sc.bone_name = "Hips"
	sc.radius = 0.05
	sc.height = 0.86
	var axis := Vector3(0.18, 0.30, 0.93).normalized()
	sc.position_offset = Vector3(0.235, 0.02, 0.10) - axis * 0.33
	sc.rotation_offset = Quaternion(Vector3.UP, axis)
	_springs = sim


func _load_clips() -> void:
	var lib: AnimationLibrary = load(ANIMS)
	var seen := {}
	for name: String in ["idle", "walk", "jog"]:
		var a := lib.get_animation(name)
		var c := {"anim": a, "len": a.length, "speed": float(a.get_meta("speed", 1.0)), "stance": a.get_meta("stance", PackedFloat32Array()), "rot": {}, "pos": -1}
		for t in a.get_track_count():
			var path := a.track_get_path(t)
			if path.get_subname_count() == 0:
				continue
			var bone := _sk.find_bone(path.get_subname(0))
			if bone < 0:
				continue
			if a.track_get_type(t) == Animation.TYPE_ROTATION_3D:
				(c["rot"] as Dictionary)[bone] = t
				seen[bone] = true
			elif a.track_get_type(t) == Animation.TYPE_POSITION_3D and bone == _hips:
				c["pos"] = t
		_clips[name] = c
	for name: String in ["Spine", "Chest"]:
		var b := _sk.find_bone(name)
		if b >= 0:
			_lean_bones[b] = _sk.get_bone_global_rest(b).basis.get_rotation_quaternion()
	for bone: int in seen:
		_bones.append(bone)
		_rest[bone] = _sk.get_bone_rest(bone).basis.get_rotation_quaternion()


# ---------------------------------------------------------------- moving

## One frame: move, then pose. The hub calls it (before it places the camera), at the display's rate, so the
## figure and the camera never step out of time with each other.
func tick(delta: float) -> void:
	_move(delta)
	_pose(delta)
	_face_update(delta)


func _move(delta: float) -> void:
	var want := Vector3.ZERO
	if not frozen and wish.length() > 0.05:
		want = wish.limit_length(1.0) * SPEEDS[clampi(gear, 0, 2)]
	var flat := Vector3(velocity.x, 0, velocity.z)
	var rate := ACCEL if want.length() > flat.length() else DECEL
	if want.length() > 0.1 and flat.length() > 0.5 and want.normalized().dot(flat.normalized()) < 0.2:
		rate = DECEL * 1.3           # a hard change of direction: brake first
	flat = flat.move_toward(want, rate * delta)
	velocity = Vector3(flat.x, velocity.y - 20.0 * delta if not is_on_floor() else -1.0, flat.z)
	move_and_slide()
	var real := get_real_velocity()
	ground_speed = Vector2(real.x, real.z).length()
	# the body turns toward where it is going (or wants to go, from a standstill)
	var heading := Vector3(real.x, 0, real.z) if ground_speed > 0.6 else want
	if heading.length() > 0.05 and not frozen:
		yaw = lerp_angle(yaw, atan2(heading.x, heading.z), 1.0 - exp(-TURN * delta))


func _pose(delta: float) -> void:
	# lean: forward into acceleration, back when braking, banked into a turn
	var real := get_real_velocity()
	var acc := (Vector3(real.x, 0, real.z) - _last_vel) / maxf(delta, 0.001)
	_last_vel = Vector3(real.x, 0, real.z)
	var fwd := facing()
	var turn_rate := angle_difference(_last_yaw, yaw) / maxf(delta, 0.001)
	_last_yaw = yaw
	var goal := Vector2(clampf(acc.dot(fwd) * 0.012 + ground_speed * 0.012, -0.16, 0.20), clampf(-turn_rate * ground_speed * 0.012, -0.22, 0.22))
	_lean = _lean.lerp(goal, 1.0 - exp(-7.0 * delta))
	# the bank turns the whole figure a little; the forward lean is put into the spine (below), so the feet stay on the floor
	_pivot.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, _lean.y * 0.5)
	# weights from the real speed
	var v := ground_speed
	var move := smoothstep(0.08, 0.9, v)
	var j := smoothstep(WALK_TOP, JOG_FROM, v)
	var want := {"idle": 1.0 - move, "walk": move * (1.0 - j), "jog": move * j}
	var k := 1.0 - exp(-12.0 * delta) if delta > 0.0 else 1.0
	var total := 0.0
	for name: String in _w:
		_w[name] = lerpf(_w[name], want[name], k)
		total += _w[name]
	for name: String in _w:
		_w[name] /= total
	# one stride phase for every gait; it advances by the distance covered
	var loco := 1.0 - float(_w["idle"])
	var before := _phase
	if loco > 0.001:
		# distance one whole stride covers at this point of it, for the mix of gaits being played
		var per_cycle := 0.0
		for name: String in GAITS:
			var c: Dictionary = _clips[name]
			var w: float = _w[name]
			if w <= 0.001:
				continue
			var table: PackedFloat32Array = c["stance"]
			var need: float = c["speed"]
			if table.size() > 0:
				var x := _phase * table.size()
				var i := int(x) % table.size()
				need = lerpf(table[i], table[(i + 1) % table.size()], x - floorf(x))
			per_cycle += w / loco * need * float(c["len"])
		var rate := v / maxf(per_cycle, 0.05)
		# when stopping, the stride still runs on to the next footfall instead of freezing mid-air
		rate = maxf(rate, 0.55 * loco) if v < 0.8 else rate
		_phase = fposmod(_phase + rate * delta, 1.0)
	else:
		_phase = 0.0
	if loco > 0.3 and delta > 0.0:
		for mark: float in [0.02, 0.52]:
			if _phase != before and fposmod(mark - before, 1.0) <= fposmod(_phase - before, 1.0):
				stepped.emit(global_position, ground_speed)
	_idle_t = fposmod(_idle_t + delta, float(_clips["idle"]["len"]))
	# mix
	var active: Array = []
	for name: String in _w:
		if _w[name] > 0.002:
			var c: Dictionary = _clips[name]
			active.append([c, _idle_t if name == "idle" else _phase * float(c["len"]), _w[name]])
	for bone in _bones:
		var q := Quaternion.IDENTITY
		var acc_w := 0.0
		for a: Array in active:
			var c: Dictionary = a[0]
			var tr: int = (c["rot"] as Dictionary).get(bone, -1)
			var qc: Quaternion = (c["anim"] as Animation).rotation_track_interpolate(tr, a[1]) if tr >= 0 else _rest[bone]
			var w: float = a[2]
			q = qc if acc_w == 0.0 else q.slerp(qc, w / (acc_w + w))
			acc_w += w
		_sk.set_bone_pose_rotation(bone, q)
	var at := Vector3.ZERO
	var at_w := 0.0
	for a: Array in active:
		var c: Dictionary = a[0]
		# (a retargeted clip keeps the hips' place per unit of hip height: the skeleton's motion scale turns it into metres)
		var p: Vector3 = (c["anim"] as Animation).position_track_interpolate(c["pos"], a[1]) * _sk.motion_scale if int(c["pos"]) >= 0 else _hips_rest
		at += p * float(a[2])
		at_w += float(a[2])
	# between the two gaits the mixed stride pushes its toes a few centimetres into the stone: carried that much higher
	at.y += 0.028 * 4.0 * float(_w["walk"]) * float(_w["jog"]) * maxf(at_w, 0.001)
	_sk.set_bone_pose_position(_hips, at / maxf(at_w, 0.001))
	for bone: int in _lean_bones:
		var g: Quaternion = _lean_bones[bone]
		_sk.set_bone_pose_rotation(bone, _sk.get_bone_pose_rotation(bone) * (g.inverse() * Quaternion(Vector3.RIGHT, _lean.x * 0.55) * g))
	# the carriage: hand on the hilt always; the free arm swings wider the faster he goes; breath when still
	fix.breath = 1.0 - loco * 0.7
	fix.spread = lerpf(0.13, 0.20, clampf(v / 6.0, 0.0, 1.0))
	fix.arm_forward = 0.45 * float(_w["idle"])
	if _reset_springs > 0 and _springs != null:
		_reset_springs -= 1
		_springs.reset()


func _face_update(delta: float) -> void:
	if _face == null or _face.mesh.get_blend_shape_count() == 0:
		return
	_blink -= delta
	if _blink < -0.12:
		_blink = randf_range(1.8, 4.5)
	# the level, half-lidded gaze of the duel
	_shape("EYE_Close", 1.0 if _blink < 0.0 else 0.26)
	_shape("BRW_Angry", 0.30)
	_shape("EYE_Angry", 0.22)


func _shape(shape_name: String, value: float) -> void:
	var i := _face.find_blend_shape_by_name(shape_name)
	if i >= 0:
		_face.set_blend_shape_value(i, value)
