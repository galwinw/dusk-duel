shader_type spatial;
// Surface for the generated, sculpted buildings (assets/world/gen, no UVs). The vertex colour is only a soft,
// low-detail tint from the concept image and alpha a baked occlusion; the crisp material comes from the town's
// texture sets, chosen per pixel from the shape (which way the surface faces, how high it sits) and from how
// dark the projected colour is, and mapped by object position along the surface's dominant axis.
//   up-facing above `roof_from` of the height  -> roof tile, rows running down the slope
//   the lowest band, and up-facing low parts   -> stone
//   walls: darker than `lum_split`             -> timber (some panels become lit paper windows), else plaster
//   under-sides                                -> timber
// Use on MeshInstance3D (MODEL_NORMAL_MATRIX is read in fragment), not on a MultiMesh.

uniform sampler2D roof_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roof_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wall_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wall_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wood_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wood_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float height = 7.0;            // of the mesh, metres
uniform float roof_from = 0.30;        // fraction of the height above which up-facing means roof
uniform float stone_to = 0.07;         // fraction of the height that is footing
uniform float lum_split = 0.3;         // projected-colour luminance between timber and plaster
uniform float lum_soft = 0.05;
uniform float lum_mean = 0.3;
uniform float roof_desat = 0.85;
uniform float roof_bright = 1.9;
uniform float roof_rough = 0.5;
uniform vec3 wood_tint : source_color = vec3(1.0);
uniform float wood_bright = 1.0;
uniform float wood_desat = 0.0;
uniform float wall_bright = 1.2;
uniform float lit = 0.35;              // share of dark wall panels that glow
uniform float all_stone = 0.0;         // 1: stone everywhere (lanterns)
uniform float all_wood = 0.0;          // 1: timber everywhere (boats)
uniform float core_glow = 0.0;         // a lamp burning in the hollow of a stone lantern
uniform float ground_y = -15.0;
instance uniform vec3 roof_tint : source_color = vec3(0.5, 0.5, 0.56);
instance uniform vec3 wall_tint : source_color = vec3(0.9, 0.88, 0.84);
instance uniform float seed = 0.0;

