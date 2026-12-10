class_name DuelFx
extends Node3D
## The fight's effects: blade trails and blade sheen, sparks, impact stars and rings, dust, the brush
## slash, the glass shatter and the screen grade (slow motion, paying back, impact frames).
## Everything is pooled; no node is created during play. Events only rewrite pooled meshes and uniforms.
##
## Dusk look (effects revision 2): light and the fighters' own colours; ink only as the brush's edge. The
## cloaks shed petals (fx/hem_petals.gd); nothing burns. Earlier note, still true for the hot parts:
## dark ink plus one hot colour. Hot parts are HDR (above 1) so the environment's
## glow picks them up; nothing is additive white. The `--ink` look keeps its flat red-and-black versions.
##
## Self-test without touching the match code: `--fxdemo=clash` (or `wound`, `heavy`, `all`) fires the
## named effects at 1.8 s between the two blades, `--fxdemo-at=<s>` moves that moment.

const FLARE := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec3 color : source_color = vec3(1.0);
uniform float t = 0.0;         // 0..1 through the effect's life
uniform int kind = 0;          // 0 clash star, 1 ring, 2 one long streak
uniform float angle = 0.0;
uniform float size = 1.0;
uniform float plain = 0.0;      // 1: ink and one hot colour (dusk); 0: every flash a stroke of red (ink look)
void vertex() {
	vec2 v = VERTEX.xy * size;
	float c = cos(angle);
	float s = sin(angle);
	v = vec2(c * v.x - s * v.y, s * v.x + c * v.y);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	VERTEX = vec3(v, 0.0);
}
float arm(vec2 p, float w) {
	return clamp(1.0 - abs(p.y) / max(w * (1.0 - abs(p.x)), 0.0001), 0.0, 1.0) * step(abs(p.x), 1.0);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float a = 0.0;
	float dark = 0.0;          // ink drawn under the light, so the flash reads against a bright sky
	float grow = 1.0 - (1.0 - t) * (1.0 - t);
	float r = length(p);
	if (kind == 0) {
		vec2 q = p / mix(0.35, 1.0, grow);
		vec2 d = vec2(q.x + q.y, q.y - q.x) * 0.7071;
		// a hot point, one long glint through it, a shorter one across, two stubs between
		a = max(arm(q, 0.040 * (1.0 - t)), arm(q.yx * vec2(1.0, 1.9), 0.040 * (1.0 - t)) * 0.8);
		a = max(a, max(arm(d * 2.6, 0.05 * (1.0 - t)), arm(d.yx * 2.6, 0.05 * (1.0 - t))) * 0.6);
		a = max(a, smoothstep(0.20 * (1.0 - t), 0.0, length(q)));
		// the shock: a thin ink ring thrown out past the light, broken into dashes
		float ang = atan(p.y, p.x);
		float dash = step(0.35, fract(ang * 2.2 + angle));
		// the ink look throws nothing more; the dusk look is light only (an ink ring here read as a bubble)
		dark = dash * 0.0;
	} else if (kind == 1) {
		float rr = mix(0.15, 0.92, grow);
		a = smoothstep(0.022 * (1.0 - t) + 0.004, 0.0, abs(r - rr)) * 0.75;
		dark = smoothstep(0.035, 0.010, abs(r - rr - 0.03)) * 0.7 * (1.0 - t) * plain;
	} else {
		vec2 q = p / vec2(mix(0.3, 1.0, grow), 1.0);
		a = arm(q, 0.034 * (1.0 - t * 0.7));
		dark = arm(q + vec2(0.0, 0.022), 0.05 * (1.0 - t * 0.7)) * 0.85 * plain;
	}
	a = a * a;
	float fade = 1.0 - t * t;
	vec3 hot = color * (1.6 + 3.4 * a * (1.0 - t)) + vec3(1.0) * a * a * 1.2 * (1.0 - t);
	vec3 lit = mix(vec3(0.85, 0.04, 0.03), hot, plain);
	float al = clamp(a, 0.0, 1.0);
	ALBEDO = mix(vec3(0.014, 0.010, 0.040), lit, clamp(al / max(al + dark, 0.0001), 0.0, 1.0));
	ALPHA = clamp(max(al, dark), 0.0, 1.0) * fade;
}
"""

const TRAIL := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform float soft = 0.0;       // 1: a pale ribbon with a hot leading edge (dusk); 0: a dry brush stroke (ink)
float hash(float p) { return fract(sin(p * 127.1) * 43758.5453); }
void fragment() {
	// UV.x = age along the trail (0 at the blade), UV.y = 0 toward the guard, 1 at the tip
	float age = UV.x;
	float v = UV.y;
	if (soft > 0.5) {
		// a streak along the path the blade's edge drew: the mesh only spans the last part of the blade,
		// and the streak's inner side climbs to the point's line as it ages, so it tapers to nothing
		float lower = 0.97 * pow(age, 0.55);
		float w = (v - lower) / max(1.0 - lower, 0.001);        // 0 on the inner side, 1 on the point's line
		float body = smoothstep(0.0, 0.30, w) * smoothstep(1.0, 0.94, v);
		float lead = smoothstep(0.35, 0.0, age);                 // just behind the steel: brightest
		float edge = smoothstep(0.45, 0.95, w);
		float fade = (1.0 - age) * (1.0 - age);
		ALBEDO = COLOR.rgb * (1.0 + 2.2 * lead * edge + 0.6 * edge);
		ALPHA = clamp(body * fade * (0.30 + 0.70 * edge) * min(1.0, COLOR.a * 1.6), 0.0, 1.0);
	} else {
		// a brush stroke: solid where the blade just was, breaking into dry bristle streaks as it ages
		float edge = smoothstep(0.0, 0.5, v);
		float bristle = hash(floor(v * 46.0)) * 0.7 + hash(floor(v * 190.0)) * 0.3;
		float wet = (1.0 - age) * (1.0 - age);
		ALBEDO = COLOR.rgb;
		ALPHA = clamp(edge * step(bristle, wet * 1.25) * min(1.0, COLOR.a * 6.0), 0.0, 1.0) * 0.92;
	}
}
"""

