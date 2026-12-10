class_name TreeBuilder
extends RefCounted
## Trees that are not spheres: a bent trunk with limbs, an irregular crown made of several lobes, each a
## small dark core hidden under leaf cards. A card is a spray of leaves cut out in the shader, shaded with
## the normal pointing out of the crown so the whole crown lights as one soft volume, and it lets the low
## sun through. Willows hang long strands, pines carry flat pads. Everything sways in one wind.
##
## Meshes are unit trees (about 8 m tall at scale 1), instanced with MultiMesh: instance colour = leaf
## colour, custom data x = wind phase. Card data rides in UV: x = u + 2 * kind (0 leaves, 1 hanging strand,
## 2 solid core), y = v + 2 * card number.

const LEAF := """
shader_type spatial;
render_mode cull_disabled, world_vertex_coords;
uniform vec3 sun_dir;
uniform vec2 wind = vec2(0.86, 0.5);
uniform float sway = 1.0;
varying float kind;
varying float card;
varying vec2 cuv;
varying float dist;
varying float phase;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
#ifdef TOON
#include "res://world/toon.gdshaderinc"
#endif
void vertex() {
	kind = floor(UV.x * 0.5 + 0.01);
	card = floor(UV.y * 0.5 + 0.01);
	cuv = vec2(UV.x - kind * 2.0, UV.y - card * 2.0);
	phase = INSTANCE_CUSTOM.x * 6.283;
	vec3 root = MODEL_MATRIX[3].xyz;
	float high = clamp((VERTEX.y - root.y) / (8.0 * length(MODEL_MATRIX[1].xyz)), 0.0, 1.5);
	float t = TIME * 0.9 + phase;
	// the whole crown leans and comes back; strands swing further toward their tips; every card shivers
	float lean = (sin(t + root.x * 0.05) * 0.6 + sin(t * 2.3 + root.z * 0.11) * 0.4) * 0.07 * high * high;
	float hang = kind > 0.5 && kind < 1.5 ? cuv.y * cuv.y : 0.0;
	float swing = (sin(t * 1.4 + card * 1.7) * 0.22 + sin(t * 0.6 + card) * 0.2) * hang;
	float shiver = sin(t * 5.0 + card * 3.1 + cuv.x * 4.0) * 0.025 * step(kind, 1.5);
	VERTEX.xz += wind * (lean + swing) * sway;
	VERTEX.y += shiver * sway;
	dist = length((VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}
float leaf(vec2 p, vec2 at, float ang, float len, float wid) {
	vec2 d = p - at;
	float c = cos(ang);
	float s = sin(ang);
	vec2 q = vec2(c * d.x + s * d.y, -s * d.x + c * d.y) / vec2(len, wid);
	// pointed at the tip, round at the stem
	float r = length(q * vec2(1.0, 1.0 + max(q.x, 0.0) * 0.9));
	return 1.0 - r;
}
void fragment() {
	vec3 base = COLOR.rgb;
	float shade = 1.0;
	float tone = 0.5;
	if (kind < 1.5) {
		bool strand = kind > 0.5;
		vec2 cells = strand ? vec2(4.0, 9.0) : vec2(5.2, 5.2);
		vec2 g = cuv * cells;
		vec2 cell = floor(g);
		float best = -1.0;
		for (int j = -1; j <= 1; j++) {
			for (int i = -1; i <= 1; i++) {
				vec2 o = cell + vec2(float(i), float(j));
				vec2 id = o + card * 7.3;
				vec2 at = o + vec2(hash(id), hash(id + 3.1)) * 0.8 + 0.1;
				vec2 centre = at / cells - 0.5;
				// leaves point away from the middle of the card; on a strand they hang
				float ang = strand ? (1.5708 + (hash(id + 5.0) - 0.5) * 0.9) : (atan(centre.y, centre.x) + (hash(id + 5.0) - 0.5) * 1.6);
				float len = (strand ? 0.75 : 0.78) * (0.7 + hash(id + 9.0) * 0.5);
				float keep = strand ? step(abs(centre.x), 0.47) : step(length(centre), 0.47 - hash(id + 1.0) * 0.10);
				float v = leaf(g, at, ang, len, len * (strand ? 0.24 : 0.42)) * keep;
				if (v > best) { best = v; tone = hash(id + 13.0); }
			}
		}
		// far off, single leaves would be smaller than a pixel: the card fills in to a soft mass
		float fill = smoothstep(70.0, 220.0, dist);
		vec2 e = (cuv - 0.5) * 2.0;
		float mass = (strand ? 1.0 - max(abs(e.x) * 1.15, abs(e.y)) : 0.92 - length(e)) + (hash(floor(cuv * 9.0) + card) - 0.5) * 0.25;
#ifdef TOON
		// each card closes up into one scalloped leaf mass with a tone of its own
		float lobes = 0.86 - length(e) + 0.10 * sin(atan(e.y, e.x) * 6.0 + card * 2.4) + 0.05 * sin(atan(e.y, e.x) * 13.0 + card);
		mass = mix(mass, strand ? mass : lobes, TOON_K);
		fill = max(fill, 0.85 * TOON_K);
#endif
		float a = mix(best, max(best, mass), fill);
		if (a < 0.04) discard;
		shade = 0.72 + 0.28 * smoothstep(0.04, 0.5, best);
		// as a mass, each card keeps one tone of its own, so the crown stays mottled instead of flat
		tone = mix(tone, hash(vec2(card, 3.0)), fill);
		shade *= mix(1.0, 0.55 + 0.6 * hash(vec2(card, 9.0)), fill);
	} else {
		tone = 0.45;
		shade = 0.74;
	}
	vec3 c = base * (0.50 + 0.70 * tone) * shade;
	c = mix(c, c * vec3(1.18, 1.0, 0.60), step(0.82, tone) * 0.6);
#ifdef TOON
	c = toon_post(c, 6.0, 0.8);
#endif
	ALBEDO = c;
	vec3 view_w = (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz;
	float through = pow(clamp(dot(-view_w, sun_dir) * 0.5 + 0.5, 0.0, 1.0), 3.0);
	BACKLIGHT = c * 0.9;
	EMISSION = c * through * (kind < 1.5 ? 0.30 : 0.22);
	ROUGHNESS = 0.62;
	SPECULAR = 0.25;
#ifdef TOON
	EMISSION *= 0.6;
	ROUGHNESS = 0.92;
	SPECULAR = 0.0;
#endif
}
"""

