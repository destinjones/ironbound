extends RefCounted

# Spruces and pines, built from ragged needle boughs. A spruce is whorls of drooping,
# saw-toothed boughs around a dark core; a Scots pine is a bare bole with dead stubs and a
# broken crown of needle clumps. The far spruce is the same shape in a handful of triangles,
# for the woods beyond the playable area.

const FloraMesh = preload("res://source/match/environment/flora/FloraMesh.gd")

const BARK = Color(0.23, 0.19, 0.16)
const PINE_BARK_LOW = Color(0.27, 0.23, 0.19)
const PINE_BARK_HIGH = Color(0.43, 0.28, 0.18)
const CORE = Color(0.07, 0.1, 0.085)
const NEEDLE_DEEP = Color(0.1, 0.155, 0.13)
const NEEDLE_TIP = Color(0.38, 0.49, 0.35)
const PINE_DEEP = Color(0.15, 0.2, 0.14)
const PINE_TIP = Color(0.45, 0.52, 0.33)
const RUST = Color(0.32, 0.23, 0.13)


static func spruce(mesh: FloraMesh, rng: RandomNumberGenerator, opts: Dictionary):
	"""opts: height, radius, whorls, base (where the crown starts), gap (boughs missing)"""
	var height = opts["height"]
	var radius = opts["radius"]
	var base = opts.get("base", 0.4)
	var whorls = opts.get("whorls", 12)
	var bend = Vector3(rng.randf_range(-0.09, 0.09), 0.0, rng.randf_range(-0.09, 0.09))
	var needle = opts.get("needle", NEEDLE_TIP)
	mesh.tube(
		[Vector3.ZERO, Vector3.UP * height * 0.45 + bend * 0.4, Vector3.UP * height * 0.93 + bend],
		[0.05 + radius * 0.06, 0.05, 0.012],
		5,
		[BARK.darkened(0.25), BARK, BARK]
	)
	_core(mesh, rng, base + 0.15, height - 0.55, radius * 0.42, bend)
	for i in range(whorls):
		var f = float(i) / whorls
		var y = lerpf(base, height - 0.22, f)
		var reach = radius * pow(1.0 - f, 0.82) + 0.14
		var count = roundi(lerpf(10.0, 5.0, f))
		var turn = rng.randf() * TAU
		for k in range(count):
			if rng.randf() < opts.get("gap", 0.08):
				continue
			var angle = turn + TAU * k / count + rng.randf_range(-0.3, 0.3)
			var length = reach * rng.randf_range(0.68, 1.2)
			var root = bend * (y / height) + Vector3.UP * (y + rng.randf_range(-0.11, 0.11))
			var light = 0.74 + 0.5 * f
			var deep = FloraMesh.vary(rng, NEEDLE_DEEP, 0.14) * Color(light, light, light)
			var tip = FloraMesh.vary(rng, needle, 0.16) * Color(light, light, light)
			if rng.randf() < opts.get("rust", 0.04):
				tip = FloraMesh.vary(rng, RUST, 0.2)
			_bough(mesh, rng, root, angle, length, rng.randf_range(0.34, 0.66), deep, tip)
	_leader(mesh, rng, bend + Vector3.UP * (height - 0.38), 0.38, needle)


static func _leader(mesh, rng, base: Vector3, length: float, needle: Color):
	"""the pointed top shoot with its last few short sprigs"""
	var tip = base + Vector3.UP * length
	var colour = FloraMesh.vary(rng, needle, 0.1)
	for k in range(5):
		var angle = TAU * k / 5.0 + rng.randf()
		var out = Vector3(cos(angle), 0.0, sin(angle))
		mesh.shaded(
			[base + out * 0.17 + Vector3.UP * 0.02, base + Vector3.UP * length * 0.55, tip],
			[NEEDLE_DEEP, colour, colour],
			(out + Vector3.UP).normalized()
		)


static func _core(mesh, rng, low: float, high: float, radius: float, bend: Vector3):
	"""a dark ragged cone inside the crown, so no daylight shows through the middle"""
	var sides = 7
	var apex = Vector3.UP * high + bend * 0.8
	var ring = []
	for k in range(sides):
		var angle = TAU * k / sides
		var reach = radius * rng.randf_range(0.75, 1.2)
		ring.append(
			Vector3(cos(angle) * reach, low + rng.randf_range(-0.12, 0.12), sin(angle) * reach)
		)
	for k in range(sides):
		var a = ring[k]
		var b = ring[(k + 1) % sides]
		var normal = (
			(Vector3(a.x + b.x, 0.0, a.z + b.z).normalized() + Vector3.UP * 0.7).normalized()
		)
		mesh.tri(a, b, apex, CORE, normal)