varying vec3 op;
varying vec3 on;
varying float wy;
#ifdef TOON
#include "res://world/toon.gdshaderinc"
#endif

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void vertex() {
	op = VERTEX;
	on = NORMAL;
	wy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	vec3 n = normalize(on);
	vec3 an = abs(n);
	float hy = op.y / height;
	float lum = dot(COLOR.rgb, vec3(0.30, 0.59, 0.11));
	// ---- which material
	float up = smoothstep(0.22, 0.42, n.y);
	float roof = up * smoothstep(roof_from - 0.03, roof_from + 0.03, hy);
	float stone = max(smoothstep(stone_to + 0.02, stone_to - 0.01, hy), up * (1.0 - roof));
	stone = max(stone, all_stone);
	roof *= 1.0 - all_stone;
	float under = smoothstep(-0.25, -0.5, n.y);
	roof *= 1.0 - all_wood;
	stone *= 1.0 - all_wood;
	float wood = max(max(smoothstep(lum_split + lum_soft, lum_split - lum_soft, lum), under), all_wood) * (1.0 - roof) * (1.0 - stone);
	float wall = (1.0 - roof) * (1.0 - stone) * (1.0 - wood);
	// ---- where on the texture: along the dominant axis, in metres
	bool xdom = an.x > an.z;
	vec3 t_axis;
	vec3 b_axis;
	vec2 uv;
	if (roof > 0.5 || (an.y > an.x && an.y > an.z)) {
		// from above; tile rows follow the fall of the slope
		float fall = 1.0 / max(n.y, 0.45);
		if (xdom) { uv = vec2(op.z, op.x * fall * sign(n.x)); t_axis = vec3(0.0, 0.0, 1.0); b_axis = vec3(sign(n.x), 0.0, 0.0); }
		else { uv = vec2(op.x, op.z * fall * sign(n.z)); t_axis = vec3(1.0, 0.0, 0.0); b_axis = vec3(0.0, 0.0, sign(n.z)); }
	} else if (xdom) {
		uv = vec2(op.z, -op.y); t_axis = vec3(0.0, 0.0, 1.0); b_axis = vec3(0.0, -1.0, 0.0);
	} else {
		uv = vec2(op.x, -op.y); t_axis = vec3(1.0, 0.0, 0.0); b_axis = vec3(0.0, -1.0, 0.0);
	}
	uv += seed * 3.7;
	vec2 gx = dFdx(uv);
	vec2 gy = dFdy(uv);
	// the switch between projections jumps: cap the gradient so no line of blur appears there
	float gl = max(dot(gx, gx), dot(gy, gy));
	if (gl > 4.0) { gx *= 0.0; gy *= 0.0; }
#ifdef TOON
	// a softer read of the texture sets: pattern without grain
	gx *= 1.0 + 3.0 * TOON_K;
	gy *= 1.0 + 3.0 * TOON_K;
#endif
	vec3 c = vec3(0.0);
	vec3 nm = vec3(0.5, 0.5, 1.0);
	float rough = 0.85;
	float spec = 0.4;
	float depth = 1.0;
	if (roof > 0.001) {
		vec3 t = textureGrad(roof_a, uv / 2.5, gx / 2.5, gy / 2.5).rgb;
		float tone = dot(t, vec3(0.30, 0.59, 0.11));
		c += mix(t, vec3(tone), roof_desat) * roof_tint * roof_bright * roof;
		nm = mix(nm, textureGrad(roof_n, uv / 2.5, gx / 2.5, gy / 2.5).rgb, roof);
		rough = mix(rough, roof_rough + tone * 0.3, roof);
		spec = mix(spec, 0.7, roof);
		depth = mix(depth, 1.6, roof);
	}
	if (wall > 0.001) {
		vec3 t = textureGrad(wall_a, uv / 2.0, gx / 2.0, gy / 2.0).rgb;
		c += t * wall_tint * wall_bright * wall;
		nm = mix(nm, textureGrad(wall_n, uv / 2.0, gx / 2.0, gy / 2.0).rgb, wall);
	}
	float glow = 0.0;
	if (wood > 0.001) {
		vec3 t = textureGrad(wood_a, uv.yx / 2.0, gx.yx / 2.0, gy.yx / 2.0).rgb;
		float tone = dot(t, vec3(0.30, 0.59, 0.11));
		c += mix(t, vec3(tone), wood_desat) * wood_tint * wood_bright * wood;
		nm = mix(nm, textureGrad(wood_n, uv.yx / 2.0, gx.yx / 2.0, gy.yx / 2.0).rgb.yxz, wood);
		rough = mix(rough, 0.75, wood);
		// some dark panels are paper windows with a lamp behind: a lattice in front of warm light
		vec2 cell = floor(vec2(uv.x / 1.6, op.y / 2.6));
		float on_ = step(1.0 - lit, hash(cell + seed * 17.0));
		vec2 inner = abs(fract(vec2(uv.x / 1.6, op.y / 2.6)) - 0.5);
		on_ *= step(inner.x, 0.36) * step(inner.y, 0.30);
		vec2 g = abs(fract(uv * vec2(4.5, 3.6)) - 0.5);
		float bar = smoothstep(0.36, 0.44, max(g.x, g.y));
		float pane = smoothstep(lum_split, lum_split - lum_soft * 2.0, lum) * (1.0 - under) * step(an.y, 0.3);
		pane *= smoothstep(0.10, 0.16, hy) * smoothstep(0.2, 0.6, COLOR.a + 0.25);
		glow = on_ * pane * (1.0 - bar * 0.85) * wood;
	}
	if (stone > 0.001) {
		vec3 t = textureGrad(stone_a, uv / 1.9, gx / 1.9, gy / 1.9).rgb;
		c += t * 1.05 * stone;
		nm = mix(nm, textureGrad(stone_n, uv / 1.9, gx / 1.9, gy / 1.9).rgb, stone);
		depth = mix(depth, 1.3, stone);
	}
	// the concept's own light and dark, kept soft, and the baked occlusion
	c *= mix(1.0, clamp(lum / max(lum_mean, 0.05), 0.55, 1.5), 0.35 * (1.0 - roof * 0.5));
	float ao = mix(0.30, 1.0, smoothstep(0.0, 0.9, COLOR.a));
	c *= mix(1.0, ao, 0.75);
	// damp and dirt climb the foot of the walls
	float foot = smoothstep(1.4, 0.0, wy - ground_y) * (1.0 - up);
	c *= 1.0 - foot * 0.35;
	float core = core_glow * smoothstep(0.62, 0.30, COLOR.a) * smoothstep(0.38, 0.46, hy) * smoothstep(0.80, 0.70, hy);
#ifdef TOON
	c = toon_post(c, 7.0, 0.7);
#endif
	ALBEDO = c * (1.0 - glow);
	EMISSION = vec3(1.0, 0.62, 0.26) * glow * 2.6 + vec3(1.0, 0.55, 0.18) * core * 5.0;
	// relief: the map's slope moves the sculpted normal along the projection's axes
	float far = smoothstep(60.0, 220.0, length(VERTEX));
	vec2 slope = (nm.xy * 2.0 - 1.0) * depth * mix(1.0, 0.4, far);
	vec3 pn = normalize(n + (t_axis - n * dot(t_axis, n)) * slope.x + (b_axis - n * dot(b_axis, n)) * -slope.y);
	NORMAL = normalize(mat3(VIEW_MATRIX) * (MODEL_NORMAL_MATRIX * pn));
	ROUGHNESS = clamp(rough + far * 0.15, 0.05, 1.0);
	SPECULAR = spec;
	AO = ao;
	AO_LIGHT_AFFECT = 0.4;
#ifdef TOON
	ROUGHNESS = clamp(mix(ROUGHNESS, 0.62, 0.35 * TOON_K), 0.30, 0.86);
	SPECULAR = spec * mix(1.0, 0.5, TOON_K);
	AO_LIGHT_AFFECT = 0.4 * (1.0 - 0.6 * TOON_K);
#endif
}
