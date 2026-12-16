class_name DuskTown
extends RefCounted
## The dusk look: the duel is fought on a high tiled terrace over a town, under a sky that runs from a yellow
## sun through hot pink to deep blue. Built by `Meadow` when `Meadow.dusk` is set.
##
## The town is our own plan, laid out in a frame that follows the sun (v toward it, u to its right): a harbour
## basin under the sun with an island, a canal past the foot of the terrace with humped bridges, an avenue, the
## beacon tower in its walled precinct, and blocks of row houses, courtyard compounds, temples, markets and
## gardens inside a ring wall. Materials are neutral (real texture sets, `TownMats`); the colour is in the light.
## Shapes come from `RoofBuilder`, `HouseBuilder`, `TreeBuilder`, batched per chunk by `TownGeo`.
## Nothing here has collision. `-- --townstats` prints counts.

static var terrace := 7.5     # half the side of the terrace the fight stands on (the test yard widens it)
const DROP := 10.0          # how far below the terrace the waterside streets lie

const SKY := """
shader_type sky;
uniform vec3 sun_dir;
uniform sampler2D pano : source_color, filter_linear, repeat_enable, hint_default_black;
uniform float pano_turn = 0.0;
uniform float pano_mix = 0.0;
uniform sampler2D cloud_tex : filter_linear_mipmap, repeat_enable;
NOISE
// smooth fractal noise from a texture (value noise in the shader left creases that read as folded paper)
float cfbm(vec2 p) {
	return texture(cloud_tex, p * 0.085).r;
}
// one deck of cloud seen from below: x = how much cloud, y = how much of the low sun reaches this part
// (the cloud between here and the sun is what shades it)
vec2 deck(vec2 n, vec2 to_sun, float cover, float soft) {
	vec2 q = n + (cfbm(n * 0.5 + vec2(4.0, 1.0)) - 0.5) * 1.0;
	float d = cfbm(q) * 0.8 + cfbm(q * 3.3 + 2.0) * 0.2;
	float d2 = cfbm(q + to_sun * 0.30) * 0.8 + cfbm((q + to_sun * 0.30) * 3.3 + 2.0) * 0.2;
	float a = smoothstep(cover, cover + soft, d);
	float lit = clamp(0.5 + (d - d2) * 4.0, 0.0, 1.0);
	// thin edges let the light through
	lit = max(lit, (1.0 - smoothstep(cover, cover + soft * 1.6, d)) * 0.9);
	return vec2(a, lit);
}
void sky() {
	vec3 d = normalize(EYEDIR);
	float el = asin(clamp(d.y, -1.0, 1.0));
	float s = dot(d, sun_dir);
	float near = max(s, 0.0);
	float t = clamp(el / 1.3, 0.0, 1.0);
	// clear sky: hot rose at the horizon, violet, then a deep blue overhead; gold round the sun
	vec3 col = mix(vec3(1.0, 0.42, 0.50), vec3(0.50, 0.24, 0.92), smoothstep(0.0, 0.26, t));
	col = mix(col, vec3(0.045, 0.10, 0.80), smoothstep(0.12, 0.60, t));
	// the side away from the sun is already in the earth's shadow: bluer, darker
	col = mix(col, col * vec3(0.50, 0.62, 1.0), smoothstep(0.3, -0.7, s) * 0.75);
	col = mix(col, vec3(1.0, 0.34, 0.56), pow(near, 3.0) * 0.75);
	col = mix(col, vec3(1.0, 0.58, 0.16), pow(near, 22.0) * 0.92);
	col = mix(col, vec3(1.0, 0.86, 0.42), pow(near, 40.0) * 0.9);
	if (pano_mix > 0.0) {
		vec2 puv = vec2((atan(d.x, -d.z) + pano_turn) / 6.2831853 + 0.5, acos(clamp(d.y, -1.0, 1.0)) / 3.14159265);
		vec3 h = texture(pano, puv).rgb;
		float hl = dot(h, vec3(0.30, 0.59, 0.11));
		float tl = hl / (hl + 0.45);
		vec3 ramp = mix(vec3(0.07, 0.09, 0.62), vec3(0.62, 0.22, 0.92), smoothstep(0.04, 0.30, tl));
		ramp = mix(ramp, vec3(1.0, 0.40, 0.66), smoothstep(0.26, 0.52, tl));
		ramp = mix(ramp, vec3(1.0, 0.76, 0.36), smoothstep(0.52, 0.86, tl));
		col = mix(col, ramp, pano_mix);
	}
	float ang = acos(clamp(s, -1.0, 1.0));
	vec2 to_sun = normalize(sun_dir.xz);
	float up = max(d.y, 0.0);
	float fade = smoothstep(0.015, 0.10, el);
	vec3 shade_col = mix(vec3(0.15, 0.11, 0.42), vec3(0.40, 0.13, 0.38), pow(near, 2.0));       // the cloud's own body
	vec3 lit_col = mix(vec3(1.0, 0.36, 0.42), vec3(1.0, 0.62, 0.26), pow(near, 14.0));         // where the sun gets under it
	// high streaks, combed out along the wind
	vec2 nh = d.xz / (up + 0.30);
	vec2 hs = vec2(nh.x * 0.80 + nh.y * 0.60, -nh.x * 0.60 + nh.y * 0.80);
	float streak = cfbm(hs * vec2(0.45, 2.8) + vec2(2.0, 9.0));
	float wisps = smoothstep(0.46, 0.80, streak) * fade * 0.55;
	col = mix(col, mix(vec3(0.95, 0.42, 0.62), vec3(1.0, 0.74, 0.40), pow(near, 3.0)), wisps * (1.0 - pano_mix));
	// two decks of heaped cloud; the lower, nearer one is bigger and darker
	vec2 hi = deck(d.xz / (up + 0.16) * 1.5 + vec2(13.0, 5.0), to_sun, 0.51, 0.24);
	vec2 lo = deck(d.xz / (up + 0.07) * 0.66, to_sun, 0.49, 0.20);
	float gap = 1.0 - 0.85 * smoothstep(0.16, 0.04, ang);          // the cloud opens round the sun
	float a1 = min(hi.x * (1.0 + 0.5 * smoothstep(0.6, -0.4, s)), 1.0) * fade * (1.0 - pano_mix) * gap;
	float a2 = lo.x * smoothstep(0.005, 0.06, el) * (1.0 - pano_mix) * gap;
	col = mix(col, mix(shade_col * 1.25, lit_col, hi.y * hi.y), a1 * 0.80);
	// the sun: a small hot disc inside its glare, dimmed where cloud crosses it
	float veil = 1.0 - max(a1, a2) * 0.8;
	col += vec3(1.0, 0.60, 0.16) * smoothstep(0.16, 0.02, ang) * 0.50 * veil;
	col = mix(col, vec3(3.2, 2.6, 1.3), smoothstep(0.034, 0.028, ang) * veil);
	col = mix(col, mix(shade_col, lit_col * 1.15, lo.y * lo.y * (0.55 + 0.45 * near)), a2 * 0.92);
	// silver lining: cloud edges close to the sun burn
	float rim = (1.0 - smoothstep(0.0, 0.9, abs(lo.x - 0.5) * 2.0)) * pow(near, 24.0);
	col += vec3(1.0, 0.66, 0.30) * rim * 0.45 * (1.0 - pano_mix);
	// haze lying on the horizon; the land's own ranges stand in front of it
	vec3 haze = mix(vec3(0.62, 0.34, 0.80), vec3(1.0, 0.52, 0.42), pow(near, 2.0));
	col = mix(col, haze, smoothstep(0.07, 0.0, el) * 0.8);
	if (el < 0.0) col = mix(col, haze, clamp(-el * 5.0, 0.0, 1.0));
	COLOR = col;
}
"""

## The town floor: packed red earth in the lanes, cobbles on the avenue, quays and squares, darker earth in
## the yards, grass in the gardens, a patchwork of fields outside the wall. `mask` is painted by the layout
## (r paved, g grass, b yard) in the town's own frame.
const GROUND := """
shader_type spatial;
uniform sampler2D mask : filter_linear, repeat_disable;
uniform sampler2D dirt_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cob_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cob_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cob_arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 axis_u;
uniform vec2 axis_v;
uniform float extent = 340.0;
uniform float town_r = 312.0;
varying vec3 wpos;
varying vec3 wn;
NOISE
#ifdef TOON
#include "res://world/toon.gdshaderinc"
#endif
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = NORMAL; }
void fragment() {
	vec2 fr = vec2(dot(wpos.xz, axis_u), dot(wpos.xz, axis_v));
	vec4 mk = texture(mask, fr / (2.0 * extent) + 0.5);
	float outside = smoothstep(town_r - 2.0, town_r + 4.0, length(fr));
	float n1 = fbm(fr * 0.05);
	float n2 = noise(fr * 0.7);
	// earth: two scales of the same texture so the repeat never lines up
	vec3 dirt = mix(texture(dirt_a, fr / 1.5).rgb, texture(dirt_a, fr / 5.3 + 0.37).rgb, 0.45 + 0.3 * n1);
	dirt = mix(dirt, vec3(dot(dirt, vec3(0.3, 0.59, 0.11))), 0.85) * vec3(1.22, 1.14, 1.04);
	vec3 cob = texture(cob_a, fr / 2.0).rgb;
	vec3 arm = texture(cob_arm, fr / 2.0).rgb;
	float paved = mk.r * (1.0 - outside);
	paved = smoothstep(0.35, 0.65, paved + (n2 - 0.5) * 0.25);
	vec3 c = mix(dirt * vec3(1.05, 0.92, 0.86) * (0.8 + 0.4 * n1), cob * 0.95, paved);
	c = mix(c, dirt * vec3(0.62, 0.52, 0.48), mk.b * (1.0 - outside) * (1.0 - paved));
	// lanes are worn pale down the middle; weeds and grass take the yards and every edge nobody walks on
	float n3 = fbm(fr * 0.23 + 11.0);
	float worn = smoothstep(0.35, 0.75, noise(fr * vec2(0.9, 0.12)) * 0.5 + noise(fr * vec2(0.12, 0.9) + 7.0) * 0.5);
	c *= mix(1.0, 1.22, worn * (1.0 - paved) * (1.0 - mk.b));
	float weeds = smoothstep(0.40, 0.75, n3 * 0.8 + n2 * 0.25 + mk.b * 0.20 - paved * 0.30) * (1.0 - outside);
	c = mix(c, mix(vec3(0.07, 0.16, 0.04), vec3(0.20, 0.28, 0.07), n2), weeds * 0.75);
	// rain left standing in the low spots of the paving
	float puddle = smoothstep(0.60, 0.80, fbm(fr * 0.4 + 23.0)) * paved * 0.6;
	c = mix(c, c * 0.8, puddle);
	vec3 grass = mix(vec3(0.10, 0.19, 0.045), vec3(0.24, 0.30, 0.07), n2 * 0.6 + n1 * 0.4);
	float turf = smoothstep(0.35, 0.6, mk.g + (n2 - 0.5) * 0.3) * (1.0 - outside);
	c = mix(c, grass, turf);
	// outside the wall: strips of field, some green, some stubble, some flooded dark
	vec2 fw = fr + (vec2(fbm(fr * 0.011), fbm(fr * 0.011 + 31.0)) - 0.5) * 60.0;      // boundaries wander like real field edges
	vec2 fg = vec2(fw.x * 0.019 + fw.y * 0.006, fw.y * 0.045 - fw.x * 0.009);
	vec2 fcell = floor(fg);
	vec2 fe = abs(fract(fg) - 0.5);
	float fk = hash(fcell);
	vec3 field = mix(vec3(0.13, 0.30, 0.07), vec3(0.34, 0.40, 0.10), step(0.45, fk));
	field = mix(field, vec3(0.46, 0.36, 0.14), step(0.74, fk));
	field = mix(field, vec3(0.05, 0.09, 0.10), step(0.90, fk)) * (0.8 + 0.4 * n2);
	field *= 1.0 - 0.55 * smoothstep(0.44, 0.49, max(fe.x, fe.y));          // hedges and ditches between them
	c = mix(c, field, outside);
	// past the fields the hills are wooded: dark crowns, lighter where a clearing or a ridge catches the sun
	float rr = length(fr);
	float steep = 1.0 - normalize(wn).y;
	float wood = smoothstep(0.38, 0.62, fbm(fr * 0.006 + 3.0) * 0.7 + smoothstep(360.0, 900.0, rr) * 0.75 + steep * 1.6) * smoothstep(326.0, 345.0, rr);
	float crown = noise(fr * 0.22) * 0.6 + noise(fr * 0.07 + 5.0) * 0.4;
	vec3 forest = mix(vec3(0.030, 0.13, 0.10), vec3(0.12, 0.30, 0.09), smoothstep(0.25, 0.8, crown));
	forest = mix(forest, vec3(0.40, 0.26, 0.06), smoothstep(0.60, 0.80, fbm(fr * 0.021 + 40.0)) * 0.5);
	c = mix(c, forest, wood);
#ifdef TOON
	c = toon_post(c, 7.0, 0.7);
#endif
	ALBEDO = c;
	vec3 nm = mix(texture(dirt_n, fr / 1.5).rgb, texture(cob_n, fr / 2.0).rgb, paved);
	TANGENT = normalize((VIEW_MATRIX * vec4(axis_u.x, 0.0, axis_u.y, 0.0)).xyz);
	BINORMAL = normalize((VIEW_MATRIX * vec4(-axis_v.x, 0.0, -axis_v.y, 0.0)).xyz);
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = mix(1.2, 0.3, smoothstep(100.0, 300.0, length(VERTEX))) * (1.0 - turf * 0.7) * (1.0 - puddle);
	ROUGHNESS = mix(mix(0.95, clamp(arm.g * 0.85, 0.3, 1.0), paved), 0.15, puddle);
	NORMAL_MAP_DEPTH *= 1.0 - wood;
	AO = mix(1.0, arm.r, paved);
	SPECULAR = 0.35;
#ifdef TOON
	NORMAL_MAP_DEPTH *= mix(1.0, 0.6, TOON_K);
	ROUGHNESS = min(ROUGHNESS, 0.86);
	SPECULAR = 0.35 * mix(1.0, 0.5, TOON_K);
#endif
}
"""

