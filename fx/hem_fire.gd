class_name HemFire
extends Node3D
## Fire on a burning cloak hem: tongues of flame that leave the cloth and trail behind it when it moves,
## embers that rise and drift on the wind, and a flickering light on the floor under it.
## Follows the lowest row of the cloak's cloth bones (`cl_cape_<row>_<col>`), so it burns wherever the
## hem really is. Everything is pooled: two MultiMeshes, one light, one floor quad per fighter.
##
## Use (one line, after the cloth is attached):
##     HemFire.attach(skeleton, Color(1.0, 0.10, 0.02), Color(1.0, 0.62, 0.14))
## or, reading `ember_a` / `ember_b` from the cloak's own material (returns null if no hem burns):
##     HemFire.attach_auto(model)
## Calling either twice on the same skeleton returns the first one.

const LICK := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec3 color_a : source_color = vec3(1.0, 0.1, 0.02);     // the flame's edge
uniform vec3 color_b : source_color = vec3(1.0, 0.62, 0.14);    // its heart
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
varying float age;
varying float seed;
void vertex() {
	age = INSTANCE_CUSTOM.x;
	seed = INSTANCE_CUSTOM.y;
	// faces the camera, stays upright along its own rise (the instance's y axis)
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 rise = MODEL_MATRIX[1].xyz;
	float tall = length(rise);
	vec3 up = rise / max(tall, 0.0001);
	vec3 to_eye = normalize(CAMERA_POSITION_WORLD - origin);
	vec3 side = normalize(cross(up, to_eye));
	float wide = length(MODEL_MATRIX[0].xyz);
	vec3 world = origin + side * VERTEX.x * wide + up * VERTEX.y * tall;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
}
void fragment() {
	float y = 1.0 - UV.y;                      // 0 at the root of the tongue, 1 at its tip
	float x = UV.x * 2.0 - 1.0;
	// the tongue leans and wavers more the higher it gets
	x += (sin(y * 4.0 + TIME * 9.0 + seed * 40.0) * 0.15 + sin(y * 9.0 - TIME * 14.0 + seed * 9.0) * 0.07) * y;
	float n = noise(vec2(x * 2.2 + seed * 13.0, y * 2.6 - TIME * 3.0 + seed * 7.0));
	// a teardrop: round at the root, drawn to a point; it thins and lifts off the cloth as it ages
	float w = 0.78 * pow(1.0 - y, 0.85) * smoothstep(0.0, 0.18, y) * (1.0 - 0.45 * age);
	float lift = age * age * 0.70;
	float inside = 1.0 - abs(x) / max(w, 0.0001) + (n - 0.5) * 0.55 - smoothstep(lift, lift * 0.6, y) * step(0.02, lift) * 2.0;
	float aa = fwidth(inside) * 1.2;
	float body = smoothstep(0.0, aa + 0.02, inside);
	// three tones, hard-edged: a pale heart low in the tongue, the hot colour, the deep edge;
	// the tip goes to smoke as it dies
	float heat = inside * (1.0 - 0.80 * y) * (1.0 - 0.55 * age);
	float mid = smoothstep(0.13, 0.13 + aa + 0.02, heat);
	float heart = smoothstep(0.42, 0.42 + aa + 0.02, heat);
	vec3 c = color_a * 1.7;
	c = mix(c, mix(color_a, color_b, 0.65) * 2.6, mid);
	c = mix(c, mix(color_b, vec3(1.0), 0.40) * 4.0, heart);
	float smoke = smoothstep(0.55, 1.0, age) * (1.0 - mid) * smoothstep(0.25, 0.7, y);
	c = mix(c, vec3(0.035, 0.022, 0.06), smoke * 0.7);
	ALBEDO = c;
	ALPHA = body * (1.0 - smoothstep(0.80, 1.0, age)) * smoothstep(0.0, 0.06, age);
}
"""

const EMBER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec3 color_a : source_color = vec3(1.0, 0.1, 0.02);
uniform vec3 color_b : source_color = vec3(1.0, 0.62, 0.14);
varying float age;
varying float seed;
void vertex() {
	age = INSTANCE_CUSTOM.x;
	seed = INSTANCE_CUSTOM.y;
	float s = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * s, INV_VIEW_MATRIX[1] * s, INV_VIEW_MATRIX[2] * s, MODEL_MATRIX[3]);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float flick = 0.65 + 0.35 * sin(TIME * (17.0 + seed * 20.0) + seed * 50.0);
	float heat = (1.0 - age) * flick;
	ALBEDO = mix(color_a, mix(color_b, vec3(1.0), 0.3), smoothstep(0.2, 0.9, heat)) * (1.2 + 4.0 * heat) * smoothstep(1.0, 0.2, r);
	ALPHA = smoothstep(1.0, 0.55, r) * smoothstep(0.0, 0.25, 1.0 - age) * smoothstep(0.0, 0.05, age);
}
"""