## The steel itself: a line of light along the blade, so the sword has width and an edge at any distance.
const SHEEN := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec3 color : source_color = vec3(1.0);
uniform float live = 0.0;       // 0 at rest, 1 while the cut is live
void fragment() {
	float x = UV.x;                 // 0 guard, 1 point
	float y = abs(UV.y * 2.0 - 1.0);
	float ends = smoothstep(0.0, 0.06, x) * smoothstep(1.0, 0.93, x);
	float core = smoothstep(0.34, 0.10, y);
	float halo = (1.0 - y) * (1.0 - y);
	float glint = smoothstep(0.10, 0.0, abs(x - fract(TIME * 0.45) * 1.6 + 0.3));
	vec3 steel = mix(vec3(0.86, 0.90, 1.0), color, 0.35);
	ALBEDO = steel * (1.15 + 1.5 * live + 1.6 * glint * core) * mix(0.9, 1.0, core);
	ALPHA = clamp(core * (0.70 + 0.30 * live) + halo * (0.10 + 0.30 * live), 0.0, 1.0) * ends;
}
"""

## The cut written on the picture: one loaded brush stroke along the blade's arc, ink with a hot core,
## wiped on in an instant, drying into bristle streaks; flecks of ink fly off it.
const SLASH := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled;
uniform vec3 color : source_color = vec3(1.0, 0.1, 0.05);
uniform float t = 0.0;
uniform float seed = 0.0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
void vertex() {
	// flecks carry their flight in NORMAL; the stroke's own vertices carry zero
	float fly = 1.0 - (1.0 - t) * (1.0 - t);
	VERTEX += NORMAL * fly + vec3(0.0, -0.25, 0.0) * t * t * step(0.5, UV2.x);
}
void fragment() {
	vec3 ink = vec3(0.012, 0.009, 0.034);
	float wipe = clamp(t * 16.0, 0.0, 1.0) * 1.08;
	if (UV2.x < 0.5) {
		float x = UV.x;
		float y = UV.y;                 // -1.5 .. 1.5; the full width of the stroke is |y| = 1
		// drawn in thin from where the blade came, swelling, pressed down on the target, a short flick off
		float prof = pow(max(sin(3.14159 * pow(x, 1.9)), 0.0), 0.80);
		float n_up = noise(vec2(x * 46.0, seed)) * 0.20 + noise(vec2(x * 190.0, seed + 3.0)) * 0.10;
		float n_dn = noise(vec2(x * 46.0, seed + 9.0)) * 0.20 + noise(vec2(x * 190.0, seed + 5.0)) * 0.10;
		float thin = 1.0 - 0.55 * smoothstep(0.50, 1.0, t);
		float w = prof * thin * (0.66 + 1.25 * (y > 0.0 ? n_up : n_dn));
		float aa = fwidth(y) * 1.2;
		float body = smoothstep(w + aa, w - aa, abs(y)) * step(0.004, prof);
		// dry brush: bristle lines run the length of the stroke and open up toward its thin start and with age
		float bristle = noise(vec2(x * 5.0 + seed, y * 34.0)) * 0.75 + noise(vec2(x * 21.0, y * 90.0 + seed)) * 0.25;
		float dry = (1.0 - smoothstep(0.0, 0.55, x)) * 0.70 + smoothstep(0.35, 1.0, t) * 0.95;
		float keep = smoothstep(dry - 0.04, dry + 0.04, bristle + 0.12);
		// the stroke is the fighter's colour: lit through its whole middle, white-hot on a thin ridge as it
		// lands, cooling to plain pigment; ink only where the brush's edge lies, so it reads on a bright sky
		float ridge = y + 0.16 * w * sin(x * 9.0 + seed);
		float flare = 1.0 - smoothstep(0.0, 0.45, t);
		float core = smoothstep(0.66 * w, 0.40 * w, abs(ridge));
		float white = smoothstep(0.14 * w, 0.03 * w, abs(ridge)) * smoothstep(0.25, 0.75, x);
		float rim = smoothstep(0.48 * w, 0.80 * w, abs(y));
		vec3 c = mix(color * (0.80 + 0.75 * flare), ink, rim * 0.92);
		c = mix(c, color * 0.22 + ink, (1.0 - core) * 0.75);
		c += vec3(1.0, 0.96, 0.9) * white * flare * 1.6;
		ALBEDO = c;
		ALPHA = body * max(keep, core * flare) * step(x, wipe);
	} else {
		// a fleck of ink: a drop pulled long by its flight; a few carry the colour
		vec2 q = UV * 2.0 - 1.0;
		float tail = mix(1.0, 0.35, smoothstep(-0.2, 1.0, q.x));
		float drop = step(length(vec2(q.x, q.y / tail)), 0.95);
		float h = fract(UV2.y * 7.31);
		ALBEDO = mix(ink, color * 1.1, step(0.55, h));
		ALPHA = drop * step(COLOR.r, wipe) * (1.0 - smoothstep(0.55 + 0.3 * h, 0.85 + 0.15 * h, t));
	}
}
"""

const SPARK := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
void fragment() {
	// a streak of burning steel: white-hot head (UV.y = 0), thin fading tail
	float x = abs(UV.x * 2.0 - 1.0);
	float along = UV.y;
	float w = mix(1.0, 0.25, along);
	float a = smoothstep(w, w * 0.35, x) * (1.0 - along * along);
	float head = smoothstep(0.30, 0.0, along) * smoothstep(0.7, 0.0, x);
	ALBEDO = COLOR.rgb * (1.0 + 0.45 * head);
	ALPHA = clamp(a, 0.0, 1.0) * COLOR.a;
}
"""

const DUST := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
varying float seed;
void vertex() {
	seed = float(INSTANCE_ID) * 3.7;
	mat4 bill = mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	bill = bill * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * bill;
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float n = noise(p * 2.3 + seed) * 0.6 + noise(p * 5.5 - seed) * 0.4;
	float a = smoothstep(1.0, 0.25, length(p) + (n - 0.5) * 0.7);
	// dust in low sun: lit warm from above, violet in its own shade
	ALBEDO = mix(vec3(0.34, 0.24, 0.44), vec3(1.0, 0.74, 0.66), clamp(0.5 - p.y * 0.6 + (n - 0.5) * 0.5, 0.0, 1.0));
	ALPHA = a * COLOR.a * 0.42;
}
"""

