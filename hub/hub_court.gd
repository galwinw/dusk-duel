class_name HubCourt
extends Node3D
## The hub's place: a walled water court on its own stone island in the harbour basin, north-east of the duel
## terrace. Built with the town's own parts (TownGeo, HouseBuilder, RoofBuilder, TownMats, TownProps) and never
## by DuskTown itself, so the duel's picture is unchanged.
##
## Local space (metres, floor at y = 0): -z looks at the sun over the water, +x is the town quay.
##   north (-z)  a low parapet: open water, the sun road, the island pavilion to the left, the beacon tower right
##   east  (+x)  the red gate (CUT BY CUT) and a causeway to the quay
##   west  (-x)  the dark gate (LAST STAND) and a jetty with a boat
##   south (+z)  the high back wall; the player arrives here
## Two paths of pale slabs cross at CROSS; a gravel bed with the maple fills the north-west, the training post
## stands in the north-east, the stone lantern (settings) in the south-west.
## Collision is simple boxes and cylinders on layer 1: the floor, four boundaries, and whatever stands in the way.

const CENTRE_U := -6.0          # the court's middle in the town's frame (u right of the sun's bearing, v toward it)
const CENTRE_V := 101.0
const FLOOR_Y := 0.5            # above the waterside streets
const HX := 13.0                # half width (x)
const HZ := 12.0                # half depth (z)
const CROSS := Vector3(0, 0, -2.0)
const GATE_Z := -2.0
const WALL_H := 1.7
const BACK_H := 2.5
const PARAPET_H := 0.55
const SPAWN := Vector3(0.0, 0.0, 8.6)
const STONE := Color(0.85, 0.85, 0.88)
const PLASTER := Color(0.80, 0.78, 0.78)
const COPING := Color(0.30, 0.42, 0.66)
const LAMP := Color(1.0, 0.58, 0.22)

## id -> {at: where the thing stands, stand: where a visitor stands, label: where its name floats, look: what the camera pushes toward}
var stations := {}
var doors := {}                 # station id -> [left hinge, right hinge]
var _geo := TownGeo.new()
var _body: StaticBody3D


static func place() -> Transform3D:
	var sd := DuskTown.sun_dir()
	var f := Vector3(sd.x, 0, sd.z).normalized()
	var r := f.cross(Vector3.UP).normalized()
	return Transform3D(Basis(r, Vector3.UP, -f), r * CENTRE_U + f * CENTRE_V + Vector3(0, FLOOR_Y - DuskTown.DROP, 0))


func _ready() -> void:
	transform = place()
	_body = StaticBody3D.new()
	add_child(_body)
	_platform()
	_walls()
	_gate("rounds", 1.0)
	_gate("health", -1.0)
	_garden()
	_post()
	_shrine()
	_dressing()
	var floor_mat := TownMats.variant("paving", {"use_vertex_tint": false, "tint": Color(0.56, 0.62, 0.90), "rough_mul": 0.5, "macro": 0.55, "moss": 0.30})
	var path_mat := TownMats.variant("paving", {"use_vertex_tint": false, "tint": Color(0.86, 0.88, 1.06), "bright": 1.5, "rough_mul": 0.5, "macro": 0.3, "moss": 0.0, "uv_scale": 0.62})
	var kerb_mat := TownMats.variant("stone", {"use_vertex_tint": false, "tint": Color(0.62, 0.66, 0.86), "rough_mul": 0.7, "uv_scale": 0.55, "moss": 0.5})
	var gravel_mat := TownMats.variant("cobble", {"use_vertex_tint": false, "tint": Color(1.0, 0.96, 0.92), "bright": 1.5, "uv_scale": 1.6, "moss": 0.0, "grime": 0.0})
	var straw_mat := TownMats.variant("timber", {"use_vertex_tint": false, "tint": Color(1.0, 0.82, 0.50), "bright": 1.7, "uv_scale": 3.0})
	_geo.merge_into(self, true, {"floor": floor_mat, "path": path_mat, "kerb": kerb_mat, "gravel": gravel_mat, "straw": straw_mat})


# ---------------------------------------------------------------- collision

