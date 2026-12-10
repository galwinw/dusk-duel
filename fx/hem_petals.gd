class_name HemPetals
extends Node3D
## Petals shed by a cloak's hem: they peel off the lowest row of the cloak's cloth bones
## (`cl_cape_<row>_<col>`), a slow trickle at rest and a stream when the cloth moves fast, tumble and
## flutter on the wind (`Meadow.WIND`), light up when the low sun is behind them, come down on the
## stone, skitter a little and are gone within a few seconds. A dark colour sheds pointed maple-like
## leaves, a pale one sheds plain petals. No fire, no light, nothing drawn on the floor.
## Everything is pooled: one MultiMesh per fighter, no node is created after `attach`.
##
## Use (one line, after the cloth is attached):
##     HemPetals.attach(skeleton, Color(0.75, 0.06, 0.05))
## Calling it twice on the same skeleton returns the first one. `burst()` throws a handful at once.

const PETAL := """
shader_type spatial;
render_mode cull_disabled, shadows_disabled;
uniform vec3 color : source_color = vec3(0.75, 0.06, 0.05);
uniform vec3 sun_dir = vec3(0.0, 0.2, -1.0);
uniform float shape = 0.0;      // 0: a pointed five-lobed leaf, 1: a plain petal
uniform float glow = 0.9;       // how strongly it lights up with the sun behind it
varying float seed;
void vertex() {
	seed = INSTANCE_CUSTOM.y;
	// cupped along its length and a little twisted, so it never reads as a flat card
	float cup = 0.55 + 0.5 * fract(seed * 7.3);
	VERTEX.z += (VERTEX.x * VERTEX.x * 1.6 + VERTEX.y * VERTEX.x * (fract(seed * 3.1) - 0.5) * 1.4) * cup;
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	p.y = -p.y;                     // the tip is up
	float inside;
	float vein;
	if (shape < 0.5) {
		// leaf: five pointed lobes fanned round the tip, short ones by the stalk, and the stalk itself
		vec2 q = p + vec2(0.0, 0.22);
		float ang = atan(q.x, q.y);
		float lobe = pow(abs(cos(ang * 3.27 * 0.5)), 2.0);
		float reach = (0.38 + 0.74 * lobe) * mix(1.0, 0.55, smoothstep(1.1, 2.7, abs(ang)));
		inside = reach - length(q);
		inside = max(inside, min(0.035 - abs(p.x), min(p.y + 0.98, -0.2 - p.y)) * 4.0);
		vein = smoothstep(0.05, 0.0, abs(sin(ang * 3.27 * 0.5)) * length(q)) * 0.30;
	} else {
		// petal: a rounded blade, pointed at the root, with a small notch at the tip
		float t = clamp(p.y * 0.5 + 0.5, 0.0, 1.0);
		float half_w = 0.62 * pow(sin(3.14159 * pow(t, 0.72)), 0.70);
		inside = half_w - abs(p.x) - smoothstep(0.80, 1.0, t) * smoothstep(0.10, 0.0, abs(p.x)) * 0.5;
		inside = min(inside, 0.98 - abs(p.y));
		vein = smoothstep(0.06, 0.0, abs(p.x)) * 0.14 * (1.0 - t);
	}
	if (inside < 0.0) discard;
	// each one its own tone: deep, plain, or a little sun-bleached
	float tone = fract(seed * 11.7);
	vec3 c = color * mix(0.50, 1.0, tone);
	c = mix(c, c * vec3(1.20, 1.9, 1.3) + vec3(0.03, 0.0, 0.0), smoothstep(0.72, 1.0, tone) * (1.0 - shape) * 0.55);
	c *= 1.0 - vein;
	c *= mix(0.78, 1.0, smoothstep(0.0, 0.25, inside));      // a darker rim
	if (!FRONT_FACING) NORMAL = -NORMAL;
	// looking toward the sun, the thin blade lights up from behind
	vec3 view_w = (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz;
	float through = pow(clamp(dot(-view_w, sun_dir) * 0.5 + 0.5, 0.0, 1.0), 2.5);
	ALBEDO = c * 0.72;
	BACKLIGHT = c * 0.6;
	EMISSION = c * through * glow;
	ROUGHNESS = 0.85;
	SPECULAR = 0.08;
}
"""

const COUNT := 84
const BIG := AABB(Vector3(-500, -500, -500), Vector3(1000, 1000, 1000))

var _shader: Shader

## 0 stops the shedding; above 1 sheds more.
var intensity := 1.0
## The petals' own clock against real time (DuelFx sets it: they hang in the air while time is borrowed).
var pace := 1.0
var sound_at := Vector3.ZERO      # the middle of the hem, world space (also how DuelFx finds the nearer cloak)
## Height of the floor they come down on.
var floor_y := 0.0