## Water that holds the sunset: a dark mirror broken by two moving swells, with the sun laid across it as a
## path of burning flecks.
const WATER := """
shader_type spatial;
render_mode specular_disabled;
uniform vec3 sun_dir;
uniform sampler2D waves : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 wpos;
NOISE
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = wpos.xz;
	vec3 a = texture(waves, p * 0.045 + TIME * vec2(0.010, 0.006)).rgb;
	vec3 b = texture(waves, p * 0.16 - TIME * vec2(0.021, 0.012)).rgb;
	vec3 c = texture(waves, p * 0.55 + TIME * vec2(0.05, -0.03)).rgb;
	vec3 nm = a * 0.35 + b * 0.40 + c * 0.25;
	float far = smoothstep(40.0, 320.0, length(VERTEX));
	vec3 nw = normalize(vec3((nm.x - 0.5) * mix(1.1, 0.5, far), 1.0, (nm.y - 0.5) * mix(1.1, 0.5, far)));
	vec3 view_w = (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz;
	vec3 r = reflect(-view_w, nw);
	r.y = abs(r.y);
	// what the water mirrors: the sky's own ramp, pink low down, blue above, gold toward the sun
	float up = clamp(r.y, 0.0, 1.0);
	float sunward = max(dot(normalize(r), sun_dir), 0.0);
	vec3 sky = mix(vec3(0.95, 0.42, 0.72), vec3(0.30, 0.22, 0.85), smoothstep(0.0, 0.45, up));
	sky = mix(sky, vec3(0.06, 0.10, 0.70), smoothstep(0.35, 0.95, up));
	sky = mix(sky, vec3(1.0, 0.55, 0.30), pow(sunward, 6.0) * 0.8);
	float fres = 0.03 + 0.97 * pow(1.0 - clamp(dot(nw, view_w), 0.0, 1.0), 5.0);
	vec3 deep = vec3(0.010, 0.016, 0.060);
	// the sun's road: where the mirrored view meets the sun, the ripples catch fire
	// (the ripples' own slopes shape each fleck: a steeper copy of the normal decides which facets face the sun)
	vec3 d1 = texture(waves, p * 0.33 + TIME * vec2(0.06, 0.02)).rgb - 0.5;
	vec3 d2 = texture(waves, p * 0.90 - TIME * vec2(0.05, 0.07)).rgb - 0.5;
	vec3 ns = normalize(vec3((nm.x - 0.5) * 1.2 + (d1.x + d2.x) * mix(1.6, 0.7, far), 1.0, (nm.y - 0.5) * 1.2 + (d1.y + d2.y) * mix(1.6, 0.7, far)));
	vec3 rs = reflect(-view_w, ns);
	float facet = max(dot(normalize(rs), sun_dir), 0.0);
	float near_glint = smoothstep(0.980, 0.998, facet) * pow(sunward, 8.0) + pow(sunward, 300.0) * 0.3;
	// far off a pixel holds many ripples: the flecks merge into a broken band of fire
	float fleck = noise(p * vec2(0.9, 0.5) + vec2(TIME * 0.45, TIME * 0.2)) * noise(p * 2.3 - vec2(TIME * 0.4, 0.0));
	float far_glint = smoothstep(0.20, 0.44, fleck) * pow(sunward, 7.0) * 1.6;
	float glint = mix(near_glint, far_glint, smoothstep(45.0, 130.0, length(VERTEX)));
	vec3 fire = mix(vec3(1.0, 0.20, 0.03), vec3(1.0, 0.70, 0.20), smoothstep(0.975, 1.0, facet));
	ALBEDO = deep;
	ROUGHNESS = 0.3;
#ifdef TOON
	// the mirror in flat bands with clean edges, the sun road as crisp flecks of one colour
	float fq = (floor(fres * 4.0) + smoothstep(0.35, 0.65, fract(fres * 4.0))) / 4.0;
	fres = mix(fres, fq, TOON_K);
	float lq = dot(sky, vec3(0.30, 0.59, 0.11));
	float lt = lq * 5.0;
	sky *= mix(1.0, (floor(lt) + smoothstep(0.35, 0.65, fract(lt))) / 5.0 / max(lq, 0.001), TOON_K);
	glint = mix(glint, smoothstep(0.30, 0.42, glint) * 0.75, TOON_K);
	fire = mix(fire, vec3(1.0, 0.62, 0.22), TOON_K);
#endif
	EMISSION = mix(deep, sky * 0.36, fres * 0.70) + fire * glint * 2.4;
}
"""

## The last pass over the picture: full colour, violet in the shade, pink in the light.
const GRADE := """
shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_linear;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void fragment() {
	vec3 c = texture(screen, SCREEN_UV).rgb;
	float l = dot(c, vec3(0.30, 0.59, 0.11));
#ifdef TOON
	// lighter and calmer for cel-shaded figures: flat skin tones burn to orange under the full grade
	c = mix(vec3(l), c, mix(1.32, 1.28, TOON_K));
	c = pow(max(c, vec3(0.0)), vec3(mix(1.22, 1.12, TOON_K)));
	c = (c - 0.5) * mix(1.14, 1.09, TOON_K) + 0.5;
#else
	c = mix(vec3(l), c, 1.32);                                   // colour past natural
	c = pow(max(c, vec3(0.0)), vec3(1.22));                      // a true dark point: shade goes deep, light stays
	c = (c - 0.5) * 1.14 + 0.5;
#endif
	c += vec3(0.010, 0.0, 0.034) * (1.0 - smoothstep(0.0, 0.40, l)); // shade leans violet, but stays dark
	c *= mix(vec3(1.0), vec3(1.05, 0.97, 1.03), smoothstep(0.45, 1.0, l));
	vec2 p = UV - 0.5;
	float v = smoothstep(0.40, 1.0, length(p * vec2(1.0, 1.2)));
#ifdef TOON
	v *= mix(1.0, 0.55, TOON_K);
#endif
	c = mix(c, c * vec3(0.46, 0.46, 0.80), v * 0.55);
	c += (hash(UV * 900.0 + fract(TIME) * 37.0) - 0.5) * 0.018;
	COLOR = vec4(clamp(c, 0.0, 1.0), 1.0);
}
"""

const EXT := 340.0          # half the side of the ground mask, metres
const TOWN_R := 312.0       # the town wall
const WATER_Y := -1.3       # water level below the streets
const CANAL: Array[float] = [-38.0, -330.0, -16.0, 85.0]        # u0, v0, u1, v1 in the town frame
const BASIN: Array[float] = [-95.0, 85.0, 18.0, 300.0]
const PRECINCT: Array[float] = [30.0, 150.0, 84.0, 216.0]
const AVENUE: Array[float] = [15.0, -330.0, 25.0, 79.0]
const GREENS: Array[Color] = [Color(0.10, 0.36, 0.14), Color(0.16, 0.46, 0.14), Color(0.32, 0.56, 0.14), Color(0.08, 0.30, 0.18)]
const ACCENTS: Array[Color] = [Color(0.86, 0.44, 0.10), Color(0.90, 0.68, 0.16), Color(0.74, 0.22, 0.12)]
const GEN_HOUSES: Array[String] = ["house_0", "house_1", "house_1", "house2_0"]
const WILLOW := Color(0.28, 0.60, 0.20)
const PINE := Color(0.10, 0.27, 0.17)

var m: Meadow
var rng := RandomNumberGenerator.new()
var F: Vector3          # toward the sun, flat: the town's v axis
var R: Vector3          # to the right of that: the u axis
var frame: Basis
var chunks := {}
var trees := {"broadleaf": [], "willow": [], "pine": [], "shrub": []}
var mask: Image
var houses := 0
var ground_mat: ShaderMaterial
var hill_noise := FastNoiseLite.new()
var ground_node: MeshInstance3D
var gen_trees := 0


static func sun_dir() -> Vector3:
	return Vector3(-0.34, 0.20, -1.0).normalized()