static var _mat: ShaderMaterial
static var _cards := 0


static func leaf_material(sun: Vector3) -> ShaderMaterial:
	if _mat == null:
		var s := Shader.new()
		s.code = TownToon.code(LEAF)
		_mat = ShaderMaterial.new()
		_mat.shader = s
		_mat.set_shader_parameter("sun_dir", sun)
	return _mat


static func _tube(geo: TownGeo, pts: Array, radii: Array, sides: int) -> void:
	var rings: Array = []
	var run := 0.0
	var runs: Array = []
	for i in pts.size():
		var dir: Vector3 = ((pts[mini(i + 1, pts.size() - 1)] as Vector3) - (pts[maxi(i - 1, 0)] as Vector3)).normalized()
		var side := dir.cross(Vector3.RIGHT if absf(dir.x) < 0.8 else Vector3.BACK).normalized()
		var up := dir.cross(side)
		var ring: Array = []
		for k in sides + 1:
			var a := TAU * k / sides
			ring.append(side * cos(a) + up * sin(a))
		rings.append(ring)
		if i > 0:
			run += (pts[i] as Vector3).distance_to(pts[i - 1])
		runs.append(run)
	for i in pts.size() - 1:
		for k in sides:
			var n0: Vector3 = rings[i][k]
			var n1: Vector3 = rings[i][k + 1]
			var m0: Vector3 = rings[i + 1][k]
			var m1: Vector3 = rings[i + 1][k + 1]
			var r0: float = radii[i]
			var r1: float = radii[i + 1]
			var p0: Vector3 = pts[i]
			var p1: Vector3 = pts[i + 1]
			var u0 := float(k) / sides * 1.2
			var u1 := float(k + 1) / sides * 1.2
			geo.quad("bark", p0 + n1 * r0, p0 + n0 * r0, p1 + m0 * r1, p1 + m1 * r1, Vector2(u1, -runs[i]), Vector2(u0, -runs[i]), Vector2(u0, -runs[i + 1]), Vector2(u1, -runs[i + 1]), Color.WHITE, [n1, n0, m0, m1])


## One leaf card: a quad facing `face`, shaded as if it faced `out`. kind 0 leaves, 1 strand.
static func _card(geo: TownGeo, at: Vector3, face: Vector3, up_hint: Vector3, w: float, h: float, out: Vector3, kind: int) -> void:
	var x := up_hint.cross(face).normalized()
	if x.length_squared() < 0.5:
		x = Vector3.RIGHT
	var y := face.cross(x).normalized()
	var n := out.normalized()
	var k := float(kind) * 2.0
	var c := float(_cards % 400) * 2.0
	_cards += 1
	var a := at - x * w * 0.5
	var b := at + x * w * 0.5
	if kind == 1:
		# hangs from `at`
		geo.quad("leaf", a - y * h, b - y * h, b, a, Vector2(k, c + 1.0), Vector2(k + 1.0, c + 1.0), Vector2(k + 1.0, c), Vector2(k, c), Color.WHITE, [n, n, n, n])
	else:
		geo.quad("leaf", a - y * h * 0.5, b - y * h * 0.5, b + y * h * 0.5, a + y * h * 0.5, Vector2(k, c + 1.0), Vector2(k + 1.0, c + 1.0), Vector2(k + 1.0, c), Vector2(k, c), Color.WHITE, [n, n, n, n])


