shader_type spatial;
render_mode cull_disabled;
// Surface for the generated, sculpted trees (assets/world/gen, no UVs). The projected vertex colour says what is
// leaf (it has colour: green, red, orange) and what is wood (grey-brown). Leaves get a leaf-sized break-up cut
// into the sculpted mass (so crowns have ragged edges and holes, and hanging willow curtains become strands),
// their own tone per leaf, light coming through from the low sun, and wind; wood gets the bark texture.
// Use on MeshInstance3D.

uniform sampler2D bark_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bark_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 sun_dir;
uniform vec2 wind = vec2(0.86, 0.5);
uniform float height = 10.0;
uniform float hang = 0.0;              // 1: leaves hang in strands (willow)
uniform float sat_split = 0.22;        // colour saturation between wood and leaf
uniform float trunk_to = 0.22;         // below this share of the height everything is wood
uniform float leaf_size = 0.34;        // metres
uniform float cut = 0.42;              // how much of the leaf mass is cut away
instance uniform vec3 leaf_tint : source_color = vec3(1.0);
instance uniform float recolor = 0.0;  // 0 keeps the concept's leaf colour, 1 replaces it with leaf_tint
instance uniform float seed = 0.0;

varying vec3 op;
varying vec3 on;
varying float dist;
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
float leafiness(vec3 c, float hy) {
	float mx = max(c.r, max(c.g, c.b));
	float mn = min(c.r, min(c.g, c.b));
	float sat = (mx - mn) / max(mx, 0.02);
	return smoothstep(sat_split - 0.06, sat_split + 0.06, sat) * smoothstep(trunk_to - 0.05, trunk_to + 0.05, hy);
}

