class_name HouseBuilder
extends RefCounted
## Buildings assembled from parts instead of a scaled box: stone plinth, plaster walls inside a timber
## frame (posts per bay, sill and head beams), doors and lattice windows (some lit), and a real roof from
## `RoofBuilder`. Local space: x along the ridge, z across; `xf` puts the middle of the footprint on the ground.
##
## Options: lod (0 near, 1 mid, 2 far), wall / wall_col, timber / timber_col, roof / roof_col, hip (0..1 of
## the half depth), rise, over (eave overhang), lift, plinth, veranda (columns under the front eave),
## lit (chance a window glows), rng.

const WALLS: Array[Color] = [Color(0.92, 0.90, 0.84), Color(0.86, 0.80, 0.68), Color(0.78, 0.76, 0.74), Color(0.84, 0.70, 0.52), Color(0.90, 0.86, 0.80)]
const ROOFS: Array[Color] = [Color(0.36, 0.46, 0.70), Color(0.30, 0.36, 0.52), Color(0.44, 0.40, 0.60), Color(0.70, 0.38, 0.26), Color(0.40, 0.50, 0.58)]
const TEAL := Color(0.18, 0.58, 0.54)
const WOOD := Color(0.80, 0.68, 0.58)
const LAMP := Color(1.0, 0.62, 0.22)