static func _bough(mesh, rng, root: Vector3, angle: float, length: float, droop: float, deep, tip):
	"""one saw-toothed frond: three barbs a side along a drooping rib"""
	var out = Vector3(cos(angle), 0.0, sin(angle))
	var side = Vector3(-out.z, 0.0, out.x)
	var width = length * 0.38
	var near = (Vector3.UP * 0.85 + out * 0.25).normalized()
	var far = (Vector3.UP * 0.7 + out * 0.75).normalized()
	var r0 = root
	var r1 = _rib(root, out, length, droop, 0.4)
	var r2 = _rib(root, out, length, droop, 0.7)
	var end = _rib(root, out, length, droop, 1.0)
	var mid = deep.lerp(tip, 0.45)
	for s in [-1.0, 1.0]:
		var fall = Vector3.DOWN * width * rng.randf_range(0.2, 0.55)
		var barb1 = (
			_rib(root, out, length, droop, 0.52) + side * s * width * rng.randf_range(0.8, 1.2)
		)
		var barb2 = (
			_rib(root, out, length, droop, 0.82) + side * s * width * rng.randf_range(0.5, 0.9)
		)
		var barb3 = end + side * s * width * rng.randf_range(0.15, 0.4)
		mesh.corner(r0, near, deep)
		mesh.corner(barb1 + fall, far, mid)
		mesh.corner(r1, near, mid)
		mesh.corner(r1, near, deep.lerp(tip, 0.3))
		mesh.corner(barb2 + fall * 0.8, far, tip)
		mesh.corner(r2, far, mid)
		mesh.corner(r2, far, mid)
		mesh.corner(barb3 + fall * 0.3, far, tip)
		mesh.corner(end, far, tip)


static func _rib(root: Vector3, out: Vector3, length: float, droop: float, t: float) -> Vector3:
	"""along a bough: falling away from the trunk, the very tip turned up"""
	var fall = -droop * t + 0.26 * t * t * t
	return root + out * (length * t) + Vector3.UP * (length * fall)


static func pine(mesh: FloraMesh, rng: RandomNumberGenerator, opts: Dictionary):
	"""opts: height, spread, clumps"""
	var height = opts["height"]
	var spread = opts.get("spread", 1.0)
	var bend = Vector3(rng.randf_range(-0.22, 0.22), 0.0, rng.randf_range(-0.22, 0.22))
	var trunk = [
		Vector3.ZERO,
		bend * 0.3 + Vector3.UP * height * 0.4,
		bend * 0.8 + Vector3.UP * height * 0.72,
		bend + Vector3.UP * height * 0.93,
	]
	mesh.tube(
		trunk,
		[0.13, 0.085, 0.055, 0.02],
		5,
		[PINE_BARK_LOW.darkened(0.3), PINE_BARK_LOW, PINE_BARK_HIGH, PINE_BARK_HIGH]
	)
	for i in range(5):
		var y = height * rng.randf_range(0.22, 0.55)
		var angle = rng.randf() * TAU
		var out = Vector3(cos(angle), rng.randf_range(-0.2, 0.35), sin(angle))
		var from = bend * (y / height) + Vector3.UP * y
		mesh.spike(from, from + out * rng.randf_range(0.2, 0.55), 0.07, PINE_BARK_LOW)
	var clumps = opts.get("clumps", 7)
	for i in range(clumps):
		var f = float(i) / (clumps - 1)
		var y = height * lerpf(0.56, 0.9, f)
		var angle = i * 2.4 + rng.randf_range(-0.5, 0.5)
		var reach = lerpf(0.85, 0.2, f) * spread * rng.randf_range(0.7, 1.2)
		var trunk_at = bend * (y / height) + Vector3.UP * (y - 0.18)
		var centre = trunk_at + Vector3(cos(angle) * reach, 0.22, sin(angle) * reach)
		mesh.tube([trunk_at, centre], [0.035, 0.012], 3, [PINE_BARK_HIGH, BARK])
		var wide = lerpf(0.62, 0.45, f) * spread
		_clump(mesh, rng, centre, wide, 0.74 + 0.3 * f)
		var above = (
			centre + Vector3(rng.randf_range(-0.12, 0.12), 0.2, rng.randf_range(-0.12, 0.12))
		)
		_clump(mesh, rng, above, wide * 0.7, 0.95 + 0.35 * f)
	_clump(mesh, rng, trunk[3] + Vector3.UP * height * 0.02, 0.5 * spread, 1.0)
	_clump(mesh, rng, trunk[3] + Vector3.UP * height * 0.07, 0.32 * spread, 1.3)