const SCREEN := """
shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_linear;
uniform float slow = 0.0;       // I am borrowing time
uniform float rival_slow = 0.0; // they are
uniform float debt = 0.0;       // I am paying back: I see them late
uniform float impact = 0.0;     // ink-and-paper frame on a wound
uniform float pulse = 0.0;
uniform float shatter = 0.0;    // the picture breaks like glass round `centre`: how far the shards have slid
uniform float crack = 0.0;      // how visible the crack lines are
uniform vec2 centre = vec2(0.5);
float h1(float n) { return fract(sin(n * 91.345 + 7.13) * 43758.5453); }
const float SECTORS = 7.0;
float edge_at(float i) { return i + (h1(mod(i, SECTORS) + 3.0) - 0.5) * 0.62; }
void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 d = uv - vec2(0.5);
	vec2 src = uv;
	float glass_dark = 0.0;
	float glass_line = 0.0;
	float glass_tilt = 0.0;
	if (shatter > 0.001 || crack > 0.001) {
		// Glass struck at one point: a few fine cracks run out from it and die away, one or two straight
		// breaks cross each wedge. Only the shards round the impact move, and only a little: the picture is
		// never doubled. Past about a third of the screen nothing happens at all.
		float asp = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
		vec2 q = (uv - centre) * vec2(asp, 1.0);         // square units: the screen's height is 1
		float r = length(q);
		float near = 1.0 - smoothstep(0.07, 0.33, r);
		if (r < 0.50) {
			float th = atan(q.y, q.x);
			float s = (th / 6.2831853 + 0.5) * SECTORS;
			s += (0.016 * sin(r * 19.0 + 1.3) + 0.007 * sin(r * 53.0)) * smoothstep(0.0, 0.12, r);   // cracks kink, they are not ruled
			float i0 = floor(s);
			if (s < edge_at(i0)) { i0 -= 1.0; } else if (s > edge_at(i0 + 1.0)) { i0 += 1.0; }
			float left = edge_at(i0);
			float right = edge_at(i0 + 1.0);
			float id = mod(i0, SECTORS);
			float id_r = mod(i0 + 1.0, SECTORS);
			float seg = 6.2831853 / SECTORS;
			float d_l = (s - left) * seg * r;
			float d_r = (right - s) * seg * r;
			float thm = ((left + right) * 0.5 / SECTORS - 0.5) * 6.2831853;
			vec2 dirm = vec2(cos(thm), sin(thm));
			vec2 perp = vec2(-dirm.y, dirm.x);
			float ha = h1(id + 11.0);
			float hb = h1(id + 23.0);
			float rho = dot(q, dirm) + (ha - 0.5) * 0.7 * dot(q, perp);
			float c1 = 0.050 + 0.05 * ha;
			float c2 = hb > 0.35 ? 0.13 + 0.09 * h1(id + 37.0) : 9.0;       // some wedges stay one long shard
			float ring = step(c1, rho) + step(c2, rho);
			float d_c = min(abs(rho - c1), abs(rho - c2));
			float lo = ring < 0.5 ? 0.0 : (ring < 1.5 ? c1 : c2);
			float hi = ring < 0.5 ? c1 : (ring < 1.5 ? min(c2, 0.30) : c2 + 0.14);
			vec2 qc = dirm * (lo + hi) * 0.5;
			float h = h1(id * 7.0 + ring * 13.0 + 1.0);
			float h2 = h1(id * 5.0 + ring * 3.0 + 41.0);
			float h3 = h1(id * 3.0 + ring * 17.0 + 67.0);
			float k = shatter * near;
			// the shard's own move: a short way out along its wedge and a small turn
			float slide = k * (0.004 + 0.016 * h);
			float turn = k * (h2 - 0.5) * 0.16;
			float cs = cos(-turn);
			float sn = sin(-turn);
			vec2 rel = q - qc - dirm * slide - perp * (h3 - 0.5) * k * 0.010;
			vec2 qs = qc + vec2(cs * rel.x - sn * rel.y, sn * rel.x + cs * rel.y);
			src = centre + qs / vec2(asp, 1.0);
			src = 1.0 - abs(1.0 - abs(src));       // a shard slid in from beyond the picture mirrors the edge
			// each crack runs its own length, thinning as it goes; cross breaks only live near the centre
			float reach_l = 0.17 + 0.20 * h1(id + 51.0);
			float reach_r = 0.17 + 0.20 * h1(id_r + 51.0);
			float run_l = 1.0 - smoothstep(reach_l * 0.45, reach_l, r);
			float run_r = 1.0 - smoothstep(reach_r * 0.45, reach_r, r);
			float run_c = 1.0 - smoothstep(0.16, 0.26, r);
			float px = SCREEN_PIXEL_SIZE.y;
			float lw = px * 1.3;
			// where shards part, a sliver of dark; right on every crack one fine bright line
			float gap = k * (0.0004 + 0.0022 * h * h);
			float de = min(min(d_l + (1.0 - run_l), d_r + (1.0 - run_r)), d_c + (1.0 - run_c));
			glass_dark = smoothstep(gap, gap * 0.5, de) * step(0.0005, k) * 0.85;
			float line = max(max(smoothstep(gap + lw, gap + lw * 0.25, d_l) * run_l, smoothstep(gap + lw, gap + lw * 0.25, d_r) * run_r),
				smoothstep(gap + lw, gap + lw * 0.25, d_c) * run_c * 0.8);
			glass_line = line * crack * step(gap * 0.5, min(min(d_l, d_r), d_c) + 0.00001);
			// a facet turned a little to or from the light
			glass_tilt = (h - 0.5) * 0.16 * min(k, 1.0);
			// the point of impact: crushed white for an instant, with a short glint across it
			float star = smoothstep(0.022, 0.0, r) + smoothstep(0.004, 0.0, abs(q.y + q.x * 0.35)) * smoothstep(0.11, 0.0, r) * 0.8;
			glass_line = max(glass_line, star * crack * min(shatter, 1.0));
		}
	}
	float edge = smoothstep(0.22, 0.80, length(d * vec2(1.0, 0.8)) * 1.45);
	float split = (slow + rival_slow) * 0.010 * edge + debt * 0.004;
	vec2 sd = src - vec2(0.5);
	vec3 c = vec3(texture(screen, src + sd * split).r, texture(screen, src).g, texture(screen, src - sd * split).b);
	float l = dot(c, vec3(0.30, 0.59, 0.11));
	c = mix(c, mix(vec3(l), c, 0.50) * vec3(0.70, 0.92, 1.30), slow * 0.85);
	c = mix(c, mix(vec3(l), c, 0.55) * vec3(1.30, 1.02, 0.60), rival_slow * 0.75);
	c *= 1.0 - (slow + rival_slow) * 0.45 * edge;
	// Paying back: the world goes dim and narrow, and pulses.
	vec3 dim = vec3(l) * vec3(0.55, 0.45, 0.80) * (0.50 + 0.10 * pulse);
	c = mix(c, dim, debt * (0.35 + 0.60 * edge));
	// Impact frame.
	vec3 ink = mix(vec3(0.07, 0.04, 0.10), vec3(1.0, 0.96, 0.90), step(0.40, l));
	c = mix(c, ink, impact);
	// Glass.
	c *= 1.0 + glass_tilt;
	c = mix(c, vec3(0.035, 0.020, 0.075), glass_dark);
	c = mix(c, vec3(1.0, 0.99, 0.96), clamp(glass_line, 0.0, 1.0));
	COLOR = vec4(c, 1.0);
}
"""

const TRAIL_LIFE := 0.20           # ink look: a wide dry brush stroke from mid-blade to the point
const STREAK_LIFE := 0.12          # dusk look: a narrow streak on the path of the last part of the edge
const STREAK_FROM := 0.80          # where along the blade the streak's mesh starts (1 = the point)
const PLAYER_PETAL := Color(0.75, 0.06, 0.05)
const RIVAL_PETAL := Color(0.86, 0.84, 0.78)
const TRAIL_SUB := 4               # smooth points added between two recorded blade positions
const SPARK_MAX := 220
const SLASH_SEGS := 56
const SLASH_FLECKS := 18
const FLOOR_Y := 0.0
const INK := Color(0.012, 0.009, 0.034)