## A lumpy dark core, so the crown has a body behind its leaves.
static func _core(geo: TownGeo, rng: RandomNumberGenerator, at: Vector3, r: Vector3, centre: Vector3) -> void:
	var lon := 6
	var lat := 4
	var pts: Array = []
	for j in lat + 1:
		var row: Array = []
		var v := PI * j / lat
		for i in lon:
			var u := TAU * i / lon
			var d := Vector3(sin(v) * cos(u), cos(v), sin(v) * sin(u))
			row.append(at + d * r * rng.randf_range(0.75, 1.1))
		row.append(row[0])
		pts.append(row)
	for j in lat:
		for i in lon:
			var a: Vector3 = pts[j + 1][i]
			var b: Vector3 = pts[j + 1][i + 1]
			var c: Vector3 = pts[j][i + 1]
			var d: Vector3 = pts[j][i]
			geo.quad("leaf", a, b, c, d, Vector2(4.5, 0.5), Vector2(4.5, 0.5), Vector2(4.5, 0.5), Vector2(4.5, 0.5), Color.WHITE,
				[(a - centre).normalized(), (b - centre).normalized(), (c - centre).normalized(), (d - centre).normalized()])


static func _lobe(geo: TownGeo, rng: RandomNumberGenerator, at: Vector3, r: Vector3, centre: Vector3, cards: int, size: float) -> void:
	_core(geo, rng, at, r * 0.72, centre)
	for i in cards:
		var d := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.55, 1.0), rng.randf_range(-1, 1)).normalized()
		var pos := at + d * r * rng.randf_range(0.78, 1.02)
		var face := (d + Vector3(rng.randf_range(-0.5, 0.5), rng.randf_range(-0.3, 0.6), rng.randf_range(-0.5, 0.5))).normalized()
		var s := size * rng.randf_range(0.8, 1.25)
		_card(geo, pos, face, Vector3(rng.randf_range(-0.4, 0.4), 1, rng.randf_range(-0.4, 0.4)).normalized(), s, s, (pos - centre) + Vector3(0, 0.6, 0), 0)


