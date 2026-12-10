class_name Meadow
extends Node3D
## The duelling ground: a clearing in a field of red flowers and pale grass, under maples, with a
## huge sun going down behind a far gate. Built in code. The look rests on four things:
##   1. one light: a low sun the fight is usually seen against, so figures read as dark shapes with a warm rim
##   2. air you can see: thick warm haze that swallows distance and catches shafts of light
##   3. a small palette: black, ember red, straw gold, and a dusk violet for everything in shade
##   4. everything moves: grass, flowers, leaves, cloth and motes all answer to the same wind
## Flat ground at y = 0. Call `set_fighters` each frame so the grass parts round their feet.

const SUN_DIR := Vector3(-0.30, 0.10, -1.0)        # toward the sun (normalised where used)
const WIND := Vector2(0.86, 0.50)                   # the way the wind blows over the ground (x, z)
const EMBER := Color(0.62, 0.035, 0.03)
const STRAW := Color(0.80, 0.62, 0.36)
const SHADE := Color(0.10, 0.06, 0.11)

const NOISE := """
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) { v += a * noise(p); p = p * 2.03 + vec2(17.0, 9.0); a *= 0.5; }
	return v;
}
"""

const SKY := """
shader_type sky;
uniform vec3 sun_dir;
uniform float sun_size = 0.15;
uniform vec3 top_col : source_color = vec3(0.10, 0.07, 0.17);
uniform vec3 mid_col : source_color = vec3(0.52, 0.20, 0.25);
uniform vec3 hor_col : source_color = vec3(1.0, 0.50, 0.24);
uniform vec3 haze_col : source_color = vec3(0.80, 0.36, 0.22);
NOISE
void sky() {
	vec3 d = normalize(EYEDIR);
	vec2 n = normalize(d.xz + vec2(0.00001));
	float el = asin(clamp(d.y, -1.0, 1.0));
	float t = clamp(el / 1.2, 0.0, 1.0);
	vec3 col = mix(hor_col, mid_col, smoothstep(0.0, 0.26, t));
	col = mix(col, top_col, smoothstep(0.16, 0.80, t));
	float s = dot(d, sun_dir);
	col += vec3(1.0, 0.38, 0.14) * (pow(max(s, 0.0), 6.0) * 0.38 + pow(max(s, 0.0), 40.0) * 0.30);
	// long streaks of cloud, lit from underneath on the sun's side
	float c = fbm(vec2(n.x * 3.0 + n.y * 1.7, el * 26.0 + n.y * 4.0) + vec2(TIME * 0.003, 0.0));
	float cl = smoothstep(0.50, 0.74, c) * smoothstep(0.03, 0.14, el) * smoothstep(0.80, 0.30, el);
	vec3 cloud = mix(vec3(0.22, 0.10, 0.19), vec3(1.0, 0.50, 0.30), pow(max(s, 0.0) * 0.5 + 0.5, 3.0));
	col = mix(col, cloud, cl * 0.8);
	// the sun: a great soft-edged disc, deeper red where it sinks into the haze
	float ang = acos(clamp(s, -1.0, 1.0));
	float disc = smoothstep(sun_size, sun_size * 0.94, ang);
	vec3 disc_col = mix(vec3(1.05, 0.13, 0.06), vec3(1.55, 0.50, 0.16), smoothstep(0.0, 0.22, el));
	col = mix(col, disc_col, disc * (1.0 - cl * 0.55));
	// three ranges of hills, each paler than the one in front of it
	float h3 = 0.050 + 0.11 * fbm(n * 2.2 + vec2(3.0, 8.0));
	float h2 = 0.020 + 0.085 * fbm(n * 3.4 + vec2(21.0, 2.0));
	float h1 = -0.004 + 0.060 * fbm(n * 5.5 + vec2(7.0, 31.0));
	float aa = 0.0025;
	vec3 glow = haze_col + vec3(0.5, 0.2, 0.06) * pow(max(s, 0.0), 5.0);
	col = mix(col, mix(vec3(0.33, 0.13, 0.20), glow, 0.60), smoothstep(h3 + aa, h3 - aa, el));
	col = mix(col, mix(vec3(0.20, 0.08, 0.14), glow, 0.40), smoothstep(h2 + aa, h2 - aa, el));
	col = mix(col, mix(vec3(0.10, 0.045, 0.08), glow, 0.22), smoothstep(h1 + aa, h1 - aa, el));
	if (el < 0.0) col = mix(col, glow * 0.55, clamp(-el * 6.0, 0.0, 1.0));
	COLOR = col;
}
"""