func _solid_box(at: Vector3, size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	cs.position = at
	_body.add_child(cs)


func _solid_post(at: Vector3, radius: float, height := 3.0) -> void:
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	cs.shape = shape
	cs.position = at + Vector3(0, height * 0.5, 0)
	_body.add_child(cs)


# ---------------------------------------------------------------- the island and its floor

func _platform() -> void:
	var water := DuskTown.WATER_Y - FLOOR_Y
	# the island: fitted stone down into the water, a broader foot at the waterline
	_geo.box("stone", Transform3D(Basis.IDENTITY, Vector3(0, (water - 0.5) * 0.5 - 0.01, 0)), Vector3(HX * 2.0 + 0.6, -(water - 0.5), HZ * 2.0 + 0.6), STONE, 15)
	_geo.box("stone", Transform3D(Basis.IDENTITY, Vector3(0, water + 0.15, 0)), Vector3(HX * 2.0 + 1.5, 0.5, HZ * 2.0 + 1.5), STONE, 31)
	var fx := HX - 0.6
	var fz := HZ - 0.6
	_geo.quad("floor", Vector3(-fx, 0, fz), Vector3(fx, 0, fz), Vector3(fx, 0, -fz), Vector3(-fx, 0, -fz), Vector2(-fx, fz), Vector2(fx, fz), Vector2(fx, -fz), Vector2(-fx, -fz), Color.WHITE)
	# a border of long slabs under the walls
	for side: Array in [[Vector3(-HX - 0.3, 0, fz), Vector3(HX + 0.3, 0, fz), Vector3(HX + 0.3, 0, HZ + 0.3), Vector3(-HX - 0.3, 0, HZ + 0.3)],
			[Vector3(HX + 0.3, 0, -fz), Vector3(-HX - 0.3, 0, -fz), Vector3(-HX - 0.3, 0, -HZ - 0.3), Vector3(HX + 0.3, 0, -HZ - 0.3)],
			[Vector3(fx, 0, fz), Vector3(fx, 0, -fz), Vector3(HX + 0.3, 0, -fz), Vector3(HX + 0.3, 0, fz)],
			[Vector3(-fx, 0, -fz), Vector3(-fx, 0, fz), Vector3(-HX - 0.3, 0, fz), Vector3(-HX - 0.3, 0, -fz)]]:
		var a: Vector3 = side[0]
		var b: Vector3 = side[1]
		var len := a.distance_to(b)
		_geo.quad("kerb", a, b, side[2], side[3], Vector2(0, 0), Vector2(len, 0), Vector2(len, 0.9), Vector2(0, 0.9), Color.WHITE)
	# the two paths: from the back wall to the parapet, and from gate to gate
	var lift := Vector3(0, 0.004, 0)
	var pw := 1.25
	_geo.quad("path", Vector3(-pw, 0, fz) + lift, Vector3(pw, 0, fz) + lift, Vector3(pw, 0, -fz) + lift, Vector3(-pw, 0, -fz) + lift, Vector2(-pw, fz), Vector2(pw, fz), Vector2(pw, -fz), Vector2(-pw, -fz), Color.WHITE)
	for sx: float in [1.0, -1.0]:
		var x0 := pw * sx
		var x1 := fx * sx
		var z0 := CROSS.z + pw
		var z1 := CROSS.z - pw
		if sx > 0.0:
			_geo.quad("path", Vector3(x0, 0, z0) + lift, Vector3(x1, 0, z0) + lift, Vector3(x1, 0, z1) + lift, Vector3(x0, 0, z1) + lift, Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1), Color.WHITE)
		else:
			_geo.quad("path", Vector3(x1, 0, z0) + lift, Vector3(x0, 0, z0) + lift, Vector3(x0, 0, z1) + lift, Vector3(x1, 0, z1) + lift, Vector2(x1, z0), Vector2(x0, z0), Vector2(x0, z1), Vector2(x1, z1), Color.WHITE)
	# a square set into the crossing, turned a quarter: the one mark on the floor
	var d := 1.95
	var c := CROSS + Vector3(0, 0.008, 0)
	_geo.quad("kerb", c + Vector3(0, 0, d), c + Vector3(d, 0, 0), c + Vector3(0, 0, -d), c + Vector3(-d, 0, 0), Vector2(0, d), Vector2(d, 0), Vector2(0, -d), Vector2(-d, 0), Color.WHITE)
	d = 1.45
	c += Vector3(0, 0.004, 0)
	_geo.quad("path", c + Vector3(0, 0, d), c + Vector3(d, 0, 0), c + Vector3(0, 0, -d), c + Vector3(-d, 0, 0), Vector2(0, d), Vector2(d, 0), Vector2(0, -d), Vector2(-d, 0), Color.WHITE)
	_solid_box(Vector3(0, -0.5, 0), Vector3(HX * 2.0 + 2.0, 1.0, HZ * 2.0 + 2.0))