var screen: ShaderMaterial
var _flare_shader: Shader
var _flares: Array = []           # [MeshInstance3D, material, age, life]
var _dust: Array[CPUParticles3D] = []
var _dust_i := 0
var _trails: Array = []           # {skin, color, pts: [[base, tip, age, strength]], mesh, sheen, sheen_mat, last, live}
var _trail_shader: Shader
var _sheen_shader: Shader
var _slashes: Array = []          # [MeshInstance3D, material, age, life]
var _slash_i := 0
var _grade := {"slow": 0.0, "rival_slow": 0.0, "debt": 0.0, "impact": 0.0}
var _goal := {"slow": 0.0, "rival_slow": 0.0, "debt": 0.0}
var _clock := 0.0
var _shatter_t := 9.0
var _shatter_amount := 0.0
var _rng := RandomNumberGenerator.new()
# sparks: simulated here (they arc, fall and bounce on the floor), drawn by one MultiMesh
var _spark_mm: MultiMesh
var _spark_pos := PackedVector3Array()
var _spark_vel := PackedVector3Array()
var _spark_age := PackedFloat32Array()
var _spark_life := PackedFloat32Array()
var _spark_hits := PackedInt32Array()
var _spark_col: Array[Color] = []
var _spark_i := 0
var _spark_live := 0
var _petals: Array[HemPetals] = []     # one per cloak (dusk look)
var _flash: OmniLight3D           # the one pooled light: steel meeting steel lights the fighters for an instant
var _flash_power := 0.0
var _pace := 1.0
var _slash_fresh := 9.0           # seconds since the last stroke was laid
var _demo := ""
var _demo_at := 1.8
var _demo_done := false
var audio: DuelAudio              # AUDIO: the sound of everything below (audio/duel_audio.gd); fed at the "AUDIO" lines


func _ready() -> void:
	_rng.seed = 11
	_flare_shader = Shader.new()
	_flare_shader.code = FLARE
	_trail_shader = Shader.new()
	_trail_shader.code = TRAIL
	_sheen_shader = Shader.new()
	_sheen_shader.code = SHEEN
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--fxdemo="):
			_demo = arg.trim_prefix("--fxdemo=")
		if arg.begins_with("--fxdemo-at="):
			_demo_at = float(arg.trim_prefix("--fxdemo-at="))
	for i in 14:
		var mi := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(2, 2)
		mi.mesh = quad
		var m := ShaderMaterial.new()
		m.shader = _flare_shader
		mi.material_override = m
		mi.visible = false
		mi.extra_cull_margin = 8.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_flares.append([mi, m, 0.0, 0.0])
	_build_slashes()
	_build_sparks()
	_build_dust()
	_flash = OmniLight3D.new()
	_flash.omni_range = 3.2
	_flash.omni_attenuation = 1.6
	_flash.shadow_enabled = false
	_flash.light_specular = 0.3
	_flash.visible = false
	add_child(_flash)
	audio = DuelAudio.new()       # AUDIO: starts the ambience and the music, reads the bout from our parent
	add_child(audio)
	# screen grade, under the HUD
	var layer := CanvasLayer.new()
	layer.layer = 0
	add_child(layer)
	var rect := ColorRect.new()
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = SCREEN
	screen = ShaderMaterial.new()
	screen.shader = shader
	rect.material = screen
	layer.add_child(rect)


func _build_slashes() -> void:
	var shader := Shader.new()
	shader.code = SLASH
	for i in 4:
		var mi := MeshInstance3D.new()
		mi.mesh = ImmediateMesh.new()
		var m := ShaderMaterial.new()
		m.shader = shader
		m.render_priority = 4
		mi.material_override = m
		mi.visible = false
		mi.custom_aabb = AABB(Vector3(-500, -500, -500), Vector3(1000, 1000, 1000))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_slashes.append([mi, m, 0.0, 0.0])


func _build_sparks() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	quad.center_offset = Vector3(0, -0.5, 0)       # the head of the streak is the instance's origin
	var shader := Shader.new()
	shader.code = SPARK
	var m := ShaderMaterial.new()
	m.shader = shader
	m.render_priority = 2
	quad.material = m
	_spark_mm = MultiMesh.new()
	_spark_mm.transform_format = MultiMesh.TRANSFORM_3D
	_spark_mm.use_colors = true
	_spark_mm.mesh = quad
	_spark_mm.instance_count = SPARK_MAX
	var gone := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO)
	_spark_pos.resize(SPARK_MAX)
	_spark_vel.resize(SPARK_MAX)
	_spark_age.resize(SPARK_MAX)
	_spark_life.resize(SPARK_MAX)
	_spark_hits.resize(SPARK_MAX)
	_spark_col.resize(SPARK_MAX)
	for i in SPARK_MAX:
		_spark_mm.set_instance_transform(i, gone)
		_spark_mm.set_instance_color(i, Color(0, 0, 0, 0))
		_spark_life[i] = 0.0
		_spark_col[i] = Color.WHITE
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _spark_mm
	mmi.custom_aabb = AABB(Vector3(-500, -500, -500), Vector3(1000, 1000, 1000))
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


func _build_dust() -> void:
	var shader := Shader.new()
	shader.code = DUST
	for i in 5:
		var p := CPUParticles3D.new()
		p.emitting = false
		p.one_shot = true
		p.explosiveness = 0.9
		p.amount = 7
		p.lifetime = 0.7
		p.direction = Vector3.UP
		p.spread = 80.0
		p.initial_velocity_min = 0.5
		p.initial_velocity_max = 1.5
		p.gravity = Vector3(0, 0.5, 0)
		p.damping_min = 2.0
		p.damping_max = 3.0
		var ramp := Curve.new()
		ramp.add_point(Vector2(0, 0.35))
		ramp.add_point(Vector2(0.3, 0.85))
		ramp.add_point(Vector2(1, 1.0))
		p.scale_amount_curve = ramp
		var fade := Gradient.new()
		fade.set_color(0, Color(1, 1, 1, 0.9))
		fade.set_color(1, Color(1, 1, 1, 0.0))
		p.color_ramp = fade
		var quad := QuadMesh.new()
		quad.size = Vector2(0.42, 0.42)
		var m := ShaderMaterial.new()
		m.shader = shader
		quad.material = m
		p.mesh = quad
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(p)
		_dust.append(p)