## kind: "broadleaf", "willow", "pine", "shrub". `detail` 1 near, 0.45 far.
static func tree(kind: String, seed: int, detail: float) -> TownGeo:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var geo := TownGeo.new()
	var sides := 6 if detail > 0.7 else 4
	if kind == "shrub":
		_lobe(geo, rng, Vector3(0, 0.9, 0), Vector3(1.3, 0.9, 1.3), Vector3(0, 0.3, 0), int(26 * detail), 1.2)
		_lobe(geo, rng, Vector3(0.9, 0.6, 0.3), Vector3(0.9, 0.6, 0.9), Vector3(0, 0.3, 0), int(14 * detail), 1.0)
		return geo
	var lean := Vector3(rng.randf_range(-0.14, 0.14), 0, rng.randf_range(-0.14, 0.14))
	if kind == "pine":
		lean *= 2.6
	var fork_h := {"broadleaf": 2.8, "willow": 3.2, "pine": 7.6}[kind] as float
	var trunk: Array = []
	var radii: Array = []
	var segs := 4 if kind != "pine" else 7
	for i in segs + 1:
		var t := float(i) / segs
		trunk.append(Vector3(lean.x * t * t * fork_h + sin(t * 4.0 + seed) * 0.10, t * fork_h, lean.z * t * t * fork_h + cos(t * 3.0 + seed) * 0.10))
		radii.append((lerpf(0.44, 0.24, t) if kind != "pine" else lerpf(0.30, 0.07, t)) * (1.0 + 0.5 * pow(1.0 - t, 6.0)))
	_tube(geo, trunk, radii, sides)
	var fork: Vector3 = trunk[-1]
	if kind == "broadleaf":
		var centre := fork + Vector3(0, 2.3, 0)
		var lobes := 7
		for i in lobes:
			var az := TAU * i / (lobes - 1) + rng.randf_range(-0.4, 0.4)
			var top := i == lobes - 1
			var reach := 0.0 if top else rng.randf_range(1.6, 2.5)
			var at := centre + Vector3(cos(az) * reach, (1.5 if top else rng.randf_range(-0.9, 0.7)), sin(az) * reach)
			var r := Vector3.ONE * rng.randf_range(1.35, 1.9)
			r.y *= 0.82
			var mid := fork.lerp(at, 0.5) + Vector3(0, 0.35, 0)
			_tube(geo, [fork, mid, at], [0.22, 0.14, 0.06], 4)
			_lobe(geo, rng, at, r, centre - Vector3(0, 1.0, 0), int(34 * detail), 1.6 if detail > 0.7 else 2.3)
	elif kind == "willow":
		var centre := fork + Vector3(0, 1.8, 0)
		var arms := 8
		for i in arms:
			var az := TAU * i / arms + rng.randf_range(-0.3, 0.3)
			var reach := rng.randf_range(2.0, 3.3)
			var out := Vector3(cos(az), 0, sin(az))
			var knee := fork + out * reach * 0.55 + Vector3(0, rng.randf_range(1.9, 2.6), 0)
			var tip := fork + out * reach + Vector3(0, rng.randf_range(1.5, 2.2), 0)
			_tube(geo, [fork, knee, tip], [0.15, 0.09, 0.04], 4)
			_lobe(geo, rng, knee, Vector3(1.3, 0.8, 1.3), centre - Vector3(0, 1.5, 0), int(9 * detail), 1.6)
			# curtains of strands hang from the arm
			var strands := int(7 * detail) + 2
			for k in strands:
				var along := rng.randf_range(0.25, 1.1)
				var from := fork.lerp(tip, along) + Vector3(rng.randf_range(-0.5, 0.5), rng.randf_range(0.3, 0.9) * (1.0 - absf(along - 0.6)), rng.randf_range(-0.5, 0.5))
				from.y = maxf(from.y, 3.6)
				var face := (out + Vector3(rng.randf_range(-0.9, 0.9), 0, rng.randf_range(-0.9, 0.9))).normalized()
				var drop := minf(rng.randf_range(2.6, 4.6), from.y - 0.5)
				_card(geo, from, face, Vector3.UP, rng.randf_range(1.0, 1.5), drop, (from - centre) * Vector3(1, 0, 1) + Vector3(0, 0.8, 0), 1)
	elif kind == "pine":
		# layered pads on bare, reaching limbs up a leaning trunk
		var pads := 7
		for i in pads:
			var f := float(i) / (pads - 1)
			var on: Vector3 = trunk[clampi(int((0.45 + 0.55 * f) * segs), 0, segs)]
			var az := rng.randf() * TAU + i * 2.4
			var reach := lerpf(3.0, 0.3, f) * rng.randf_range(0.75, 1.15)
			var at := on + Vector3(cos(az) * reach, 0.5 + reach * 0.12, sin(az) * reach)
			_tube(geo, [on, on.lerp(at, 0.55) + Vector3(0, 0.25, 0), at], [0.10, 0.06, 0.03], 4)
			var wide := lerpf(2.3, 1.3, f) * rng.randf_range(0.85, 1.15)
			var r := Vector3(wide, 0.42, wide * rng.randf_range(0.7, 1.0))
			_core(geo, rng, at, r * Vector3(0.8, 0.7, 0.8), at - Vector3(0, 1.5, 0))
			for k in int(22 * detail):
				var d := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).limit_length(1.0)
				var pos := at + d * r * 1.05 + Vector3(0, rng.randf_range(-0.05, 0.4), 0)
				var face := Vector3(rng.randf_range(-0.6, 0.6) + d.x * 0.5, 1, rng.randf_range(-0.6, 0.6) + d.z * 0.5).normalized()
				_card(geo, pos, face, Vector3(rng.randf_range(-1, 1), 0.1, rng.randf_range(-1, 1)).normalized(), 1.35, 1.35, Vector3(d.x, 1.6, d.z), 0)
	return geo


## Build the mesh for one tree kind and scatter it. `items`: [Transform3D, Color].
static func scatter(parent: Node3D, kind: String, seed: int, detail: float, items: Array, sun: Vector3, shadow: bool) -> int:
	if items.is_empty():
		return 0
	var geo := tree(kind, seed, detail)
	var holder := Node3D.new()
	var bark := TownMats.variant("bark", {"use_vertex_tint": false, "tint": Color(1.0, 0.85, 0.75) if kind != "pine" else Color(1.3, 0.8, 0.6), "bright": 1.5})
	var mi := geo.merge_into(holder, false, {"leaf": leaf_material(sun), "bark": bark})
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mi.mesh
	mm.instance_count = items.size()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed * 7 + 1
	var box := AABB((items[0][0] as Transform3D).origin, Vector3.ZERO)
	for i in items.size():
		var xf: Transform3D = items[i][0]
		mm.set_instance_transform(i, xf)
		mm.set_instance_color(i, items[i][1])
		mm.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), 0, 0))
		box = box.expand(xf.origin)
	holder.free()
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.custom_aabb = box.grow(14.0)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return geo.tris * items.size()