# ---------------------------------------------------------------- walls, parapet

func _walls() -> void:
	var e := HX - 0.25
	var s := HZ - 0.25
	var gap := 2.2                 # half of what a gate takes out of its wall
	# north: the low parapet with piers, open to the water
	HouseBuilder.wall(_geo, Vector3(-e, 0, -s), Vector3(e, 0, -s), PARAPET_H - 0.12, 0.36, "plaster", PLASTER, COPING, 0)
	var x := -e
	while x <= e + 0.01:
		_geo.box("stone", Transform3D(Basis.IDENTITY, Vector3(x, 0.40, -s)), Vector3(0.50, 0.80, 0.50), STONE, 15)
		_geo.box("stone", Transform3D(Basis.IDENTITY, Vector3(x, 0.85, -s)), Vector3(0.62, 0.10, 0.62), STONE, 31)
		x += e * 2.0 / 6.0
	# east and west: shoulder-high walls either side of the gates
	for sx: float in [1.0, -1.0]:
		HouseBuilder.wall(_geo, Vector3(sx * e, 0, -s), Vector3(sx * e, 0, GATE_Z - gap), WALL_H, 0.42, "plaster", PLASTER, COPING, 0)
		HouseBuilder.wall(_geo, Vector3(sx * e, 0, GATE_Z + gap), Vector3(sx * e, 0, s), WALL_H, 0.42, "plaster", PLASTER, COPING, 0)
		for z: float in [-s, s]:
			_geo.box("stone", Transform3D(Basis.IDENTITY, Vector3(sx * e, (WALL_H + 0.3) * 0.5, z)), Vector3(0.66, WALL_H + 0.3, 0.66), STONE, 15)
			_geo.box("stone", Transform3D(Basis.IDENTITY, Vector3(sx * e, WALL_H + 0.35, z)), Vector3(0.80, 0.10, 0.80), STONE, 31)
	# south: the high back wall
	HouseBuilder.wall(_geo, Vector3(-e, 0, s), Vector3(e, 0, s), BACK_H, 0.46, "plaster", PLASTER, COPING, 0)
	# stone lanterns burn on the two seaward corners
	for sx: float in [1.0, -1.0]:
		var corner := Vector3(sx * e, 0.0, -s)
		if TownProps.has("lantern_0"):
			TownProps.place(self, "lantern_0", Transform3D(Basis(Vector3.UP, 0.4 * sx).scaled(Vector3.ONE * 0.62), corner + Vector3(0, WALL_H + 0.4, 0)), 60.0, {"seed": 2.0 + sx})
		_lamp(corner * 0.95 + Vector3(0, WALL_H + 1.25, 0), 1.5, 6.0)
	# boundaries: nobody leaves, whatever the height of the wall
	var t := 1.0
	_solid_box(Vector3(0, 3.0, -s - t * 0.5 + 0.22), Vector3(HX * 2.0 + 2.0, 6.0, t))
	_solid_box(Vector3(0, 3.0, s + t * 0.5 - 0.26), Vector3(HX * 2.0 + 2.0, 6.0, t))
	_solid_box(Vector3(e + t * 0.5 - 0.24, 3.0, 0), Vector3(t, 6.0, HZ * 2.0 + 2.0))
	_solid_box(Vector3(-e - t * 0.5 + 0.24, 3.0, 0), Vector3(t, 6.0, HZ * 2.0 + 2.0))