func add_trail(skin: DuelSkin, color: Color) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = ImmediateMesh.new()
	var m := ShaderMaterial.new()
	m.shader = _trail_shader
	m.set_shader_parameter("soft", 1.0 if Meadow.dusk else 0.0)
	mi.material_override = m
	mi.custom_aabb = AABB(Vector3(-500, -500, -500), Vector3(1000, 1000, 1000))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var sheen := MeshInstance3D.new()
	sheen.mesh = ImmediateMesh.new()
	var sm := ShaderMaterial.new()
	sm.shader = _sheen_shader
	sm.set_shader_parameter("color", color)
	sm.render_priority = 1
	sheen.material_override = sm
	sheen.custom_aabb = AABB(Vector3(-500, -500, -500), Vector3(1000, 1000, 1000))
	sheen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sheen.visible = Meadow.dusk
	add_child(sheen)
	_trails.append({"skin": skin, "color": color, "pts": [], "mesh": mi.mesh, "sheen": sheen.mesh, "sheen_mat": sm, "last": Vector3.ZERO, "live": 0.0})
	audio.watch(skin)             # AUDIO: footsteps
	if Meadow.dusk:
		# the cloak's hem sheds petals: deep red leaves for the player, bone-white petals for the opponent.
		# AUDIO: nothing loops here (the fire crackle went with the burning hem); a wound's burst rustles once.
		var sk := skin.find_child("GeneralSkeleton", true, false) as Skeleton3D
		if sk == null:
			for node in skin.find_children("*", "Skeleton3D", true, false):
				sk = node as Skeleton3D
				break
		var petals := HemPetals.attach(sk, RIVAL_PETAL if skin.rival else PLAYER_PETAL)
		if petals != null and not _petals.has(petals):
			_petals.append(petals)


## The cloak nearest `at` throws a handful of petals (a wound, a hard step). Does nothing in the other looks.
func _petal_burst(at: Vector3, amount: int, push: Vector3, within := 1.6) -> HemPetals:
	var best: HemPetals = null
	var best_d := within
	for p in _petals:
		var d := Vector2(p.sound_at.x - at.x, p.sound_at.z - at.z).length()
		if d < best_d:
			best_d = d
			best = p
	if best != null:
		best.burst(amount, push)
	return best


func clear_trails() -> void:
	for tr: Dictionary in _trails:
		(tr["pts"] as Array).clear()


## kind: 0 star, 1 ring, 2 streak (angle in the screen plane). Kind 3 is the brush slash (see `slash`).
func flare(at: Vector3, kind: int, color: Color, size: float, life: float, angle := 0.0) -> void:
	if kind == 3:
		slash(at, angle, color, size, life)
		return
	audio.flare(at, kind, size)   # AUDIO: kind 1 = parry ring, kind 2 = a cut reaching a body
	if Meadow.dusk:
		if kind == 1:
			# a parry is steel on steel: a hard flash at the meeting point and a shower of sparks, no ring
			kind = 0
			size *= 0.72
			life = minf(life, 0.18)
			angle = _rng.randf() * 1.5
			_emit_sparks(at, Vector3.ZERO, color.lerp(Color(1.0, 0.8, 0.4), 0.6), 30, 1.3)
		if kind == 0:
			_flash.global_position = at
			_flash.light_color = Color(1.0, 0.74, 0.40)
			_flash_power = maxf(_flash_power, clampf(size, 0.4, 1.3) * 5.0)
		elif kind == 2:
			_petal_burst(at, 5, Vector3(0, 0.6, 0), 1.2)
	var best: Array = _flares[0]
	for f: Array in _flares:
		if not (f[0] as MeshInstance3D).visible:
			best = f
			break
		if float(f[2]) / maxf(float(f[3]), 0.001) > float(best[2]) / maxf(float(best[3]), 0.001):
			best = f
	var mi: MeshInstance3D = best[0]
	var m: ShaderMaterial = best[1]
	mi.global_position = at
	mi.visible = true
	m.set_shader_parameter("kind", kind)
	m.set_shader_parameter("plain", 1.0 if Meadow.dusk else 0.0)
	m.set_shader_parameter("color", color)
	m.set_shader_parameter("size", size)
	m.set_shader_parameter("angle", angle)
	m.set_shader_parameter("t", 0.0)
	best[2] = 0.0
	best[3] = life


## Burning steel thrown from `at` round `dir`: each spark arcs, falls, and bounces on the floor.
func sparks(at: Vector3, dir: Vector3, color: Color, amount := 22, speed := 1.0) -> void:
	audio.sparks(at, amount)      # AUDIO: steel on steel
	if OS.get_environment("FX_LOG") != "":
		print("fx sparks t=%.2f amount=%d" % [_clock, amount])
	_emit_sparks(at, dir, color, amount, speed)


func _emit_sparks(at: Vector3, dir: Vector3, color: Color, amount: int, speed: float) -> void:
	var all_round := dir.length() <= 0.01       # no direction given: they fly every way (a parry)
	var axis := dir.normalized() if not all_round else Vector3.UP
	var side := axis.cross(Vector3.RIGHT if absf(axis.x) < 0.9 else Vector3.UP).normalized()
	var side2 := axis.cross(side)
	var n := mini(int(amount * 2.0), 80)
	for k in n:
		var i := _spark_i
		_spark_i = (_spark_i + 1) % SPARK_MAX
		# most leave in a cone round `dir`; a few fly wide and fast
		var wide := _rng.randf() < 0.22
		var cone := _rng.randf() * (2.6 if all_round else (1.35 if wide else 0.75))
		var turn := _rng.randf() * TAU
		var v := (axis * cos(cone) + (side * cos(turn) + side2 * sin(turn)) * sin(cone))
		var sp := lerpf(2.2, 8.5, _rng.randf() * _rng.randf()) * speed * (1.5 if wide else 1.0)
		_spark_pos[i] = at + v * 0.02
		_spark_vel[i] = v * sp
		_spark_age[i] = 0.0
		_spark_life[i] = lerpf(0.35, 1.05, _rng.randf())
		_spark_hits[i] = 0
		if Meadow.dusk:
			# burning steel is gold whatever the caller's tint; the tint only leans it (red for a wound)
			# and each its own heat: some gold, most amber, some already orange
			var base := Color(1.0, 0.44, 0.05).lerp(Color(1.0, clampf(color.g, 0.24, 0.52), clampf(color.b * 0.4, 0.04, 0.20)), 0.45)
			_spark_col[i] = base.lerp(Color(1.0, 0.22, 0.02), _rng.randf() * 0.7)
		else:
			_spark_col[i] = Color(0.80, 0.04, 0.03) if (k % 2) == 0 else Color(0.03, 0.03, 0.035)   # flecks of red and of ink
	_spark_live = SPARK_MAX


func dust(at: Vector3, amount := 7) -> void:
	audio.dust(at)                # AUDIO: a hard footfall
	_petal_burst(at, 2, Vector3(0, 0.3, 0), 1.1)       # a hard step shakes a couple of petals loose
	var p := _dust[_dust_i]
	_dust_i = (_dust_i + 1) % _dust.size()
	p.global_position = at + Vector3(0, 0.08, 0)
	p.amount = amount
	p.restart()
	p.emitting = true