static func house(geo: TownGeo, xf: Transform3D, w: float, dep: float, h: float, o: Dictionary = {}) -> float:
	var lod: int = o.get("lod", 0)
	var rng: RandomNumberGenerator = o.get("rng")
	var wall: String = o.get("wall", "plaster")
	var wall_col: Color = o.get("wall_col", WALLS[0])
	var timber: String = o.get("timber", "timber")
	var timber_col: Color = o.get("timber_col", WOOD)
	var ph: float = o.get("plinth", 0.4)
	var over: float = o.get("over", 0.75)
	var hw := w * 0.5
	var hd := dep * 0.5
	# plinth
	if lod < 2 and ph > 0.01:
		geo.box("stone", xf * Transform3D(Basis.IDENTITY, Vector3(0, ph * 0.5, 0)), Vector3(w + 0.36, ph, dep + 0.36), Color(0.9, 0.9, 0.9), 31)
	# walls
	geo.box(wall, xf * Transform3D(Basis.IDENTITY, Vector3(0, ph + h * 0.5, 0)), Vector3(w, h, dep), wall_col, 15, Vector2(w * 3.1, h))
	var top := ph + h
	if lod < 2:
		var pt := 0.22          # post thickness
		var out := 0.06
		# posts: every bay near, corners only further off
		var nx := maxi(1, roundi(w / 2.7)) if lod == 0 else 1
		var nz := maxi(1, roundi(dep / 2.9)) if lod == 0 else 1
		for sz: float in [1.0, -1.0]:
			for i in nx + 1:
				var x := -hw + w * i / nx
				geo.box(timber, xf * Transform3D(Basis.IDENTITY, Vector3(x, ph + h * 0.5, sz * (hd + out - pt * 0.5))), Vector3(pt, h, pt), timber_col, 15)
		for sx: float in [1.0, -1.0]:
			for i in range(1, nz):
				var z := -hd + dep * i / nz
				geo.box(timber, xf * Transform3D(Basis.IDENTITY, Vector3(sx * (hw + out - pt * 0.5), ph + h * 0.5, z)), Vector3(pt, h, pt), timber_col, 15)
		# head beam all round, sill beam near
		for band: Array in ([[top - 0.13, 0.26], [ph + 0.09, 0.18], [ph + h * 0.62, 0.12]] if lod == 0 else [[top - 0.13, 0.26]]):
			var y: float = band[0]
			var bh: float = band[1]
			geo.box(timber, xf * Transform3D(Basis.IDENTITY, Vector3(0, y, hd + out * 0.5)), Vector3(w + out * 2.0, bh, out), timber_col, 4 | 16 | 32)
			geo.box(timber, xf * Transform3D(Basis.IDENTITY, Vector3(0, y, -hd - out * 0.5)), Vector3(w + out * 2.0, bh, out), timber_col, 8 | 16 | 32)
			geo.box(timber, xf * Transform3D(Basis.IDENTITY, Vector3(hw + out * 0.5, y, 0)), Vector3(out, bh, dep + out * 2.0), timber_col, 1 | 16 | 32)
			geo.box(timber, xf * Transform3D(Basis.IDENTITY, Vector3(-hw - out * 0.5, y, 0)), Vector3(out, bh, dep + out * 2.0), timber_col, 2 | 16 | 32)
		# openings, bay by bay: a door in the middle of the front, lattice windows elsewhere
		var lit: float = o.get("lit", 0.22)
		var door_bay := nx / 2
		var wy := ph + h * 0.62
		for sz: float in [1.0, -1.0]:
			for i in nx:
				if lod > 0 and rng.randf() < 0.4:
					continue
				var x := -hw + w * (i + 0.5) / nx
				var bay := w / nx - pt
				var face := sz * (hd + 0.025)
				if sz > 0.0 and i == door_bay:
					var dw := minf(bay * 0.8, 1.7)
					_panel(geo, "planks", xf, Vector3(x, ph + minf(h * 0.62, 2.1) * 0.5, face), dw, minf(h * 0.62, 2.1), sz, Color(0.45, 0.36, 0.30), true)
				elif rng.randf() < 0.75:
					var ww := minf(bay * 0.78, 1.9)
					var wh := minf(h * 0.36, 1.1)
					var glow := rng.randf() < lit
					var c := Color(LAMP.r, LAMP.g * rng.randf_range(0.85, 1.15), LAMP.b, rng.randf_range(0.6, 1.0)) if glow else Color(0.10, 0.09, 0.10, 0.0)
					_panel(geo, "glow", xf, Vector3(x, wy - wh * 0.5 - 0.08, face), ww, wh, sz, c, true)
		if lod == 0:
			for sx: float in [1.0, -1.0]:
				for i in nz:
					if rng.randf() < 0.5:
						continue
					var z := -hd + dep * (i + 0.5) / nz
					var glow := rng.randf() < lit
					var c := Color(LAMP.r, LAMP.g, LAMP.b, 0.8) if glow else Color(0.10, 0.09, 0.10, 0.0)
					_panel(geo, "glow", xf, Vector3(sx * (hw + 0.025), wy - 0.55 - 0.08, z), minf(dep / nz * 0.6, 1.5), 1.0, sx, c, false)
	# veranda: free-standing columns under the front and back eaves
	if o.get("veranda", false) and lod < 2:
		var n := maxi(2, roundi(w / 3.2))
		for sz: float in [1.0, -1.0]:
			for i in n + 1:
				var x := -hw + w * i / n
				_column(geo, timber, xf * Vector3(x, ph, sz * (hd + over - 0.35)), 0.17, h, timber_col)
			geo.box(timber, xf * Transform3D(Basis.IDENTITY, Vector3(0, top - 0.14, sz * (hd + over - 0.35))), Vector3(w + 0.5, 0.26, 0.2), timber_col, 4 | 8 | 32)
		if ph > 0.01:
			geo.box("stone", xf * Transform3D(Basis.IDENTITY, Vector3(0, ph * 0.5, 0)), Vector3(w + 0.8, ph, dep + over * 2.0 + 0.3), Color(0.9, 0.9, 0.9), 31)
	# roof
	var rise: float = o.get("rise", dep * 0.30 + 0.5)
	var ro := {
		"lod": lod, "hip": float(o.get("hip", 0.0)) * (hd + over), "lift": o.get("lift", 0.10), "col": o.get("roof_col", ROOFS[0]),
		"wall": wall, "wall_col": wall_col, "aw": hw, "bw": hd, "thick": o.get("thick", 0.16),
	}
	for k: String in ["cut", "p", "rows"]:
		if o.has(k):
			ro[k] = o[k]
	if o.has("trim"):
		ro["trim"] = o["trim"]
	if o.has("trim_col"):
		ro["trim_col"] = o["trim_col"]
	if o.has("ridge_h"):
		ro["ridge_h"] = o["ridge_h"]
	RoofBuilder.roof(geo, o.get("roof", "roof"), xf * Transform3D(Basis.IDENTITY, Vector3(0, top, 0)), hw + over, hd + over, rise, ro)
	return top + rise


