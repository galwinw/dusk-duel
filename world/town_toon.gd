class_name TownToon
extends RefCounted
## The "anime touch" on the town: a switchable variant of the world's own shaders, so the terrace and town look
## drawn by the same hand as the cel-shaded fighters (`Meadow.anime`, `-- --anime`). Nothing here runs, and no
## shader changes, unless `on()` is true.
##   - every world shader has `#ifdef TOON` blocks; `code()` / `shader()` hand back the variant with TOON defined
##     (banded light with a violet shade and hard cast shadows from `toon.gdshaderinc`, calmer albedo, clumped
##     foliage, banded water)
##   - `outline()` adds one full-screen pass that draws a thin ink line on depth and normal breaks of the world.
##     Fighters (ROUGHNESS 1.0, they carry their own hull outline) are skipped; leaf masses (ROUGHNESS 0.92) get a
##     line only round the mass, never inside it.
## Env `TOWN_PLAIN=1` turns the touch off under `--anime` (the "before" picture); `TOWN_TOON=0..1` is its
## strength (default 1); `TOWN_LINES=0..1` scales the outline alone (default 1).

const INK := Color(0.13, 0.09, 0.16)          # the fighters' outline ink (art/character_look.gd)

const OUTLINE := """
shader_type spatial;
render_mode unshaded, blend_mul, depth_test_disabled, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D nr_tex : hint_normal_roughness_texture, filter_nearest, repeat_disable;
uniform vec3 ink : source_color = vec3(0.13, 0.09, 0.16);
uniform float opacity = 0.8;
uniform float px = 1.0;                 // line half-width in pixels at 900 lines
uniform float depth_threshold = 0.035;
uniform float normal_threshold = 0.95;
uniform float fade_start = 22.0;
uniform float fade_end = 150.0;
uniform float far_keep = 0.0;           // share of the line that survives past fade_end
void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}
float tag_leaf(float r) { return step(0.885, r) * step(r, 0.96); }
void fragment() {
	vec2 o = vec2(px * VIEWPORT_SIZE.y / 900.0) / VIEWPORT_SIZE;
	vec2 o2 = vec2(o.x, -o.y);
	vec2 uv = SCREEN_UV;
	float rc = texture(depth_tex, uv).r;
	float r0 = texture(depth_tex, uv + o).r;
	float r1 = texture(depth_tex, uv - o).r;
	float r2 = texture(depth_tex, uv + o2).r;
	float r3 = texture(depth_tex, uv - o2).r;
	float nearest = max(max(max(r0, r1), max(r2, r3)), rc);
	// second difference of depth: a slope gives none, a step or a crease does
	float curv = (abs(r0 + r1 - 2.0 * rc) + abs(r2 + r3 - 2.0 * rc)) / max(nearest, 1e-7);
	float depth_edge = smoothstep(depth_threshold, depth_threshold * 1.6, curv);
	vec4 nc = texture(nr_tex, uv);
	vec4 n0 = texture(nr_tex, uv + o);
	vec4 n1 = texture(nr_tex, uv - o);
	vec4 n2 = texture(nr_tex, uv + o2);
	vec4 n3 = texture(nr_tex, uv - o2);
	float nd = (length(n0.xyz - n1.xyz) + length(n2.xyz - n3.xyz)) * 2.0;
	float normal_edge = smoothstep(normal_threshold, normal_threshold + 0.25, nd) * step(1e-6, rc);
	// the fighters draw their own outline
	float any_char = step(0.975, max(nc.a, max(max(n0.a, n1.a), max(n2.a, n3.a))));
	// a leaf mass: no lines inside it, one round it where it stands in front of something else
	float lc = tag_leaf(nc.a);
	float l_min = min(lc, min(min(tag_leaf(n0.a), tag_leaf(n1.a)), min(tag_leaf(n2.a), tag_leaf(n3.a))));
	float l_max = max(lc, max(max(tag_leaf(n0.a), tag_leaf(n1.a)), max(tag_leaf(n2.a), tag_leaf(n3.a))));
	float edge = max(depth_edge, normal_edge);
	edge = mix(edge, depth_edge * (1.0 - l_min) * 0.75, l_max);
	vec4 v = INV_PROJECTION_MATRIX * vec4(uv * 2.0 - 1.0, nearest, 1.0);
	float dist = -v.z / v.w;
	float fade = mix(1.0, far_keep, smoothstep(fade_start, fade_end, dist));
	float a = edge * opacity * fade * (1.0 - any_char);
	// multiply: the line takes the colour of what it lies on, never flat black
	ALBEDO = mix(vec3(1.0), ink * 1.6 + 0.04, a);
}
"""

static var _variants := {}


static func on() -> bool:
	return Meadow.anime and Meadow.dusk and OS.get_environment("TOWN_PLAIN") != "1"


## Strength of the touch, 0..1.
static func k() -> float:
	var s := OS.get_environment("TOWN_TOON")
	return clampf(float(s), 0.0, 1.0) if s != "" else 1.0


static func lines() -> float:
	var s := OS.get_environment("TOWN_LINES")
	return clampf(float(s), 0.0, 2.0) if s != "" else 1.0


## Shader source with TOON defined (unchanged when the touch is off).
static func code(src: String) -> String:
	if not on():
		return src
	var at := src.find(";", src.find("shader_type"))
	return src.substr(0, at + 1) + "\n#define TOON\n#define TOON_K %.3f\n" % k() + src.substr(at + 1)


## The TOON variant of a shader file (the file's own shader when the touch is off).
static func shader(base: Shader) -> Shader:
	if not on():
		return base
	if not _variants.has(base):
		var s := Shader.new()
		s.code = code(base.code)
		_variants[base] = s
	return _variants[base]


## The ink line over the world: one full-screen quad, drawn before every other transparent thing.
static func outline(parent: Node3D) -> void:
	if not on() or lines() <= 0.0:
		return
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	var s := Shader.new()
	s.code = OUTLINE
	var mat := ShaderMaterial.new()
	mat.shader = s
	mat.render_priority = -100
	mat.set_shader_parameter("ink", INK)
	mat.set_shader_parameter("opacity", 0.8 * lines() * lerpf(0.5, 1.0, k()))
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 16384.0
	mi.custom_aabb = AABB(Vector3.ONE * -1.0e5, Vector3.ONE * 2.0e5)
	mi.ignore_occlusion_culling = true
	parent.add_child(mi)