const GROUND := """
shader_type spatial;
varying vec3 wpos;
NOISE
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float r = length(wpos.xz);
	float n = fbm(wpos.xz * 0.9);
	float fine = noise(wpos.xz * 9.0);
	vec3 earth = mix(vec3(0.045, 0.036, 0.032), vec3(0.085, 0.066, 0.052), n);
	vec3 turf = mix(vec3(0.045, 0.040, 0.022), vec3(0.090, 0.070, 0.032), fine);
	// the clearing where the duel is fought: trodden earth, ragged at the edge
	float clearing = smoothstep(4.4, 2.4, r + (n - 0.5) * 2.0);
	vec3 c = mix(turf, earth * (0.85 + fine * 0.3), clearing * 0.85 + 0.1);
	// fallen leaves: thick under the trees' side of the clearing, thin in the middle
	vec2 g = wpos.xz * 9.0;
	vec2 cell = floor(g);
	vec2 p = fract(g) - vec2(hash(cell), hash(cell + 3.0)) * 0.6 - 0.2;
	float ang = atan(p.y, p.x) + hash(cell + 7.0) * 6.28;
	float leaf = step(length(p), 0.07 + 0.16 * pow(abs(cos(ang * 2.5)), 1.6));
	float litter = step(hash(cell + 11.0), 0.10 + 0.35 * fbm(wpos.xz * 0.35)) * leaf;
	c = mix(c, mix(vec3(0.20, 0.022, 0.018), vec3(0.34, 0.09, 0.02), hash(cell + 5.0)), litter);
	ALBEDO = c;
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
}
"""

## Grass, flowers and plumes. Vertices arrive in world space. UV.y is the height up the plant
## (0 root, 1 tip), COLOR the plant's own colour (alpha = how much it glows when lit from behind).
const PLANT := """
shader_type spatial;
render_mode cull_disabled, world_vertex_coords, shadows_disabled;
uniform vec2 wind = vec2(0.86, 0.5);
uniform vec3 root_col : source_color = vec3(0.03, 0.03, 0.015);
uniform vec3 tip_col : source_color = vec3(0.8, 0.62, 0.36);
uniform vec3 alt_col : source_color = vec3(0.5, 0.2, 0.1);
uniform vec3 sun_dir;
uniform float sway = 1.0;
uniform float glow = 0.9;
uniform bool own_colour = false;
uniform vec3 fighter_a;
uniform vec3 fighter_b;
varying float lift;
varying float rnd;
varying vec3 tint;
NOISE
void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	lift = UV.y;
	rnd = INSTANCE_CUSTOM.x;
	// gusts roll across the field in bands; a quicker shiver rides on top
	vec2 across = root.xz - wind * TIME * 2.6;
	float gust = noise(across * 0.11) * 0.75 + noise(across * 0.37) * 0.35;
	float shiver = sin(TIME * (3.0 + rnd * 2.0) + root.x * 1.7 + root.z * 1.3) * 0.12;
	float bend = lift * lift * (0.10 + gust * 0.62 + shiver) * sway;
	float tall = length(MODEL_MATRIX[1].xyz);
	VERTEX.xz += wind * bend * tall;
	VERTEX.y -= bend * bend * tall * 0.45;
	// parted by whoever stands in it
	vec3 a = VERTEX - fighter_a;
	vec3 b = VERTEX - fighter_b;
	float pa = smoothstep(0.75, 0.15, length(a.xz)) * step(abs(a.y), 1.2);
	float pb = smoothstep(0.75, 0.15, length(b.xz)) * step(abs(b.y), 1.2);
	VERTEX.xz += (normalize(a.xz + vec2(0.0001)) * pa + normalize(b.xz + vec2(0.0001)) * pb) * lift * 0.30;
	VERTEX.y -= (pa + pb) * lift * tall * 0.45;
	NORMAL = normalize(vec3(wind.x * bend, 1.0, wind.y * bend));
	float patch = fbm(root.xz * 0.07);
	tint = mix(tip_col, alt_col, smoothstep(0.45, 0.75, patch) * 0.8) * (0.75 + rnd * 0.5);
}
void fragment() {
	vec3 c = own_colour ? COLOR.rgb * (0.8 + rnd * 0.4) : mix(root_col, tint, lift * lift);
	float back = own_colour ? COLOR.a : lift;
	// Looking toward the sun, thin leaves and petals light up from behind.
	vec3 view_w = (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz;
	float through = pow(clamp(dot(-view_w, sun_dir) * 0.5 + 0.5, 0.0, 1.0), 3.0);
	ALBEDO = c * mix(0.35, 1.0, lift);
	EMISSION = c * through * back * glow;
	ROUGHNESS = 0.9;
	SPECULAR = 0.05;
}
"""

## Maple leaves: cards with a pointed-leaf cut-out, glowing when the sun is behind them.
const LEAF := """
shader_type spatial;
render_mode cull_disabled, world_vertex_coords;
uniform vec2 wind = vec2(0.86, 0.5);
uniform vec3 sun_dir;
uniform float cells = 3.0;
varying float rnd;
NOISE
void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	rnd = INSTANCE_CUSTOM.x;
	float gust = noise((root.xz - wind * TIME * 2.6) * 0.11);
	VERTEX.xz += wind * (gust * 0.16 + sin(TIME * 2.3 + rnd * 40.0 + VERTEX.y * 3.0) * 0.035);
	VERTEX.y += sin(TIME * 3.1 + rnd * 23.0 + VERTEX.x * 4.0) * 0.03;
}
void fragment() {
	// each card is a spray of leaves: a few pointed stars per cell
	vec2 g = UV * cells;
	vec2 cell = floor(g);
	float keep = 0.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 o = cell + vec2(float(i), float(j));
			vec2 p = g - o - vec2(hash(o + rnd), hash(o + rnd + 5.0));
			float ang = atan(p.y, p.x) + hash(o) * 6.28;
			float lobe = 0.16 + 0.42 * pow(abs(cos(ang * 2.5)), 1.6);
			keep = max(keep, step(length(p), lobe * (0.6 + hash(o + 2.0) * 0.5)));
		}
	}
	vec2 edge = abs(UV - 0.5) * 2.0;
	if (keep * step(max(edge.x, edge.y), 0.96) < 0.5) discard;
	vec3 c = mix(vec3(0.36, 0.02, 0.02), vec3(0.78, 0.11, 0.02), smoothstep(0.25, 0.95, rnd));
	c = mix(c, vec3(0.20, 0.01, 0.02), step(rnd, 0.18));
	vec3 view_w = (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz;
	float through = pow(clamp(dot(-view_w, sun_dir) * 0.5 + 0.5, 0.0, 1.0), 2.5);
	ALBEDO = c * 0.6;
	EMISSION = c * through * 1.0;
	ROUGHNESS = 0.8;
	SPECULAR = 0.1;
}
"""