static func light(env: Environment, sun: DirectionalLight3D, fill: DirectionalLight3D, bounce: DirectionalLight3D, kick: DirectionalLight3D) -> void:
	# The colour lives in the light, not in the materials: an orange sun, a violet sky filling the shade,
	# pink haze over the distance. Surfaces themselves are plain plaster, timber, tile and stone.
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.5
	env.ambient_light_color = Color(0.22, 0.34, 1.0)
	env.ambient_light_energy = 0.50
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 5.0
	env.glow_intensity = 0.13
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.25
	env.fog_light_color = Color(0.56, 0.48, 0.92)
	env.fog_light_energy = 0.85
	env.fog_sun_scatter = 0.14
	env.fog_density = 0.00030
	env.fog_aerial_perspective = 0.65            # haze takes the sky's colour: gold and rose under the sun, blue away from it
	env.fog_height = -12.0
	env.fog_height_density = 0.0008
	env.volumetric_fog_enabled = false
	env.ssao_radius = 1.6
	env.ssao_intensity = 2.2
	env.ssao_power = 1.4
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.18
	sun.light_color = Color(1.0, 0.66, 0.38)
	sun.light_energy = 3.4
	fill.light_color = Color(0.26, 0.40, 1.0)
	fill.light_energy = 0.32
	bounce.light_color = Color(1.0, 0.88, 0.76)      # a warm key on the fighters so cloth keeps its own colour
	bounce.light_energy = 1.5
	kick.light_color = Color(0.40, 0.50, 1.0)
	kick.light_energy = 0.7
	if TownToon.on():
		# the anime touch: flat shapes want less contact shadow and a little less colour pushed into them;
		# cel-shaded skin takes the whole light colour, so the sun and the fighters' reflector are paler
		var k := TownToon.k()
		env.ssao_intensity = lerpf(2.2, 1.0, k)
		env.adjustment_saturation = lerpf(1.18, 1.14, k)
		env.adjustment_contrast = lerpf(1.06, 1.03, k)
		sun.light_color = Color(1.0, 0.66, 0.38).lerp(Color(1.0, 0.68, 0.41), k)
		sun.light_energy = lerpf(3.4, 3.3, k)
		env.ambient_light_energy = lerpf(0.50, 0.60, k)
		bounce.light_color = Color(1.0, 0.88, 0.76).lerp(Color(1.0, 0.95, 0.92), k)
		bounce.light_energy = lerpf(1.5, 0.8, k)
		kick.light_energy = lerpf(0.7, 0.4, k)


static func build(host: Meadow) -> void:
	var t := DuskTown.new()
	t._build(host)


# ---------------------------------------------------------------- frame helpers

## Town frame to world: u to the right of the sun's bearing, v toward it, y above the streets.
func P(u: float, v: float, y := 0.0) -> Vector3:
	return R * u + F * v + Vector3(0, y - DROP + H(u, v), 0)


## Height of the ground above the waterside streets. The town lies in a bowl: flat along the canal, the
## avenue and round the basin, climbing to either side and behind the far quay so its roofs stack up into
## view from the terrace; past the wall the slopes run on into hills, lowest under the sun.
func H(u: float, v: float) -> float:
	var sl := maxf(0.0, -52.0 - u)
	var sr := maxf(0.0, u - 80.0)
	var sf := maxf(0.0, v - 316.0)
	var h := 0.105 * sl * sl / (sl + 30.0) + 0.085 * sr * sr / (sr + 40.0) + 0.10 * sf * sf / (sf + 40.0)
	var r := sqrt(u * u + v * v)
	if h > 0.0:
		h *= 1.0 + 0.22 * hill_noise.get_noise_2d(u * 2.0, v * 2.0)
		h = minf(h, 30.0 + (h - 30.0) * 0.35) if h > 30.0 else h
	if r > 330.0:
		var k := smoothstep(330.0, 1150.0, r)
		var sunward := v / r                       # 1 toward the sun
		var amp := lerpf(250.0, 60.0, smoothstep(0.55, 0.97, sunward))
		amp = lerpf(amp, 330.0, smoothstep(-0.2, -0.8, sunward) * 0.5)
		var n := 1.0 - absf(hill_noise.get_noise_2d(u * 0.5, v * 0.5))          # ridges
		var n2 := hill_noise.get_noise_2d(u * 1.7 + 300.0, v * 1.7) * 0.5 + 0.5
		h += k * amp * (0.25 + 0.75 * n * n) * (0.75 + 0.5 * n2) * (0.6 + 0.4 * smoothstep(900.0, 2600.0, r))
	return h


## A building's transform: local x along the ridge, front (local +z) facing (sin yaw, -cos yaw) in (u, v).
func XF(u: float, v: float, yaw: float, y := 0.0) -> Transform3D:
	# on a slope a building is cut into the hill, never left hanging: it stands at the lowest ground nearby
	var h := H(u, v)
	if h > 0.01:
		for o: Vector2 in [Vector2(4, 0), Vector2(-4, 0), Vector2(0, 4), Vector2(0, -4)]:
			h = minf(h, H(u + o.x, v + o.y))
	return Transform3D(frame * Basis(Vector3.UP, yaw), R * u + F * v + Vector3(0, y - DROP + h, 0))


func _geo(u: float, v: float) -> TownGeo:
	var key := Vector2i(floori(u / 110.0), floori(v / 110.0))
	if not chunks.has(key):
		chunks[key] = TownGeo.new()
	return chunks[key]


func _lod(u: float, v: float) -> int:
	var d := Vector2(u, v).length()
	return 0 if d < 105.0 else (1 if d < 210.0 else 2)


func _paint(u0: float, v0: float, u1: float, v1: float, c: Color) -> void:
	var s := mask.get_width() / (2.0 * EXT)
	var x0 := int(clampf((u0 + EXT) * s, 0, mask.get_width()))
	var y0 := int(clampf((v0 + EXT) * s, 0, mask.get_height()))
	var x1 := int(clampf((u1 + EXT) * s, 0, mask.get_width()))
	var y1 := int(clampf((v1 + EXT) * s, 0, mask.get_height()))
	if x1 > x0 and y1 > y0:
		mask.fill_rect(Rect2i(x0, y0, x1 - x0, y1 - y0), c)


func _tree(kind: String, u: float, v: float, scale: float, col: Color, y := 0.0) -> void:
	var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(scale, scale * rng.randf_range(0.9, 1.15), scale))
	(trees[kind] as Array).append([Transform3D(b, P(u, v, y)), col, Vector2(u, v).length()])


## A sculpted tree where the terrace sees it close, a built one otherwise. `size` is the height in metres.
func _gtree(name: String, u: float, v: float, size: float, tint := Color(0, 0, 0, 0), y := 0.0) -> void:
	var d := Vector2(u, v).length()
	if d < 290.0 and TownProps.has(name):
		var hgt := TownProps.mesh(name, "lo").get_aabb().end.y
		var sc := size / hgt
		var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc * rng.randf_range(0.92, 1.1), sc, sc * rng.randf_range(0.92, 1.1))), P(u, v, y - 0.035 * size))
		var opts := {"seed": rng.randf() * 10.0}
		if tint.a > 0.0:
			opts["leaf_tint"] = Color(tint.r, tint.g, tint.b)
			opts["recolor"] = tint.a
		opts["shadow"] = d < 150.0
		TownProps.place(m, name, xf, 70.0 if d < 130.0 else 0.0, opts)
		gen_trees += 1
	elif name.begins_with("willow"):
		_tree("willow", u, v, size / 8.5, WILLOW.lerp(GREENS[2], rng.randf() * 0.6), y)
	else:
		_tree("broadleaf", u, v, size / 8.5, ACCENTS[rng.randi() % ACCENTS.size()] if tint.a < 0.5 else Color(tint.r, tint.g, tint.b), y)


func _leafy(u: float, v: float, scale: float, y := 0.0) -> void:
	var r := rng.randf()
	if r < 0.14:
		_tree("pine", u, v, scale * 1.05, PINE.lerp(GREENS[3], rng.randf() * 0.5), y)
	elif r < 0.32:
		_tree("broadleaf", u, v, scale, ACCENTS[rng.randi() % ACCENTS.size()], y)
	else:
		_tree("broadleaf", u, v, scale, GREENS[rng.randi() % GREENS.size()], y)


## A generated prop (TownProps) standing on the ground at (u, v); detailed mesh only where the terrace can see it close.
func _prop(name: String, u: float, v: float, yaw: float, scale := 1.0, opts := {}, y := 0.0) -> bool:
	if not TownProps.has(name):
		return false
	var xf := XF(u, v, yaw, y)
	xf.basis = xf.basis.scaled(Vector3(scale, scale * (opts.get("tall", 1.0) as float), scale))
	if not opts.has("seed"):
		opts["seed"] = rng.randf() * 10.0
	var d := Vector2(u, v).length()
	TownProps.place(m, name, xf, opts.get("near", 85.0 if d < 150.0 else 0.0), opts)
	houses += 1
	return true


func _house_tints() -> Dictionary:
	var roof: Color = HouseBuilder.ROOFS[[0, 1, 1, 2, 4, 4][rng.randi() % 6]].lerp(Color(0.45, 0.47, 0.52), rng.randf() * 0.5)
	return {"roof_tint": roof, "wall_tint": HouseBuilder.WALLS[rng.randi() % HouseBuilder.WALLS.size()]}


func _in(r: Array, u: float, v: float, pad := 0.0) -> bool:
	return u > r[0] - pad and u < r[2] + pad and v > r[1] - pad and v < r[3] + pad


# ---------------------------------------------------------------- build

func _build(host: Meadow) -> void:
	m = host
	rng.seed = 5
	var sd := sun_dir()
	F = Vector3(sd.x, 0, sd.z).normalized()
	R = F.cross(Vector3.UP).normalized()
	frame = Basis(R, Vector3.UP, -F)
	hill_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	hill_noise.seed = 11
	hill_noise.frequency = 0.0022
	hill_noise.fractal_octaves = 4
	mask = Image.create(1024, 1024, false, Image.FORMAT_RGBA8)
	mask.fill(Color(0, 0, 0, 1))
	ground_mat = ShaderMaterial.new()
	ground_mat.shader = m._shader(TownToon.code(GROUND))
	_terrace()
	_blocks()
	_precinct()
	_waterside()
	_town_wall()
	_countryside()
	_ground_and_water()
	var tris := 0
	for key: Vector2i in chunks:
		var centre := Vector2(key.x + 0.5, key.y + 0.5) * 110.0
		var geo: TownGeo = chunks[key]
		geo.merge_into(m, centre.length() < 300.0, {"ground": ground_mat})
		tris += geo.tris
	# trees: full detail and shadows near, lighter meshes far off
	var seed := 3
	for kind: String in trees:
		if OS.get_environment("TOWN_NOTREES") == "1":
			break
		var near: Array = [[], []]
		var far: Array = [[], []]
		for it: Array in trees[kind]:
			((near if (it[2] as float) < 150.0 else far)[rng.randi() % 2] as Array).append(it)
		for k in 2:
			seed += 1
			tris += TreeBuilder.scatter(m, kind, seed, 1.0, near[k], sd, true)
			tris += TreeBuilder.scatter(m, kind, seed + 20, 0.45, far[k], sd, false)
	_sky()
	_lens_and_shadows()
	TownToon.outline(m)
	if OS.get_environment("TOWN_PROPTEST") == "1":
		# every generated prop in a row above the terrace, for looking at the surface shader
		var x := -40.0
		for name: String in TownProps.KIND:
			if TownProps.has(name):
				TownProps.place(m, name, Transform3D(Basis(Vector3.UP, 0.6), Vector3(x, 0.0, -40.0 if x < 60.0 else -60.0)), 300.0, {"seed": x})
				x += 14.0
	if OS.get_cmdline_user_args().has("--townstats"):
		print("town: %d buildings, %d chunks, %d trees, %d triangles" % [houses, chunks.size(), (trees["broadleaf"] as Array).size() + (trees["willow"] as Array).size() + (trees["pine"] as Array).size(), tris])