var _sk: Skeleton3D
var _color := Color(0.75, 0.06, 0.05)
var _hem: PackedInt32Array = []        # bone index per column, lowest row
var _above: PackedInt32Array = []      # the row above it
var _closed := false
var _last: PackedVector3Array = []
var _now: PackedVector3Array = []
var _up: PackedVector3Array = []
var _speed := PackedFloat32Array()     # how fast each hem point moves, smoothed
var _mm: MultiMesh
var _mat: ShaderMaterial
var _rng := RandomNumberGenerator.new()
var _p := PackedVector3Array()
var _v := PackedVector3Array()
var _axis := PackedVector3Array()
var _turn := PackedFloat32Array()      # angle round the axis
var _spin := PackedFloat32Array()
var _age := PackedFloat32Array()
var _life := PackedFloat32Array()
var _size := PackedFloat32Array()
var _seed := PackedFloat32Array()
var _down := PackedFloat32Array()      # 0 in the air, else the age at which it came down
var _next := 0
var _owe := 0.0
var _clock := 0.0
var _first := true
var _live := 0


## Petals from `skeleton`'s cloak hem, in `color`. Returns null if the skeleton has no `cl_<piece>_r_c` bones.
static func attach(skeleton: Skeleton3D, color: Color, piece := "cape") -> HemPetals:
	if skeleton == null:
		return null
	var old := skeleton.get_node_or_null("HemPetals") as HemPetals
	if old != null:
		return old
	var f := HemPetals.new()
	f.name = "HemPetals"
	f._sk = skeleton
	f._color = color
	if not f._scan(piece):
		f.free()
		return null
	skeleton.add_child(f)
	return f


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
	_shader = Shader.new()
	_shader.code = PETAL
	var pale := _color.get_luminance() > 0.45
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	quad.subdivide_width = 2
	quad.subdivide_depth = 2
	_mat = ShaderMaterial.new()
	_mat.shader = _shader
	_mat.set_shader_parameter("color", _color)
	_mat.set_shader_parameter("sun_dir", Meadow.sun_dir())
	_mat.set_shader_parameter("shape", 1.0 if pale else 0.0)
	_mat.set_shader_parameter("glow", 0.16 if pale else 0.30)     # a pale petal is already bright in the sun
	quad.material = _mat
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_custom_data = true
	_mm.mesh = quad
	_mm.instance_count = COUNT
	var gone := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO)
	for i in COUNT:
		_mm.set_instance_transform(i, gone)
		_mm.set_instance_custom_data(i, Color(0, 0, 0, 0))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _mm
	mmi.custom_aabb = BIG
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	for a: PackedVector3Array in [_p, _v, _axis]:
		a.resize(COUNT)
	for a: PackedFloat32Array in [_turn, _spin, _age, _life, _size, _seed, _down]:
		a.resize(COUNT)
	var n := _hem.size()
	_now.resize(n)
	_last.resize(n)
	_up.resize(n)
	_speed.resize(n)


## A handful at once (a wound, a dash): `amount` petals thrown off the hem, carried by `push` (m/s).
func burst(amount: int, push := Vector3.ZERO) -> void:
	if _first or _hem.size() < 2:
		return
	for k in mini(amount, COUNT / 2):
		_shed(push * _rng.randf_range(0.25, 0.8), 1.0)


func _shed(push: Vector3, kick: float) -> void:
	var n := _hem.size()
	var segs := n if _closed else n - 1
	# where the cloth moves fastest sheds first: the quicker of two tries
	var c := _rng.randi() % segs
	var c2 := _rng.randi() % segs
	if _speed[c2] > _speed[c]:
		c = c2
	var d := (c + 1) % n
	var u := _rng.randf()
	var at := _now[c].lerp(_now[d], u) + _up[c].lerp(_up[d], u) * _rng.randf() * 0.30
	var moved := (_now[c] - _last[c]).lerp(_now[d] - _last[d], u)      # per second, set in _process
	var body := _sk.global_position
	var out := Vector3(at.x - body.x, 0, at.z - body.z).normalized()
	var i := _next
	_next = (_next + 1) % COUNT
	_p[i] = at + out * 0.02
	_p[i].y = maxf(_p[i].y, floor_y + 0.03)
	# it leaves with part of the cloth's own move, a little outward, and a small lift
	_v[i] = moved * 0.45 + push + out * _rng.randf_range(0.05, 0.45) * kick \
		+ Vector3(_rng.randf_range(-0.2, 0.2), (0.15 + 1.25 * _rng.randf() * _rng.randf()) * kick + 0.35 * minf(moved.length(), 3.0) * _rng.randf(), _rng.randf_range(-0.2, 0.2))
	_axis[i] = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.4, 0.4), _rng.randf_range(-1, 1)).normalized()
	_turn[i] = _rng.randf() * TAU
	_spin[i] = _rng.randf_range(2.5, 8.0) * (1.0 if _rng.randf() < 0.5 else -1.0)
	_age[i] = 0.0
	_life[i] = _rng.randf_range(2.6, 4.6)
	_size[i] = _rng.randf_range(0.042, 0.072)
	_seed[i] = _rng.randf()
	_down[i] = 0.0
	_live = COUNT


