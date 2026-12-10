shader_type spatial;
// One surface shader for everything built in the town: roof tiles, plaster, timber, stone, paving.
// UVs arrive in metres (the generators lay them out at world scale); `uv_scale` is 1 / the width one
// repeat of the texture covers. Vertex colour rgb is the per-building tint, alpha a baked darkening
// (1 = none). `boxmap` projects by world position instead, for primitive meshes without usable UVs.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float uv_scale = 0.5;
uniform vec3 tint : source_color = vec3(1.0);
uniform float desat = 0.0;            // 0 keeps the texture's colour, 1 leaves only its tone under the tint
uniform float bright = 1.0;
uniform float rough_mul = 1.0;
uniform float rough_add = 0.0;
uniform float normal_depth = 1.0;
uniform float spec = 0.5;
uniform float macro = 0.22;           // large-scale tone variation, so repeats do not show from above
uniform float moss = 0.0;             // green growth on up-facing parts
uniform float grime = 0.0;            // darkening toward the foot of walls (needs world y of the ground)
uniform float ground_y = -15.0;
uniform float mip_bias = 0.0;          // above 0 softens fine regular patterns (tile rows) that would shimmer far off
uniform bool boxmap = false;
uniform bool use_vertex_tint = true;

varying vec3 wpos;
varying vec3 wnrm;
#ifdef TOON
#include "res://world/toon.gdshaderinc"
#endif

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	if (boxmap) {
		vec3 a = abs(wnrm);
		if (a.y > a.x && a.y > a.z) {
			UV = wpos.xz;
		} else if (a.x > a.z) {
			UV = vec2(wpos.z * sign(wnrm.x) * -1.0, -wpos.y);
		} else {
			UV = vec2(wpos.x * sign(wnrm.z), -wpos.y);
		}
	}
}

void fragment() {
	vec2 uv = UV * uv_scale;
	vec3 tex = texture(albedo_tex, uv, mip_bias).rgb;
	vec3 arm = texture(arm_tex, uv, mip_bias).rgb;
#ifdef TOON
	// the pattern stays (tile rows, plank lines), the photographic grain under it goes
	tex = mix(tex, texture(albedo_tex, uv, mip_bias + 3.0).rgb, 0.65 * TOON_K);
#endif
	float tone = dot(tex, vec3(0.30, 0.59, 0.11));
	vec3 c = mix(tex, vec3(tone), desat) * tint * bright;
	if (use_vertex_tint) c *= COLOR.rgb;
	// tone drifts over tens of metres and again over a few, never the same on two neighbours
	float m1 = vnoise(wpos.xz * 0.045 + wpos.y * 0.07);
	float m2 = vnoise(wpos.xz * 0.31 + vec2(wpos.y * 0.4, 7.0));
	c *= 1.0 + macro * ((m1 - 0.5) * 1.4 + (m2 - 0.5) * 0.8);
	float up = clamp(wnrm.y, 0.0, 1.0);
	float growth = moss * smoothstep(0.50, 0.80, m2 * 0.6 + m1 * 0.5 + (1.0 - arm.r) * 0.5) * smoothstep(0.2, 0.7, up);
	c = mix(c, vec3(0.085, 0.11, 0.035) * (0.6 + tone), growth);
	float foot = grime * smoothstep(1.6, 0.0, wpos.y - ground_y + (m2 - 0.5) * 1.2) * (1.0 - up);
	c *= 1.0 - foot * 0.45;
	c *= mix(0.25, 1.0, COLOR.a);
#ifdef TOON
	c = toon_post(c, 7.0, 0.7);
#endif
	ALBEDO = c;
	// far away the relief flattens and the surface dulls, so distant roofs do not sparkle
	float far = smoothstep(120.0, 320.0, length(VERTEX));
	// tangent frame from the screen-space change of position and UV (the meshes carry no tangents)
	vec3 dp1 = dFdx(VERTEX);
	vec3 dp2 = dFdy(VERTEX);
	vec2 du1 = dFdx(uv);
	vec2 du2 = dFdy(uv);
	vec3 p2 = cross(dp2, NORMAL);
	vec3 p1 = cross(NORMAL, dp1);
	vec3 tv = p2 * du1.x + p1 * du2.x;
	vec3 bv = p2 * du1.y + p1 * du2.y;
	float inv = inversesqrt(max(max(dot(tv, tv), dot(bv, bv)), 1e-12));
	TANGENT = tv * inv;
	BINORMAL = -bv * inv;
	NORMAL_MAP = texture(normal_tex, uv, mip_bias).rgb;
	NORMAL_MAP_DEPTH = normal_depth * mix(1.0, 0.45, far);
	ROUGHNESS = clamp(arm.g * rough_mul + rough_add + far * 0.15 + growth * 0.2, 0.04, 1.0);
	AO = arm.r;
	AO_LIGHT_AFFECT = 0.35;
	SPECULAR = spec;
#ifdef TOON
	NORMAL_MAP_DEPTH *= mix(1.0, 0.75, TOON_K);
	ROUGHNESS = clamp(mix(ROUGHNESS, 0.62, 0.35 * TOON_K), 0.30, 0.86);
	SPECULAR = spec * mix(1.0, 0.5, TOON_K);
	AO_LIGHT_AFFECT = 0.35 * (1.0 - 0.6 * TOON_K);
#endif
}