func _sky() -> void:
	var cn := FastNoiseLite.new()
	cn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	cn.seed = 4
	cn.frequency = 0.009
	cn.fractal_octaves = 5
	cn.fractal_gain = 0.52
	var ct := NoiseTexture2D.new()
	ct.width = 512
	ct.height = 512
	ct.seamless = true
	ct.generate_mipmaps = true
	ct.noise = cn
	(m.environment.sky.sky_material as ShaderMaterial).set_shader_parameter("cloud_tex", ct)
	# `-- --hdrisky[=0..1]`: cloud shapes from the Poly Haven sunset panorama, turned so its sun sits on ours
	var mix_amount := 0.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--hdrisky"):
			mix_amount = float(arg.get_slice("=", 1)) if arg.contains("=") else 0.8
	if mix_amount <= 0.0:
		return
	var tex: Texture2D = load("res://assets/world/polyhaven/belfast_sunset_puresky/belfast_sunset_puresky_4k.hdr")
	var img := tex.get_image()
	if img.is_compressed():
		img.decompress()
	img.resize(256, 128, Image.INTERPOLATE_BILINEAR)
	var best := 0.0
	var bx := 0
	for y in 80:
		for x in 256:
			var l := img.get_pixel(x, y).get_luminance()
			if l > best:
				best = l
				bx = x
	var sd := sun_dir()
	var sky_mat := m.environment.sky.sky_material as ShaderMaterial
	sky_mat.set_shader_parameter("pano", tex)
	sky_mat.set_shader_parameter("pano_turn", (bx / 256.0 - 0.5) * TAU - atan2(sd.x, -sd.z))
	sky_mat.set_shader_parameter("pano_mix", mix_amount)


func _lens_and_shadows() -> void:
	# the town has to read: sharp far focus, and sun shadows that reach across it
	for c in m.get_children():
		if c is WorldEnvironment and (c as WorldEnvironment).camera_attributes is CameraAttributesPractical:
			var lens := (c as WorldEnvironment).camera_attributes as CameraAttributesPractical
			lens.dof_blur_far_distance = 90.0
			lens.dof_blur_far_transition = 400.0
			lens.dof_blur_amount = 0.03
	# the light stands a little higher than the painted sun, or every street would lie in one long shadow
	var sd := sun_dir()
	m.sun.basis = Basis.looking_at(-Vector3(sd.x, 0.34, sd.z).normalized())
	m.sun.directional_shadow_max_distance = 420.0
	m.sun.directional_shadow_split_1 = 0.035
	m.sun.directional_shadow_split_2 = 0.11
	m.sun.directional_shadow_split_3 = 0.34
	m.sun.directional_shadow_blend_splits = true
	m.sun.directional_shadow_fade_start = 0.9
	# shadows were two thirds of the frame at 8192 px / 420 m / high-quality filter; this is a fifth of that cost
	m.sun.directional_shadow_max_distance = 260.0
	RenderingServer.directional_shadow_atlas_set_size(4096, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW)


# ---------------------------------------------------------------- the terrace

func _terrace() -> void:
	var geo := TownGeo.new()
	var floor_mat := TownMats.variant("paving", {"use_vertex_tint": false, "tint": Color(0.56, 0.62, 0.90), "rough_mul": 0.5, "macro": 0.55, "moss": 0.30})
	var e := terrace
	var fi := e - 0.6
	geo.quad("floor", Vector3(-fi, 0, fi), Vector3(fi, 0, fi), Vector3(fi, 0, -fi), Vector3(-fi, 0, -fi), Vector2(-fi, fi), Vector2(fi, fi), Vector2(fi, -fi), Vector2(-fi, -fi), Color.WHITE)
	# a border of long stone slabs round the paving (still flat, y = 0)
	for k in 4:
		var bx := Basis(Vector3.UP, k * PI * 0.5)
		geo.quad("kerb", bx * Vector3(-e, 0, -fi), bx * Vector3(e, 0, -fi), bx * Vector3(e, 0, -e), bx * Vector3(-e, 0, -e) if false else bx * Vector3(-e, 0, -e), Vector2(-e, 0), Vector2(e, 0), Vector2(e, 0.6), Vector2(-e, 0.6), Color.WHITE)
	# the keep it stands on: fitted stone, a broader foot, a band under the roof skirt
	var grey := Color(0.85, 0.85, 0.88)
	geo.box("stone", Transform3D(Basis.IDENTITY, Vector3(0, -DROP * 0.5 - 0.01, 0)), Vector3(e * 2.0, DROP, e * 2.0), grey, 15)
	geo.box("stone", Transform3D(Basis.IDENTITY, Vector3(0, -DROP + 2.0, 0)), Vector3(e * 2.0 + 1.6, 4.0, e * 2.0 + 1.6), grey, 31)
	geo.box("brick", Transform3D(Basis.IDENTITY, Vector3(0, -2.3, 0)), Vector3(e * 2.0 + 0.5, 0.5, e * 2.0 + 0.5), grey, 31 | 32)
	# a tiled skirt roof just under the parapet, so the nearest thing past the edge is real roof
	RoofBuilder.roof(geo, "roof_glazed", Transform3D(Basis.IDENTITY, Vector3(0, -1.75, 0)), e + 2.5, e + 2.5, 11.0, {"cut": 2.75, "lift": 0.55, "col": Color(0.30, 0.42, 0.66), "rows": 5, "aw": e, "bw": e, "thick": 0.2})
	# parapet: a low wall under a tile coping, stone posts at the corners
	var pe := e + 0.06
	var corners := [Vector3(-pe, 0, pe), Vector3(pe, 0, pe), Vector3(pe, 0, -pe), Vector3(-pe, 0, -pe)]
	for k in 4:
		HouseBuilder.wall(geo, corners[k], corners[(k + 1) % 4], 0.40, 0.36, "plaster", Color(0.80, 0.78, 0.78), Color(0.30, 0.42, 0.66), 0)
		var c: Vector3 = corners[k]
		geo.box("stone", Transform3D(Basis.IDENTITY, c + Vector3(0, 0.45, 0)), Vector3(0.62, 0.9, 0.62), grey, 15)
		if not TownProps.has("lantern_0"):
			RoofBuilder.roof(geo, "roof_glazed", Transform3D(Basis.IDENTITY, c + Vector3(0, 0.9, 0)), 0.48, 0.48, 0.36, {"hip": 0.48, "lod": 1, "rows": 2, "col": Color(0.30, 0.42, 0.66), "thick": 0.07, "aw": 0.31, "bw": 0.31, "p": 1.2, "ridge_h": 0.12})
	# the duelling ring: bands of pale stone set flush into the paving round a centre stone
	for band: Array in [[2.75, 3.05], [5.9, 6.05], [0.0, 0.55]]:
		var seg := 56
		for i in seg:
			var a0 := TAU * i / seg
			var a1 := TAU * (i + 1) / seg
			var d0 := Vector3(cos(a0), 0, sin(a0))
			var d1 := Vector3(cos(a1), 0, sin(a1))
			var r0: float = band[0]
			var r1: float = band[1]
			var lift := Vector3(0, 0.004, 0)
			geo.quad("inlay", d1 * r1 + lift, d0 * r1 + lift, d0 * r0 + lift, d1 * r0 + lift, Vector2(a1 * r1, 0), Vector2(a0 * r1, 0), Vector2(a0 * r1, r1 - r0), Vector2(a1 * r1, r1 - r0), Color.WHITE)
	# piers break the long run of the parapet; a stone lantern burns on each corner
	for k in 4:
		var bx := Basis(Vector3.UP, k * PI * 0.5)
		for along: float in [-e * 0.5, 0.0, e * 0.5]:
			geo.box("stone", Transform3D(bx, bx * Vector3(along, 0.36, -pe)), Vector3(0.50, 0.72, 0.50), grey, 15)
			geo.box("stone", Transform3D(bx, bx * Vector3(along, 0.76, -pe)), Vector3(0.62, 0.10, 0.62), grey, 31)
		var corner: Vector3 = bx * Vector3(pe, 0.0, -pe)
		if TownProps.has("lantern_0"):
			TownProps.place(m, "lantern_0", Transform3D(Basis(Vector3.UP, k * PI * 0.5 + 0.4).scaled(Vector3.ONE * 0.62), corner + Vector3(0, 0.9, 0)), 60.0, {"seed": float(k)})
			var lamp := OmniLight3D.new()
			lamp.light_color = Color(1.0, 0.58, 0.22)
			lamp.light_energy = 1.6
			lamp.omni_range = 5.5
			lamp.omni_attenuation = 1.4
			lamp.shadow_enabled = false
			lamp.position = corner * 0.93 + Vector3(0, 1.75, 0)
			m.add_child(lamp)
	var kerb_mat := TownMats.variant("stone", {"use_vertex_tint": false, "tint": Color(0.62, 0.66, 0.86), "rough_mul": 0.7, "uv_scale": 0.55, "moss": 0.5})
	var inlay_mat := TownMats.variant("stone", {"use_vertex_tint": false, "tint": Color(0.95, 0.95, 1.1), "bright": 1.35, "rough_mul": 0.55, "uv_scale": 0.8, "moss": 0.0, "grime": 0.0})
	geo.merge_into(m, true, {"floor": floor_mat, "kerb": kerb_mat, "inlay": inlay_mat})
	# old trees stand close under the walls; their crowns reach the parapet
	# (kept to the sides of the duel's view: the middle stays open to the water)
	var green := Color(0.20, 0.50, 0.14, 1.0)
	var deep := Color(0.10, 0.36, 0.16, 1.0)
	var gold := Color(0.92, 0.62, 0.12, 0.85)
	var fresh := Color(0.34, 0.56, 0.16, 0.5)
	var keep := Color(0.95, 0.42, 0.10, 0.45)          # the maple's own red, pulled toward amber
	for at: Array in [["willow_1", -14.0, 15.0, 11.0, fresh], ["maple_1", -47.0, 22.0, 17.0, deep], ["maple_0", -46.5, 60.0, 16.0, gold], ["willow_1", -44.0, 30.0, 12.0, fresh],
			["willow_1", -10.5, 28.0, 10.0, fresh], ["maple_1", 27.5, 36.0, 13.0, keep], ["maple_0", 30.0, 62.0, 15.0, green]]:
		_gtree(at[0], at[1], at[2], at[3], at[4])
	# built broadleaves stand nearest (their leaf sprays hold up at arm's length better than the sculpted crowns)
	for at: Array in [[-13.0, -15.0, 1.5, 0], [9.0, -19.0, 1.4, 1], [13.0, 25.0, 1.55, 0], [-50.0, 41.0, 2.3, 2], [15.0, 44.0, 1.8, 1]]:
		_tree("broadleaf", at[0], at[1], at[2], GREENS[at[3]])
	_tree("broadleaf", -3.0, -22.0, 1.5, ACCENTS[1])


