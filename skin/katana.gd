class_name Katana
extends Node3D
## The sword, built in code. Local space: the guard is at the origin, the blade runs along +Z, the
## cutting edge faces -Y (the spine and the curve are toward +Y).
## Blade: ridged cross-section, polished steel with a frosted temper line along the edge. Brass collar,
## iron guard with a raised rim, a hilt of pale ray skin under crossed silk wrapping, fittings at both ends.

const LENGTH := 0.80
const SHADER := """
shader_type spatial;
render_mode cull_disabled, fog_disabled;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 second : source_color = vec3(0.9, 0.85, 0.7);
uniform int kind = 0;              // 0 plain, 1 blade, 2 wrapped hilt, 3 braided cord
uniform float rough = 0.5;
uniform float metal = 0.0;
uniform vec3 glow_col : source_color = vec3(1.0, 0.9, 0.7);
uniform float glow = 0.0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
void fragment() {
	vec3 c = tint;
	float r = rough;
	float m = metal;
	float h = 0.0;
	if (kind == 1) {
		// the temper line: a wavering frosted band along the edge; above it the steel is mirror-bright
		float line = 0.30 + 0.055 * sin(UV.x * 88.0) + 0.035 * sin(UV.x * 37.0 + 1.3) + 0.03 * noise(vec2(UV.x * 160.0, 1.0));
		float temper = smoothstep(line + 0.03, line - 0.03, UV.y) * step(UV.y, 0.60);
		float grain = noise(vec2(UV.x * 30.0, UV.y * 220.0));
		c = mix(vec3(0.50, 0.53, 0.60), vec3(0.86, 0.88, 0.92), temper) * (0.94 + 0.12 * grain);
		r = mix(0.16, 0.46, temper) + 0.05 * grain;
		c = mix(c, vec3(0.34, 0.36, 0.42), step(0.60, UV.y) * 0.5);     // the burnished flat above the ridge
		m = 1.0;
	} else if (kind == 2 || kind == 3) {
		vec2 q = kind == 2 ? vec2(UV.x * 2.0, UV.y / 0.024) : vec2(UV.x * 1.0, UV.y / 0.006);
		float a = abs(fract(q.x + q.y) - 0.5) * 2.0;
		float b = abs(fract(q.x - q.y) - 0.5) * 2.0;
		float wide = kind == 2 ? 0.70 : 0.98;
		float ha = sqrt(max(0.0, 1.0 - (a / wide) * (a / wide)));
		float hb = sqrt(max(0.0, 1.0 - (b / wide) * (b / wide)));
		float over = mod(floor(q.x + q.y) + floor(q.x - q.y), 2.0);
		float top = max(ha * mix(0.72, 1.0, over), hb * mix(1.0, 0.72, over));
		float open = step(wide, a) * step(wide, b);
		float thread = noise(vec2((q.x + q.y) * 40.0, (q.x - q.y) * 40.0));
		vec3 silk = tint * (0.45 + 0.65 * top) * (0.85 + 0.3 * thread);
		// under the wrap: ray skin, pale and pebbled
		float pebble = noise(UV * vec2(260.0, 900.0));
		vec3 skin = second * (0.65 + 0.5 * pebble);
		c = mix(silk, skin, open);
		h = mix(top * 0.0016, pebble * 0.0003, open);
		r = mix(0.62, 0.5, open);
	} else {
		float speck = noise(UV * vec2(300.0, 700.0));
		c *= 0.92 + 0.16 * speck;
		r += 0.05 * speck;
	}
	// height to normal
	vec3 dpx = dFdx(VERTEX);
	vec3 dpy = dFdy(VERTEX);
	vec3 n = normalize(NORMAL);
	vec3 r1 = cross(dpy, n);
	vec3 r2 = cross(n, dpx);
	float det = dot(dpx, r1);
	vec3 grad = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
	NORMAL = normalize(abs(det) * n - grad);
	ALBEDO = c;
	METALLIC = m;
	ROUGHNESS = clamp(r, 0.04, 1.0);
	SPECULAR = 0.5;
	EMISSION = glow_col * glow * 0.22;
}
"""
const GHOST := """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;
uniform vec3 color : source_color = vec3(1.0, 0.2, 0.12);
uniform float alpha = 0.6;
void fragment() {
	float fres = 1.0 - abs(dot(NORMAL, VIEW));
	ALBEDO = color * (1.2 + fres * 2.0);
	ALPHA = alpha;
}
"""

static var _shader: Shader
static var _ghost_shader: Shader
static var _meshes := {}

var blade_material: ShaderMaterial
var _parts: Array[MeshInstance3D] = []


## `accent` colours the handle wrap and the scabbard cord; `ghost` makes a see-through red phantom.
static func make(accent: Color, ghost := false) -> Katana:
	var k := Katana.new()
	k._build(accent, ghost)
	return k


static func _mat(tint: Color, kind := 0, rough := 0.5, metal := 0.0, second := Color(0.8, 0.76, 0.66)) -> ShaderMaterial:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("kind", kind)
	m.set_shader_parameter("rough", rough)
	m.set_shader_parameter("metal", metal)
	m.set_shader_parameter("second", second)
	return m


static func _mesh(key: String, maker: Callable) -> ArrayMesh:
	if not _meshes.has(key):
		_meshes[key] = maker.call()
	return _meshes[key]


func _build(accent: Color, ghost: bool) -> void:
	var ghost_mat: ShaderMaterial = null
	if ghost:
		if _ghost_shader == null:
			_ghost_shader = Shader.new()
			_ghost_shader.code = GHOST
		ghost_mat = ShaderMaterial.new()
		ghost_mat.shader = _ghost_shader
	blade_material = ghost_mat if ghost else _mat(Color(1, 1, 1), 1)
	_part(_mesh("blade", _blade), blade_material)
	var brass := _mat(Color(0.50, 0.34, 0.12), 0, 0.34, 0.9)
	var iron := _mat(Color(0.045, 0.042, 0.048), 0, 0.5, 0.75)
	var horn := _mat(Color(0.03, 0.028, 0.03), 0, 0.3, 0.2)
	var silk := Color(accent.r * 0.55, accent.g * 0.55, accent.b * 0.55)
	# collar: a brass wedge the blade seats in
	_part(_mesh("collar", func() -> ArrayMesh: return _oval([[0.004, 0.0062, 0.0185], [0.012, 0.0062, 0.0185], [0.030, 0.0052, 0.0172], [0.032, 0.0040, 0.0165]], 14)), ghost_mat if ghost else brass)
	# guard: an iron disc with a raised rim, a brass washer either side
	_part(_mesh("guard", func() -> ArrayMesh: return _oval([[-0.0030, 0.0005, 0.0005], [-0.0030, 0.034, 0.036], [-0.0042, 0.037, 0.039], [-0.0030, 0.0395, 0.0415], [0.0030, 0.0395, 0.0415],
		[0.0042, 0.037, 0.039], [0.0030, 0.034, 0.036], [0.0030, 0.0005, 0.0005]], 40)), ghost_mat if ghost else iron)
	_part(_mesh("washer", func() -> ArrayMesh: return _oval([[-0.0052, 0.011, 0.021], [-0.0031, 0.012, 0.022], [0.0031, 0.012, 0.022], [0.0052, 0.011, 0.021]], 20)), ghost_mat if ghost else brass)
	# hilt: ray skin under crossed silk, slightly waisted, with a collar and a pommel cap
	var hilt := _mat(silk, 2, 0.6, 0.0, Color(0.62, 0.58, 0.48))
	_part(_mesh("hilt", func() -> ArrayMesh: return _oval([[-0.262, 0.0120, 0.0180], [-0.200, 0.0113, 0.0170], [-0.130, 0.0110, 0.0166], [-0.060, 0.0114, 0.0172], [-0.010, 0.0122, 0.0184]], 20)), ghost_mat if ghost else hilt)
	_part(_mesh("hilt_collar", func() -> ArrayMesh: return _oval([[-0.020, 0.0128, 0.0190], [-0.006, 0.0134, 0.0198], [-0.0045, 0.0128, 0.0190]], 20)), ghost_mat if ghost else iron)
	_part(_mesh("pommel", func() -> ArrayMesh: return _oval([[-0.286, 0.0010, 0.0010], [-0.284, 0.0090, 0.0140], [-0.276, 0.0128, 0.0188], [-0.258, 0.0130, 0.0192], [-0.256, 0.0122, 0.0182]], 20)), ghost_mat if ghost else iron)
	if not ghost:
		# an ornament under the wrap on each side
		for side: float in [1.0, -1.0]:
			var orn := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.006
			sm.height = 0.012
			orn.mesh = sm
			orn.scale = Vector3(0.5, 0.9, 3.2)
			orn.position = Vector3(side * 0.0105, 0.0, -0.105 - side * 0.03)
			orn.material_override = brass
			orn.layers = 3
			add_child(orn)