## Light lying on the floor under the fire (on top of the real OmniLight: the floor is in full sun,
## so the pool is drawn as well as lit).
const POOL := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec3 color : source_color = vec3(1.0, 0.4, 0.1);
uniform float power = 1.0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float n = noise(p * 3.0 + vec2(TIME * 1.7, -TIME * 1.1));
	float a = smoothstep(1.0, 0.0, r + (n - 0.5) * 0.35);
	ALBEDO = color * a * a * power * (0.8 + 0.4 * n);
}
"""

const LICKS := 96
const EMBERS := 40
const BIG := AABB(Vector3(-500, -500, -500), Vector3(1000, 1000, 1000))

static var _lick_shader: Shader
static var _ember_shader: Shader
static var _pool_shader: Shader

## 0 puts the fire out (flames stop leaving the hem, the light dies); above 1 it flares.
var intensity := 1.0
var sound_at := Vector3.ZERO      # AUDIO: the middle of the burning hem, world space (read by DuelAudio)
## Height of the floor the light falls on.
var floor_y := 0.0

var _sk: Skeleton3D
var _a := Color(1.0, 0.10, 0.02)
var _b := Color(1.0, 0.62, 0.14)
var _hem: PackedInt32Array = []        # bone index per column, lowest row
var _above: PackedInt32Array = []      # the row above it
var _closed := false
var _last: PackedVector3Array = []
var _now: PackedVector3Array = []
var _up: PackedVector3Array = []
var _fire: MultiMesh
var _embers: MultiMesh
var _light: OmniLight3D
var _pool: MeshInstance3D
var _pool_mat: ShaderMaterial
var _rng := RandomNumberGenerator.new()
var _lp := PackedVector3Array()
var _lv := PackedVector3Array()
var _la := PackedFloat32Array()
var _ll := PackedFloat32Array()
var _ls := PackedFloat32Array()        # size
var _lseed := PackedFloat32Array()
var _li := 0
var _ep := PackedVector3Array()
var _ev := PackedVector3Array()
var _ea := PackedFloat32Array()
var _el := PackedFloat32Array()
var _eseed := PackedFloat32Array()
var _ei := 0
var _owe_l := 0.0
var _owe_e := 0.0
var _clock := 0.0
var _first := true


## Fire on `skeleton`'s cloak hem. `color_a` is the flame's deep edge, `color_b` its heart
## (the cloak material's `ember_a` / `ember_b`). Returns null if the skeleton has no `cl_<piece>_r_c` bones.
static func attach(skeleton: Skeleton3D, color_a: Color, color_b: Color, piece := "cape") -> HemFire:
	if skeleton == null:
		return null
	var old := skeleton.get_node_or_null("HemFire") as HemFire
	if old != null:
		return old
	var f := HemFire.new()
	f.name = "HemFire"
	f._sk = skeleton
	f._a = color_a
	f._b = color_b
	if not f._scan(piece):
		f.free()
		return null
	skeleton.add_child(f)
	return f


## Finds the skeleton and the burning cloak material (shader parameter `ember` above 0) under `model`
## and attaches with that material's `ember_a` / `ember_b`. Returns null when nothing burns.
static func attach_auto(model: Node) -> HemFire:
	if model == null:
		return null
	var found := model.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		return null
	var sk := found[0] as Skeleton3D
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var m := mi.get_surface_override_material(s) as ShaderMaterial
			if m == null:
				continue
			var ember: Variant = m.get_shader_parameter("ember")
			if ember == null or float(ember) <= 0.0:
				continue
			var a: Variant = m.get_shader_parameter("ember_a")
			var b: Variant = m.get_shader_parameter("ember_b")
			return attach(sk, a if a != null else Color(1.0, 0.07, 0.01), b if b != null else Color(1.0, 0.62, 0.12))
	return null


func _scan(piece: String) -> bool:
	var cells := {}
	var rows := 0
	var cols := 0
	var prefix := "cl_%s_" % piece
	for i in _sk.get_bone_count():
		var bone := _sk.get_bone_name(i)
		if not bone.begins_with(prefix):
			continue
		var parts := bone.trim_prefix(prefix).split("_")
		if parts.size() != 2:
			continue
		var cell := Vector2i(int(parts[0]), int(parts[1]))
		cells[cell] = i
		rows = maxi(rows, cell.x + 1)
		cols = maxi(cols, cell.y + 1)
	if rows < 2 or cols < 2:
		return false
	# the hem is whichever end row hangs lower at rest
	var low := rows - 1
	var next := rows - 2
	if cells.has(Vector2i(0, 0)) and cells.has(Vector2i(rows - 1, 0)):
		if _sk.get_bone_global_rest(cells[Vector2i(0, 0)]).origin.y < _sk.get_bone_global_rest(cells[Vector2i(rows - 1, 0)]).origin.y:
			low = 0
			next = 1
	for c in cols:
		if cells.has(Vector2i(low, c)) and cells.has(Vector2i(next, c)):
			_hem.append(cells[Vector2i(low, c)])
			_above.append(cells[Vector2i(next, c)])
	if _hem.size() < 2:
		return false
	var first := _sk.get_bone_global_rest(_hem[0]).origin
	var second := _sk.get_bone_global_rest(_hem[1]).origin
	var last := _sk.get_bone_global_rest(_hem[_hem.size() - 1]).origin
	_closed = first.distance_to(last) < first.distance_to(second) * 2.2
	return true


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	_rng.seed = hash(_sk.get_path()) if _sk.is_inside_tree() else 5
	if _lick_shader == null:
		_lick_shader = Shader.new()
		_lick_shader.code = LICK
		_ember_shader = Shader.new()
		_ember_shader.code = EMBER
		_pool_shader = Shader.new()
		_pool_shader.code = POOL
	_fire = _make(LICKS, _lick_shader, Vector2(1, 1), Vector3(0, 0.5, 0), 1)
	_embers = _make(EMBERS, _ember_shader, Vector2(1, 1), Vector3.ZERO, 2)
	for a: PackedVector3Array in [_lp, _lv]:
		a.resize(LICKS)
	for a: PackedFloat32Array in [_la, _ll, _ls, _lseed]:
		a.resize(LICKS)
	for a: PackedVector3Array in [_ep, _ev]:
		a.resize(EMBERS)
	for a: PackedFloat32Array in [_ea, _el, _eseed]:
		a.resize(EMBERS)
	_now.resize(_hem.size())
	_last.resize(_hem.size())
	_up.resize(_hem.size())
	_light = OmniLight3D.new()
	_light.light_color = _a.lerp(_b, 0.45)
	_light.omni_range = 2.4
	_light.omni_attenuation = 1.3
	_light.shadow_enabled = false
	_light.light_specular = 0.2
	add_child(_light)
	_pool = MeshInstance3D.new()
	var quad := PlaneMesh.new()
	quad.size = Vector2(2.6, 2.6)
	_pool.mesh = quad
	_pool_mat = ShaderMaterial.new()
	_pool_mat.shader = _pool_shader
	_pool_mat.set_shader_parameter("color", _a.lerp(_b, 0.35))
	_pool.material_override = _pool_mat
	_pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_pool)


func _make(count: int, shader: Shader, size: Vector2, offset: Vector3, priority: int) -> MultiMesh:
	var quad := QuadMesh.new()
	quad.size = size
	quad.center_offset = offset
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("color_a", _a)
	m.set_shader_parameter("color_b", _b)
	m.render_priority = priority
	quad.material = m
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = quad
	mm.instance_count = count
	var gone := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO)
	for i in count:
		mm.set_instance_transform(i, gone)
		mm.set_instance_custom_data(i, Color(1, 0, 0, 0))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.custom_aabb = BIG
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	return mm


func _process(delta: float) -> void:
	if _sk == null or not _sk.is_inside_tree():
		return
	var dt := minf(delta, 0.05)
	_clock += dt
	var world := _sk.global_transform
	var n := _hem.size()
	var centre := Vector3.ZERO
	var lowest := 1e9
	for c in n:
		_last[c] = _now[c]
		var p := world * _sk.get_bone_global_pose(_hem[c]).origin
		var q := world * _sk.get_bone_global_pose(_above[c]).origin
		_now[c] = p
		_up[c] = q - p
		centre += p
		lowest = minf(lowest, p.y)
	centre /= float(n)
	if _first:
		_first = false
		for c in n:
			_last[c] = _now[c]
	var shown := is_visible_in_tree() and _sk.is_visible_in_tree()
	var power := intensity if shown else 0.0
	var body := world.origin
	# ---- new tongues and embers, along the hem
	var segs := n if _closed else n - 1
	_owe_l += dt * 84.0 * power
	_owe_e += dt * 15.0 * power
	while _owe_l >= 1.0:
		_owe_l -= 1.0
		var c := _rng.randi() % segs
		var d := (c + 1) % n
		var u := _rng.randf()
		var lift := _rng.randf() * _rng.randf() * 0.55          # most right at the edge, some up the burning band
		var at := _now[c].lerp(_now[d], u) + _up[c].lerp(_up[d], u) * lift
		var moved := (_now[c] - _last[c]).lerp(_now[d] - _last[d], u) / maxf(dt, 0.001)
		var out := Vector3(at.x - body.x, 0, at.z - body.z).normalized()
		var i := _li
		_li = (_li + 1) % LICKS
		_lp[i] = at + out * 0.015 - Vector3(0, 0.035, 0)
		_lv[i] = moved * 0.40 + out * _rng.randf_range(0.0, 0.25) + Vector3(0, _rng.randf_range(0.25, 0.70), 0)
		_la[i] = 0.0
		_ll[i] = _rng.randf_range(0.28, 0.55) / (1.0 + minf(moved.length() * 0.12, 0.8))
		_ls[i] = _rng.randf_range(0.060, 0.135) * clampf(0.7 + 0.3 * power, 0.5, 1.4)
		_lseed[i] = _rng.randf()
	while _owe_e >= 1.0:
		_owe_e -= 1.0
		var c := _rng.randi() % segs
		var d := (c + 1) % n
		var at := _now[c].lerp(_now[d], _rng.randf()) + _up[c] * _rng.randf() * 0.5
		var moved := (_now[c] - _last[c]) / maxf(dt, 0.001)
		var i := _ei
		_ei = (_ei + 1) % EMBERS
		_ep[i] = at
		_ev[i] = moved * 0.35 + Vector3(_rng.randf_range(-0.3, 0.3), _rng.randf_range(0.5, 1.3), _rng.randf_range(-0.3, 0.3))
		_ea[i] = 0.0
		_el[i] = _rng.randf_range(0.8, 1.9)
		_eseed[i] = _rng.randf()
	# ---- move and draw
	var gone := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO)
	var wind := Vector3(Meadow.WIND.x, 0, Meadow.WIND.y)
	for i in LICKS:
		var life := _ll[i]
		if life <= 0.0:
			continue
		var age := _la[i] + dt
		if age >= life:
			_ll[i] = 0.0
			_fire.set_instance_transform(i, gone)
			continue
		_la[i] = age
		var v := _lv[i]
		v.y += 1.6 * dt
		v.x = lerpf(v.x, wind.x * 0.35, minf(dt * 3.0, 1.0))
		v.z = lerpf(v.z, wind.z * 0.35, minf(dt * 3.0, 1.0))
		_lv[i] = v
		var p := _lp[i] + v * dt
		_lp[i] = p
		var k := age / life
		var size := _ls[i] * (0.55 + 0.9 * sin(minf(k * 2.2, 1.0) * PI * 0.5))
		# the tongue rises along its own flight, so a moving hem leaves leaning, trailing flames
		var rise := (v + Vector3(0, 1.2, 0)).normalized()
		var side := rise.cross(Vector3.FORWARD if absf(rise.z) < 0.9 else Vector3.RIGHT).normalized()
		_fire.set_instance_transform(i, Transform3D(Basis(side * size, rise * size * 1.7, side.cross(rise)), p))
		_fire.set_instance_custom_data(i, Color(k, _lseed[i], 0, 0))
	for i in EMBERS:
		var life := _el[i]
		if life <= 0.0:
			continue
		var age := _ea[i] + dt
		if age >= life:
			_el[i] = 0.0
			_embers.set_instance_transform(i, gone)
			continue
		_ea[i] = age
		var seed_i := _eseed[i]
		var v := _ev[i]
		v = v.lerp(wind * 0.6 + Vector3(sin(_clock * 3.1 + seed_i * 40.0) * 0.5, 0.55, cos(_clock * 2.3 + seed_i * 25.0) * 0.5), minf(dt * 1.8, 1.0))
		_ev[i] = v
		var p := _ep[i] + v * dt
		_ep[i] = p
		var size := lerpf(0.012, 0.026, seed_i) * (1.0 - 0.5 * age / life)
		_embers.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * size), p))
		_embers.set_instance_custom_data(i, Color(age / life, seed_i, 0, 0))
	# ---- the light it throws: flickers, and fades as the hem leaves the floor
	var flicker := 0.78 + 0.22 * sin(_clock * 19.0) * sin(_clock * 7.3 + 1.0) + 0.12 * sin(_clock * 43.0)
	var near := clampf(1.0 - (lowest - floor_y - 0.25) / 1.1, 0.0, 1.0)
	_light.global_position = Vector3(centre.x, maxf(lowest, floor_y + 0.10) + 0.12, centre.z)
	sound_at = _light.global_position
	_light.light_energy = 4.0 * flicker * power
	_light.visible = power > 0.01
	_pool.global_position = Vector3(centre.x, floor_y + 0.015, centre.z)
	_pool.visible = power > 0.01 and near > 0.01
	_pool_mat.set_shader_parameter("power", 0.60 * flicker * near * power)