void vertex() {
	op = VERTEX;
	on = NORMAL;
	float hy = VERTEX.y / height;
	float leaf = leafiness(COLOR.rgb, hy);
	vec3 root = MODEL_MATRIX[3].xyz;
	float t = TIME * 0.9 + seed * 6.283;
	// the crown leans and comes back; leaves shiver; hanging strands swing further the lower they hang
	float lean = (sin(t + root.x * 0.05) * 0.6 + sin(t * 2.3 + root.z * 0.11) * 0.4) * 0.016 * hy * hy * height;
	float shiver = sin(t * 5.0 + VERTEX.x * 3.1 + VERTEX.z * 2.3) * 0.02 * leaf;
	float swing = hang * leaf * (1.0 - hy) * (sin(t * 1.4 + VERTEX.x * 0.9) * 0.16 + sin(t * 0.6 + VERTEX.z) * 0.12);
	vec2 w = mat2(MODEL_MATRIX[0].xz, MODEL_MATRIX[2].xz) * wind;      // the wind's direction in the tree's own space
	w = normalize(w + vec2(0.0001));
	VERTEX.xz += w * (lean + swing);
	VERTEX.y += shiver;
	dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	vec3 n = normalize(on);
	vec3 an = abs(n);
	float hy = op.y / height;
	float leaf = leafiness(COLOR.rgb, hy);
	float ao = mix(0.35, 1.0, smoothstep(0.0, 0.9, COLOR.a));
	// along the dominant axis, in metres
	vec2 uv;
	vec3 t_axis;
	vec3 b_axis;
	if (an.y > an.x && an.y > an.z) { uv = op.xz; t_axis = vec3(1.0, 0.0, 0.0); b_axis = vec3(0.0, 0.0, 1.0); }
	else if (an.x > an.z) { uv = vec2(op.z, -op.y); t_axis = vec3(0.0, 0.0, 1.0); b_axis = vec3(0.0, -1.0, 0.0); }
	else { uv = vec2(op.x, -op.y); t_axis = vec3(1.0, 0.0, 0.0); b_axis = vec3(0.0, -1.0, 0.0); }
	vec3 view_w = (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz;
	if (leaf > 0.5) {
		// one cell = one leaf (or one strand of leaves): its own tone, and a share of them simply missing
		vec2 cells = uv / (leaf_size * mix(vec2(1.0), vec2(0.42, 2.6), hang));
		vec2 id = floor(cells) + seed * 13.0;
		vec2 f = fract(cells) - 0.5;
		float tone = hash(id);
		float shape = 1.0 - length(f * vec2(1.0 + hang * 0.6, 1.0)) * 1.5 + (hash(id + 7.0) - 0.5) * 0.5;
		float clump = vnoise(uv * 0.9 + seed) * 0.6 + vnoise(uv * 0.33 + 4.0) * 0.4;
		// far off single leaves are smaller than a pixel: the mass closes up
		float fill = smoothstep(50.0, 160.0, dist);
		float a = mix(shape - 0.30 + (clump - cut) * 2.2, 1.0, fill);
#ifdef TOON
		// leaves gather into masses: fewer, larger openings, a scalloped edge instead of single leaves
		float big = vnoise(uv * 0.55 + seed * 3.0) * 0.65 + vnoise(uv * 1.7 + 9.0) * 0.35;
		a = mix(a, mix((shape - 0.30) * 0.35 + 0.30 + (big - cut * mix(0.80, 0.62, hang)) * 2.6, 1.0, fill), TOON_K);
		tone = mix(tone, 0.5, 0.8 * TOON_K);
#endif
		if (a < 0.0) discard;
		vec3 c = COLOR.rgb;
		float l = dot(c, vec3(0.30, 0.59, 0.11));
		c = mix(c, leaf_tint * (0.35 + l * 1.9), recolor);
		c = mix(vec3(dot(c, vec3(0.30, 0.59, 0.11))), c, 1.2);            // the projection washes colour out: put it back
		c *= 0.50 + 0.95 * mix(tone, 0.5, fill * 0.6);
		c = mix(c, c * vec3(1.20, 1.05, 0.62), step(0.84, tone) * 0.6);
		c *= mix(1.0, ao, 0.8) * 1.1;
#ifdef TOON
		// two flat tones in clumps, the way foliage is painted on a cel
		float patch = smoothstep(0.47, 0.53, vnoise(uv * 0.8 + seed * 5.0) * 0.6 + vnoise(uv * 2.1 + 2.0) * 0.4);
		c *= mix(1.0, mix(0.80, 1.14, patch), TOON_K);
		c = toon_post(c, 6.0, 0.8);
#endif
		ALBEDO = max(c, vec3(0.0));
		float through = pow(clamp(dot(-view_w, sun_dir) * 0.5 + 0.5, 0.0, 1.0), 3.0);
		BACKLIGHT = ALBEDO * 0.9;
		EMISSION = ALBEDO * through * 0.55;
		ROUGHNESS = 0.6;
		SPECULAR = 0.25;
		// leaves do not shade as one smooth lump: tilt each a little, and face it to the eye
		// the crown takes the light as one soft volume (normals point out of its middle), each leaf tilted a little
		vec3 out_n = normalize(op - vec3(0.0, height * 0.62, 0.0));
		vec3 pn = normalize(mix(n * (FRONT_FACING ? 1.0 : -1.0), out_n, 0.72) + (t_axis * (hash(id + 3.0) - 0.5) + b_axis * (hash(id + 5.0) - 0.5)) * 0.45);
#ifdef TOON
		// the crown takes the light as one volume, and its sunward edge catches a rim
		pn = normalize(mix(pn, out_n, 0.85 * TOON_K));
		vec3 out_w = normalize(MODEL_NORMAL_MATRIX * out_n);
		float rim = smoothstep(0.25, 0.60, dot(out_w, sun_dir)) * smoothstep(0.50, 0.75, 1.0 - abs(dot(out_w, view_w)));
		EMISSION = ALBEDO * through * 0.30 + ALBEDO * vec3(1.0, 0.80, 0.55) * rim * 0.55 * TOON_K;
		ROUGHNESS = 0.92;
		SPECULAR = 0.0;
#endif
		NORMAL = normalize(mat3(VIEW_MATRIX) * (MODEL_NORMAL_MATRIX * pn));
	} else {
		vec3 t = texture(bark_a, uv.yx * vec2(0.5, 1.0)).rgb;
		vec3 nm = texture(bark_n, uv.yx * vec2(0.5, 1.0)).rgb;
		ALBEDO = t * vec3(1.25, 1.0, 0.85) * mix(1.0, ao, 0.8);
		vec2 slope = (nm.yx * 2.0 - 1.0) * 1.2;
		vec3 pn = normalize(n + (t_axis - n * dot(t_axis, n)) * slope.x + (b_axis - n * dot(b_axis, n)) * -slope.y);
		vec3 vn = normalize(mat3(VIEW_MATRIX) * (MODEL_NORMAL_MATRIX * pn));
		NORMAL = FRONT_FACING ? vn : -vn;
		ROUGHNESS = 0.9;
#ifdef TOON
		ALBEDO = toon_post(ALBEDO, 6.0, 0.8);
		ROUGHNESS = 0.86;
#endif
	}
	AO = ao;
	AO_LIGHT_AFFECT = 0.3;
}