func _lamp(at: Vector3, energy: float, reach: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.light_color = LAMP
	lamp.light_energy = energy
	lamp.omni_range = reach
	lamp.omni_attenuation = 1.4
	lamp.shadow_enabled = false
	lamp.position = at
	add_child(lamp)


# ---------------------------------------------------------------- the two gates

## A roofed gate set into the east (side = 1) or west (side = -1) wall: posts, two beams, a tiled roof with
## lifted corners, two door leaves on hinges (they open outward when the player goes through), paper lamps.
func _gate(id: String, side: float) -> void:
	var red := id == "rounds"
	var timber := "lacquer" if red else "planks"
	var tcol := Color(1, 1, 1) if red else Color(0.62, 0.58, 0.66)
	var roof_col := Color(0.20, 0.40, 0.72) if red else Color(0.16, 0.46, 0.46)
	# local frame of the gate: x along the wall, +z into the court
	var xf := Transform3D(Basis(Vector3.UP, -side * PI * 0.5), Vector3(side * (HX - 0.25), 0, GATE_Z))
	var half := 1.25               # half the opening
	var ph := 3.05                 # post height
	_geo.box("stone", xf * Transform3D(Basis.IDENTITY, Vector3(0, 0.06, 0.1)), Vector3(4.6, 0.12, 2.0), STONE, 31)
	for sx: float in [1.0, -1.0]:
		_geo.box("stone", xf * Transform3D(Basis.IDENTITY, Vector3(sx * (half + 0.2), 0.27, 0)), Vector3(0.62, 0.30, 0.62), STONE, 31)
		_geo.box(timber, xf * Transform3D(Basis.IDENTITY, Vector3(sx * (half + 0.2), ph * 0.5 + 0.2, 0)), Vector3(0.36, ph - 0.2, 0.36), tcol, 15)
		# the wall steps up to meet the gate
		HouseBuilder.wall(_geo, xf * Vector3(sx * (half + 0.38), 0, 0), xf * Vector3(sx * 2.2, 0, 0), WALL_H + 0.55, 0.42, "plaster", PLASTER, COPING, 0)
		# a paper lamp on a bracket, court side
		var lamp_at := Vector3(sx * (half + 0.2), 2.05, 0.42)
		_geo.box(timber, xf * Transform3D(Basis.IDENTITY, lamp_at + Vector3(0, 0.36, -0.14)), Vector3(0.07, 0.07, 0.36), tcol, 31)
		_geo.box("glow", xf * Transform3D(Basis.IDENTITY, lamp_at), Vector3(0.24, 0.40, 0.24), Color(LAMP.r, LAMP.g, LAMP.b, 0.9), 15)
		_geo.box("planks", xf * Transform3D(Basis.IDENTITY, lamp_at + Vector3(0, 0.23, 0)), Vector3(0.30, 0.06, 0.30), Color(0.3, 0.26, 0.3), 31)
		_geo.box("planks", xf * Transform3D(Basis.IDENTITY, lamp_at - Vector3(0, 0.23, 0)), Vector3(0.28, 0.05, 0.28), Color(0.3, 0.26, 0.3), 31)
	_lamp(xf * Vector3(0, 2.3, 1.3), 1.5, 5.5)
	# beams: the lintel, and a longer tie beam above it
	_geo.box(timber, xf * Transform3D(Basis.IDENTITY, Vector3(0, ph - 0.36, 0)), Vector3(half * 2.0 + 0.76, 0.26, 0.30), tcol, 31)
	_geo.box(timber, xf * Transform3D(Basis.IDENTITY, Vector3(0, ph + 0.06, 0)), Vector3(half * 2.0 + 1.9, 0.24, 0.34), tcol, 31)
	for sx: float in [1.0, -1.0, 0.0]:
		_geo.box(timber, xf * Transform3D(Basis.IDENTITY, Vector3(sx * (half + 0.2), ph + 0.2, 0)), Vector3(0.22, 0.16, 1.5), tcol, 31)
	RoofBuilder.roof(_geo, "roof_glazed", xf * Transform3D(Basis.IDENTITY, Vector3(0, ph + 0.28, 0)), half + 1.55, 1.35, 0.95,
		{"lift": 0.32, "col": roof_col, "rows": 4, "aw": half + 0.4, "bw": 0.2, "thick": 0.12, "wall": timber, "wall_col": tcol, "ridge_h": 0.2})
	# the leaves: each its own node on a hinge at the post
	var leaf_mat := TownMats.variant(timber, {"use_vertex_tint": false, "tint": (Color(0.78, 0.15, 0.11) if red else Color(0.42, 0.38, 0.46))})
	var iron := TownMats.variant("planks", {"use_vertex_tint": false, "tint": Color(0.16, 0.14, 0.18), "bright": 0.8})
	var hinges: Array[Node3D] = []
	for sx: float in [1.0, -1.0]:
		var hinge := Node3D.new()
		hinge.transform = xf * Transform3D(Basis.IDENTITY, Vector3(sx * half, 0.12, -0.02))
		add_child(hinge)
		var leaf := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(half - 0.01, ph - 0.62, 0.07)
		leaf.mesh = bm
		leaf.material_override = leaf_mat
		leaf.position = Vector3(-sx * half * 0.5, (ph - 0.62) * 0.5, 0)
		hinge.add_child(leaf)
		for y: float in [0.35, 1.25, 2.10]:
			var band := MeshInstance3D.new()
			var bb := BoxMesh.new()
			bb.size = Vector3(half - 0.05, 0.09, 0.10)
			band.mesh = bb
			band.material_override = iron
			band.position = Vector3(-sx * half * 0.5, y, 0)
			hinge.add_child(band)
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.055
		tm.outer_radius = 0.08
		ring.mesh = tm
		ring.material_override = iron
		ring.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(-sx * (half - 0.22), 1.25, 0.07))
		hinge.add_child(ring)
		hinge.set_meta("sx", sx)
		hinge.set_meta("yaw", hinge.rotation.y)
		hinges.append(hinge)
	doors[id] = hinges
	var into := xf.basis.z                # toward the court
	stations[id] = {"at": xf.origin, "stand": xf.origin + into * 2.3, "label": xf.origin + Vector3(0, ph + 1.75, 0) + into * 0.6,
		"look": xf.origin + Vector3(0, 1.5, 0), "face": -into, "clear": 2.15}
	# what lies beyond
	if side > 0.0:
		# the causeway to the quay: flat slabs on three piers, a low kerb either side
		var x0 := HX + 0.3
		var x1 := 18.0 - CENTRE_U + 0.4
		var water := DuskTown.WATER_Y - FLOOR_Y
		var top := -0.02
		_geo.quad("kerb", Vector3(x0, top, GATE_Z + 1.5), Vector3(x1, -0.5, GATE_Z + 1.5), Vector3(x1, -0.5, GATE_Z - 1.5), Vector3(x0, top, GATE_Z - 1.5), Vector2(0, 0), Vector2(x1 - x0, 0), Vector2(x1 - x0, 3.0), Vector2(0, 3.0), Color.WHITE)
		for sz: float in [1.0, -1.0]:
			var zz := GATE_Z + sz * 1.5
			_geo.bar("stone", [Vector3(x0, top, zz), Vector3(x1, -0.5, zz)], 0.16, 0.34, STONE)
			var a := Vector3(x0, top, zz)
			var b := Vector3(x1, -0.5, zz)
			var drop := Vector3(0, 0.45, 0)
			var len := x1 - x0
			if sz > 0.0:
				_geo.quad("stone", a - drop, b - drop, b, a, Vector2(0, 0.45), Vector2(len, 0.45), Vector2(len, 0), Vector2(0, 0), STONE)
			else:
				_geo.quad("stone", b - drop, a - drop, a, b, Vector2(0, 0.45), Vector2(len, 0.45), Vector2(len, 0), Vector2(0, 0), STONE)
		for k in 3:
			var px := lerpf(x0, x1, (k + 0.5) / 3.0)
			_geo.box("stone", Transform3D(Basis.IDENTITY, Vector3(px, (water - 0.6) * 0.5 - 0.3, GATE_Z)), Vector3(1.0, -(water - 0.6), 2.6), STONE, 15)
	else:
		# a jetty of planks on posts, and the boat that waits there
		var x0 := -HX - 0.3
		var x1 := -HX - 6.2
		var water := DuskTown.WATER_Y - FLOOR_Y
		_geo.box("planks", Transform3D(Basis.IDENTITY, Vector3((x0 + x1) * 0.5, -0.30, GATE_Z)), Vector3(x0 - x1, 0.12, 2.3), Color(0.72, 0.66, 0.70), 31)
		for k in 3:
			for sz: float in [1.0, -1.0]:
				var px := lerpf(x0, x1, (k + 0.5) / 3.0)
				HouseBuilder._column(_geo, "planks", Vector3(px, water - 0.6, GATE_Z + sz * 1.05), 0.11, -(water - 0.6) + 0.25 + (0.55 if k == 2 else 0.0), Color(0.5, 0.46, 0.5), 6)
		if TownProps.has("boat_1"):
			TownProps.place(self, "boat_1", Transform3D(Basis(Vector3.UP, 0.12).scaled(Vector3.ONE * 1.7), Vector3(x1 - 0.2, water - 0.12, GATE_Z - 2.6)), 80.0, {"seed": 4.0, "shadow": true})