# ---------------------------------------------------------------- blocks of houses

func _blocks() -> void:
	_paint(AVENUE[0], AVENUE[1], AVENUE[2], AVENUE[3], Color(1, 0, 0, 1))
	_paint(CANAL[0] - 6.0, CANAL[1], CANAL[2] + 6.0, CANAL[3], Color(1, 0, 0, 1))
	_paint(BASIN[0] - 7.0, BASIN[1] - 7.0, BASIN[2] + 7.0, BASIN[3] + 7.0, Color(1, 0, 0, 1))
	_paint(-12.0, -12.0, 12.0, 12.0, Color(1, 0, 0, 1))
	for r: Array in [
			[-330.0, -330.0, -44.0, 79.0], [-330.0, 79.0, -102.0, 330.0], [-10.0, -330.0, 15.0, -22.0], [-10.0, 24.0, 15.0, 79.0],
			[25.0, -330.0, 330.0, 79.0], [25.0, 222.0, 330.0, 330.0], [88.0, 79.0, 330.0, 222.0], [27.0, 84.0, 84.0, 138.0], [-102.0, 307.0, 25.0, 330.0]]:
		_split(r[0], r[1], r[2], r[3])


func _split(u0: float, v0: float, u1: float, v1: float) -> void:
	var w := u1 - u0
	var d := v1 - v0
	var big := maxf(w, d)
	if big <= rng.randf_range(30.0, 54.0) or (big < 62.0 and rng.randf() < 0.12):
		_block(u0 + 2.3, v0 + 2.3, u1 - 2.3, v1 - 2.3)
		return
	var t := rng.randf_range(0.38, 0.62)
	if w >= d:
		_split(u0, v0, u0 + w * t, v1)
		_split(u0 + w * t, v0, u1, v1)
	else:
		_split(u0, v0, u1, v0 + d * t)
		_split(u0, v0 + d * t, u1, v1)


func _block(u0: float, v0: float, u1: float, v1: float) -> void:
	var cu := (u0 + u1) * 0.5
	var cv := (v0 + v1) * 0.5
	if Vector2(cu, cv).length() > TOWN_R - 22.0 or u1 - u0 < 9.0 or v1 - v0 < 9.0:
		return
	var b := {"cu": cu, "cv": cv}
	if u1 - u0 >= v1 - v0:
		b["th"] = 0.0 if rng.randf() < 0.5 else PI
		b["hx"] = (u1 - u0) * 0.5
		b["hz"] = (v1 - v0) * 0.5
	else:
		b["th"] = PI * 0.5 if rng.randf() < 0.5 else -PI * 0.5
		b["hx"] = (v1 - v0) * 0.5
		b["hz"] = (u1 - u0) * 0.5
	b["lod"] = _lod(cu, cv)
	var s: float = b["hz"]
	var r := rng.randf()
	if s >= 9.0 and r < 0.10:
		_paint(u0, v0, u1, v1, Color(0, 1, 0, 1))
		_garden(b)
	elif s >= 9.0 and r < 0.15:
		_paint(u0 - 2.0, v0 - 2.0, u1 + 2.0, v1 + 2.0, Color(1, 0, 0, 1))
		_market(b)
	elif s >= 14.0 and r < 0.27:
		_paint(u0, v0, u1, v1, Color(1, 0, 0, 1))
		_temple(b)
	elif s >= 11.0 and r < 0.60:
		_paint(u0, v0, u1, v1, Color(0, 0, 1, 1))
		_compound(b)
	else:
		_paint(u0, v0, u1, v1, Color(0, 0, 1, 1))
		_rows(b)


func _buv(b: Dictionary, bx: float, bz: float) -> Vector2:
	var th: float = b["th"]
	return Vector2((b["cu"] as float) + bx * cos(th) + bz * sin(th), (b["cv"] as float) + bx * sin(th) - bz * cos(th))


func _bxf(b: Dictionary, bx: float, bz: float, yaw: float, y := 0.0) -> Transform3D:
	var at := _buv(b, bx, bz)
	return XF(at.x, at.y, (b["th"] as float) + yaw, y)


func _bgeo(b: Dictionary) -> TownGeo:
	return _geo(b["cu"], b["cv"])


func _btree(b: Dictionary, bx: float, bz: float, scale: float, kind := "") -> void:
	var at := _buv(b, bx, bz)
	if kind == "":
		_leafy(at.x, at.y, scale)
	else:
		_tree(kind, at.x, at.y, scale, WILLOW if kind == "willow" else (PINE if kind == "pine" else GREENS[rng.randi() % GREENS.size()]))


func _style(lod: int, rich := false) -> Dictionary:
	var o := {"lod": lod, "rng": rng}
	var r := rng.randf()
	o["wall_col"] = HouseBuilder.WALLS[rng.randi() % HouseBuilder.WALLS.size()]
	o["wall"] = "plaster_old" if r < 0.22 else "plaster"
	var rr := rng.randf()
	if rich and rr < 0.45:
		o["roof"] = "roof_glazed"
		o["roof_col"] = HouseBuilder.TEAL.lerp(Color(0.2, 0.4, 0.7), rng.randf() * 0.5)
	elif rr < 0.14:
		o["roof"] = "roof_old"
		o["roof_col"] = Color(0.95, 0.82, 0.78)
	else:
		var pick := [0, 0, 0, 1, 1, 2, 3, 3, 4][rng.randi() % 9] as int
		o["roof_col"] = HouseBuilder.ROOFS[pick].lerp(Color(0.5, 0.5, 0.55), rng.randf() * 0.25)
	if rich and rng.randf() < 0.6:
		o["timber"] = "lacquer"
		o["timber_col"] = Color(1, 1, 1)
	else:
		o["timber_col"] = HouseBuilder.WOOD * rng.randf_range(0.75, 1.0)
	return o


func _rows(b: Dictionary) -> void:
	var hx: float = b["hx"]
	var hz: float = b["hz"]
	var lod: int = b["lod"]
	var geo := _bgeo(b)
	var sides := [1.0, -1.0] if hz >= 8.0 else [1.0]
	for side: float in sides:
		var x := -hx + rng.randf_range(0.3, 1.5)
		while x < hx - 5.0:
			var w := rng.randf_range(6.0, 11.0)
			if x + w > hx - 0.4:
				w = hx - 0.4 - x
			if w < 5.0:
				break
			var dep := rng.randf_range(4.8, minf(7.4, hz - 1.4)) if sides.size() == 2 else minf(rng.randf_range(5.5, 8.0), hz * 2.0 - 1.8)
			var o := _style(lod)
			var tall := rng.randf() < 0.17
			var h := rng.randf_range(5.2, 6.2) if tall else rng.randf_range(2.7, 3.6)
			o["hip"] = (0.55 if tall else (0.0 if rng.randf() < 0.75 else 0.45))
			o["over"] = rng.randf_range(0.6, 0.9)
			o["lift"] = 0.08 if not tall else 0.2
			var bz := side * (hz - dep * 0.5 - (o["over"] as float) - 0.15) if sides.size() == 2 else 0.0
			var at := _buv(b, x + w * 0.5, bz)
			var dist := Vector2(at.x, at.y).length()
			var pick: String = GEN_HOUSES[rng.randi() % GEN_HOUSES.size()]
			if dist < 170.0 and rng.randf() < (0.62 if dist < 110.0 else 0.3) and TownProps.has(pick):
				# a sculpted house among the built ones; it stands taller, so the roofline breaks
				var sc := clampf((w + 1.0) / 8.0, 0.82, 1.12) * rng.randf_range(0.92, 1.05)
				_prop(pick, at.x, at.y, (b["th"] as float) + PI * 0.5 * (rng.randi() % 4) + rng.randf_range(-0.04, 0.04), sc, _house_tints(), -0.12)
			else:
				HouseBuilder.house(geo, _bxf(b, x + w * 0.5, bz + rng.randf_range(-0.3, 0.0) * side, (0.0 if side > 0.0 else PI) + rng.randf_range(-0.03, 0.03)), w, dep, h, o)
				houses += 1
			x += w + (rng.randf_range(0.4, 1.4) if rng.randf() < 0.8 else rng.randf_range(3.0, 6.0))
	# back yards: fruit trees, the odd big one
	if sides.size() == 2 and hz > 9.5:
		var x := -hx + rng.randf_range(2.0, 7.0)
		while x < hx - 2.0:
			if rng.randf() < 0.7:
				_btree(b, x, rng.randf_range(-1.0, 1.0), rng.randf_range(0.55, 0.95))
			x += rng.randf_range(5.0, 12.0)


func _compound(b: Dictionary) -> void:
	var hx: float = b["hx"]
	var hz: float = b["hz"]
	var lod: int = b["lod"]
	var geo := _bgeo(b)
	var rich := rng.randf() < 0.4
	var wall_col := Color(0.86, 0.84, 0.80) if not rich else Color(1, 1, 1)
	var wall_key := "plaster" if not rich else "plaster_red"
	var cope := HouseBuilder.ROOFS[rng.randi() % 3]
	var ex := hx - 0.4
	var ez := hz - 0.4
	var pts := [Vector2(-ex, ez), Vector2(-1.7, ez), Vector2(1.7, ez), Vector2(ex, ez), Vector2(ex, -ez), Vector2(-ex, -ez), Vector2(-ex, ez)]
	for i in pts.size() - 1:
		if i == 1:
			continue          # the gate
		var a := _buv(b, (pts[i] as Vector2).x, (pts[i] as Vector2).y)
		var c := _buv(b, (pts[i + 1] as Vector2).x, (pts[i + 1] as Vector2).y)
		HouseBuilder.wall(geo, P(a.x, a.y), P(c.x, c.y), 2.5, 0.4, wall_key, wall_col, cope, lod)
	# gate: two posts under a small roof
	if lod < 2:
		var g := _bxf(b, 0.0, ez, 0.0)
		for sx: float in [-1.0, 1.0]:
			HouseBuilder._column(geo, "lacquer" if rich else "timber", g * Vector3(sx * 1.7, 0, 0), 0.16, 3.2, Color(1, 1, 1))
		RoofBuilder.roof(geo, "roof", g * Transform3D(Basis.IDENTITY, Vector3(0, 3.2, 0)), 2.9, 1.3, 0.85, {"lod": lod, "col": cope, "lift": 0.15, "aw": 1.8, "bw": 0.2, "wall": wall_key, "wall_col": wall_col})
	# the main hall at the back, facing the gate
	var o := _style(lod, rich)
	var w := minf(hx * 2.0 - 6.0, rng.randf_range(12.0, 18.0))
	var dep := rng.randf_range(6.8, 8.6)
	o["hip"] = 0.5
	o["over"] = 1.3
	o["lift"] = 0.28
	o["veranda"] = true
	HouseBuilder.house(geo, _bxf(b, 0.0, -ez + dep * 0.5 + 2.3, 0.0), w, dep, rng.randf_range(3.6, 4.4), o)
	houses += 1
	# wings along the sides
	if hx >= 12.5 and ez * 2.0 > dep + 13.0:
		var room := ez * 2.0 - dep - 7.5
		for sx: float in [-1.0, 1.0]:
			if rng.randf() < 0.85:
				var oo := _style(lod)
				oo["roof_col"] = o["roof_col"]
				oo["roof"] = o.get("roof", "roof")
				oo["over"] = 0.8
				var ww := minf(room, rng.randf_range(8.0, 11.0))
				HouseBuilder.house(geo, _bxf(b, sx * (ex - 3.6), ez - 2.0 - ww * 0.5, -sx * PI * 0.5), ww, 4.8, 3.0, oo)
				houses += 1
	# the yard
	_btree(b, rng.randf_range(-3.0, 3.0), ez * 0.25, rng.randf_range(0.8, 1.25))
	if rng.randf() < 0.5:
		_btree(b, -ex + 2.5, -ez + 2.5, rng.randf_range(0.7, 1.0), "pine")


