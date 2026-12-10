class_name TownGeo
extends RefCounted
## Collects triangles for many buildings into one mesh with a surface per material, so a whole chunk of
## town is one node. UVs are given in metres; the surface shader works out the tangent frame per pixel, so none is stored.
## Quads are given counter-clockwise as seen from the outside.

var surf := {}          # material name -> [verts, normals, uvs, colours]
var tris := 0


func _s(key: String) -> Array:
	if not surf.has(key):
		surf[key] = [PackedVector3Array(), PackedVector3Array(), PackedVector2Array(), PackedColorArray()]
	return surf[key]


func tri(key: String, a: Vector3, b: Vector3, c: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, col: Color) -> void:
	var n := (b - a).cross(c - a).normalized()
	var s := _s(key)
	var v: PackedVector3Array = s[0]
	var nn: PackedVector3Array = s[1]
	var uu: PackedVector2Array = s[2]
	var cc: PackedColorArray = s[3]
	v.append(a); v.append(c); v.append(b)
	uu.append(ua); uu.append(uc); uu.append(ub)
	for i in 3:
		nn.append(n)
		cc.append(col)
	tris += 1


## Flat quad; pass `nrm` (four normals) for a smooth-shaded strip.
func quad(key: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2, col: Color, nrm: Array = []) -> void:
	var n := (b - a).cross(d - a).normalized()
	if n.length_squared() < 0.5:
		n = (c - b).cross(d - b).normalized()
	var s := _s(key)
	var v: PackedVector3Array = s[0]
	var nn: PackedVector3Array = s[1]
	var uu: PackedVector2Array = s[2]
	var cc: PackedColorArray = s[3]
	v.append(a); v.append(c); v.append(b); v.append(a); v.append(d); v.append(c)
	uu.append(ua); uu.append(uc); uu.append(ub); uu.append(ua); uu.append(ud); uu.append(uc)
	if nrm.is_empty():
		for i in 6:
			nn.append(n)
	else:
		nn.append(nrm[0]); nn.append(nrm[2]); nn.append(nrm[1]); nn.append(nrm[0]); nn.append(nrm[3]); nn.append(nrm[2])
	for i in 6:
		cc.append(col)
	tris += 2


## A box with world-scale UVs: sides read upright (u along the wall, v down), top reads in plan.
## `faces` bit mask: 1 +x, 2 -x, 4 +z, 8 -z, 16 top, 32 bottom.
func box(key: String, xf: Transform3D, size: Vector3, col: Color, faces := 31, uv_off := Vector2.ZERO) -> void:
	var h := size * 0.5
	var p := func(x: float, y: float, z: float) -> Vector3: return xf * Vector3(x * h.x, y * h.y, z * h.z)
	var u0 := uv_off
	if faces & 4:
		quad(key, p.call(-1, -1, 1), p.call(1, -1, 1), p.call(1, 1, 1), p.call(-1, 1, 1), u0 + Vector2(0, size.y), u0 + Vector2(size.x, size.y), u0 + Vector2(size.x, 0), u0, col)
	if faces & 8:
		quad(key, p.call(1, -1, -1), p.call(-1, -1, -1), p.call(-1, 1, -1), p.call(1, 1, -1), u0 + Vector2(0, size.y), u0 + Vector2(size.x, size.y), u0 + Vector2(size.x, 0), u0, col)
	if faces & 1:
		quad(key, p.call(1, -1, 1), p.call(1, -1, -1), p.call(1, 1, -1), p.call(1, 1, 1), u0 + Vector2(0, size.y), u0 + Vector2(size.z, size.y), u0 + Vector2(size.z, 0), u0, col)
	if faces & 2:
		quad(key, p.call(-1, -1, -1), p.call(-1, -1, 1), p.call(-1, 1, 1), p.call(-1, 1, -1), u0 + Vector2(0, size.y), u0 + Vector2(size.z, size.y), u0 + Vector2(size.z, 0), u0, col)
	if faces & 16:
		quad(key, p.call(-1, 1, 1), p.call(1, 1, 1), p.call(1, 1, -1), p.call(-1, 1, -1), u0 + Vector2(0, size.z), u0 + Vector2(size.x, size.z), u0 + Vector2(size.x, 0), u0, col)
	if faces & 32:
		quad(key, p.call(-1, -1, -1), p.call(1, -1, -1), p.call(1, -1, 1), p.call(-1, -1, 1), u0 + Vector2(0, size.z), u0 + Vector2(size.x, size.z), u0 + Vector2(size.x, 0), u0, col)


## A bar swept along a path, with a rounded top: ridges, copings, rails. `w` half width, `h` height.
func bar(key: String, pts: Array, w: float, h: float, col: Color, side_hint := Vector3.ZERO) -> void:
	if pts.size() < 2:
		return
	var prof := [Vector2(-w, 0.0), Vector2(-w, h * 0.55), Vector2(-w * 0.5, h), Vector2(w * 0.5, h), Vector2(w, h * 0.55), Vector2(w, 0.0)]
	var rings: Array = []
	var run := 0.0
	var runs: Array = []
	for i in pts.size():
		var p: Vector3 = pts[i]
		var dir: Vector3 = ((pts[mini(i + 1, pts.size() - 1)] as Vector3) - (pts[maxi(i - 1, 0)] as Vector3)).normalized()
		var side := dir.cross(Vector3.UP).normalized() if side_hint == Vector3.ZERO else side_hint
		if side.length_squared() < 0.5:
			side = Vector3.RIGHT
		var up := side.cross(dir).normalized()
		var ring: Array = []
		for q: Vector2 in prof:
			ring.append(p + side * q.x + up * q.y)
		rings.append(ring)
		if i > 0:
			run += p.distance_to(pts[i - 1])
		runs.append(run)
	for i in pts.size() - 1:
		for k in prof.size() - 1:
			var a: Vector3 = rings[i][k]
			var b: Vector3 = rings[i + 1][k]
			var c: Vector3 = rings[i + 1][k + 1]
			var d: Vector3 = rings[i][k + 1]
			var v0 := float(k) * 0.3
			var v1 := float(k + 1) * 0.3
			quad(key, b, a, d, c, Vector2(runs[i + 1], v0), Vector2(runs[i], v0), Vector2(runs[i], v1), Vector2(runs[i + 1], v1), col)
	# end caps
	for e in 2:
		var ring: Array = rings[0] if e == 0 else rings[-1]
		for k in range(1, prof.size() - 1):
			var a: Vector3 = ring[0]
			var b: Vector3 = ring[k]
			var c: Vector3 = ring[k + 1]
			if e == 0:
				tri(key, a, b, c, Vector2.ZERO, Vector2(0.3, 0), Vector2(0.3, 0.3), col)
			else:
				tri(key, a, c, b, Vector2.ZERO, Vector2(0.3, 0.3), Vector2(0.3, 0), col)


func merge_into(parent: Node3D, shadow: bool, mats: Dictionary = {}) -> MeshInstance3D:
	if surf.is_empty():
		return null
	var mesh := ArrayMesh.new()
	var names: Array = []
	for key: String in surf:
		var s: Array = surf[key]
		if (s[0] as PackedVector3Array).is_empty():
			continue
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = s[0]
		arr[Mesh.ARRAY_NORMAL] = s[1]
		arr[Mesh.ARRAY_TEX_UV] = s[2]
		arr[Mesh.ARRAY_COLOR] = s[3]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		names.append(key)
	for i in names.size():
		var key: String = names[i]
		mesh.surface_set_material(i, mats[key] if mats.has(key) else (TownMats.glow() if key == "glow" else TownMats.get_mat(key)))
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi
