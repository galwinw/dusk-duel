class_name CharacterLook
extends RefCounted
## The cel look of characters: two-tone ramp with a hard terminator and a tinted shadow, rim light,
## a specular band on hair, flat clean faces, and an ink outline whose colour follows the surface.
## Colour comes from vertex colours (painted by tools/character/build_character.py) times an
## optional texture (skin and face only).

const INK := Color(0.13, 0.09, 0.16)

const BODY_CODE := """
shader_type spatial;
render_mode RENDER_MODES;
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_disable;
uniform bool use_tex = false;
uniform vec3 shade : source_color = vec3(0.55, 0.42, 0.62);   // what the surface colour is multiplied by in shadow
uniform float shade_mix = 1.0;
uniform float terminator = 0.0;      // shifts the light/shadow boundary (-1..1)
uniform float softness = 0.025;
uniform float rim = 0.5;
uniform vec3 rim_color : source_color = vec3(1.0, 0.86, 0.66);
uniform float spec_band = 0.0;       // hair: strength of the highlight band
uniform float spec_shift = 0.1;
uniform float alpha_cut = 0.0;
uniform float gain = 1.0;
uniform vec3 flash : source_color = vec3(0.0);
uniform float heat_glow = 0.0;       // 0..1 warm emissive wash (charging, jetting)
uniform bool swap = false;           // the rival's colours: red and blue trade places
uniform vec4 wash : source_color = vec4(0.0);   // rgb pulled over the surface by a (borrowing gold, blind dark)
varying vec3 strand;
varying float fuzz;

void vertex() {
	strand = normalize((MODELVIEW_MATRIX * vec4(BINORMAL, 0.0)).xyz);
	fuzz = fract(UV.x * 3.0 + floor(UV.x * 6.0) * 0.37);
}

void fragment() {
	vec4 c = vec4(COLOR.rgb, 1.0);
	if (use_tex) {
		c *= texture(tex, UV);
	}
	if (swap) {
		c.rgb = c.bgr;
	}
	ALBEDO = mix(c.rgb * gain, wash.rgb, wash.a);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	// A fixed rim from above and behind, in view space: keeps the silhouette readable from the chase camera.
	float fres = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float r = smoothstep(0.62, 0.68, fres) * smoothstep(0.1, 0.35, NORMAL.y * 0.8 + NORMAL.x * 0.35 + 0.25);
	EMISSION = flash + ALBEDO * rim_color * r * rim + ALBEDO * vec3(1.0, 0.45, 0.15) * heat_glow * (0.35 + fres);
ALPHA_CODE
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float band = smoothstep(-softness, softness, ndl + terminator * 0.5);
	if (LIGHT_IS_DIRECTIONAL) {
		float lit = band * smoothstep(0.35, 0.55, ATTENUATION);
		// In shadow the surface keeps a tinted share of the light: saturated, never grey.
		DIFFUSE_LIGHT += LIGHT_COLOR * mix(shade * shade_mix, vec3(1.0), lit) / PI;
		if (spec_band > 0.0) {
			vec3 h = normalize(LIGHT + VIEW);
			float th = dot(normalize(strand + NORMAL * spec_shift), h);
			float kk = sqrt(max(0.0, 1.0 - th * th));
			float s = smoothstep(0.9975 - fuzz * 0.002, 0.9990, kk) * lit * smoothstep(0.55, 0.75, dot(NORMAL, h));
			SPECULAR_LIGHT += LIGHT_COLOR * vec3(1.0, 0.72, 0.6) * s * spec_band;
		}
	} else {
		// Firelight: a warm pool with a hard edge.
		float lit = band * smoothstep(0.25, 0.32, ATTENUATION);
		DIFFUSE_LIGHT += LIGHT_COLOR * lit * 0.45 / PI;
	}
}
"""

const OUTLINE_CODE := """
shader_type spatial;
render_mode unshaded, cull_front;
uniform vec3 ink : source_color = vec3(0.1);
uniform float width = 0.011;
uniform float tint = 0.45;
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_disable;
uniform bool use_tex = false;
void vertex() {
	// Lines keep a readable weight at gameplay distance and do not balloon up close.
	float d = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	VERTEX += NORMAL * width * clamp(d / 4.0, 0.45, 2.2);
}
void fragment() {
	vec3 c = COLOR.rgb;
	if (use_tex) {
		c *= texture(tex, UV).rgb;
	}
	ALBEDO = mix(ink, c * 0.32, tint);
}
"""