func _garden(b: Dictionary) -> void:
	var hx: float = b["hx"]
	var hz: float = b["hz"]
	var geo := _bgeo(b)
	var n := int(hx * hz / 16.0) + 3
	for i in n:
		var bx := rng.randf_range(-hx + 2.0, hx - 2.0)
		var bz := rng.randf_range(-hz + 2.0, hz - 2.0)
		if Vector2(bx, bz).length() < 5.0:
			continue
		if rng.randf() < 0.25:
			_btree(b, bx, bz, rng.randf_range(0.9, 1.5), "shrub")
		else:
			_btree(b, bx, bz, rng.randf_range(0.8, 1.45), "willow" if rng.randf() < 0.2 else "")
	# a pavilion in the middle
	var o := {"lod": b["lod"], "rng": rng, "hip": 1.0, "over": 1.5, "lift": 0.45, "veranda": false, "roof": "roof_glazed", "roof_col": HouseBuilder.TEAL, "timber": "lacquer", "timber_col": Color(1, 1, 1), "wall": "plaster_red", "wall_col": Color(1, 1, 1), "rise": 2.6}
	HouseBuilder.house(geo, _bxf(b, 0, 0, 0), 4.4, 4.4, 2.8, o)
	houses += 1


func _market(b: Dictionary) -> void:
	var hx: float = b["hx"]
	var hz: float = b["hz"]
	var lod: int = b["lod"]
	var geo := _bgeo(b)
	var cloths := [Color(0.80, 0.30, 0.22), Color(0.85, 0.66, 0.30), Color(0.30, 0.44, 0.66), Color(0.50, 0.30, 0.52)]
	for sz: float in [-1.0, 1.0]:
		var x := -hx + 3.0
		while x < hx - 3.0:
			if rng.randf() < 0.8:
				var s := _bxf(b, x, sz * hz * 0.45, 0.0 if sz < 0 else PI)
				if lod < 2:
					for c: Vector3 in [Vector3(-1.5, 0, -1.0), Vector3(1.5, 0, -1.0), Vector3(-1.5, 0, 1.0), Vector3(1.5, 0, 1.0)]:
						HouseBuilder._column(geo, "timber", s * c, 0.07, 2.3, HouseBuilder.WOOD, 4)
					geo.box("planks", s * Transform3D(Basis.IDENTITY, Vector3(0, 0.45, 0)), Vector3(2.8, 0.9, 1.4), Color(0.8, 0.7, 0.6), 31)
				RoofBuilder.roof(geo, "roof_old", s * Transform3D(Basis.IDENTITY, Vector3(0, 2.3, 0)), 2.1, 1.6, 0.7, {"lod": maxi(lod, 1), "rows": 2, "col": cloths[rng.randi() % cloths.size()], "p": 1.1, "thick": 0.05, "aw": 1.5, "bw": 1.0, "ridge_h": 0.1})
			x += rng.randf_range(4.6, 7.0)
	# a hall on one end and a big tree
	var o := _style(lod, true)
	o["hip"] = 0.5
	o["over"] = 1.2
	o["lift"] = 0.25
	o["veranda"] = true
	if hx > 14.0:
		HouseBuilder.house(geo, _bxf(b, -hx + 5.0, 0.0, -PI * 0.5), minf(hz * 2.0 - 4.0, 14.0), 6.5, 4.0, o)
		houses += 1
	_btree(b, hx - 4.0, 0.0, 1.5)


func _temple(b: Dictionary) -> void:
	var hx: float = b["hx"]
	var hz: float = b["hz"]
	var lod: int = b["lod"]
	var geo := _bgeo(b)
	var ex := hx - 0.4
	var ez := hz - 0.4
	var red := Color(1, 1, 1)
	var cope := HouseBuilder.TEAL
	var pts := [Vector2(-ex, ez), Vector2(-2.6, ez), Vector2(2.6, ez), Vector2(ex, ez), Vector2(ex, -ez), Vector2(-ex, -ez), Vector2(-ex, ez)]
	for i in pts.size() - 1:
		if i == 1:
			continue
		var a := _buv(b, (pts[i] as Vector2).x, (pts[i] as Vector2).y)
		var c := _buv(b, (pts[i + 1] as Vector2).x, (pts[i + 1] as Vector2).y)
		HouseBuilder.wall(geo, P(a.x, a.y), P(c.x, c.y), 3.0, 0.5, "plaster_red", red, cope, lod)
	var o := {"lod": lod, "rng": rng, "roof": "roof_glazed", "roof_col": HouseBuilder.TEAL.lerp(Color(0.16, 0.36, 0.72), rng.randf()), "timber": "lacquer", "timber_col": red,
		"wall": "plaster_red", "wall_col": red, "lift": 0.45, "over": 1.7, "veranda": true, "top_hip": 0.5, "skirt": 1.5, "plinth": 0.9, "lit": 0.5}
	# gatehouse
	var go := o.duplicate()
	go["hip"] = 0.5
	go["veranda"] = false
	go["over"] = 1.2
	HouseBuilder.house(geo, _bxf(b, 0.0, ez, 0.0), 7.0, 3.2, 3.6, go)
	# the great hall: two storeys under two roofs
	var w := minf(ex * 2.0 - 9.0, rng.randf_range(17.0, 23.0))
	var dep := minf(ez * 2.0 - 14.0, rng.randf_range(10.5, 13.0))
	HouseBuilder.tiered(geo, _bxf(b, 0.0, -ez + dep * 0.5 + 3.4, 0.0), [[w, dep, 4.6], [w - 4.4, dep - 4.4, 3.6]], o)
	houses += 2
	for sx: float in [-1.0, 1.0]:
		_btree(b, sx * (ex - 3.0), ez - 4.0, rng.randf_range(0.95, 1.3), "pine")
		if rng.randf() < 0.7:
			_btree(b, sx * (ex - 3.5), 0.0, rng.randf_range(1.0, 1.5), "")


# ---------------------------------------------------------------- the tower precinct

func _precinct() -> void:
	var p := PRECINCT
	_paint(p[0] - 4.0, p[1] - 9.0, p[2] + 4.0, p[3] + 4.0, Color(1, 0, 0, 1))
	var cu := (p[0] + p[2]) * 0.5
	var cv := (p[1] + p[3]) * 0.5
	var geo := _geo(cu, cv)
	var red := Color(1, 1, 1)
	var cope := Color(0.20, 0.44, 0.70)
	# precinct wall with a gate toward the terrace
	var pts := [Vector2(cu - 4.0, p[1]), Vector2(p[0], p[1]), Vector2(p[0], p[3]), Vector2(p[2], p[3]), Vector2(p[2], p[1]), Vector2(cu + 4.0, p[1])]
	for i in pts.size() - 1:
		HouseBuilder.wall(geo, P((pts[i] as Vector2).x, (pts[i] as Vector2).y), P((pts[i + 1] as Vector2).x, (pts[i + 1] as Vector2).y), 3.6, 0.6, "plaster_red", red, cope, 0)
	var o := {"lod": 0, "rng": rng, "roof": "roof_glazed", "roof_col": cope, "timber": "lacquer", "timber_col": red, "wall": "plaster_red", "wall_col": red,
		"lift": 0.55, "over": 1.8, "veranda": true, "top_hip": 0.5, "skirt": 1.6, "plinth": 1.0, "lit": 0.6}
	HouseBuilder.tiered(geo, XF(cu, p[1], 0.0), [[9.0, 4.0, 4.4], [6.4, 2.6, 2.8]], o)
	# side halls and a rear hall
	for sx: float in [-1.0, 1.0]:
		var so := o.duplicate()
		so["hip"] = 0.5
		HouseBuilder.house(geo, XF(cu + sx * 19.5, cv - 6.0, -sx * PI * 0.5), 18.0, 7.0, 4.2, so)
		_tree("pine", cu + sx * 20.0, p[1] + 7.0, 1.3, PINE)
		_tree("broadleaf", cu + sx * 21.0, p[3] - 6.0, 1.4, ACCENTS[1 if sx > 0 else 0])
	HouseBuilder.tiered(geo, XF(cu, p[3] - 8.0, 0.0), [[26.0, 9.0, 4.8], [21.0, 5.5, 3.4]], o)
	houses += 5
	# ---- the drum tower of the precinct on its stone base (sculpted; the built one stands in if it is missing)
	var bu := cu
	var bv := cv + 2.0
	geo.box("brick", XF(bu, bv, 0.0, 1.6), Vector3(23.0, 3.2, 23.0), Color(0.9, 0.9, 0.92), 31)
	geo.box("brick", XF(bu, bv - 13.5, 0.0, 0.8), Vector3(7.0, 1.6, 5.0), Color(0.9, 0.9, 0.92), 31)
	if not _prop("tower_0", bu, bv, 0.4, 1.25, {"roof_tint": Color(0.16, 0.40, 0.74), "wall_tint": Color(1, 1, 1), "near": 0.0}, 3.0):
		var tiers: Array = []
		for k in 7:
			tiers.append([16.4 - k * 1.55, 16.4 - k * 1.55, 6.6 - k * 0.38])
		var to := {"lod": 0, "rng": rng, "roof": "roof_glazed", "roof_col": Color(0.16, 0.40, 0.74), "timber": "lacquer", "timber_col": red, "wall": "plaster_red", "wall_col": red,
			"lift": 0.95, "over": 2.5, "veranda": false, "top_hip": 1.0, "top_rise": 7.5, "skirt": 2.1, "plinth": 0.0, "lit": 0.85, "thick": 0.24, "ridge_h": 0.34}
		HouseBuilder.tiered(geo, XF(bu, bv, 0.0, 3.2), tiers, to)
		houses += 7


# ---------------------------------------------------------------- canal, basin, bridges, island