func _process(delta: float) -> void:
	if _sk == null or not _sk.is_inside_tree():
		return
	var real := minf(delta, 0.05)
	var dt := real * clampf(pace, 0.0, 1.5)
	_clock += dt
	var world := _sk.global_transform
	var n := _hem.size()
	var centre := Vector3.ZERO
	var jumped := false
	var busy := 0.0
	for c in n:
		var before := _now[c]
		var p := world * _sk.get_bone_global_pose(_hem[c]).origin
		var q := world * _sk.get_bone_global_pose(_above[c]).origin
		_now[c] = p
		_up[c] = q - p
		centre += p
		var moved := Vector3.ZERO if _first else (p - before) / maxf(real, 0.001)
		if moved.length() > 30.0:
			jumped = true           # a round reset moved the fighter: not a swirl of the cloak
			moved = Vector3.ZERO
		_last[c] = p - moved        # so that (_now - _last) is this frame's speed in m/s
		_speed[c] = lerpf(_speed[c], moved.length(), clampf(real * 12.0, 0.0, 1.0))
		busy += _speed[c]
	busy /= float(n)
	sound_at = centre / float(n)
	_first = false
	var shown := is_visible_in_tree() and _sk.is_visible_in_tree()
	# ---- shedding: a trickle at rest, a stream when the hem moves
	if shown and not jumped and intensity > 0.0:
		_owe += dt * intensity * (2.0 + clampf((busy - 0.25) * 7.0, 0.0, 24.0))
		while _owe >= 1.0:
			_owe -= 1.0
			_shed(Vector3.ZERO, 0.6 + minf(busy, 2.0) * 0.4)
	if _live <= 0 or dt <= 0.0:
		return
	# ---- flight
	var gone := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO)
	var wind := Vector3(Meadow.WIND.x, 0, Meadow.WIND.y)
	var alive := 0
	for i in COUNT:
		var life := _life[i]
		if life <= 0.0:
			continue
		var age := _age[i] + dt
		if age >= life:
			_life[i] = 0.0
			_mm.set_instance_transform(i, gone)
			continue
		alive += 1
		_age[i] = age
		var s := _seed[i]
		var p := _p[i]
		var v := _v[i]
		var basis: Basis
		if _down[i] > 0.0:
			# on the stone: slides a little way with the wind, lying flat, then is gone
			v = v.lerp(Vector3.ZERO, minf(dt * 3.5, 1.0))
			v.y = 0.0
			p += v * dt
			p.y = floor_y + 0.012 + s * 0.006
			basis = Basis(Vector3.UP, _turn[i]) * Basis(Vector3.RIGHT, -PI * 0.5 + (s - 0.5) * 0.25)
		else:
			# in the air: the wind comes in gusts; the petal falls slowly, slips sideways as it rocks,
			# and now and then is lifted
			var gust := 0.55 + 0.45 * sin(_clock * 0.9 + p.x * 0.7 + p.z * 0.5) + 0.25 * sin(_clock * 2.3 + s * 30.0)
			var rock := sin(_clock * (3.0 + s * 3.0) + s * 40.0)
			var slip := Vector3(cos(s * TAU), 0, sin(s * TAU)) * rock * 0.55
			var sink := -(0.20 + 0.22 * s) + 0.42 * maxf(sin(_clock * 1.3 + s * 17.0), 0.0) * gust
			var want := wind * (0.95 * gust) + slip + Vector3(0, sink, 0)
			v = v.lerp(want, minf(dt * 2.4, 1.0))
			p += v * dt
			_turn[i] += _spin[i] * dt * (0.6 + 0.5 * absf(rock))
			basis = Basis(_axis[i], _turn[i])
			if p.y <= floor_y + 0.015 and v.y <= 0.0:
				_down[i] = age
				_life[i] = minf(life, age + 0.9 + s * 0.9)
				life = _life[i]
				v = Vector3(v.x, 0, v.z) * 0.6
				_turn[i] = s * TAU
		_p[i] = p
		_v[i] = v
		# it unfurls as it leaves the cloth and shrivels as it goes
		var k := age / life
		var size := _size[i] * smoothstep(0.0, 0.12, age) * (1.0 - smoothstep(0.80, 1.0, k))
		_mm.set_instance_transform(i, Transform3D(basis.scaled_local(Vector3(size * 0.82, size, size)), p))
		_mm.set_instance_custom_data(i, Color(k, s, 0, 0))
	_live = alive