func impact_frame(amount := 1.0) -> void:
	_grade["impact"] = amount


## The cut written on the picture: one brush stroke through `at` (angle in the screen plane), bent along
## the arc the cutting blade has just drawn. A stroke at another angle (the second stroke of a heavy cut)
## crosses it, bent the other way. `size` 6.5 gives a stroke about 4 m long.
func slash(at: Vector3, angle: float, color: Color, size := 6.5, life := 0.60) -> void:
	audio.slash(at)               # AUDIO: a wounding cut
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	if OS.get_environment("FX_LOG") != "":
		print("fx slash t=%.2f angle=%.2f size=%.1f" % [_clock, angle, size])
	var right := cam.global_basis.x
	var up := cam.global_basis.y
	# a wound: the cloak nearest the cut loses a handful of petals, thrown the way the cut travels
	var cut_dir := (right * cos(angle) + up * sin(angle))
	var shed := _petal_burst(at, 12, cut_dir * 1.6 + Vector3(0, 0.5, 0))
	if shed != null:
		audio.play("cloth", shed.sound_at, -7.0)       # AUDIO: the cloak's rustle as the petals go
	var length := size * 0.33    # 6.5 gives 2.1 m, nearly all of it behind the target
	var anchor := Vector2.ZERO   # the stroke is laid through the target itself
	var kappa := 0.0
	var back := 0.84             # how much of the stroke lies behind the target: it lands there and flicks off
	# the blade path: the trail whose point has been moving fastest
	var best_pts: Array = []
	var best_score := 0.0
	for tr: Dictionary in _trails:
		var score := 0.0
		for p: Array in tr["pts"]:
			score += float(p[3])
		if score > best_score:
			best_score = score
			best_pts = tr["pts"]
	var fast: Array = []
	for p: Array in best_pts:
		if float(p[3]) > 0.05:
			var rel: Vector3 = (p[1] as Vector3) - at
			fast.append(Vector2(rel.dot(right), rel.dot(up)))
	var on_path := false
	if fast.size() >= 4:
		var c: Vector2 = fast[0]                    # where the point is now
		var b: Vector2 = fast[fast.size() / 2]
		var a: Vector2 = fast[fast.size() - 1]      # where the fast part of the cut began
		var chord := c - a
		var la := (b - a).length()
		var lb := (c - b).length()
		if chord.length() > 0.25 and la > 0.02 and lb > 0.02:
			kappa = 2.0 * (b - a).cross(c - b) / (la * lb * chord.length())
			var half := asin(clampf(kappa * chord.length() * 0.5, -0.9, 0.9))
			var tangent := chord.angle() + half     # the blade's heading at the moment of the cut
			if absf(angle_difference(tangent, angle)) < 0.8:
				on_path = true
				angle = tangent
	if not on_path:
		# no path to follow (or this is the crossing stroke): bend against the first stroke
		var s := -signf(kappa) if absf(kappa) > 0.01 else (1.0 if (_slash_i % 2) == 0 else -1.0)
		kappa = s * maxf(absf(kappa) * 0.6, 0.16)
	else:
		back = 0.86
	kappa = signf(kappa) * clampf(absf(kappa), 0.20, 1.25 / length)
	var s_item: Array = _slashes[_slash_i]
	_slash_i = (_slash_i + 1) % _slashes.size()
	var mi: MeshInstance3D = s_item[0]
	var m: ShaderMaterial = s_item[1]
	var mesh: ImmediateMesh = mi.mesh
	if not on_path and _slash_fresh < 0.08:
		# the second stroke of a heavy cut: a short one laid across the first, through the target
		back = 0.55
		length *= 0.62
	_slash_fresh = 0.0
	var half_w := 0.068 * size / 6.5
	mesh.clear_surfaces()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var prev_l := Vector3.ZERO
	var prev_r := Vector3.ZERO
	var centres: Array[Vector2] = []
	var tangents: Array[Vector2] = []
	for i in SLASH_SEGS + 1:
		var x := float(i) / SLASH_SEGS
		var s := (x - back) * length
		var th := angle + kappa * s
		var pt := anchor + Vector2(sin(th) - sin(angle), cos(angle) - cos(th)) / kappa
		var tg := Vector2(cos(th), sin(th))
		centres.append(pt)
		tangents.append(tg)
		var nrm := Vector2(-tg.y, tg.x) * half_w * 1.5
		var wl := at + right * (pt.x + nrm.x) + up * (pt.y + nrm.y)
		var wr := at + right * (pt.x - nrm.x) + up * (pt.y - nrm.y)
		if i > 0:
			var x0 := float(i - 1) / SLASH_SEGS
			_slash_vert(mesh, prev_l, Vector2(x0, 1.5), Vector2.ZERO, Vector3.ZERO, 0.0)
			_slash_vert(mesh, prev_r, Vector2(x0, -1.5), Vector2.ZERO, Vector3.ZERO, 0.0)
			_slash_vert(mesh, wl, Vector2(x, 1.5), Vector2.ZERO, Vector3.ZERO, 0.0)
			_slash_vert(mesh, prev_r, Vector2(x0, -1.5), Vector2.ZERO, Vector3.ZERO, 0.0)
			_slash_vert(mesh, wr, Vector2(x, -1.5), Vector2.ZERO, Vector3.ZERO, 0.0)
			_slash_vert(mesh, wl, Vector2(x, 1.5), Vector2.ZERO, Vector3.ZERO, 0.0)
		prev_l = wl
		prev_r = wr
	# flecks of ink thrown off the stroke, mostly to the outside of the bend and along the heading
	for f in SLASH_FLECKS:
		var x := lerpf(0.45, 0.97, _rng.randf())       # they fly off where the stroke lands
		var k := int(x * SLASH_SEGS)
		var tg := tangents[k]
		var nrm := Vector2(-tg.y, tg.x)
		var out := (-signf(kappa) if _rng.randf() < 0.7 else signf(kappa)) * lerpf(1.3, 4.5, _rng.randf() * _rng.randf()) * half_w
		var pt := centres[k] + nrm * out
		var long := lerpf(0.025, 0.085, _rng.randf() * _rng.randf()) * size / 6.5
		var wide := long * lerpf(0.25, 0.5, _rng.randf())
		var fly2 := tg * lerpf(0.15, 0.9, _rng.randf()) + nrm * signf(out) * lerpf(0.05, 0.45, _rng.randf())
		var fly := right * fly2.x + up * fly2.y
		var fseed := _rng.randf()
		var o := at + right * pt.x + up * pt.y
		var ax := (right * tg.x + up * tg.y) * long
		var ay := (right * nrm.x + up * nrm.y) * wide
		_slash_vert(mesh, o - ax - ay, Vector2(0, 0), Vector2(1.0, fseed), fly, x)
		_slash_vert(mesh, o + ax - ay, Vector2(1, 0), Vector2(1.0, fseed), fly, x)
		_slash_vert(mesh, o + ax + ay, Vector2(1, 1), Vector2(1.0, fseed), fly, x)
		_slash_vert(mesh, o - ax - ay, Vector2(0, 0), Vector2(1.0, fseed), fly, x)
		_slash_vert(mesh, o + ax + ay, Vector2(1, 1), Vector2(1.0, fseed), fly, x)
		_slash_vert(mesh, o - ax + ay, Vector2(0, 1), Vector2(1.0, fseed), fly, x)
	mesh.surface_end()
	m.set_shader_parameter("color", color)
	m.set_shader_parameter("seed", _rng.randf() * 40.0)
	m.set_shader_parameter("t", 0.0)
	mi.visible = true
	s_item[2] = 0.0
	s_item[3] = life