func _part(mesh: Mesh, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.layers = 3
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if (mat as ShaderMaterial).shader == _ghost_shader else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(mi)
	_parts.append(mi)


## Where the blade's centre line is at `k` (0 = guard, 1 = tip), in local space.
static func spine_at(k: float) -> Vector3:
	return Vector3(0, 0.030 * k * k, LENGTH * k)


static func _commit(st: SurfaceTool) -> ArrayMesh:
	st.generate_normals()
	return st.commit()


## A lofted solid of oval rings along Z. rings: [z, half thickness (x), half height (y)], curved like the blade if `curve`.
static func _oval(rings: Array, sides: int, curve := false, v_scale := 1.0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var along := 0.0
	for i in rings.size():
		var ring: Array = rings[i]
		if i > 0:
			along += absf(float(ring[0]) - float(rings[i - 1][0])) + absf(float(ring[2]) - float(rings[i - 1][2])) * 0.5
		var z: float = ring[0]
		var lift := 0.030 * pow(z / LENGTH, 2.0) if curve else 0.0
		for j in sides + 1:
			var a := TAU * float(j) / sides
			st.set_uv(Vector2(float(j) / sides, along * v_scale))
			st.add_vertex(Vector3(cos(a) * float(ring[1]), sin(a) * float(ring[2]) + lift, z))
	for i in rings.size() - 1:
		for j in sides:
			var a := i * (sides + 1) + j
			var b := a + 1
			var c := a + sides + 1
			var d := c + 1
			st.add_index(a)
			st.add_index(b)
			st.add_index(c)
			st.add_index(b)
			st.add_index(d)
			st.add_index(c)
	return _commit(st)


static func _blade() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 56
	var t := 0.0068     # thickness at the ridge
	# each ring: back peak, back corner, ridge, edge, ridge, back corner (the faces between are flat and meet in hard lines)
	var rings: Array = []
	for i in n + 1:
		var k := float(i) / n
		var c := spine_at(k)
		var tang := Vector3(0, 0.060 * k, LENGTH).normalized()
		var up := Vector3(0, tang.z, -tang.y)
		var w := lerpf(0.0315, 0.0225, clampf(k / 0.88, 0.0, 1.0))
		var tip := clampf((k - 0.88) / 0.12, 0.0, 1.0)      # the point: the edge sweeps up to meet the back
		var edge_y := -w * 0.5 + tip * tip * w * 0.985
		var thin := (1.0 - 0.25 * k) * (1.0 - tip * 0.9)
		var ridge_y := lerpf(w * 0.16, w * 0.5, tip * tip)
		var back := w * 0.5 - tip * tip * w * 0.012
		var pts := [Vector2(0, back + 0.0011 * thin), Vector2(t * 0.34 * thin, back - 0.0004), Vector2(t * 0.5 * thin, ridge_y), Vector2(0, edge_y),
			Vector2(-t * 0.5 * thin, ridge_y), Vector2(-t * 0.34 * thin, back - 0.0004)]
		var ring: Array = []
		for p: Vector2 in pts:
			ring.append(c + Vector3(p.x, 0, 0) + up * p.y)
		rings.append(ring)
	var vs := [1.0, 0.96, 0.60, 0.0, 0.60, 0.96]
	for j in 6:
		var j2 := (j + 1) % 6
		st.set_smooth_group(j)
		for i in n:
			var k0 := float(i) / n
			var k1 := float(i + 1) / n
			var quad := [[rings[i][j], Vector2(k0, vs[j])], [rings[i][j2], Vector2(k0, vs[j2])], [rings[i + 1][j2], Vector2(k1, vs[j2])], [rings[i + 1][j], Vector2(k1, vs[j])]]
			for idx: int in [0, 2, 1, 0, 3, 2]:
				st.set_uv(quad[idx][1])
				st.add_vertex(quad[idx][0])
	return _commit(st)


## The scabbard, worn at the left hip. Same local frame as the sword (mouth at the origin).
static func scabbard(accent: Color) -> Node3D:
	var root := Node3D.new()
	var lacquer := _mat(Color(0.030, 0.022, 0.030), 0, 0.2, 0.0)
	var horn := _mat(Color(0.02, 0.018, 0.02), 0, 0.35, 0.1)
	var iron := _mat(Color(0.045, 0.042, 0.048), 0, 0.5, 0.75)
	var cord := _mat(Color(accent.r * 0.6, accent.g * 0.6, accent.b * 0.6), 3, 0.7, 0.0)
	var body: Array = []
	for i in 25:
		var k := float(i) / 24.0
		body.append([0.004 + k * 0.80, lerpf(0.0128, 0.0105, k), lerpf(0.0218, 0.0178, k)])
	body.append([0.812, 0.0070, 0.0120])
	body.append([0.816, 0.0005, 0.0005])
	var parts := [
		[_mesh("saya", func() -> ArrayMesh: return _oval(body, 20, true)), lacquer],
		[_mesh("saya_mouth", func() -> ArrayMesh: return _oval([[0.0, 0.0105, 0.019], [0.0, 0.0142, 0.0232], [0.024, 0.0142, 0.0232], [0.026, 0.0128, 0.0218]], 20, true)), horn],
		[_mesh("saya_end", func() -> ArrayMesh: return _oval([[0.770, 0.0112, 0.0186], [0.772, 0.0120, 0.0196], [0.808, 0.0096, 0.0150], [0.818, 0.0006, 0.0006]], 20, true)), iron],
		# the knob the cord is tied to, and the cord wound round the scabbard there
		[_mesh("saya_knob", func() -> ArrayMesh: return _oval([[0.150, 0.0005, 0.002], [0.153, 0.0185, 0.008], [0.178, 0.0195, 0.009], [0.181, 0.0005, 0.002]], 12, true)), horn],
		[_mesh("saya_cord", func() -> ArrayMesh: return _oval([[0.184, 0.0138, 0.0226], [0.186, 0.0158, 0.0246], [0.226, 0.0156, 0.0244], [0.228, 0.0136, 0.0222]], 20, true)), cord],
	]
	for part: Array in parts:
		var mi := MeshInstance3D.new()
		mi.mesh = part[0]
		mi.material_override = part[1]
		mi.layers = 3
		root.add_child(mi)
	# the loose end of the cord, hanging
	var tail := MeshInstance3D.new()
	tail.mesh = _mesh("saya_tail", func() -> ArrayMesh: return _oval([[0.0, 0.0022, 0.0050], [0.06, 0.0022, 0.0050], [0.13, 0.0022, 0.0050], [0.150, 0.0034, 0.0070], [0.162, 0.0008, 0.0012]], 8, false, 1.0))
	tail.material_override = cord
	tail.layers = 3
	tail.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.016, -0.012, 0.205))
	root.add_child(tail)
	return root


func set_glow(amount: float, color := Color(1.0, 0.9, 0.7)) -> void:
	if blade_material != null and blade_material.shader == _shader:
		blade_material.set_shader_parameter("glow", amount)
		blade_material.set_shader_parameter("glow_col", color)


func set_ghost(color: Color, alpha: float) -> void:
	if blade_material != null and blade_material.shader == _ghost_shader:
		blade_material.set_shader_parameter("color", color)
		blade_material.set_shader_parameter("alpha", alpha)
