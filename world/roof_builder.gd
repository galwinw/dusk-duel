class_name RoofBuilder
extends RefCounted
## Tiled roofs as real shapes: a sagging slope (steep at the ridge, flat at the eave), deep eaves with a
## fascia and a soffit, corners that lift, a raised ridge with upturned ends, hip ridges, and UVs in metres
## that run down the slope so tile rows are straight on every face.
##
## One surface covers the three classic forms. Local space: ridge along x, eave line at y = 0,
## half-extents `a` (x) and `b` (z) INCLUDING the overhang. `hip` is how far in from the short ends the
## hips run before a gable takes over: 0 = plain gable roof, b = full hip (a == b gives a pyramid),
## in between = hip-and-gable.
##
## Options (all optional): p (sag exponent, 1.45), hip, cut (skirt roof round a taller core), lift (corner lift, m), thick (eave depth),
## rows, lod (0 near: ridges + hip ridges + verges; 1 mid: main ridge only; 2 far: bare shell),
## col (tile tint), trim / trim_col (ridge material, tint), wall / wall_col (gable infill),
## aw, bw (half-extents of the walls below, for the soffit), ridge_up (how far the ridge ends turn up).


static func _h(d: float, b: float, rise: float, p: float) -> float:
	return rise * pow(maxf(d, 0.0) / b, p)


static func _lift(x: float, z: float, a: float, b: float, amount: float) -> float:
	if amount <= 0.0:
		return 0.0
	var sx := smoothstep(0.45, 1.0, absf(x) / a)
	var sz := smoothstep(0.45, 1.0, absf(z) / b)
	return amount * pow(sx * sz, 1.6)


