class_name HubPoseFix
extends SkeletonModifier3D
## Small corrections on top of the locomotion clips, which were made for a bare-armed figure with shorter legs:
##   - the right arm is carried a little off the body, so the hand clears the coat's skirt
##   - the left hand rests on the sheathed sword at the hip (two-bone IK to a point on the hilt, fingers curled):
##     how a swordsman steadies the scabbard when he walks or runs. `hilt` is its weight.
##   - breath: the chest rises and falls a little, most when standing
## Runs before the spring bones (it is added to the skeleton first), so the coat and sleeves follow the result.

var hilt := 1.0                 # 0..1: the left hand on the sword
var spread := 0.16              # radians the right upper arm is swung out from the body
var arm_forward := 0.0          # radians the right upper arm is swung forward (standing: the clip rests the hand behind the back)
var breath := 1.0               # 0..1
var hand_at := Vector3(0.262, 0.078, 0.045)        # the left wrist, in the hips' space: the hand closes round the scabbard's mouth from outside
var elbow_pole := Vector3(0.25, -0.35, -0.90)

var _clock := 0.0
var _curl := {}                 # bone index -> local rotation of a loosely closed hand


func _process(delta: float) -> void:
	_clock += delta


func _ready() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	for finger: String in ["Index", "Middle", "Ring", "Little"]:
		for joint: Array in [["Proximal", 62.0], ["Intermediate", 80.0], ["Distal", 50.0]]:
			_add_curl(sk, "Left" + finger + joint[0], Vector3(0, 0, -float(joint[1])))
	_add_curl(sk, "LeftThumbMetacarpal", Vector3(0, -18.0, -10.0))
	_add_curl(sk, "LeftThumbProximal", Vector3(0, -16.0, -8.0))


func _add_curl(sk: Skeleton3D, bone: String, e: Vector3) -> void:
	var i := sk.find_bone(bone)
	if i < 0:
		return
	var g := sk.get_bone_global_rest(i).basis.get_rotation_quaternion()
	var r := Quaternion.from_euler(Vector3(deg_to_rad(e.x), deg_to_rad(e.y), deg_to_rad(e.z)))
	_curl[i] = (sk.get_bone_rest(i).basis.get_rotation_quaternion() * (g.inverse() * r * g)).normalized()


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	# breath
	var chest := sk.find_bone("UpperChest")
	if chest >= 0 and breath > 0.0:
		var b := sin(_clock * TAU / 3.8) * 0.014 * breath
		sk.set_bone_pose_rotation(chest, sk.get_bone_pose_rotation(chest) * Quaternion(Vector3.RIGHT, -b))
		for side: String in ["Left", "Right"]:
			var sh := sk.find_bone(side + "Shoulder")
			if sh >= 0:
				sk.set_bone_pose_rotation(sh, sk.get_bone_pose_rotation(sh) * Quaternion(Vector3.FORWARD, b * (1.0 if side == "Left" else -1.0) * 0.8))
	# right arm off the coat
	var ru := sk.find_bone("RightUpperArm")
	if ru >= 0 and (spread != 0.0 or arm_forward != 0.0):
		_turn_global(sk, ru, Basis(Vector3(1, 0, 0), -arm_forward) * Basis(Vector3(0, 0, 1), -spread))
	# left hand to the hilt
	var hips := sk.find_bone("Hips")
	var lu := sk.find_bone("LeftUpperArm")
	var ll := sk.find_bone("LeftLowerArm")
	var lh := sk.find_bone("LeftHand")
	if hilt <= 0.001 or hips < 0 or lu < 0 or ll < 0 or lh < 0:
		return
	var hg := sk.get_bone_global_pose(hips)
	var target := hg * hand_at
	var gu := sk.get_bone_global_pose(lu)
	var gl := sk.get_bone_global_pose(ll)
	var gh := sk.get_bone_global_pose(lh)
	var l1 := sk.get_bone_rest(ll).origin.length()
	var l2 := sk.get_bone_rest(lh).origin.length()
	var to := target - gu.origin
	var d := clampf(to.length(), absf(l1 - l2) + 0.01, (l1 + l2) * 0.995)
	var n := to.normalized()
	var cos_a := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var pole := hg.basis.orthonormalized() * elbow_pole
	var pp := pole - n * pole.dot(n)
	pp = pp.normalized() if pp.length() > 0.001 else Vector3(0, -1, 0)
	var mid := gu.origin + n * (l1 * cos_a) + pp * (l1 * sqrt(1.0 - cos_a * cos_a))
	var wrist := gu.origin + n * d
	# upper arm
	var parent_u := sk.get_bone_global_pose(sk.get_bone_parent(lu))
	var cur := (gl.origin - gu.origin).normalized()
	var new_u := Basis(Quaternion(cur, (mid - gu.origin).normalized())) * gu.basis.orthonormalized()
	var q_u := (parent_u.basis.orthonormalized().inverse() * new_u).get_rotation_quaternion()
	q_u = sk.get_bone_pose_rotation(lu).slerp(q_u, hilt)
	sk.set_bone_pose_rotation(lu, q_u)
	var gu2 := Transform3D(parent_u.basis.orthonormalized() * Basis(q_u), gu.origin)
	# forearm
	var gl2 := gu2 * sk.get_bone_pose(ll)
	var gh2 := gl2 * sk.get_bone_pose(lh)
	cur = (gh2.origin - gl2.origin).normalized()
	var new_l := Basis(Quaternion(cur, (wrist - gl2.origin).normalized())) * gl2.basis.orthonormalized()
	var q_l := (gu2.basis.inverse() * new_l).get_rotation_quaternion()
	q_l = sk.get_bone_pose_rotation(ll).slerp(q_l, hilt)
	sk.set_bone_pose_rotation(ll, q_l)
	gl2 = Transform3D(gu2.basis * Basis(q_l), gl2.origin)
	# the hand holds the scabbard just behind its mouth: palm against it from outside, fingers down and round it, thumb toward the guard
	var fingers := (hg.basis.orthonormalized() * Vector3(0.054, -0.91, 0.279)).normalized()
	var palm := (hg.basis.orthonormalized() * Vector3(-1.0, -0.05, 0.0)).normalized()
	palm = (palm - fingers * palm.dot(fingers)).normalized()
	var f0 := Vector3(1, 0, 0)
	var p0 := Vector3(0, -1, 0)
	var want := Basis(fingers, palm, fingers.cross(palm)) * Basis(f0, p0, f0.cross(p0)).inverse() * sk.get_bone_global_rest(lh).basis.orthonormalized()
	var q_h := (gl2.basis.inverse() * want).get_rotation_quaternion()
	sk.set_bone_pose_rotation(lh, sk.get_bone_pose_rotation(lh).slerp(q_h, hilt))
	for i: int in _curl:
		sk.set_bone_pose_rotation(i, sk.get_bone_pose_rotation(i).slerp(_curl[i], hilt))


## Turns a bone by `turn` given in the skeleton's space, keeping its place.
func _turn_global(sk: Skeleton3D, bone: int, turn: Basis) -> void:
	var g := sk.get_bone_global_pose(bone)
	var parent := sk.get_bone_global_pose(sk.get_bone_parent(bone))
	var q := (parent.basis.orthonormalized().inverse() * (turn * g.basis.orthonormalized())).get_rotation_quaternion()
	sk.set_bone_pose_rotation(bone, q)