static var _shaders := {}
static var _globals_ready := false


static func _shader(modes: String, alpha: String) -> Shader:
	var key := modes + "|" + alpha
	if not _shaders.has(key):
		var s := Shader.new()
		s.code = BODY_CODE.replace("RENDER_MODES", modes).replace("ALPHA_CODE", alpha)
		_shaders[key] = s
	return _shaders[key]


static func _outline(width: float, texture: Texture2D) -> ShaderMaterial:
	if not _shaders.has("outline"):
		var s := Shader.new()
		s.code = OUTLINE_CODE
		_shaders["outline"] = s
	var m := ShaderMaterial.new()
	m.shader = _shaders["outline"]
	m.set_shader_parameter("ink", INK)
	m.set_shader_parameter("width", width)
	if texture != null:
		m.set_shader_parameter("tex", texture)
		m.set_shader_parameter("use_tex", true)
	return m


## Replaces every imported material on `model` with the cel materials. Returns the materials that
## were made, so the skin can drive `flash` and `heat_glow` on them.
static func dress(model: Node3D, outfit: String, swap := false) -> Array[ShaderMaterial]:
	var made: Array[ShaderMaterial] = []
	var plain := outfit == "dummy"
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(s)
			var mat_name := src.resource_name if src != null else ""
			var texture: Texture2D = null
			if src is BaseMaterial3D:
				texture = (src as BaseMaterial3D).albedo_texture
			var m := _material_for(mat_name, texture, plain)
			if swap and (mat_name.contains("CLOTH") or mat_name.contains("HAIR")):
				m.set_shader_parameter("swap", true)
			mi.set_surface_override_material(s, m)
			made.append(m)
	return made


static func _material_for(mat_name: String, texture: Texture2D, plain: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	var cut := "\tALPHA = c.a;\n\tALPHA_SCISSOR_THRESHOLD = alpha_cut;\n"
	if mat_name.contains("HAIR"):
		m.shader = _shader("cull_disabled", "")
		m.set_shader_parameter("shade", Color(0.50, 0.36, 0.62))
		m.set_shader_parameter("spec_band", 0.16)
		m.set_shader_parameter("rim", 0.9)
		m.set_shader_parameter("rim_color", Color(1.0, 0.62, 0.45))
		m.next_pass = _outline(0.010, null)
	elif mat_name.contains("CLOTH"):
		m.shader = _shader("cull_disabled", "")
		m.set_shader_parameter("shade", Color(0.56, 0.40, 0.60))
		m.set_shader_parameter("rim", 0.55)
		m.next_pass = _outline(0.011, null)
	elif mat_name.contains("Face_00_SKIN"):
		m.shader = _shader("shadows_disabled", "")
		m.set_shader_parameter("shade", Color(0.86, 0.58, 0.54))
		m.set_shader_parameter("rim", 0.0)
		m.set_shader_parameter("softness", 0.012)
		m.set_shader_parameter("terminator", 0.12)
		if not plain:
			m.set_shader_parameter("tex", texture)
			m.set_shader_parameter("use_tex", true)
		m.next_pass = _outline(0.0065, null if plain else texture)
	elif mat_name.contains("SKIN"):
		m.shader = _shader("cull_back", "")
		m.set_shader_parameter("shade", Color(0.86, 0.58, 0.54))
		m.set_shader_parameter("rim", 0.5)
		if not plain:
			m.set_shader_parameter("tex", texture)
			m.set_shader_parameter("use_tex", true)
		m.next_pass = _outline(0.009, null if plain else texture)
	else:
		# Face features: brows, lashes, eye layers, mouth. Flat, never in shadow, no outline.
		var blended := mat_name.contains("Brow") or mat_name.contains("Eyelash") or mat_name.contains("Eyeline") \
			or mat_name.contains("Highlight") or mat_name.contains("Extra")
		if blended:
			m.shader = _shader("shadows_disabled, depth_draw_never, cull_back", "\tALPHA = c.a;\n")
			m.render_priority = 2 if mat_name.contains("Highlight") else 1
		else:
			m.shader = _shader("shadows_disabled, cull_back", cut)
			m.set_shader_parameter("alpha_cut", 0.5)
		m.set_shader_parameter("tex", texture)
		m.set_shader_parameter("use_tex", true)
		m.set_shader_parameter("shade", Color(0.9, 0.8, 0.85))
		m.set_shader_parameter("rim", 0.0)
	return m