static func roof(geo: TownGeo, key: String, xf: Transform3D, a: float, b: float, rise: float, o: Dictionary = {}) -> void:
	var p: float = o.get("p", 1.45)
	var hip: float = clampf(o.get("hip", 0.0), 0.0, b)
	var lift: float = o.get("lift", 0.0)
	var thick: float = o.get("thick", 0.16)
	var lod: int = o.get("lod", 0)
	var rows: int = o.get("rows", [6, 4, 2][lod])
	var col: Color = o.get("col", Color.WHITE)
	var trim: String = o.get("trim", key)
	var trim_col: Color = o.get("trim_col", col.darkened(0.25))
	var aw: float = o.get("aw", a - 0.7)
	var bw: float = o.get("bw", b - 0.7)
	var nb := xf.basis.orthonormalized()
	# the rows: distances in from the eave, sharing the value `hip` so both faces meet exactly on the hips
	var ds: Array = []
	var n_low := 0
	var cut: float = o.get("cut", 0.0)          # a skirt roof: stop this far in from the eave (needs a full hip)
	if cut > 0.0:
		hip = b
		n_low = rows
		for i in rows + 1:
			ds.append(cut * i / rows)
	elif hip > 0.01:
		n_low = maxi(1, roundi(rows * hip / b))
		for i in n_low + 1:
			ds.append(hip * i / n_low)
	else:
		ds.append(0.0)
	if hip < b - 0.01 and cut <= 0.0:
		var n_high := maxi(1, rows - n_low)
		for i in range(1, n_high + 1):
			ds.append(hip + (b - hip) * i / n_high)
	# arc length down the slope from the ridge, for V
	var arc: Array = []
	arc.resize(ds.size())
	arc[ds.size() - 1] = 0.0
	for i in range(ds.size() - 2, -1, -1):
		var dd: float = ds[i + 1] - ds[i]
		var dh := _h(ds[i + 1], b, rise, p) - _h(ds[i], b, rise, p)
		arc[i] = arc[i + 1] + sqrt(dd * dd + dh * dh)
	var fr := [-1.0, -0.82, -0.6, -0.2, 0.2, 0.6, 0.82, 1.0] if (lift > 0.0 and lod < 2) else ([-1.0, 0.0, 1.0] if lod < 2 else [-1.0, 1.0])
	var eps := 0.04
	# ---- the two long faces
	for sz: float in [1.0, -1.0]:
		var prev: Array = []
		var prev_n: Array = []
		var prev_uv: Array = []
		for i in ds.size():
			var d: float = ds[i]
			var half := a - minf(d, hip)
			var row: Array = []
			var row_n: Array = []
			var row_uv: Array = []
			for f: float in fr:
				var x := half * f
				var z := sz * (b - d)
				var y := _h(d, b, rise, p) + _lift(x, z, a, b, lift)
				var gx := (_lift(x + eps, z, a, b, lift) - _lift(x - eps, z, a, b, lift)) / (2.0 * eps)
				var gz := (_h(b - absf(z + eps), b, rise, p) + _lift(x, z + eps, a, b, lift) - _h(b - absf(z - eps), b, rise, p) - _lift(x, z - eps, a, b, lift)) / (2.0 * eps)
				row.append(xf * Vector3(x, y, z))
				row_n.append(nb * Vector3(-gx, 1.0, -gz).normalized())
				row_uv.append(Vector2(x * sz, arc[i]))
			if i > 0:
				for j in fr.size() - 1:
					if sz > 0.0:
						geo.quad(key, prev[j], prev[j + 1], row[j + 1], row[j], prev_uv[j], prev_uv[j + 1], row_uv[j + 1], row_uv[j], col, [prev_n[j], prev_n[j + 1], row_n[j + 1], row_n[j]])
					else:
						geo.quad(key, prev[j + 1], prev[j], row[j], row[j + 1], prev_uv[j + 1], prev_uv[j], row_uv[j], row_uv[j + 1], col, [prev_n[j + 1], prev_n[j], row_n[j], row_n[j + 1]])
			else:
				_eave(geo, trim, xf, row, fr, a, sz, true, thick, aw, bw, trim_col, lod)
			prev = row
			prev_n = row_n
			prev_uv = row_uv
	# ---- the two hipped ends
	if hip > 0.01:
		for sx: float in [1.0, -1.0]:
			var prev: Array = []
			var prev_n: Array = []
			var prev_uv: Array = []
			for i in n_low + 1:
				var d: float = ds[i]
				var half := b - d
				var row: Array = []
				var row_n: Array = []
				var row_uv: Array = []
				for f: float in fr:
					var z := half * f
					var x := sx * (a - d)
					var y := _h(d, b, rise, p) + _lift(x, z, a, b, lift)
					var gz := (_lift(x, z + eps, a, b, lift) - _lift(x, z - eps, a, b, lift)) / (2.0 * eps)
					var gx := (_h(a - absf(x + eps), b, rise, p) + _lift(x + eps, z, a, b, lift) - _h(a - absf(x - eps), b, rise, p) - _lift(x - eps, z, a, b, lift)) / (2.0 * eps)
					row.append(xf * Vector3(x, y, z))
					row_n.append(nb * Vector3(-gx, 1.0, -gz).normalized())
					row_uv.append(Vector2(-z * sx, arc[i]))
				if i > 0:
					for j in fr.size() - 1:
						if sx < 0.0:
							geo.quad(key, prev[j], prev[j + 1], row[j + 1], row[j], prev_uv[j], prev_uv[j + 1], row_uv[j + 1], row_uv[j], col, [prev_n[j], prev_n[j + 1], row_n[j + 1], row_n[j]])
						else:
							geo.quad(key, prev[j + 1], prev[j], row[j], row[j + 1], prev_uv[j + 1], prev_uv[j], row_uv[j], row_uv[j + 1], col, [prev_n[j + 1], prev_n[j], row_n[j], row_n[j + 1]])
				else:
					_eave(geo, trim, xf, row, fr, b, sx, false, thick, aw, bw, trim_col, lod)
				prev = row
				prev_n = row_n
				prev_uv = row_uv
	# ---- gables: the upright triangle where the hips stop (or the whole end of a plain gable roof)
	if hip < b - 0.01:
		var wall: String = o.get("wall", "plaster")
		var wall_col: Color = o.get("wall_col", Color.WHITE)
		var y0 := _h(hip, b, rise, p)
		for sx: float in [1.0, -1.0]:
			var gx := sx * ((a - hip - 0.45) if hip > 0.01 else aw)
			var zmax := (b - hip) if hip > 0.01 else bw
			var zs: Array = [-zmax]
			for i in ds.size():
				if b - ds[i] < zmax - 0.01 and b - ds[i] > 0.01:
					zs.append(-(b - (ds[i] as float)))
			zs.append(0.0)
			for i in range(zs.size() - 2, -1, -1):
				zs.append(-(zs[i] as float))
			for i in zs.size() - 1:
				var z0: float = zs[i]
				var z1: float = zs[i + 1]
				var t0 := maxf(_h(b - absf(z0), b, rise, p) - 0.03, y0)
				var t1 := maxf(_h(b - absf(z1), b, rise, p) - 0.03, y0)
				var pa := xf * Vector3(gx, y0, z0)
				var pb := xf * Vector3(gx, y0, z1)
				var pc := xf * Vector3(gx, t1, z1)
				var pd := xf * Vector3(gx, t0, z0)
				if sx > 0.0:
					geo.quad(wall, pb, pa, pd, pc, Vector2(z1, -y0), Vector2(z0, -y0), Vector2(z0, -t0), Vector2(z1, -t1), wall_col)
				else:
					geo.quad(wall, pa, pb, pc, pd, Vector2(z0, -y0), Vector2(z1, -y0), Vector2(z1, -t1), Vector2(z0, -t0), wall_col)
			# verge: the tiled edge running down the gable
			if lod == 0:
				var edge := sx * (a - hip)
				for sz: float in [1.0, -1.0]:
					var pts: Array = []
					for i in ds.size():
						if ds[i] >= hip - 0.001:
							pts.append(xf * Vector3(edge - sx * 0.10, _h(ds[i], b, rise, p) + _lift(edge, sz * (b - (ds[i] as float)), a, b, lift), sz * (b - (ds[i] as float))))
					geo.bar(trim, pts, 0.11, 0.13, trim_col)
	if lod >= 2:
		return
	# ---- main ridge, its ends turning up
	var ridge_len := a - hip
	var up: float = o.get("ridge_up", 0.12 + lift * 0.5)
	var rh: float = o.get("ridge_h", 0.26)
	if cut > 0.0:
		pass
	elif ridge_len > 0.3:
		var pts: Array = []
		for f: float in [-1.0, -0.9, -0.7, -0.35, 0.0, 0.35, 0.7, 0.9, 1.0]:
			pts.append(xf * Vector3(ridge_len * f * 1.02, rise - 0.04 + up * pow(absf(f), 3.0), 0.0))
		geo.bar(trim, pts, rh * 0.5, rh, trim_col, nb.z)
	else:
		# a pyramid ends in a finial
		geo.bar(trim, [xf * Vector3(0, rise - 0.1, 0), xf * Vector3(0.001, rise + rh * 2.2, 0)], rh * 0.9, rh * 0.5, trim_col, nb.x)
	# ---- hip ridges, from each corner up to where the gable (or the main ridge) starts
	if hip > 0.01 and lod == 0:
		for sx: float in [1.0, -1.0]:
			for sz: float in [1.0, -1.0]:
				var pts: Array = []
				var steps := maxi(n_low, 3)
				for i in steps + 1:
					var d := (cut if cut > 0.0 else hip) * i / steps
					var x := sx * (a - d)
					var z := sz * (b - d)
					pts.append(xf * Vector3(x, _h(d, b, rise, p) + _lift(x, z, a, b, lift) - 0.03, z))
				geo.bar(trim, pts, 0.10, 0.17, trim_col)