func _waterside() -> void:
	# willows and lanterns along the quays
	var v := CANAL[1] + 20.0
	while v < CANAL[3] - 6.0:
		for side: float in [CANAL[0] - 2.2, CANAL[2] + 2.2]:
			if rng.randf() < 0.62 and Vector2(side, v).length() > 16.0:
				_gtree("willow_1", side + rng.randf_range(-0.6, 0.6), v + rng.randf_range(-3, 3), rng.randf_range(7.5, 11.0), Color(0.34, 0.56, 0.16, rng.randf_range(0.3, 0.6)))
		v += rng.randf_range(11.0, 18.0)
	for edge: Array in [[BASIN[0] - 3.0, BASIN[1], BASIN[0] - 3.0, BASIN[3]], [BASIN[2] + 3.0, BASIN[1] + 80.0, BASIN[2] + 3.0, BASIN[3]], [BASIN[0], BASIN[3] + 3.0, BASIN[2], BASIN[3] + 3.0]]:
		var n := int(Vector2(edge[2] - edge[0], edge[3] - edge[1]).length() / 15.0)
		for i in n:
			if rng.randf() < 0.7:
				var t := (i + rng.randf()) / n
				_gtree("willow_1" if rng.randf() < 0.75 else "maple_1", lerpf(edge[0], edge[2], t), lerpf(edge[1], edge[3], t), rng.randf_range(8.0, 11.5), Color(0.2, 0.5, 0.14, 1.0))
	# stone lanterns along the avenue and the quays
	if TownProps.has("lantern_0"):
		var lv := -150.0
		while lv < 150.0:
			for lu: float in [AVENUE[0] + 0.8, AVENUE[1 + 1] - 0.8, CANAL[0] - 4.6, CANAL[2] + 4.6]:
				if Vector2(lu, lv).length() > 14.0 and (lv < 78.0 or lu < 0.0) and lv < CANAL[3] - 4.0:
					TownProps.place(m, "lantern_0", XF(lu, lv, rng.randf() * TAU).scaled_local(Vector3.ONE * 0.9), 0.0, {"seed": rng.randf() * 9.0, "shadow": false})
			lv += 16.0
	# bridges over the canal, one hump each
	for bv: float in [46.0, -78.0, -190.0]:
		_bridge(CANAL[0] - 2.5, CANAL[2] + 2.5, bv, 5.0, 3.0)
	# the island in the basin: a walled garden with a red pavilion, reached by a long bridge
	var iu := -62.0
	var iv := 196.0
	var geo := _geo(iu, iv)
	geo.box("stone", XF(iu, iv, 0.0, WATER_Y * 0.5 + 0.05), Vector3(34.0, -WATER_Y + 0.1, 26.0), Color(0.85, 0.85, 0.88), 15)
	geo.quad("ground", P(iu - 17.0, iv - 13.0, 0.1), P(iu + 17.0, iv - 13.0, 0.1), P(iu + 17.0, iv + 13.0, 0.1), P(iu - 17.0, iv + 13.0, 0.1), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Color.WHITE)
	_paint(iu - 17.0, iv - 13.0, iu + 17.0, iv + 13.0, Color(0, 1, 0, 1))
	var o := {"lod": 1, "rng": rng, "roof": "roof_glazed", "roof_col": HouseBuilder.TEAL, "timber": "lacquer", "timber_col": Color(1, 1, 1), "wall": "plaster_red", "wall_col": Color(1, 1, 1),
		"lift": 0.6, "over": 1.8, "veranda": true, "top_hip": 1.0, "top_rise": 3.6, "skirt": 1.4, "plinth": 0.8, "lit": 0.8}
	if not _prop("gate_1", iu - 3.0, iv, 0.5, 1.0, {"roof_tint": HouseBuilder.TEAL, "wall_tint": Color(1, 1, 1), "near": 0.0}, 0.1):
		HouseBuilder.tiered(geo, XF(iu - 3.0, iv, 0.0, 0.1), [[9.0, 9.0, 3.8], [5.6, 5.6, 3.0]], o)
		houses += 2
	# ---- the beacon: the tall tower on a stone mole at the mouth of the basin, where the sun goes down behind it
	var mu := 13.0
	var mv := 132.0
	geo = _geo(mu, mv)
	geo.box("stone", XF(mu, mv, 0.0, WATER_Y * 0.5 + 0.3), Vector3(26.0, -WATER_Y + 0.6, 26.0), Color(0.85, 0.85, 0.88), 15)
	geo.quad("cobble", P(mu - 13.0, mv - 13.0, 0.6), P(mu + 13.0, mv - 13.0, 0.6), P(mu + 13.0, mv + 13.0, 0.6), P(mu - 13.0, mv + 13.0, 0.6), Vector2(0, 0), Vector2(26, 0), Vector2(26, 26), Vector2(0, 26), Color.WHITE)
	if not _prop("tower_1", mu, mv, 0.3, 1.0, {"roof_tint": Color(0.16, 0.40, 0.74), "wall_tint": Color(1, 1, 1), "near": 400.0}, 0.6):
		HouseBuilder.tiered(geo, XF(mu, mv, 0.0, 0.6), [[13.0, 13.0, 6.0], [11.0, 11.0, 5.5], [9.0, 9.0, 5.0], [7.0, 7.0, 4.5]], o)
	for at: Array in [[-10.0, -10.0], [10.5, 10.0], [-10.5, 9.5]]:
		_gtree("maple_0" if rng.randf() < 0.5 else "maple_1", mu + (at[0] as float), mv + (at[1] as float), rng.randf_range(8.0, 11.0), Color(0, 0, 0, 0), 0.6)
	# boats: moored along the canal and out on the basin
	for at: Array in [[-34.5, 34.0, 0.1], [-19.5, 58.0, 3.2], [-33.0, 70.0, 0.2], [-27.0, 96.0, 0.5], [-48.0, 128.0, 1.3], [-12.0, 150.0, 2.2], [-70.0, 160.0, 0.8], [-30.0, 215.0, 2.9],
			[4.0, 180.0, 1.0], [-80.0, 240.0, 0.3], [-20.0, 262.0, 2.0], [-35.5, -20.0, 0.0], [-19.0, -52.0, 3.1], [-34.0, -110.0, 0.1], [-45.0, 205.0, 1.9]]:
		if TownProps.has("boat_1"):
			var bxf := Transform3D(frame * Basis(Vector3.UP, at[2] as float).scaled(Vector3.ONE * rng.randf_range(1.5, 2.0)), P(at[0], at[1], WATER_Y - 0.12))
			TownProps.place(m, "boat_1", bxf, 80.0, {"seed": rng.randf() * 10.0, "shadow": false})
	# ---- on the slopes: a hill temple west of the water and a lookout on the eastern ridge
	_prop("house2_0", -235.0, 150.0, 1.2, 2.3, {"roof_tint": HouseBuilder.TEAL, "wall_tint": Color(1, 1, 1), "near": 0.0})
	_prop("tower_0", -262.0, 176.0, 0.0, 0.9, {"roof_tint": Color(0.2, 0.36, 0.7), "wall_tint": Color(1, 1, 1), "near": 0.0})
	_prop("gate_0", -205.0, 128.0, 2.0, 1.5, {"roof_tint": HouseBuilder.TEAL, "wall_tint": Color(1, 1, 1), "near": 0.0})
	_prop("gate_0", 215.0, 130.0, 0.6, 1.9, {"roof_tint": Color(0.2, 0.36, 0.7), "wall_tint": Color(1, 1, 1), "near": 0.0})
	_prop("house2_0", 150.0, 215.0, 2.6, 2.0, {"roof_tint": HouseBuilder.ROOFS[1], "wall_tint": Color(1, 1, 1), "near": 0.0})
	for k in 26:
		var a := rng.randf() * TAU
		var rr := rng.randf_range(10.0, 34.0)
		var c: Vector2 = [Vector2(-240.0, 155.0), Vector2(212.0, 132.0)][k % 2]
		_tree("pine" if rng.randf() < 0.6 else "broadleaf", c.x + cos(a) * rr, c.y + sin(a) * rr, rng.randf_range(1.2, 1.9), PINE if rng.randf() < 0.6 else GREENS[rng.randi() % 4])
	for at: Array in [[-13.0, -8.0], [12.0, 9.0], [13.0, -9.0], [-12.0, 9.0], [6.0, -10.0]]:
		_gtree("willow_1" if rng.randf() < 0.6 else "maple_0", iu + (at[0] as float), iv + (at[1] as float), rng.randf_range(9.0, 12.0), Color(0, 0, 0, 0), 0.1)
	_bridge(iu + 17.0, BASIN[2] + 1.5, iv, 4.0, 3.6)
	# across the water: a long hall on the far quay, and a drum tower over the western roofs
	var far_o := o.duplicate()
	far_o["lod"] = 1
	far_o["roof_col"] = Color(0.20, 0.36, 0.70)
	far_o["top_hip"] = 0.5
	far_o.erase("top_rise")
	HouseBuilder.tiered(_geo(-45.0, 322.0), XF(-45.0, 322.0, 0.0), [[44.0, 13.0, 6.5], [36.0, 8.0, 4.5]], far_o)
	var drum := far_o.duplicate()
	drum["roof_col"] = HouseBuilder.ROOFS[0]
	_geo(-118.0, 62.0).box("brick", XF(-118.0, 62.0, 0.0, 4.5), Vector3(20.0, 9.0, 14.0), Color(0.9, 0.9, 0.92), 31)
	if not _prop("gate_0", -118.0, 62.0, 0.0, 1.7, {"roof_tint": HouseBuilder.ROOFS[0], "wall_tint": Color(1, 1, 1), "near": 0.0}, 8.6):
		HouseBuilder.tiered(_geo(-118.0, 62.0), XF(-118.0, 62.0, 0.0, 9.0), [[16.0, 10.0, 4.6], [12.4, 6.4, 4.0], [9.0, 3.4, 3.2]], drum)
	houses += 5
	_paint(iu + 16.0, iv - 2.0, BASIN[2] + 2.0, iv + 2.0, Color(1, 0, 0, 1))