const MOTE := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
void vertex() {
	mat4 mw = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]), normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
	mw = mw * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * mw;
}
void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float a = smoothstep(1.0, 0.0, d);
	ALBEDO = COLOR.rgb * (a * a * 3.0 + smoothstep(0.35, 0.0, d) * 4.0);
	ALPHA = a * COLOR.a;
}
"""

const SKY_INK := """
shader_type sky;
uniform vec3 sun_dir;
uniform float sun_size = 0.115;
NOISE
void sky() {
	// brush and paper: pale washed sky, one red sun, hills as three flat washes of ink
	vec3 d = normalize(EYEDIR);
	vec2 n = normalize(d.xz + vec2(0.00001));
	float el = asin(clamp(d.y, -1.0, 1.0));
	vec3 paper = vec3(0.90, 0.88, 0.83);
	float wash = fbm(vec2(n.x * 2.0 + n.y * 1.3, el * 7.0) + vec2(TIME * 0.002, 0.0));
	vec3 col = paper * (0.80 + 0.24 * wash) * mix(1.0, 0.86, smoothstep(0.15, 1.2, el));
	float c = fbm(vec2(n.x * 3.0 + n.y * 1.7, el * 22.0 + n.y * 4.0) + vec2(TIME * 0.003, 0.0));
	float cl = smoothstep(0.52, 0.78, c) * smoothstep(0.03, 0.14, el) * smoothstep(0.80, 0.30, el);
	col = mix(col, vec3(0.56, 0.55, 0.55), cl * 0.55);
	float s = dot(d, sun_dir);
	float ang = acos(clamp(s, -1.0, 1.0));
	float edge = sun_size * (1.0 + 0.012 * sin(atan(d.y - sun_dir.y, dot(n, normalize(sun_dir.xz)) - 1.0) * 23.0));
	float disc = smoothstep(edge, edge * 0.985, ang);
	col = mix(col, vec3(0.86, 0.035, 0.030), disc);
	float h3 = 0.050 + 0.11 * fbm(n * 2.2 + vec2(3.0, 8.0));
	float h2 = 0.020 + 0.085 * fbm(n * 3.4 + vec2(21.0, 2.0));
	float h1 = -0.004 + 0.060 * fbm(n * 5.5 + vec2(7.0, 31.0));
	float aa = 0.002;
	col = mix(col, vec3(0.70, 0.69, 0.67), smoothstep(h3 + aa, h3 - aa, el));
	col = mix(col, vec3(0.52, 0.51, 0.50), smoothstep(h2 + aa, h2 - aa, el));
	col = mix(col, vec3(0.30, 0.30, 0.30), smoothstep(h1 + aa, h1 - aa, el));
	if (el < 0.0) col = mix(col, vec3(0.62, 0.61, 0.59), clamp(-el * 6.0, 0.0, 1.0));
	COLOR = col;
}
"""

const INK_GRADE := """
shader_type canvas_item;
// The whole picture redrawn as ink on paper: tones fall into a few washes between ink black and paper,
// and only true red survives as colour.
uniform sampler2D screen : hint_screen_texture, filter_linear;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
void fragment() {
	vec3 c = texture(screen, SCREEN_UV).rgb;
	float l = dot(c, vec3(0.30, 0.59, 0.11));
	float red = clamp((c.r - 1.75 * max(c.g, c.b)) * 9.0, 0.0, 1.0) * smoothstep(0.05, 0.16, c.r);
	float grain = noise(UV * vec2(900.0, 520.0));
	float fibre = noise(UV * vec2(60.0, 900.0));
	float t = smoothstep(0.015, 0.50, l);
	// washes: a soft step every fifth of the way, broken up by the paper so the edges look brushed
	float q = floor(t * 5.0 + 0.5 + (grain - 0.5) * 0.5) / 5.0;
	t = mix(t, q, 0.55);
	vec3 paper = vec3(0.925, 0.900, 0.845) * (0.965 + 0.05 * fibre + 0.02 * grain);
	vec3 ink = vec3(0.045, 0.043, 0.050);
	vec3 o = mix(ink, paper, t);
	o = mix(o, vec3(0.80, 0.055, 0.045) * (0.55 + 0.75 * smoothstep(0.03, 0.35, c.r)), red);
	// the page darkens toward its edges
	vec2 p = UV - 0.5;
	o *= 1.0 - 0.30 * smoothstep(0.38, 0.98, length(p * vec2(1.0, 1.2)));
	COLOR = vec4(o, 1.0);
}
"""

const VIGNETTE := """
shader_type canvas_item;
uniform float amount = 0.55;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void fragment() {
	vec2 p = UV - 0.5;
	float v = smoothstep(0.35, 0.95, length(p * vec2(1.0, 1.25)));
	float grain = (hash(UV * 900.0 + fract(TIME) * 37.0) - 0.5) * 0.035;
	COLOR = vec4(vec3(0.04, 0.01, 0.03) + grain, v * amount + abs(grain));
}
"""

## true: the scene is drawn as black ink and red on paper; false: the painted sunset.
static var ink := false
## true: the full-colour dusk over the town (world/dusk_town.gd). Takes the place of the meadow.
static var dusk := true
## true: fighters are the cel-shaded anime-style figure (test of that art direction; `-- --anime`).
static var anime := true

var environment: Environment
var sun: DirectionalLight3D
var _plants: Array[ShaderMaterial] = []
var _rng := RandomNumberGenerator.new()
var _leaf_xf: Array[Transform3D] = []
var _bark: StandardMaterial3D


func _ready() -> void:
	_rng.seed = 11
	_sky_and_light()
	if dusk:
		DuskTown.build(self)
		_lens()
		return
	_ground()
	_grass()
	if not ink:          # the ink picture keeps red for the sun, the leaves and the fighters
		_flowers()
		_plumes()
	_trees()
	_gate()
	_stones()
	_drift()
	_lens()


func set_fighters(a: Vector3, b: Vector3) -> void:
	for m in _plants:
		m.set_shader_parameter("fighter_a", a)
		m.set_shader_parameter("fighter_b", b)


static func sun_dir() -> Vector3:
	return DuskTown.sun_dir() if dusk else SUN_DIR.normalized()


func _shader(code: String) -> Shader:
	var s := Shader.new()
	s.code = code.replace("NOISE", NOISE)
	return s


func _sky_and_light() -> void:
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = _shader(DuskTown.SKY if dusk else (SKY_INK if ink else SKY))
	sky_mat.set_shader_parameter("sun_dir", sun_dir())
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	# shade is dusk violet, never grey: the sky gives the colour, we set how much
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.46, 0.27, 0.42)
	env.ambient_light_energy = 0.42
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.0
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 0.13
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 0.95
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.set_glow_level(1, 0.0)
	env.set_glow_level(2, 0.6)
	env.set_glow_level(3, 1.0)
	env.set_glow_level(4, 1.0)
	env.set_glow_level(5, 0.4)
	env.set_glow_level(6, 0.0)
	# far haze takes the colour of the sky behind it; near air is thick enough to hold shafts of light
	env.fog_enabled = true
	env.fog_light_color = Color(0.95, 0.42, 0.24)
	env.fog_light_energy = 0.55
	env.fog_sun_scatter = 0.35
	env.fog_density = 0.0035
	env.fog_aerial_perspective = 0.55
	env.fog_sky_affect = 0.0
	env.fog_height = 6.0
	env.fog_height_density = 0.02
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0018
	env.volumetric_fog_albedo = Color(1.0, 0.80, 0.66)
	env.volumetric_fog_emission = Color(0.10, 0.035, 0.05)
	env.volumetric_fog_emission_energy = 0.25
	env.volumetric_fog_anisotropy = 0.5
	env.volumetric_fog_length = 70.0
	env.volumetric_fog_detail_spread = 2.4
	env.volumetric_fog_ambient_inject = 0.3
	env.volumetric_fog_sky_affect = 0.0
	env.ssao_enabled = true
	env.ssao_radius = 0.6
	env.ssao_intensity = 1.6
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.14
	env.adjustment_saturation = 1.08
	if ink:
		# no colour in the light: tone only, and a pale mist to lose the distance in
		env.ambient_light_color = Color(0.80, 0.80, 0.83)
		env.ambient_light_energy = 0.55
		env.fog_light_color = Color(0.84, 0.83, 0.80)
		env.fog_light_energy = 0.9
		env.fog_density = 0.0022
		env.fog_aerial_perspective = 0.0
		env.fog_sun_scatter = 0.0
		env.volumetric_fog_density = 0.0009
		env.volumetric_fog_albedo = Color(0.95, 0.95, 0.95)
		env.volumetric_fog_emission = Color(0.6, 0.6, 0.6)
		env.volumetric_fog_emission_energy = 0.10
		env.glow_intensity = 0.03
		env.adjustment_contrast = 1.0
		env.adjustment_saturation = 1.0
	environment = env
	var we := WorldEnvironment.new()
	we.environment = env
	var lens := CameraAttributesPractical.new()
	lens.dof_blur_far_enabled = true
	lens.dof_blur_far_distance = 16.0
	lens.dof_blur_far_transition = 40.0
	lens.dof_blur_amount = 0.05
	we.camera_attributes = lens
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.basis = Basis.looking_at(-sun_dir())
	sun.light_color = Color(1.0, 0.74, 0.52)
	sun.light_energy = 2.0
	sun.light_volumetric_fog_energy = 1.0
	sun.light_angular_distance = 1.5
	sun.shadow_enabled = true
	sun.shadow_blur = 1.6
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 55.0
	add_child(sun)
	# a faint cool fill from the sky opposite the sun, so backs turned to the light keep their shape
	var fill := DirectionalLight3D.new()
	fill.basis = Basis.looking_at(Vector3(-sun_dir().x, 0.9, -sun_dir().z) * -1.0)
	fill.light_color = Color(0.50, 0.42, 0.78)
	fill.light_energy = 0.34
	fill.light_volumetric_fog_energy = 0.0
	fill.shadow_enabled = false
	add_child(fill)
	# the fighters only (render layer 2): light thrown back at them from the ground and the sky behind the
	# camera, the way a film crew holds a reflector, so robes and armour read against the sun
	var bounce := DirectionalLight3D.new()
	bounce.basis = Basis.looking_at(Vector3(-sun_dir().x * 0.6 + 0.35, 0.55, -sun_dir().z) * -1.0)
	bounce.light_color = Color(1.0, 0.80, 0.66)
	bounce.light_energy = 1.7
	bounce.light_specular = 0.6
	bounce.light_volumetric_fog_energy = 0.0
	bounce.shadow_enabled = false
	bounce.light_cull_mask = 2
	add_child(bounce)
	var kick := DirectionalLight3D.new()
	kick.basis = Basis.looking_at(Vector3(-0.9, 0.35, 0.25) * -1.0)
	kick.light_color = Color(0.45, 0.50, 0.95)
	kick.light_energy = 0.55
	kick.light_volumetric_fog_energy = 0.0
	kick.shadow_enabled = false
	kick.light_cull_mask = 2
	add_child(kick)
	if ink:
		sun.light_color = Color(1.0, 0.98, 0.95)
		sun.light_energy = 1.5
		fill.light_color = Color(0.70, 0.72, 0.78)
		bounce.light_color = Color(1.0, 1.0, 1.0)
		bounce.light_energy = 0.9
		kick.light_color = Color(0.85, 0.88, 1.0)
		kick.light_energy = 0.35
	if dusk:
		DuskTown.light(env, sun, fill, bounce, kick)


func _add(mesh: Mesh, xf: Transform3D, material: Material, shadow := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.transform = xf
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _matte(color: Color, rough := 0.9) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic_specular = 0.2
	return m


func _ground() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(600, 600)
	var m := ShaderMaterial.new()
	m.shader = _shader(GROUND)
	_add(plane, Transform3D.IDENTITY, m, false)


func _plant_mat(sway: float, own_colour: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader(PLANT)
	m.set_shader_parameter("wind", WIND)
	m.set_shader_parameter("sun_dir", sun_dir())
	m.set_shader_parameter("sway", sway)
	m.set_shader_parameter("own_colour", own_colour)
	m.set_shader_parameter("fighter_a", Vector3(0, -50, 0))
	m.set_shader_parameter("fighter_b", Vector3(0, -50, 0))
	_plants.append(m)
	return m


func _scatter(mesh: Mesh, material: Material, xfs: Array[Transform3D]) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
		mm.set_instance_custom_data(i, Color(_rng.randf(), _rng.randf(), _rng.randf(), 1.0))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 4.0
	add_child(mi)
	return mi


## Value noise matching nothing in particular: just lumpy, for where things grow.
func _lump(x: float, z: float, scale: float) -> float:
	return (sin(x * scale * 1.3 + 1.7) * cos(z * scale * 0.9 - 0.4) + sin((x + z) * scale * 0.6 + 2.2) + cos((x - z * 1.4) * scale * 0.8)) / 3.0 * 0.5 + 0.5


func _blade(width: float, bow: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := 4
	for r in rows:
		var y0 := float(r) / rows
		var y1 := float(r + 1) / rows
		var w0 := width * (1.0 - y0 * y0)
		var w1 := width * (1.0 - y1 * y1)
		var a := Vector3(-w0, y0, bow * y0 * y0)
		var b := Vector3(w0, y0, bow * y0 * y0)
		var c := Vector3(-w1, y1, bow * y1 * y1)
		var d := Vector3(w1, y1, bow * y1 * y1)
		for v: Vector3 in [a, b, c, b, d, c]:
			st.set_uv(Vector2(0.5, v.y))
			st.set_normal(Vector3.UP)
			st.add_vertex(v)
	return st.commit()


func _grass() -> void:
	var xfs: Array[Transform3D] = []
	for i in 150000:
		var r := 46.0 * pow(_rng.randf(), 0.62)
		var a := _rng.randf() * TAU
		var at := Vector3(cos(a) * r, 0.0, sin(a) * r)
		# trodden short in the clearing, long and loose beyond it
		var open := smoothstep(1.4, 5.0, r + (_lump(at.x, at.z, 0.9) - 0.5) * 2.0)
		if _rng.randf() > open * 1.2 + 0.03:
			continue
		var tall := lerpf(0.07, _rng.randf_range(0.28, 0.62), open) * (0.6 + 0.8 * _lump(at.x, at.z, 0.23))
		var wide := (1.0 + r * 0.045) * _rng.randf_range(0.8, 1.3)
		var b := Basis(Vector3.UP, _rng.randf() * TAU) * Basis(Vector3.RIGHT, _rng.randf_range(-0.25, 0.25))
		xfs.append(Transform3D(b.scaled_local(Vector3(wide, tall, tall)), at))
	var m := _plant_mat(1.0, false)
	m.set_shader_parameter("root_col", Color(0.030, 0.026, 0.014))
	m.set_shader_parameter("tip_col", STRAW)
	m.set_shader_parameter("alt_col", Color(0.42, 0.15, 0.07))
	_scatter(_blade(0.011, 0.30), m, xfs)


func _flower_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stem := Color(0.05, 0.07, 0.03, 0.2)
	for k in 2:
		var side := Vector3(0.006, 0, 0) if k == 0 else Vector3(0, 0, 0.006)
		for v: Vector3 in [-side, side, Vector3(0, 0.8, 0) - side, side, Vector3(0, 0.8, 0) + side, Vector3(0, 0.8, 0) - side]:
			st.set_color(stem)
			st.set_uv(Vector2(0.5, v.y))
			st.set_normal(Vector3.UP)
			st.add_vertex(v)
	# a crown of narrow petals curling up and back, and long thread-like filaments beyond them
	var petal := Color(EMBER.r * 0.7, EMBER.g, EMBER.b, 0.6)
	var hot := Color(0.62, 0.03, 0.025, 1.0)
	for i in 12:
		var a := TAU * i / 12.0
		var out := Vector3(cos(a), 0, sin(a))
		var tan := Vector3(-sin(a), 0, cos(a))
		var long := i % 2 == 1
		var reach := 0.20 if long else 0.13
		var rise := 0.22 if long else 0.10
		var w := 0.006 if long else 0.022
		var root := Vector3(0, 0.80, 0)
		var mid := root + out * reach * 0.7 + Vector3(0, rise * 0.35, 0)
		var tip := root + out * reach + Vector3(0, rise, 0)
		for v: Array in [[root - tan * w * 0.4, petal], [root + tan * w * 0.4, petal], [mid - tan * w, hot], [root + tan * w * 0.4, petal], [mid + tan * w, hot], [mid - tan * w, hot],
				[mid - tan * w, hot], [mid + tan * w, hot], [tip, hot]]:
			st.set_color(v[1])
			st.set_uv(Vector2(0.5, minf((v[0] as Vector3).y, 1.0)))
			st.set_normal(Vector3.UP)
			st.add_vertex(v[0])
	return st.commit()


func _flowers() -> void:
	var xfs: Array[Transform3D] = []
	var tries := 0
	while xfs.size() < 15000 and tries < 400000:
		tries += 1
		var r := 3.2 + 37.0 * pow(_rng.randf(), 0.8)
		var a := _rng.randf() * TAU
		var at := Vector3(cos(a) * r, 0.0, sin(a) * r)
		# they grow in drifts, thick in some places and absent in others
		var drift := _lump(at.x, at.z, 0.16) * 0.7 + _lump(at.z, at.x, 0.47) * 0.3
		if _rng.randf() > smoothstep(0.38, 0.62, drift) * smoothstep(3.0, 5.5, r):
			continue
		var s := _rng.randf_range(0.42, 0.72)
		var b := Basis(Vector3.UP, _rng.randf() * TAU) * Basis(Vector3.RIGHT, _rng.randf_range(-0.18, 0.18))
		xfs.append(Transform3D(b.scaled_local(Vector3(s * 1.3, s, s * 1.3)), at))
	_scatter(_flower_mesh(), _plant_mat(0.55, true), xfs)


func _plume_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stalk := Color(0.30, 0.22, 0.12, 0.3)
	var fluff := Color(0.34, 0.24, 0.15, 0.5)
	var pts := [[Vector3(-0.006, 0, 0), stalk], [Vector3(0.006, 0, 0), stalk], [Vector3(-0.005, 0.72, 0.05), stalk],
		[Vector3(0.006, 0, 0), stalk], [Vector3(0.005, 0.72, 0.05), stalk], [Vector3(-0.005, 0.72, 0.05), stalk]]
	# the plume: a soft feather that droops over at the top
	var spine := [Vector3(0, 0.70, 0.05), Vector3(0, 0.82, 0.09), Vector3(0, 0.93, 0.16), Vector3(0, 1.0, 0.27)]
	var widths := [0.003, 0.016, 0.012, 0.001]
	for i in 3:
		var a: Vector3 = spine[i]
		var b: Vector3 = spine[i + 1]
		var wa: float = widths[i]
		var wb: float = widths[i + 1]
		for v: Vector3 in [a - Vector3(wa, 0, 0), a + Vector3(wa, 0, 0), b - Vector3(wb, 0, 0), a + Vector3(wa, 0, 0), b + Vector3(wb, 0, 0), b - Vector3(wb, 0, 0)]:
			pts.append([v, fluff])
	for p: Array in pts:
		st.set_color(p[1])
		st.set_uv(Vector2(0.5, (p[0] as Vector3).y))
		st.set_normal(Vector3.UP)
		st.add_vertex(p[0])
	return st.commit()


func _plumes() -> void:
	var xfs: Array[Transform3D] = []
	var tries := 0
	while xfs.size() < 5200 and tries < 200000:
		tries += 1
		var r := 7.5 + 38.0 * pow(_rng.randf(), 0.9)
		var a := _rng.randf() * TAU
		var at := Vector3(cos(a) * r, 0.0, sin(a) * r)
		if _rng.randf() > smoothstep(0.50, 0.72, _lump(at.z + 40.0, at.x, 0.21)):
			continue
		var s := _rng.randf_range(1.1, 1.9)
		var b := Basis(Vector3.UP, _rng.randf() * TAU) * Basis(Vector3.RIGHT, _rng.randf_range(-0.12, 0.12))
		xfs.append(Transform3D(b.scaled_local(Vector3(s, s, s)), at))
	_scatter(_plume_mesh(), _plant_mat(0.8, true), xfs)


# ---------------------------------------------------------------- trees

func _limb(a: Vector3, b: Vector3, r0: float, r1: float) -> void:
	var c := CylinderMesh.new()
	c.bottom_radius = r0
	c.top_radius = r1
	c.height = a.distance_to(b) * 1.04
	c.radial_segments = 7
	c.rings = 1
	var up := (b - a).normalized()
	var side := up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.FORWARD).normalized()
	_add(c, Transform3D(Basis(side, up, side.cross(up)), (a + b) * 0.5), _bark)


func _branch(at: Vector3, dir: Vector3, length: float, radius: float, depth: int, leaves: int) -> void:
	# limbs wander: two short lengths with a kink between them
	var kink := (dir + Vector3(_rng.randf_range(-0.25, 0.25), _rng.randf_range(-0.1, 0.2), _rng.randf_range(-0.25, 0.25))).normalized()
	var mid := at + dir * length * 0.5
	var end := mid + kink * length * 0.5
	_limb(at, mid, radius, radius * 0.82)
	_limb(mid, end, radius * 0.82, radius * 0.62)
	if depth >= 2:
		# layered sprays, wider than they are deep
		for i in leaves:
			var off := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.35, 0.35), _rng.randf_range(-1, 1)) * length * 0.95
			var size := _rng.randf_range(0.7, 1.25) * (0.6 + length * 0.22)
			var b := Basis.from_euler(Vector3(_rng.randf_range(-1.3, 1.3), _rng.randf() * TAU, _rng.randf_range(-0.6, 0.6)))
			_leaf_xf.append(Transform3D(b.scaled_local(Vector3.ONE * size), end + off))
	if depth >= 4:
		return
	var kids := 3 if depth < 2 else 2
	var spin := _rng.randf() * TAU
	for i in kids:
		var az := spin + TAU * i / kids + _rng.randf_range(-0.4, 0.4)
		var tilt := _rng.randf_range(0.55, 1.05)
		var out := Vector3(cos(az), 0, sin(az))
		var d := (kink * cos(tilt) + out * sin(tilt)).normalized()
		d.y = maxf(d.y, -0.05) * 0.7 + 0.12        # maples spread sideways in tiers
		_branch(end, d.normalized(), length * _rng.randf_range(0.66, 0.80), radius * 0.60, depth + 1, leaves)


func _maple(at: Vector3, scale: float, lean: Vector3, leaves := 26) -> void:
	_branch(at - Vector3(0, 0.2, 0), (Vector3.UP + lean).normalized(), 2.6 * scale, 0.26 * scale, 0, leaves)


func _trees() -> void:
	_bark = _matte(Color(0.035, 0.022, 0.026), 0.95)
	# five near maples ring the clearing, leaning in over it; the way to the sun is left open
	_maple(Vector3(-9.5, 0, -5.5), 1.25, Vector3(0.30, 0, 0.12))
	_maple(Vector3(8.0, 0, -9.5), 1.10, Vector3(-0.22, 0, 0.20))
	_maple(Vector3(11.5, 0, 4.5), 1.30, Vector3(-0.32, 0, -0.10))
	_maple(Vector3(-3.5, 0, 12.0), 1.20, Vector3(0.10, 0, -0.30))
	_maple(Vector3(-12.5, 0, 6.0), 1.05, Vector3(0.28, 0, -0.10))
	# a wood behind them, lost in the haze
	var gap := atan2(sun_dir().z, sun_dir().x)
	for i in 22:
		var a := TAU * i / 22.0 + _rng.randf_range(-0.1, 0.1)
		if absf(angle_difference(a, gap)) < 0.42:
			continue
		var r := _rng.randf_range(21.0, 40.0)
		_maple(Vector3(cos(a) * r, 0, sin(a) * r), _rng.randf_range(1.3, 2.0), Vector3(_rng.randf_range(-0.15, 0.15), 0, _rng.randf_range(-0.15, 0.15)), 10)
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	var m := ShaderMaterial.new()
	m.shader = _shader(LEAF)
	m.set_shader_parameter("wind", WIND)
	m.set_shader_parameter("sun_dir", sun_dir())
	var leaves := _scatter(quad, m, _leaf_xf)
	leaves.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func _gate() -> void:
	# A plain two-post gate far off toward the sun: a dark shape for the light to stand behind.
	var flat := Vector3(sun_dir().x, 0, sun_dir().z).normalized()
	var at := flat * 25.0
	var face := Basis.looking_at(-flat)
	var red := _matte(Color(0.16, 0.022, 0.02), 0.8)
	var dark := _matte(Color(0.03, 0.02, 0.025), 0.8)
	for sx: float in [-1.0, 1.0]:
		var post := CylinderMesh.new()
		post.top_radius = 0.26
		post.bottom_radius = 0.33
		post.height = 6.6
		post.radial_segments = 12
		_add(post, Transform3D(face * Basis(Vector3.FORWARD, sx * 0.04), at + face.x * sx * 2.6 + Vector3(0, 3.3, 0)), red)
		var foot := CylinderMesh.new()
		foot.top_radius = 0.42
		foot.bottom_radius = 0.46
		foot.height = 0.5
		_add(foot, Transform3D(face, at + face.x * sx * 2.75 + Vector3(0, 0.25, 0)), dark)
	var tie := BoxMesh.new()
	tie.size = Vector3(6.6, 0.38, 0.30)
	_add(tie, Transform3D(face, at + Vector3(0, 5.25, 0)), red)
	var lintel := BoxMesh.new()
	lintel.size = Vector3(7.6, 0.42, 0.44)
	_add(lintel, Transform3D(face, at + Vector3(0, 6.55, 0)), red)
	# the top beam: black, wider, its ends lifting
	for sx: float in [-1.0, 1.0]:
		var half := BoxMesh.new()
		half.size = Vector3(4.6, 0.34, 0.62)
		_add(half, Transform3D(face * Basis(Vector3.FORWARD, sx * -0.075), at + face.x * sx * 2.2 + Vector3(0, 7.02, 0)), dark)
	var strut := BoxMesh.new()
	strut.size = Vector3(0.34, 1.0, 0.24)
	_add(strut, Transform3D(face, at + Vector3(0, 5.9, 0)), red)


func _stones() -> void:
	var rock := _matte(Color(0.045, 0.036, 0.042), 0.9)
	for i in 16:
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(7.0, 26.0)
		var ball := SphereMesh.new()
		var s := _rng.randf_range(0.35, 1.3)
		ball.radius = s
		ball.height = s * _rng.randf_range(0.9, 1.5)
		ball.radial_segments = 9
		ball.rings = 5
		var tilt := Basis.from_euler(Vector3(_rng.randf_range(-0.4, 0.4), _rng.randf() * TAU, _rng.randf_range(-0.4, 0.4)))
		_add(ball, Transform3D(tilt.scaled_local(Vector3(1.0, 0.8, _rng.randf_range(0.7, 1.4))), Vector3(cos(a) * r, s * 0.15, sin(a) * r)), rock)


# ---------------------------------------------------------------- things in the air

func _drift() -> void:
	var wind3 := Vector3(WIND.x, 0, WIND.y)
	# falling maple leaves, turning as they come down the wind
	var leaves := CPUParticles3D.new()
	leaves.amount = 150
	leaves.lifetime = 11.0
	leaves.preprocess = 11.0
	leaves.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	leaves.emission_box_extents = Vector3(16, 1.5, 16)
	leaves.position = Vector3(0, 6.5, 0) - wind3 * 7.0
	leaves.direction = wind3 + Vector3(0, -0.55, 0)
	leaves.spread = 22.0
	leaves.initial_velocity_min = 1.0
	leaves.initial_velocity_max = 2.4
	leaves.gravity = Vector3(0.3, -0.35, 0.15)
	leaves.angular_velocity_min = -220.0
	leaves.angular_velocity_max = 220.0
	leaves.angle_max = 360.0
	leaves.scale_amount_min = 0.6
	leaves.scale_amount_max = 1.3
	leaves.particle_flag_rotate_y = true
	var leaf := QuadMesh.new()
	leaf.size = Vector2(0.10, 0.10)
	var lm := ShaderMaterial.new()
	lm.shader = _shader(LEAF)
	lm.set_shader_parameter("wind", Vector2.ZERO)
	lm.set_shader_parameter("sun_dir", sun_dir())
	lm.set_shader_parameter("cells", 1.0)
	leaf.material = lm
	leaves.mesh = leaf
	add_child(leaves)
	# motes: dust and seed catching the sun, a few bright as embers
	var motes := CPUParticles3D.new()
	motes.amount = 260
	motes.lifetime = 9.0
	motes.preprocess = 9.0
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	motes.emission_box_extents = Vector3(15, 2.2, 15)
	motes.position = Vector3(0, 2.2, 0)
	motes.direction = wind3 + Vector3(0, 0.25, 0)
	motes.spread = 40.0
	motes.initial_velocity_min = 0.15
	motes.initial_velocity_max = 0.7
	motes.gravity = Vector3(0.05, 0.03, 0.03)
	motes.scale_amount_min = 0.4
	motes.scale_amount_max = 1.6
	var fade := Gradient.new()
	fade.set_color(0, Color(1.0, 0.55, 0.22, 0.0))
	fade.add_point(0.25, Color(1.0, 0.60, 0.25, 0.9))
	fade.add_point(0.7, Color(1.0, 0.42, 0.15, 0.7))
	fade.set_color(1, Color(1.0, 0.3, 0.1, 0.0))
	motes.color_ramp = fade
	var dot := QuadMesh.new()
	dot.size = Vector2(0.035, 0.035)
	var dm := ShaderMaterial.new()
	dm.shader = _shader(MOTE)
	dot.material = dm
	motes.mesh = dot
	add_child(motes)


func _lens() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 1
	add_child(layer)
	var rect := ColorRect.new()
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = _shader(TownToon.code(DuskTown.GRADE) if dusk else (INK_GRADE if ink else VIGNETTE))
	rect.material = m
	layer.add_child(rect)
