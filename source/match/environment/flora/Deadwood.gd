extends RefCounted

# Dead standing trees with real forks and twigs, rotting stumps and fallen logs. Grey,
# weathered wood, darker at the foot, moss where rain sits.

const FloraMesh = preload("res://source/match/environment/flora/FloraMesh.gd")

const WOOD = Color(0.6, 0.57, 0.5)
const WOOD_DARK = Color(0.28, 0.24, 0.2)
const BARK = Color(0.34, 0.28, 0.22)
const HEART = Color(0.5, 0.42, 0.3)
const MOSS = Color(0.33, 0.4, 0.2)


static func dead_tree(mesh: FloraMesh, rng: RandomNumberGenerator, opts: Dictionary):
	"""opts: height, branches, snapped (the top broke off), wood"""
	var height = opts["height"]
	var snapped = opts.get("snapped", false)
	var wood = opts.get("wood", WOOD)
	var trunk = [Vector3.ZERO]
	var drift = Vector3.ZERO
	for i in range(1, 5):
		drift += Vector3(rng.randf_range(-0.11, 0.11), 0.0, rng.randf_range(-0.11, 0.11))
		trunk.append(drift + Vector3.UP * height * i / 4.0)
	var radii = [0.17, 0.11, 0.09, 0.06, 0.04 if snapped else 0.008]
	var colours = []
	for i in range(5):
		colours.append(FloraMesh.vary(rng, WOOD_DARK.lerp(wood, minf(i / 2.0, 1.0)), 0.08))
	mesh.tube(trunk, radii, 6, colours, rng.randf())
	if snapped:
		for i in range(4):
			var from = (
				trunk[4]
				+ Vector3(rng.randf_range(-0.03, 0.03), -0.04, rng.randf_range(-0.03, 0.03))
			)
			var to = from + Vector3(rng.randf_range(-0.08, 0.08), rng.randf_range(0.14, 0.45), 0.0)
			mesh.spike(from, to, 0.07, wood.darkened(0.2), HEART)
	var branches = opts.get("branches", 6)
	var angle = rng.randf() * TAU
	for i in range(branches):
		var t = lerpf(0.34, 0.9, float(i) / maxi(branches - 1, 1)) + rng.randf_range(-0.05, 0.05)
		var from = _along(trunk, t)
		angle += 2.4 + rng.randf_range(-0.5, 0.5)
		var rise = rng.randf_range(0.1, 0.75)
		var out = Vector3(cos(angle), rise, sin(angle)).normalized()
		var length = (1.15 - t) * height * rng.randf_range(0.3, 0.55) + 0.25
		_limb(mesh, rng, from, out, length, lerpf(0.062, 0.03, t), wood)
	for i in range(3):
		var turn = TAU * i / 3.0 + rng.randf()
		var out = Vector3(cos(turn), 0.0, sin(turn))
		mesh.spike(Vector3.UP * 0.25, out * rng.randf_range(0.28, 0.45), 0.2, WOOD_DARK)


static func _limb(
	mesh, rng, from: Vector3, out: Vector3, length: float, radius: float, wood: Color
):
	"""a crooked branch: two lengths with a kink, then twigs"""
	var kink = Vector3(
		rng.randf_range(-0.3, 0.3), rng.randf_range(-0.35, 0.45), rng.randf_range(-0.3, 0.3)
	)
	var elbow = from + out * length * 0.55
	var end = elbow + (out + kink).normalized() * length * 0.5
	var colour = FloraMesh.vary(rng, wood, 0.1)
	mesh.tube([from, elbow, end], [radius, radius * 0.6, 0.008], 4, [colour, colour, colour])
	for i in range(4):
		var base = (
			from.lerp(elbow, rng.randf_range(0.4, 1.0)) if i < 2 else elbow.lerp(end, rng.randf())
		)
		var bend = Vector3(
			rng.randf_range(-0.9, 0.9), rng.randf_range(-0.3, 1.0), rng.randf_range(-0.9, 0.9)
		)
		var tip = base + (out * 0.6 + bend).normalized() * length * rng.randf_range(0.22, 0.45)
		mesh.spike(base, tip, 0.04, colour, colour.lightened(0.12))


static func _along(trunk: Array, t: float) -> Vector3:
	var at = clampf(t, 0.0, 0.999) * (trunk.size() - 1)
	var i = int(at)
	return trunk[i].lerp(trunk[i + 1], at - i)


static func far_dead(mesh: FloraMesh, rng: RandomNumberGenerator, opts: Dictionary):
	var height = opts["height"]
	var colour = WOOD.darkened(0.12)
	mesh.tube([Vector3.ZERO, Vector3.UP * height], [0.11, 0.0], 3, [WOOD_DARK, colour])
	for i in range(5):
		var y = height * (0.4 + 0.11 * i)
		var angle = i * 2.4 + rng.randf()
		var out = Vector3(cos(angle), 0.55, sin(angle)).normalized()
		var from = Vector3.UP * y
		mesh.spike(from, from + out * rng.randf_range(0.5, 1.0), 0.09, colour)