## A humped stone bridge along u, from u0 to u1 at v.
func _bridge(u0: float, u1: float, v: float, width: float, rise: float) -> void:
	var geo := _geo((u0 + u1) * 0.5, v)
	var half := (u1 - u0) * 0.5
	var mid := (u0 + u1) * 0.5
	var n := 14
	var hw := width * 0.5
	var stone := Color(0.88, 0.88, 0.9)
	var rails: Array = [[], []]
	for i in n:
		var x0 := -half + 2.0 * half * i / n
		var x1 := -half + 2.0 * half * (i + 1) / n
		var t0 := rise * (1.0 - pow(x0 / half, 2.0)) + 0.12
		var t1 := rise * (1.0 - pow(x1 / half, 2.0)) + 0.12
		var span := half - 3.0
		var b0 := maxf((rise - 0.75) * (1.0 - pow(x0 / span, 2.0)), WATER_Y - 0.2) if absf(x0) < span else WATER_Y - 0.2
		var b1 := maxf((rise - 0.75) * (1.0 - pow(x1 / span, 2.0)), WATER_Y - 0.2) if absf(x1) < span else WATER_Y - 0.2
		geo.quad("cobble", P(mid + x0, v - hw, t0), P(mid + x1, v - hw, t1), P(mid + x1, v + hw, t1), P(mid + x0, v + hw, t0), Vector2(x0, 0), Vector2(x1, 0), Vector2(x1, width), Vector2(x0, width), Color.WHITE)
		geo.quad("stone", P(mid + x1, v - hw, b1), P(mid + x1, v - hw, t1), P(mid + x0, v - hw, t0), P(mid + x0, v - hw, b0), Vector2(x1, -b1), Vector2(x1, -t1), Vector2(x0, -t0), Vector2(x0, -b0), stone)
		geo.quad("stone", P(mid + x0, v + hw, b0), P(mid + x0, v + hw, t0), P(mid + x1, v + hw, t1), P(mid + x1, v + hw, b1), Vector2(x0, -b0), Vector2(x0, -t0), Vector2(x1, -t1), Vector2(x1, -b1), stone)
		geo.quad("stone", P(mid + x0, v - hw, b0), P(mid + x0, v + hw, b0), P(mid + x1, v + hw, b1), P(mid + x1, v - hw, b1), Vector2(x0, 0), Vector2(x0, width), Vector2(x1, width), Vector2(x1, 0), stone.darkened(0.3))
		if i == 0:
			(rails[0] as Array).append(P(mid + x0, v - hw + 0.18, t0))
			(rails[1] as Array).append(P(mid + x0, v + hw - 0.18, t0))
		(rails[0] as Array).append(P(mid + x1, v - hw + 0.18, t1))
		(rails[1] as Array).append(P(mid + x1, v + hw - 0.18, t1))
	for rail: Array in rails:
		# a stone curb, lacquered posts and a hand rail over it
		geo.bar("stone", rail, 0.30, 0.34, stone, -F)
		var top: Array = []
		for k in rail.size():
			var q: Vector3 = rail[k]
			top.append(q + Vector3(0, 1.05, 0))
			if k % 2 == 0 or k == rail.size() - 1:
				var ends := k == 0 or k == rail.size() - 1
				HouseBuilder._column(geo, "stone" if ends else "lacquer", q, 0.20 if ends else 0.09, 1.55 if ends else 1.12, stone if ends else Color(1, 1, 1), 6)
				if ends:
					geo.box("stone", Transform3D(Basis.IDENTITY, q + Vector3(0, 1.62, 0)), Vector3(0.56, 0.16, 0.56), stone, 31)
		geo.bar("lacquer", top, 0.12, 0.12, Color(1, 1, 1), -F)
		var mid_rail: Array = []
		for q: Vector3 in top:
			mid_rail.append(q - Vector3(0, 0.45, 0))
		geo.bar("lacquer", mid_rail, 0.06, 0.06, Color(1, 1, 1), -F)


# ---------------------------------------------------------------- the town wall

func _town_wall() -> void:
	var n := 32
	var brick := Color(0.86, 0.84, 0.86)
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var p0 := Vector2(cos(a0), sin(a0)) * TOWN_R
		var p1 := Vector2(cos(a1), sin(a1)) * TOWN_R
		var geo := _geo(p0.x, p0.y)
		var water_gate := absf(p0.x - (CANAL[0] + CANAL[2]) * 0.5) < 30.0 and p0.y < 0.0
		HouseBuilder.wall(geo, P(p0.x, p0.y, WATER_Y if water_gate else 0.0), P(p1.x, p1.y, WATER_Y if water_gate else 0.0), 9.0 - (WATER_Y if water_gate else 0.0), 5.0, "brick", brick, Color(0.45, 0.45, 0.5), 2)
		if i % 4 == 0:
			# a gate tower astride the wall
			var o := {"lod": 1, "rng": rng, "roof": "roof", "roof_col": HouseBuilder.ROOFS[1], "timber": "lacquer", "timber_col": Color(1, 1, 1), "wall": "plaster_red", "wall_col": Color(1, 1, 1),
				"lift": 0.5, "over": 1.8, "veranda": false, "top_hip": 0.5, "skirt": 1.5, "plinth": 0.0, "lit": 0.5}
			geo.box("brick", XF(p0.x, p0.y, a0 + PI * 0.5, 5.5), Vector3(22.0, 11.0, 12.0), brick, 31)
			if not _prop("gate_1" if i % 8 == 0 else "gate_0", p0.x, p0.y, a0 + PI * 0.5, 1.9, {"roof_tint": HouseBuilder.ROOFS[1], "wall_tint": Color(1, 1, 1), "near": 0.0}, 10.6):
				HouseBuilder.tiered(geo, XF(p0.x, p0.y, a0 + PI * 0.5, 11.0), [[17.0, 8.0, 4.2], [13.0, 5.0, 3.4]], o)
				houses += 2


# ---------------------------------------------------------------- beyond the wall

## Copses and tree lines in the fields and up the first slopes, thickest where the terrace looks.
func _countryside() -> void:
	for k in 70:
		var a := rng.randf() * TAU
		var r := rng.randf_range(335.0, 720.0)
		var c := Vector2(sin(a), cos(a)) * r
		if (c.y < -100.0 and rng.randf() < 0.6) or c.y > r * 0.80:
			continue          # thinner behind the duel's view; none straight under the sun, where the fighters stand against it
		var n := rng.randi_range(5, 12)
		var line := rng.randf() < 0.4
		var dir := Vector2(cos(a + 1.3), sin(a + 1.3))
		for i in n:
			var q := c + (dir * (i - n * 0.5) * rng.randf_range(7.0, 11.0) if line else Vector2(rng.randf_range(-22.0, 22.0), rng.randf_range(-22.0, 22.0)))
			var pine := rng.randf() < 0.45
			_tree("pine" if pine else "broadleaf", q.x, q.y, rng.randf_range(1.1, 1.9), PINE.lerp(GREENS[3], rng.randf() * 0.5) if pine else (GREENS[rng.randi() % 4] if rng.randf() < 0.8 else ACCENTS[rng.randi() % 3]))


# ---------------------------------------------------------------- ground and water

## The land as one height field: lines every 5 m across the town (and exactly on the water's edges, where the
## cells are left out), spreading wider and wider out to the hills.
func _ground_mesh() -> void:
	var lines: Array[float] = []
	var x := 0.0
	var step := 5.0
	while x < 3400.0:
		lines.append(x)
		if x > 0.0:
			lines.append(-x)
		if x >= 345.0:
			step = minf(step * 1.32, 260.0)
		x += step
	for e: float in [CANAL[0], CANAL[2], BASIN[0], BASIN[2], CANAL[1], CANAL[3], BASIN[3]]:
		for i in range(lines.size() - 1, -1, -1):
			if absf(lines[i] - e) < 2.4:
				lines.remove_at(i)
		lines.append(e)
	lines.sort()
	var n := lines.size()
	var verts := PackedVector3Array()
	var nrms := PackedVector3Array()
	verts.resize(n * n)
	nrms.resize(n * n)
	var hs := PackedFloat32Array()
	hs.resize(n * n)
	for j in n:
		for i in n:
			hs[j * n + i] = H(lines[i], lines[j])
	for j in n:
		for i in n:
			var h := hs[j * n + i]
			verts[j * n + i] = R * lines[i] + F * lines[j] + Vector3(0, h - DROP, 0)
			var i0 := maxi(i - 1, 0)
			var i1 := mini(i + 1, n - 1)
			var j0 := maxi(j - 1, 0)
			var j1 := mini(j + 1, n - 1)
			var du := (hs[j * n + i1] - hs[j * n + i0]) / (lines[i1] - lines[i0])
			var dv := (hs[j1 * n + i] - hs[j0 * n + i]) / (lines[j1] - lines[j0])
			nrms[j * n + i] = (Vector3.UP - R * du - F * dv).normalized()
	var idx := PackedInt32Array()
	for j in n - 1:
		for i in n - 1:
			var cu := (lines[i] + lines[i + 1]) * 0.5
			var cv := (lines[j] + lines[j + 1]) * 0.5
			if _in(CANAL, cu, cv) or _in(BASIN, cu, cv):
				continue
			var a := j * n + i
			idx.append_array([a, a + n + 1, a + 1, a, a + n, a + n + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = nrms
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	ground_node = MeshInstance3D.new()
	ground_node.mesh = mesh
	ground_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.add_child(ground_node)


func _ground_and_water() -> void:
	var geo := TownGeo.new()
	_ground_mesh()
	# quay walls down to the water, and a kerb along the edge
	var stone := Color(0.82, 0.82, 0.86)
	var edges := [
		[CANAL[0], CANAL[1], CANAL[0], CANAL[3]], [CANAL[2], CANAL[3], CANAL[2], CANAL[1]],
		[CANAL[0], BASIN[1], BASIN[0], BASIN[1]], [BASIN[0], BASIN[1], BASIN[0], BASIN[3]], [BASIN[0], BASIN[3], BASIN[2], BASIN[3]],
		[BASIN[2], BASIN[3], BASIN[2], BASIN[1]], [BASIN[2], BASIN[1], CANAL[2], BASIN[1]]]
	for e: Array in edges:
		var a := Vector2(e[0], e[1])
		var b := Vector2(e[2], e[3])
		var len := a.distance_to(b)
		geo.quad("stone", P(a.x, a.y, WATER_Y - 0.3), P(b.x, b.y, WATER_Y - 0.3), P(b.x, b.y, 0.0), P(a.x, a.y, 0.0), Vector2(0, 1.6), Vector2(len, 1.6), Vector2(len, 0), Vector2(0, 0), stone)
		var out := (b - a).normalized().rotated(PI * 0.5) * 0.35
		var steps := maxi(1, int(len / 40.0))
		var pts: Array = []
		for k in steps + 1:
			var q := a.lerp(b, float(k) / steps) + out
			pts.append(P(q.x, q.y, 0.0))
		geo.bar("stone", pts, 0.34, 0.30, stone)
	# the ground material, with the mask the layout painted
	mask.resize(512, 512, Image.INTERPOLATE_BILINEAR)
	mask.resize(1024, 1024, Image.INTERPOLATE_BILINEAR)
	var gm := ground_mat
	gm.set_shader_parameter("mask", ImageTexture.create_from_image(mask))
	gm.set_shader_parameter("dirt_a", TownMats.tex("red_dirt_mud_01", "diff"))
	gm.set_shader_parameter("dirt_n", TownMats.tex("red_dirt_mud_01", "nor_gl"))
	gm.set_shader_parameter("cob_a", TownMats.tex("cobblestone_floor_08", "diff"))
	gm.set_shader_parameter("cob_n", TownMats.tex("cobblestone_floor_08", "nor_gl"))
	gm.set_shader_parameter("cob_arm", TownMats.tex("cobblestone_floor_08", "arm"))
	gm.set_shader_parameter("axis_u", Vector2(R.x, R.z))
	gm.set_shader_parameter("axis_v", Vector2(F.x, F.z))
	gm.set_shader_parameter("extent", EXT)
	gm.set_shader_parameter("town_r", TOWN_R)
	geo.merge_into(m, false, {"ground": gm})
	ground_node.material_override = gm
	# water
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.012
	noise.fractal_octaves = 4
	var waves := NoiseTexture2D.new()
	waves.width = 512
	waves.height = 512
	waves.seamless = true
	waves.as_normal_map = true
	waves.bump_strength = 5.0
	waves.generate_mipmaps = true
	waves.noise = noise
	var wm := ShaderMaterial.new()
	wm.shader = m._shader(TownToon.code(WATER))
	wm.set_shader_parameter("sun_dir", sun_dir())
	wm.set_shader_parameter("waves", waves)
	var wgeo := TownGeo.new()
	for r: Array in [CANAL, BASIN]:
		wgeo.quad("water", P(r[0], r[1], WATER_Y), P(r[2], r[1], WATER_Y), P(r[2], r[3], WATER_Y), P(r[0], r[3], WATER_Y), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Color.WHITE)
	wgeo.merge_into(m, false, {"water": wm})