## Fascia and soffit under one eave edge. `row` holds the eave points of that face.
static func _eave(geo: TownGeo, key: String, xf: Transform3D, row: Array, fr: Array, half: float, s: float, long_face: bool, thick: float, aw: float, bw: float, col: Color, lod: int) -> void:
	var down := xf.basis.y.normalized() * thick
	var flip := (s > 0.0) == long_face
	var dark := col.darkened(0.35)
	for j in row.size() - 1:
		var a: Vector3 = row[j]
		var b: Vector3 = row[j + 1]
		var u0: float = half * (fr[j] as float)
		var u1: float = half * (fr[j + 1] as float)
		if flip:
			geo.quad(key, a - down, b - down, b, a, Vector2(u0, thick), Vector2(u1, thick), Vector2(u1, 0), Vector2(u0, 0), col)
		else:
			geo.quad(key, b - down, a - down, a, b, Vector2(u1, thick), Vector2(u0, thick), Vector2(u0, 0), Vector2(u1, 0), col)
		if lod >= 2:
			continue
		# soffit: from the lowered eave edge back to the wall head
		var ia: Vector3
		var ib: Vector3
		if long_face:
			ia = xf * Vector3(clampf(u0, -aw, aw), -0.02, s * bw)
			ib = xf * Vector3(clampf(u1, -aw, aw), -0.02, s * bw)
		else:
			ia = xf * Vector3(s * aw, -0.02, clampf(u0, -bw, bw))
			ib = xf * Vector3(s * aw, -0.02, clampf(u1, -bw, bw))
		if flip:
			geo.quad("timber", ia, ib, b - down, a - down, Vector2(u0, 0), Vector2(u1, 0), Vector2(u1, 1), Vector2(u0, 1), dark)
		else:
			geo.quad("timber", ib, ia, a - down, b - down, Vector2(u1, 0), Vector2(u0, 0), Vector2(u0, 1), Vector2(u1, 1), dark)
