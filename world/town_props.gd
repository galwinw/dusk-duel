class_name TownProps
extends RefCounted
## The generated, sculpted props (assets/world/gen/<name>_hi.glb and _lo.glb: vertex colour = soft tint from the
## concept, alpha = baked occlusion, no UVs, base at y = 0, metres). `place()` puts one in the world as two
## MeshInstance3D that hand over by distance (visibility ranges); the surface is `prop_surface.gdshader`, one
## material per prop (its height and the tone that separates timber from plaster are measured from the mesh),
## the look per `STYLES` entry, tints and a seed per instance through instance uniforms.

const DIR := "res://assets/world/gen/"
const SURFACE := preload("res://world/prop_surface.gdshader")
const FOLIAGE := preload("res://world/prop_foliage.gdshader")

## What each prop is dressed in. roof/wall/wood/stone: texture set ids; the rest are shader parameters.
const STYLES := {
	"house": {"roof": "clay_roof_tiles_02", "wall": "painted_plaster_wall", "wood": "weathered_planks", "stone": "japanese_stone_wall",
		"p": {"roof_from": 0.30, "stone_to": 0.06, "lit": 0.30, "wood_bright": 1.1, "wall_bright": 1.25}},
	"hall": {"roof": "clay_roof_tiles_02", "wall": "red_plaster_weathered", "wood": "weathered_planks", "stone": "japanese_stone_wall",
		"p": {"roof_from": 0.30, "stone_to": 0.10, "lit": 0.45, "wood_tint": Color(0.78, 0.15, 0.11), "wood_bright": 2.8, "wood_desat": 0.75, "wall_bright": 1.1, "roof_rough": 0.3}},
	"tower": {"roof": "clay_roof_tiles_02", "wall": "red_plaster_weathered", "wood": "weathered_planks", "stone": "stone_brick_wall_001",
		"p": {"roof_from": 0.10, "stone_to": 0.05, "lit": 0.6, "wood_tint": Color(0.78, 0.15, 0.11), "wood_bright": 2.6, "wood_desat": 0.75, "wall_bright": 1.1, "roof_rough": 0.3}},
	"stone": {"roof": "clay_roof_tiles_02", "wall": "painted_plaster_wall", "wood": "weathered_planks", "stone": "japanese_stone_wall",
		"p": {"all_stone": 1.0, "lit": 0.0, "core_glow": 1.0}},
	"wood": {"roof": "clay_roof_tiles_02", "wall": "painted_plaster_wall", "wood": "dark_wooden_planks", "stone": "japanese_stone_wall",
		"p": {"all_wood": 1.0, "lit": 0.0, "wood_bright": 1.5}},
	"maple": {"foliage": true, "p": {"leaf_size": 0.36, "cut": 0.44, "trunk_to": 0.30}},
	"willow": {"foliage": true, "p": {"leaf_size": 0.30, "cut": 0.50, "hang": 1.0, "trunk_to": 0.16, "sat_split": 0.16}},
}
## prop name -> style
const KIND := {
	"house_0": "house", "house_1": "house", "house2_0": "hall", "gate_0": "hall", "gate_1": "hall",
	"tower_0": "tower", "tower_1": "tower", "lantern_0": "stone", "boat_1": "wood",
	"maple_0": "maple", "maple_1": "maple", "willow_1": "willow",
}

static var _meshes := {}
static var _mats := {}
static var count := 0
static var tris := 0


static func has(name: String) -> bool:
	return ResourceLoader.exists(DIR + name + "_hi.glb") and ResourceLoader.exists(DIR + name + "_lo.glb")


static func _find(n: Node) -> Mesh:
	if n is MeshInstance3D:
		return (n as MeshInstance3D).mesh
	for c in n.get_children():
		var r := _find(c)
		if r != null:
			return r
	return null


static func mesh(name: String, lod: String) -> Mesh:
	var key := name + "_" + lod
	if not _meshes.has(key):
		var scene: PackedScene = load(DIR + key + ".glb")
		var inst := scene.instantiate()
		_meshes[key] = _find(inst)
		inst.free()
	return _meshes[key]


## The prop's material: shared textures, plus what was measured on the mesh.
static func material(name: String) -> ShaderMaterial:
	if _mats.has(name):
		return _mats[name]
	var style: Dictionary = STYLES[KIND.get(name, "house")]
	var mat := ShaderMaterial.new()
	if style.has("foliage"):
		mat.shader = TownToon.shader(FOLIAGE)
		mat.set_shader_parameter("bark_a", TownMats.tex("bark_willow", "diff"))
		mat.set_shader_parameter("bark_n", TownMats.tex("bark_willow", "nor_gl"))
		mat.set_shader_parameter("sun_dir", DuskTown.sun_dir())
		mat.set_shader_parameter("height", mesh(name, "lo").get_aabb().end.y)
		var fp: Dictionary = style["p"]
		for k: String in fp:
			mat.set_shader_parameter(k, fp[k])
		_mats[name] = mat
		return mat
	mat.shader = TownToon.shader(SURFACE)
	for slot: String in ["roof", "wall", "wood", "stone"]:
		mat.set_shader_parameter(slot + "_a", TownMats.tex(style[slot], "diff"))
		mat.set_shader_parameter(slot + "_n", TownMats.tex(style[slot], "nor_gl"))
	var m := mesh(name, "lo")
	var arr := m.surface_get_arrays(0)
	var cols: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var lums: Array[float] = []
	for i in cols.size():
		if absf(nrm[i].y) < 0.35:
			lums.append(cols[i].get_luminance())
	lums.sort()
	var lo: float = lums[int(lums.size() * 0.18)] if not lums.is_empty() else 0.3
	var mid: float = lums[int(lums.size() * 0.5)] if not lums.is_empty() else 0.3
	var hi: float = lums[int(lums.size() * 0.75)] if not lums.is_empty() else 0.3
	mat.set_shader_parameter("height", m.get_aabb().end.y)
	mat.set_shader_parameter("lum_split", lerpf(lo, mid, 0.3))
	mat.set_shader_parameter("lum_soft", maxf((hi - lo) * 0.12, 0.012))
	mat.set_shader_parameter("lum_mean", mid)
	mat.set_shader_parameter("ground_y", -DuskTown.DROP)
	var p: Dictionary = style["p"]
	for k: String in p:
		mat.set_shader_parameter(k, p[k])
	_mats[name] = mat
	return mat


## Put a prop in the world. `near` is the distance at which the detailed mesh hands over to the light one
## (0: light one only). opts: roof_tint, wall_tint (Color), seed (float), shadow (bool).
static func place(parent: Node3D, name: String, xf: Transform3D, near := 70.0, opts := {}) -> void:
	var mat := material(name)
	var seed: float = opts.get("seed", randf())
	for lod: String in ["hi", "lo"]:
		if lod == "hi" and near <= 0.0:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = mesh(name, lod)
		mi.material_override = mat
		mi.transform = xf
		if lod == "hi":
			mi.visibility_range_end = near
			mi.lod_bias = 2.0
		else:
			mi.visibility_range_begin = near
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if opts.get("shadow", true) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for k: String in ["roof_tint", "wall_tint", "leaf_tint", "recolor"]:
			if opts.has(k):
				mi.set_instance_shader_parameter(k, opts[k])
		mi.set_instance_shader_parameter("seed", seed)
		parent.add_child(mi)
	count += 1