static func stump(mesh: FloraMesh, rng: RandomNumberGenerator, opts: Dictionary):
	"""opts: radius, height"""
	var radius = opts["radius"]
	var height = opts["height"]
	var sides = 8
	var foot = []
	var waist = []
	var rim = []
	for k in range(sides):
		var angle = TAU * k / sides
		var out = Vector3(cos(angle), 0.0, sin(angle))
		var flare = rng.randf_range(1.25, 1.9) if k % 2 == 0 else rng.randf_range(1.0, 1.2)
		foot.append(out * radius * flare)
		waist.append(out * radius * rng.randf_range(0.92, 1.05) + Vector3.UP * height * 0.4)
		var top = height * rng.randf_range(0.7, 1.35)
		rim.append(out * radius * 0.85 + Vector3.UP * top)
	var heart = Vector3.UP * height * 0.8
	var moss_side = rng.randi() % sides
	for k in range(sides):
		var j = (k + 1) % sides
		var out = (foot[k] + foot[j]).normalized()
		var bark = FloraMesh.vary(rng, BARK, 0.14)
		var mossy = absi(k - moss_side) < 2
		var low = MOSS if mossy else bark.darkened(0.25)
		mesh.shaded([foot[k], foot[j], waist[j]], [low, low, bark], out)
		mesh.shaded([foot[k], waist[j], waist[k]], [low, bark, bark], out)
		mesh.shaded([waist[k], waist[j], rim[j]], [bark, bark, bark], out)
		mesh.shaded([waist[k], rim[j], rim[k]], [bark, bark, bark], out)
		var ring = FloraMesh.vary(rng, HEART, 0.12)
		mesh.shaded([rim[k], rim[j], heart], [ring, ring, WOOD_DARK], Vector3.UP)
	for i in range(3):
		var from = rim[rng.randi() % sides] + Vector3.DOWN * 0.04
		mesh.spike(from, from + Vector3.UP * rng.randf_range(0.1, 0.24), 0.07, BARK, HEART)


static func fallen_log(mesh: FloraMesh, rng: RandomNumberGenerator, opts: Dictionary):
	"""opts: length, radius, moss (0..1). Lies along X, partly sunk into the ground"""
	var length = opts["length"]
	var radius = opts["radius"]
	var moss = opts.get("moss", 0.6)
	var sides = 8
	var steps = 4
	var rings = []
	for i in range(steps + 1):
		var t = float(i) / steps
		var centre = Vector3((t - 0.5) * length, radius * 0.72, rng.randf_range(-0.06, 0.06))
		var wide = radius * lerpf(1.08, 0.8, t) * rng.randf_range(0.9, 1.1)
		var ring = []
		for k in range(sides):
			var angle = TAU * k / sides
			ring.append(centre + Vector3(0.0, sin(angle), cos(angle)) * wide)
		rings.append([centre, ring])
	for i in range(steps):
		var a = rings[i]
		var b = rings[i + 1]
		for k in range(sides):
			var j = (k + 1) % sides
			var points = [a[1][k], a[1][j], b[1][j], b[1][k]]
			var n0 = (a[1][k] - a[0]).normalized()
			var n1 = (a[1][j] - a[0]).normalized()
			var c0 = _mossy(rng, n0, moss)
			var c1 = _mossy(rng, n1, moss)
			mesh.corner(points[0], n0, c0)
			mesh.corner(points[1], n1, c1)
			mesh.corner(points[2], n1, c1)
			mesh.corner(points[0], n0, c0)
			mesh.corner(points[2], n1, c1)
			mesh.corner(points[3], n0, c0)
	for end in [0, steps]:
		var centre = rings[end][0]
		var normal = Vector3(-1.0 if end == 0 else 1.0, 0.25, 0.0).normalized()
		for k in range(sides):
			var a = rings[end][1][k]
			var b = rings[end][1][(k + 1) % sides]
			var tooth = centre + normal * rng.randf_range(0.0, 0.13)
			mesh.shaded(
				[a, b, tooth], [HEART.darkened(0.3), HEART.darkened(0.3), WOOD_DARK], normal
			)
	for i in range(4):
		var from = Vector3(rng.randf_range(-0.4, 0.4) * length, radius, 0.0)
		var side = rng.randf_range(-1.0, 1.0)
		var tip = from + Vector3(rng.randf_range(-0.2, 0.2), rng.randf_range(0.1, 0.4), side * 0.35)
		mesh.spike(from, tip, 0.075, BARK, WOOD)


static func _mossy(rng, normal: Vector3, moss: float) -> Color:
	var bark = FloraMesh.vary(rng, BARK, 0.16)
	if normal.y > 0.35 and rng.randf() < moss:
		return FloraMesh.vary(rng, MOSS, 0.2)
	return bark.darkened(0.35) if normal.y < -0.2 else bark