# ---------------------------------------------------------------- the garden bed and its maple

func _garden() -> void:
	var x0 := -HX + 1.6
	var x1 := -3.4
	var z0 := -HZ + 1.6
	var z1 := -5.4
	var y := 0.10
	_geo.quad("gravel", Vector3(x0, y, z1), Vector3(x1, y, z1), Vector3(x1, y, z0), Vector3(x0, y, z0), Vector2(x0, z1), Vector2(x1, z1), Vector2(x1, z0), Vector2(x0, z0), Color.WHITE)
	var ring := [Vector3(x0, 0, z1), Vector3(x1, 0, z1), Vector3(x1, 0, z0), Vector3(x0, 0, z0), Vector3(x0, 0, z1)]
	for i in 4:
		_geo.bar("stone", [ring[i], ring[i + 1]], 0.14, 0.20, STONE)
	var at := Vector3((x0 + x1) * 0.5 - 0.6, y, (z0 + z1) * 0.5 - 0.2)
	if TownProps.has("maple_1"):
		var hgt := TownProps.mesh("maple_1", "lo").get_aabb().end.y
		var sc := 6.4 / hgt
		TownProps.place(self, "maple_1", Transform3D(Basis(Vector3.UP, 2.2).scaled(Vector3.ONE * sc), at - Vector3(0, 0.2, 0)), 90.0,
			{"seed": 3.0, "leaf_tint": Color(0.95, 0.42, 0.10), "recolor": 0.45})
	# three standing stones in the gravel
	for rock: Array in [[Vector3(x1 - 1.3, y, z1 - 1.0), Vector3(0.9, 0.7, 0.6), 0.5], [Vector3(x1 - 2.2, y, z1 - 1.5), Vector3(0.5, 1.15, 0.5), 0.2], [Vector3(x0 + 1.2, y, z0 + 1.1), Vector3(0.8, 0.5, 1.1), 1.1]]:
		var size: Vector3 = rock[1]
		_geo.box("stone", Transform3D(Basis(Vector3.UP, rock[2]) * Basis(Vector3.RIGHT, 0.06), (rock[0] as Vector3) + Vector3(0, size.y * 0.5 - 0.05, 0)), size, Color(0.72, 0.72, 0.80), 31)
	_solid_box(Vector3((x0 + x1) * 0.5, 0.6, (z0 + z1) * 0.5), Vector3(x1 - x0 + 0.28, 1.2, z1 - z0 + 0.28))


