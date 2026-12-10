class_name TownMats
extends RefCounted
## The town's materials: one `town_surface.gdshader` material per texture set (assets/world, all CC0).
## Colour stays neutral here; per-building tint comes in through vertex colour, the sunset through light.

const PH := "res://assets/world/polyhaven/"
const SURFACE := preload("res://world/town_surface.gdshader")

## name: [texture set, tile size in metres, {shader parameters}]
const SETS := {
	"roof": ["clay_roof_tiles_02", 2.5, {"desat": 0.80, "bright": 1.9, "rough_mul": 0.62, "normal_depth": 1.5, "moss": 0.35, "spec": 0.6, "mip_bias": 0.8}],
	"roof_glazed": ["clay_roof_tiles_02", 2.5, {"desat": 0.85, "bright": 1.9, "rough_mul": 0.36, "normal_depth": 1.5, "spec": 0.8, "mip_bias": 0.8}],
	"roof_old": ["roof_09", 4.0, {"desat": 0.45, "bright": 1.25, "rough_mul": 0.8, "normal_depth": 1.4, "moss": 0.6, "mip_bias": 0.6}],
	"plaster": ["painted_plaster_wall", 2.0, {"bright": 1.25, "grime": 1.0, "macro": 0.16}],
	"plaster_old": ["white_rough_plaster", 2.4, {"bright": 1.0, "grime": 1.0, "macro": 0.2}],
	"plaster_red": ["red_plaster_weathered", 2.0, {"bright": 1.1, "grime": 0.8}],
	"timber": ["weathered_planks", 2.0, {"bright": 1.0, "rough_mul": 0.9, "macro": 0.3}],
	"lacquer": ["weathered_planks", 2.0, {"desat": 0.75, "bright": 2.8, "tint": Color(0.78, 0.15, 0.11), "rough_mul": 0.7, "macro": 0.2}],
	"planks": ["dark_wooden_planks", 2.0, {"bright": 1.1, "macro": 0.3}],
	"stone": ["japanese_stone_wall", 1.9, {"bright": 1.0, "moss": 0.5, "grime": 0.6, "normal_depth": 1.3}],
	"brick": ["stone_brick_wall_001", 2.5, {"desat": 0.5, "bright": 1.7, "moss": 0.4, "grime": 0.6, "normal_depth": 1.3}],
	"paving": ["cobblestone_pavement", 2.5, {"desat": 0.35, "bright": 1.15, "rough_mul": 0.62, "normal_depth": 1.6, "spec": 0.7, "macro": 0.3}],
	"cobble": ["cobblestone_floor_08", 2.0, {"bright": 1.0, "normal_depth": 1.3}],
	"bark": ["bark_willow", 1.0, {"bright": 0.9, "macro": 0.1}],
}

static var _cache := {}


static func tex(id: String, kind: String) -> Texture2D:
	var ext := "png" if kind == "nor_gl" else "jpg"
	return load("%s%s/%s_%s_2k.%s" % [PH, id, id, kind, ext])


static func get_mat(name: String) -> ShaderMaterial:
	if _cache.has(name):
		return _cache[name]
	var spec: Array = SETS[name]
	var m := ShaderMaterial.new()
	m.shader = TownToon.shader(SURFACE)
	m.set_shader_parameter("albedo_tex", tex(spec[0], "diff"))
	m.set_shader_parameter("normal_tex", tex(spec[0], "nor_gl"))
	m.set_shader_parameter("arm_tex", tex(spec[0], "arm"))
	m.set_shader_parameter("uv_scale", 1.0 / float(spec[1]))
	m.set_shader_parameter("ground_y", -DuskTown.DROP)
	var params: Dictionary = spec[2]
	for k: String in params:
		m.set_shader_parameter(k, params[k])
	_cache[name] = m
	return m


## A copy of a set with its own parameters (for primitive meshes: box-mapped, one flat tint).
static func variant(name: String, params: Dictionary) -> ShaderMaterial:
	var m: ShaderMaterial = get_mat(name).duplicate()
	for k: String in params:
		m.set_shader_parameter(k, params[k])
	return m


## Paper windows and lanterns: the vertex colour, glowing. Alpha scales the glow.
static func glow() -> ShaderMaterial:
	if _cache.has("_glow"):
		return _cache["_glow"]
	var s := Shader.new()
	s.code = """
shader_type spatial;
uniform float energy = 3.0;
void fragment() {
	// a lattice in front of lit paper
	vec2 g = abs(fract(UV * vec2(5.0, 4.0)) - 0.5);
	float bar = smoothstep(0.38, 0.44, max(g.x, g.y));
	ALBEDO = COLOR.rgb * 0.25 * (1.0 - bar);
	EMISSION = COLOR.rgb * energy * COLOR.a * (1.0 - bar * 0.9);
	ROUGHNESS = 0.8;
}
"""
	var m := ShaderMaterial.new()
	m.shader = s
	_cache["_glow"] = m
	return m