static func _clump(mesh, rng, centre: Vector3, radius: float, light: float):
	"""a flattened head of needle sprigs, shaded as one mass"""
	var fronds = 15
	for k in range(fronds):
		var angle = TAU * k / fronds + rng.randf_range(-0.4, 0.4)
		var rise = rng.randf_range(-0.22, 0.38)
		var out = Vector3(cos(angle), rise, sin(angle)).normalized()
		var side = out.cross(Vector3.UP).normalized() * radius * 0.21
		var length = radius * rng.randf_range(0.75, 1.3)
		var deep = FloraMesh.vary(rng, PINE_DEEP, 0.14) * Color(light, light, light)
		var tip = FloraMesh.vary(rng, PINE_TIP, 0.16) * Color(light, light, light)
		var normal = (out * 0.7 + Vector3.UP * (0.55 + rise)).normalized()
		var heart = centre + Vector3.UP * rng.randf_range(-0.08, 0.14)
		var end = heart + out * length + Vector3.DOWN * radius * 0.12
		var waist = heart + out * length * 0.55
		mesh.shaded([heart, waist + side, end], [deep, deep.lerp(tip, 0.6), tip], normal)
		mesh.shaded([heart, end, waist - side], [deep, tip, deep.lerp(tip, 0.6)], normal)
		var barb = heart + out * length * 0.6 + side * (2.3 if k % 2 == 0 else -2.3)
		mesh.shaded([heart, barb, waist], [deep, tip, deep], normal)


static func far_spruce(mesh: FloraMesh, rng: RandomNumberGenerator, opts: Dictionary):
	"""about 120 triangles with the near spruce's torn outline: two to a bough.
	opts: height, radius, whorls, blades (boughs to a whorl)"""
	var height = opts["height"]
	var radius = opts["radius"]
	mesh.tube([Vector3.ZERO, Vector3.UP * height * 0.4], [0.09, 0.05], 3, [BARK, BARK])
	_core(mesh, rng, 0.55, height - 0.3, radius * 0.45, Vector3.ZERO)
	var whorls = opts.get("whorls", 7)
	var blades = opts.get("blades", 7)
	for i in range(whorls):
		var f = float(i) / whorls
		var y = lerpf(0.5, height - 0.45, f)
		var reach = radius * pow(1.0 - f, 0.8) + 0.2
		var turn = rng.randf() * TAU
		var light = 0.76 + 0.45 * f
		for k in range(blades):
			var angle = turn + TAU * k / blades + rng.randf_range(-0.25, 0.25)
			var out = Vector3(cos(angle), 0.0, sin(angle))
			var side = Vector3(-out.z, 0.0, out.x) * reach * rng.randf_range(0.22, 0.36)
			var length = reach * rng.randf_range(0.7, 1.25)
			var root = Vector3.UP * (y + 0.3)
			var end = out * length + Vector3.UP * (y - length * rng.randf_range(0.1, 0.35))
			var deep = NEEDLE_DEEP * Color(light, light, light)
			var tip = FloraMesh.vary(rng, NEEDLE_DEEP.lerp(NEEDLE_TIP, 0.7), 0.18)
			tip *= Color(light, light, light)
			var waist = root.lerp(end, 0.7) + Vector3.DOWN * 0.08
			var normal = (out * 0.7 + Vector3.UP * 0.75).normalized()
			mesh.shaded([root, waist + side, end], [deep, tip, tip], normal)
			mesh.shaded([root, end, waist - side], [deep, tip, deep], normal)
	_leader(mesh, rng, Vector3.UP * (height - 0.4), 0.4, NEEDLE_TIP)
