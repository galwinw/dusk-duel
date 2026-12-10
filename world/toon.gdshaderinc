// The "anime touch" for the town (only compiled into the TOON variants of the world shaders, see TownToon).
// Same language as the fighters' cel shader (art/character_look.gd): light falls in flat steps with a crisp
// edge, shade keeps a violet share of the light instead of going black, cast shadows have a hard edge, and a
// highlight is one clean shape. TOON_K (0..1) is the strength: 0 gives back ordinary Lambert shading.
// World roughness is kept at or below 0.86 in the variants: 0.92 tags leaf masses and 1.0 the fighters for
// the outline pass (world/town_toon.gd).

const vec3 TOON_SHADE = vec3(0.50, 0.40, 0.72);

// tone falls into soft-edged steps; hue is kept
vec3 toon_post(vec3 c, float steps, float amount) {
	float l = max(dot(c, vec3(0.30, 0.59, 0.11)), 0.0001);
	float t = sqrt(l) * steps;
	float q = (floor(t) + smoothstep(0.30, 0.70, fract(t))) / steps;
	return c * mix(1.0, clamp(q * q / l, 0.5, 1.6), amount * TOON_K);
}

void light() {
	float t_ndl = dot(NORMAL, LIGHT);
	if (LIGHT_IS_DIRECTIONAL) {
		// three tones: shade, half light (the ground under a low sun), full light
		float t_banded = smoothstep(0.0, 0.05, t_ndl) * 0.30 + smoothstep(0.50, 0.56, t_ndl) * 0.42;
		float t_d = mix(max(t_ndl, 0.0), t_banded, TOON_K);
		float t_sh = mix(ATTENUATION, smoothstep(0.10, 0.42, ATTENUATION), TOON_K);
		float t_lit = t_d * t_sh;
		float t_lum = dot(LIGHT_COLOR, vec3(0.30, 0.59, 0.11));
		DIFFUSE_LIGHT += (LIGHT_COLOR * t_lit + TOON_SHADE * t_lum * 0.055 * TOON_K * (1.0 - min(t_lit * 3.0, 1.0))) / PI;
		vec3 t_h = normalize(LIGHT + VIEW);
		float t_gloss = 1.0 - ROUGHNESS;
		float t_s = pow(max(dot(NORMAL, t_h), 0.0), mix(6.0, 90.0, t_gloss));
		// a highlight is two flat shapes: a wide sheen and a core
		t_s = mix(t_s, smoothstep(0.06, 0.14, t_s) * 0.30 + smoothstep(0.42, 0.58, t_s) * 0.70, TOON_K);
		SPECULAR_LIGHT += LIGHT_COLOR * t_s * t_gloss * t_gloss * SPECULAR_AMOUNT * 0.6 * t_sh * step(0.0, t_ndl);
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * max(t_ndl, 0.0) / PI;
	}
}