# ---------------------------------------------------------------- the training post

func _post() -> void:
	var at := Vector3(7.4, 0, -7.2)
	_geo.box("stone", Transform3D(Basis(Vector3.UP, 0.4), at + Vector3(0, 0.09, 0)), Vector3(1.5, 0.18, 1.5), STONE, 31)
	_geo.box("planks", Transform3D(Basis(Vector3.UP, 0.4), at + Vector3(0, 0.26, 0)), Vector3(0.62, 0.16, 0.62), Color(0.62, 0.56, 0.60), 31)
	HouseBuilder._column(_geo, "planks", at + Vector3(0, 0.18, 0), 0.115, 1.92, Color(0.82, 0.74, 0.74), 8)
	_geo.box("planks", Transform3D(Basis.IDENTITY, at + Vector3(0, 2.12, 0)), Vector3(0.26, 0.05, 0.26), Color(0.5, 0.45, 0.5), 31)
	# straw rope bound round it where the cuts land: head, shoulder, flank
	for band: Array in [[1.72, 0.26], [1.30, 0.30], [0.86, 0.22]]:
		HouseBuilder._column(_geo, "straw", at + Vector3(0, band[0] as float, 0), 0.155, band[1], Color.WHITE, 10)
	# two arms, as a sword held out and a guard
	_geo.box("planks", Transform3D(Basis(Vector3.UP, 0.4) * Basis(Vector3.FORWARD, 0.18), at + Vector3(0.34, 1.50, 0.14)), Vector3(0.92, 0.07, 0.07), Color(0.82, 0.74, 0.74), 31)
	_geo.box("planks", Transform3D(Basis(Vector3.UP, 2.3) * Basis(Vector3.FORWARD, -0.30), at + Vector3(-0.2, 1.06, -0.22)), Vector3(0.70, 0.07, 0.07), Color(0.82, 0.74, 0.74), 31)
	_solid_post(at, 0.42)
	stations["practice"] = {"at": at, "stand": at + Vector3(-1.3, 0, 1.5), "label": at + Vector3(0, 2.95, 0), "look": at + Vector3(0, 1.3, 0), "face": Vector3(1.3, 0, -1.5).normalized(), "clear": 0.9}