## A flat panel on a wall face: a door or a window, with a thin timber surround when `framed`.
static func _panel(geo: TownGeo, key: String, xf: Transform3D, at: Vector3, w: float, h: float, s: float, col: Color, on_z: bool) -> void:
	var r := Vector3(w * 0.5, 0, 0) if on_z else Vector3(0, 0, w * 0.5)
	var u := Vector3(0, h * 0.5, 0)
	var a := xf * (at - r - u)
	var b := xf * (at + r - u)
	var c := xf * (at + r + u)
	var d := xf * (at - r + u)
	if (s > 0.0) == on_z:
		geo.quad(key, a, b, c, d, Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0), col)
	else:
		geo.quad(key, b, a, d, c, Vector2(1, 1), Vector2(0, 1), Vector2(0, 0), Vector2(1, 0), col)
	# lintel and sill stand a little proud of the panel
	var n := Vector3(0, 0, s * 0.04) if on_z else Vector3(s * 0.04, 0, 0)
	var size := Vector3(w + 0.16, 0.09, 0.08) if on_z else Vector3(0.08, 0.09, w + 0.16)
	var mask := (4 if s > 0.0 else 8) if on_z else (1 if s > 0.0 else 2)
	geo.box("timber", xf * Transform3D(Basis.IDENTITY, at + u + n), size, WOOD, mask | 16 | 32)
	geo.box("timber", xf * Transform3D(Basis.IDENTITY, at - u + n), size, WOOD, mask | 16 | 32)


## A round column (eight sides), foot at `at`.
static func _column(geo: TownGeo, key: String, at: Vector3, r: float, h: float, col: Color, sides := 8) -> void:
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var p0 := Vector3(cos(a0), 0, sin(a0)) * r
		var p1 := Vector3(cos(a1), 0, sin(a1)) * r
		var up := Vector3(0, h, 0)
		geo.quad(key, at + p1, at + p0, at + p0 + up, at + p1 + up, Vector2(a1 * r, h), Vector2(a0 * r, h), Vector2(a0 * r, 0), Vector2(a1 * r, 0), col,
			[p1.normalized(), p0.normalized(), p0.normalized(), p1.normalized()])


## A free-standing wall with a tiled coping, from `p0` to `p1` (ground points).
static func wall(geo: TownGeo, p0: Vector3, p1: Vector3, h: float, thick: float, key: String, col: Color, roof_col: Color, lod: int) -> void:
	var d := p1 - p0
	var len := d.length()
	if len < 0.5:
		return
	var x := d / len
	var z := x.cross(Vector3.UP).normalized()
	var basis := Basis(x, Vector3.UP, z)
	var mid := (p0 + p1) * 0.5
	geo.box(key, Transform3D(basis, mid + Vector3(0, h * 0.5, 0)), Vector3(len, h, thick), col, 4 | 8 | 1 | 2)
	if lod < 2:
		RoofBuilder.roof(geo, "roof", Transform3D(basis, mid + Vector3(0, h, 0)), len * 0.5 + 0.1, thick * 0.5 + 0.22, 0.24, {"lod": 2 if lod > 0 else 1, "rows": 2, "col": roof_col, "p": 1.0, "thick": 0.06, "aw": len * 0.5, "bw": thick * 0.5, "wall": key, "wall_col": col, "ridge_h": 0.14, "ridge_up": 0.0})
	else:
		geo.box(key, Transform3D(basis, mid + Vector3(0, h + 0.08, 0)), Vector3(len, 0.16, thick + 0.3), roof_col.darkened(0.3), 31)


## Storeys stacked under skirt roofs, the top one under a full roof: halls, gate towers, the beacon tower.
## `tiers`: [[width, depth, wall height], ...] from the ground up. Returns the height of the top.
static func tiered(geo: TownGeo, xf: Transform3D, tiers: Array, o: Dictionary = {}) -> float:
	var y := 0.0
	var over: float = o.get("over", 1.6)
	for i in tiers.size():
		var t: Array = tiers[i]
		var oo := o.duplicate()
		oo["plinth"] = o.get("plinth", 0.5) if i == 0 else 0.0
		oo["over"] = over
		var here := xf * Transform3D(Basis.IDENTITY, Vector3(0, y, 0))
		if i < tiers.size() - 1:
			var nxt: Array = tiers[i + 1]
			var inset: float = ((t[0] as float) - (nxt[0] as float)) * 0.5
			var b: float = (t[1] as float) * 0.5 + over
			var cut := over + inset + 0.25
			var skirt: float = o.get("skirt", 1.5)
			oo["hip"] = 1.0
			oo["cut"] = cut
			oo["rise"] = skirt / pow(cut / b, 1.45)
			oo["rows"] = 4
			house(geo, here, t[0], t[1], t[2], oo)
			y += (oo["plinth"] as float) + (t[2] as float) + skirt * 0.55
		else:
			oo["hip"] = o.get("top_hip", 0.5)
			oo["rise"] = o.get("top_rise", (t[1] as float) * 0.34 + 0.8)
			y += house(geo, here, t[0], t[1], t[2], oo)
	return y