func _slash_vert(mesh: ImmediateMesh, at: Vector3, uv: Vector2, uv2: Vector2, fly: Vector3, along: float) -> void:
	mesh.surface_set_normal(fly)
	mesh.surface_set_color(Color(along, 0, 0, 1))
	mesh.surface_set_uv(uv)
	mesh.surface_set_uv2(uv2)
	mesh.surface_add_vertex(at)


## The picture breaks like glass round a point of the screen (0..1 across and down).
func shatter(centre: Vector2, amount := 1.0) -> void:
	_shatter_t = 0.0
	_shatter_amount = amount
	audio.shatter()               # AUDIO: the heavy cut and the glass
	screen.set_shader_parameter("centre", centre)


func grade(slow: float, rival_slow: float, debt: float) -> void:
	_goal["slow"] = slow
	_goal["rival_slow"] = rival_slow
	_goal["debt"] = debt
	audio.slow_motion(maxf(slow, rival_slow))     # AUDIO: borrowed time pitches the fight down


## `dt` is real time, `fight_dt` the fight's own (slow while time is borrowed, zero in hit-stop).
func update(dt: float, fight_dt: float) -> void:
	_clock += dt
	if _demo != "" and not _demo_done and _clock >= _demo_at:
		_demo_done = true
		_run_demo()
	for f: Array in _flares:
		var mi: MeshInstance3D = f[0]
		if not mi.visible:
			continue
		f[2] = float(f[2]) + maxf(fight_dt, dt * 0.25)
		var k := float(f[2]) / float(f[3])
		if k >= 1.0:
			mi.visible = false
		else:
			(f[1] as ShaderMaterial).set_shader_parameter("t", k)
	for f: Array in _slashes:
		var mi: MeshInstance3D = f[0]
		if not mi.visible:
			continue
		f[2] = float(f[2]) + maxf(fight_dt, dt * 0.5)       # the stroke lands even while the hit holds the fight still
		var k := float(f[2]) / float(f[3])
		if k >= 1.0:
			mi.visible = false
		else:
			(f[1] as ShaderMaterial).set_shader_parameter("t", k)
	_update_sparks(maxf(fight_dt, dt * 0.12))
	for key: String in _goal:
		_grade[key] = lerpf(_grade[key], _goal[key], clampf(dt * 10.0, 0.0, 1.0))
	_grade["impact"] = move_toward(_grade["impact"], 0.0, dt * 9.0)
	for key: String in _grade:
		screen.set_shader_parameter(key, _grade[key])
	screen.set_shader_parameter("pulse", sin(_clock * 9.0))
	# glass: breaks in an instant, the shards round the impact hang a moment and drop back; the cracks go last.
	# All of it is over in 0.45 s.
	_shatter_t += dt
	var st := _shatter_t
	var slide := 0.0
	var crack := 0.0
	if st < 0.45:
		if st < 0.035:
			slide = 1.0 - (1.0 - st / 0.035) * (1.0 - st / 0.035)
		elif st < 0.17:
			slide = 1.0 + 0.25 * (st - 0.035) / 0.135
		else:
			var back := clampf((st - 0.17) / 0.17, 0.0, 1.0)
			slide = 1.25 * (1.0 - back * back * (3.0 - 2.0 * back))
		crack = 1.0 - smoothstep(0.20, 0.45, st)
	screen.set_shader_parameter("shatter", slide * _shatter_amount)
	screen.set_shader_parameter("crack", crack * minf(_shatter_amount, 1.0))
	# the clash light: there for a few frames
	_slash_fresh += dt
	_flash_power = move_toward(_flash_power, 0.0, dt * 45.0)
	_flash.visible = _flash_power > 0.05
	_flash.light_energy = _flash_power
	# petals hang in the air while time is borrowed or the hit holds the fight still
	_pace = lerpf(_pace, clampf(fight_dt / maxf(dt, 0.0001), 0.12, 1.0), clampf(dt * 12.0, 0.0, 1.0))
	for p in _petals:
		p.pace = _pace
	var cam := get_viewport().get_camera_3d()
	for tr: Dictionary in _trails:
		_trail(tr, fight_dt)
		if Meadow.dusk and cam != null:
			_sheen(tr, cam.global_position, dt)
	audio.update(dt, fight_dt)    # AUDIO: settles this tick's events into sounds, runs loops and ducking


func _update_sparks(dt: float) -> void:
	if _spark_live <= 0:
		return
	var cam := get_viewport().get_camera_3d()
	var eye := cam.global_position if cam != null else Vector3(0, 1.6, 4)
	var gone := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO)
	var alive := 0
	for i in SPARK_MAX:
		var life := _spark_life[i]
		if life <= 0.0:
			continue
		var age := _spark_age[i] + dt
		if age >= life:
			_spark_life[i] = 0.0
			_spark_mm.set_instance_transform(i, gone)
			continue
		alive += 1
		_spark_age[i] = age
		var v := _spark_vel[i]
		v.y -= 13.0 * dt
		v *= 1.0 - minf(1.6 * dt, 0.5)
		var p := _spark_pos[i] + v * dt
		if p.y < FLOOR_Y + 0.012 and v.y < 0.0:
			# it strikes the stone and skips: loses most of its fall, scatters a little, burns out sooner
			p.y = FLOOR_Y + 0.012
			var hits := _spark_hits[i] + 1
			_spark_hits[i] = hits
			v.y = -v.y * (0.50 - 0.12 * hits) * (0.7 + 0.6 * fposmod(float(i) * 0.618, 1.0))
			v.x = v.x * 0.72 + (fposmod(float(i) * 0.371, 1.0) - 0.5) * 0.9
			v.z = v.z * 0.72 + (fposmod(float(i) * 0.733, 1.0) - 0.5) * 0.9
			_spark_life[i] = minf(life, age + 0.34 - 0.07 * hits)
		_spark_pos[i] = p
		_spark_vel[i] = v
		var heat := 1.0 - age / life
		var speed := v.length()
		var dir := v / maxf(speed, 0.001)
		var to_eye := (eye - p).normalized()
		var side := dir.cross(to_eye)
		side = side.normalized() if side.length() > 0.01 else Vector3.RIGHT
		var long := clampf(speed * 0.036, 0.022, 0.32)
		var wide := (0.023 if Meadow.dusk else 0.017) * (0.55 + 0.45 * heat) * (0.7 + 0.6 * fposmod(float(i) * 0.618, 1.0))
		# the streak's head is at p, its tail lies back along the flight
		_spark_mm.set_instance_transform(i, Transform3D(Basis(side * wide, dir * long, to_eye), p))
		var c := _spark_col[i]
		if Meadow.dusk:
			# gold while it burns, orange as it cools, a dull red coal at the end (brighter than white: the glow takes it)
			var hot := c * (1.15 + 0.5 * heat * heat)
			var warm := Color(1.0, 0.33, 0.04) * 1.1
			var coal := Color(0.55, 0.10, 0.03)
			var out := coal.lerp(warm, smoothstep(0.0, 0.35, heat)).lerp(hot, smoothstep(0.30, 0.85, heat))
			_spark_mm.set_instance_color(i, Color(out.r, out.g, out.b, smoothstep(0.0, 0.15, heat)))
		else:
			_spark_mm.set_instance_color(i, Color(c.r, c.g, c.b, smoothstep(0.0, 0.15, heat)))
	_spark_live = alive