# ---------------------------------------------------------------- the lantern (settings)

func _shrine() -> void:
	var at := Vector3(-8.2, 0, 5.2)
	_geo.box("stone", Transform3D(Basis(Vector3.UP, -0.3), at + Vector3(0, 0.11, 0)), Vector3(2.3, 0.22, 2.3), STONE, 31)
	_geo.box("stone", Transform3D(Basis(Vector3.UP, -0.3), at + Vector3(0, 0.31, 0)), Vector3(1.5, 0.18, 1.5), STONE, 31)
	if TownProps.has("lantern_0"):
		TownProps.place(self, "lantern_0", Transform3D(Basis(Vector3.UP, -0.3).scaled(Vector3.ONE * 0.86), at + Vector3(0, 0.38, 0)), 60.0, {"seed": 7.0})
	else:
		_geo.box("stone", Transform3D(Basis(Vector3.UP, -0.3), at + Vector3(0, 1.2, 0)), Vector3(0.6, 1.7, 0.6), STONE, 31)
	_lamp(at + Vector3(0.5, 1.75, -0.5), 1.8, 6.0)
	# a low offering table before it
	var front := Vector3(0.75, 0, -1.35)
	_geo.box("planks", Transform3D(Basis(Vector3.UP, -0.5), at + front + Vector3(0, 0.36, 0)), Vector3(0.9, 0.05, 0.42), Color(0.62, 0.56, 0.60), 31)
	for sx: float in [1.0, -1.0]:
		_geo.box("planks", Transform3D(Basis(Vector3.UP, -0.5), at + front + Basis(Vector3.UP, -0.5) * Vector3(sx * 0.36, 0.17, 0)), Vector3(0.06, 0.34, 0.36), Color(0.5, 0.45, 0.5), 31)
	_geo.box("glow", Transform3D(Basis(Vector3.UP, -0.5), at + front + Vector3(0, 0.45, 0)), Vector3(0.10, 0.13, 0.10), Color(LAMP.r, LAMP.g, LAMP.b, 0.8), 15)
	_solid_box(at + Vector3(0, 0.6, 0), Vector3(2.0, 1.2, 2.0))
	_solid_post(at + front, 0.5, 0.8)
	stations["settings"] = {"at": at, "stand": at + Vector3(1.5, 0, -2.5), "label": at + Vector3(0, 2.95, 0), "look": at + Vector3(0, 1.3, 0), "face": Vector3(-1.5, 0, 2.5).normalized(), "clear": 1.1}


# ---------------------------------------------------------------- outside the walls

func _dressing() -> void:
	# a stone bench under the back wall
	var b := Vector3(6.6, 0, HZ - 1.25)
	_geo.box("stone", Transform3D(Basis.IDENTITY, b + Vector3(0, 0.44, 0)), Vector3(2.6, 0.12, 0.62), STONE, 31)
	for sx: float in [1.0, -1.0]:
		_geo.box("stone", Transform3D(Basis.IDENTITY, b + Vector3(sx * 0.95, 0.19, 0)), Vector3(0.30, 0.38, 0.52), STONE, 15)
	_solid_box(b + Vector3(0, 0.4, 0), Vector3(2.7, 0.8, 0.7))
	# trees on the quay behind the back wall and beside the causeway: their crowns stand over the coping
	var quay_y := -FLOOR_Y
	for tree: Array in [["willow_1", Vector3(-9.5, quay_y, HZ + 7.5), 9.5, Color(0.34, 0.56, 0.16), 0.5], ["maple_0", Vector3(9.0, quay_y, HZ + 8.5), 9.0, Color(0.92, 0.62, 0.12), 0.85],
			["willow_1", Vector3(27.5, quay_y, 6.5), 9.0, Color(0.34, 0.56, 0.16), 0.5]]:
		var name: String = tree[0]
		if TownProps.has(name):
			var sc := (tree[2] as float) / TownProps.mesh(name, "lo").get_aabb().end.y
			TownProps.place(self, name, Transform3D(Basis(Vector3.UP, (tree[2] as float) * 0.7).scaled(Vector3.ONE * sc), (tree[1] as Vector3) - Vector3(0, 0.3, 0)), 90.0,
				{"seed": tree[2], "leaf_tint": tree[3], "recolor": tree[4]})