func _trail(tr: Dictionary, dt: float) -> void:
	var skin: DuelSkin = tr["skin"]
	var pts: Array = tr["pts"]
	var mesh: ImmediateMesh = tr["mesh"]
	var trail_life := STREAK_LIFE if Meadow.dusk else TRAIL_LIFE
	if dt > 0.0:
		var tip := skin.blade_tip
		var speed := tip.distance_to(tr["last"]) / dt
		tr["last"] = tip
		for p: Array in pts:
			p[2] = float(p[2]) + dt
		var strength := clampf((speed - 4.5) / 7.0, 0.0, 1.0)
		if speed > 60.0:
			strength = 0.0           # a teleport (round reset), not a cut
		else:
			audio.blade(skin, tip, speed, dt)      # AUDIO: one whoosh per swing, from the point's speed
		pts.push_front([skin.blade_base.lerp(tip, STREAK_FROM if Meadow.dusk else 0.30), tip, 0.0, strength])
		while pts.size() > 1 and (float(pts[-1][2]) > trail_life or pts.size() > 48):
			pts.pop_back()
		tr["live"] = move_toward(float(tr["live"]), strength, dt * (14.0 if strength > float(tr["live"]) else 5.0))
	mesh.clear_surfaces()
	var live := false
	for p: Array in pts:
		if float(p[3]) > 0.02:
			live = true
	var n := pts.size()
	if n < 3 or not live:
		return
	var color: Color = tr["color"]
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in n:
		var p: Array = pts[i]
		var steps := TRAIL_SUB if i < n - 1 else 1
		var q: Array = pts[mini(i + 1, n - 1)]
		var pre: Array = pts[maxi(i - 1, 0)]
		var post: Array = pts[mini(i + 2, n - 1)]
		for j in steps:
			var u := float(j) / steps
			var base: Vector3 = p[0]
			var tip: Vector3 = p[1]
			if j > 0:
				base = base.cubic_interpolate(q[0], pre[0], post[0], u)
				tip = tip.cubic_interpolate(q[1], pre[1], post[1], u)
			var age := clampf(lerpf(float(p[2]), float(q[2]), u) / trail_life, 0.0, 1.0)
			mesh.surface_set_color(Color(color.r, color.g, color.b, lerpf(float(p[3]), float(q[3]), u)))
			mesh.surface_set_uv(Vector2(age, 0.0))
			mesh.surface_add_vertex(base)
			mesh.surface_set_uv(Vector2(age, 1.0))
			mesh.surface_add_vertex(tip)
	mesh.surface_end()


## A ribbon of light laid along the blade, turned to the camera.
func _sheen(tr: Dictionary, eye: Vector3, _dt: float) -> void:
	var skin: DuelSkin = tr["skin"]
	var mesh: ImmediateMesh = tr["sheen"]
	mesh.clear_surfaces()
	if skin.sword == null or not skin.sword.is_visible_in_tree():
		return
	(tr["sheen_mat"] as ShaderMaterial).set_shader_parameter("live", float(tr["live"]))
	var xf := skin.sword.global_transform
	var half := 0.021 + 0.012 * float(tr["live"])
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in 9:
		var k := float(i) / 8.0
		var at := xf * (Katana.spine_at(k) + Vector3(0, -0.010 * (1.0 - k * k), 0))
		var ahead := xf * (Katana.spine_at(minf(k + 0.05, 1.05)) + Vector3(0, -0.010, 0))
		var side := (ahead - at).cross(eye - at)
		side = side.normalized() * half if side.length() > 0.00001 else Vector3.ZERO
		mesh.surface_set_uv(Vector2(k, 0.0))
		mesh.surface_add_vertex(at - side)
		mesh.surface_set_uv(Vector2(k, 1.0))
		mesh.surface_add_vertex(at + side)
	mesh.surface_end()


## `--fxdemo=<clash|wound|heavy|all>`: the effects on their own, at the point between the two blades.
func _run_demo() -> void:
	var at := Vector3(0, 1.3, 0)
	if _trails.size() >= 2:
		at = ((_trails[0]["skin"] as DuelSkin).blade_tip + (_trails[1]["skin"] as DuelSkin).blade_tip) * 0.5
	var cam := get_viewport().get_camera_3d()
	if _demo == "parry":
		flare(at, 1, Color(0.6, 0.9, 1.0), 1.8, 0.28)
	if _demo == "petals":
		for p in _petals:
			p.burst(14, Vector3(0, 0.8, 0))
	if _demo in ["clash", "all"]:
		flare(at, 0, Color(1.0, 0.9, 0.6), 1.1, 0.16, 0.6)
		sparks(at, Vector3.UP, Color(1.0, 0.85, 0.5), 26, 1.2)
		dust(Vector3(at.x, 0.0, at.z), 7)
	if _demo in ["wound", "heavy", "all"]:
		flare(at, 2, Color(1.0, 0.35, 0.25), 1.4, 0.22, 0.5)
		sparks(at, Vector3(0.6, 0.5, 0.0), Color(1.0, 0.3, 0.2), 30, 1.2)
		slash(at, 0.5, Color(1.0, 0.80, 0.42))
	if _demo in ["heavy", "all"]:
		slash(at, 0.5 + 1.15, Color(1.0, 0.80, 0.42), 7.5, 0.75)
		if cam != null:
			shatter(cam.unproject_position(at) / Vector2(get_viewport().get_visible_rect().size))
