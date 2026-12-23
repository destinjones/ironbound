extends RefCounted

# The few broadleaved things left: pale, thin birches with a sick scatter of leaves, and
# sparse shrubs, some of them dead twigs.

const FloraMesh = preload("res://source/match/environment/flora/FloraMesh.gd")

const BIRCH = Color(0.7, 0.71, 0.65)
const BIRCH_MARK = Color(0.17, 0.16, 0.14)
const BIRCH_TWIG = Color(0.27, 0.22, 0.2)
const BIRCH_LEAF = Color(0.55, 0.56, 0.3)
const STEM = Color(0.3, 0.24, 0.18)
const DRY_STEM = Color(0.44, 0.36, 0.26)


static func birch(mesh: FloraMesh, rng: RandomNumberGenerator, opts: Dictionary):
	"""opts: height, stems, leaves (0..1)"""
	var height = opts["height"]
	var leaves = opts.get("leaves", 1.0)
	var stems = opts.get("stems", 1)
	for s in range(stems):
		var turn = TAU * s / stems + rng.randf()
		var lean = Vector3(cos(turn), 0.0, sin(turn)) * (0.28 if stems > 1 else 0.07)
		var tall = height * (1.0 - 0.2 * s)
		_stem(mesh, rng, lean, tall, leaves / (1.0 + 0.35 * (stems - 1)))


static func _stem(mesh, rng, lean: Vector3, height: float, leaves: float):
	"""one white bole: pale lengths broken by short dark scars, then limbs and leaves"""
	var points = [lean * 0.3]
	var t = 0.0
	var dark = []
	while t < 0.93:
		var scar = not dark.is_empty() and not dark[-1]
		t = minf(t + (rng.randf_range(0.025, 0.05) if scar else rng.randf_range(0.11, 0.2)), 0.94)
		var sway = Vector3(rng.randf_range(-0.025, 0.025), 0.0, rng.randf_range(-0.025, 0.025))
		points.append(lean * (0.3 + t) + Vector3.UP * height * t + sway)
		dark.append(scar)
	for i in range(dark.size()):
		var low = float(i) / dark.size()
		var high = float(i + 1) / dark.size()
		var colour = BIRCH_MARK if dark[i] else FloraMesh.vary(rng, BIRCH, 0.08)
		if i == 0:
			colour = BIRCH_MARK.lightened(0.15)
		var radii = [lerpf(0.085, 0.018, low), lerpf(0.085, 0.018, high)]
		mesh.tube([points[i], points[i + 1]], radii, 5, [colour, colour])
	var angle = rng.randf() * TAU
	for i in range(8):
		var f = i / 7.0
		var at = clampf(lerpf(0.4, 1.0, f), 0.0, 0.999) * (points.size() - 1)
		var from = points[int(at)].lerp(points[int(at) + 1], at - int(at))
		angle += 2.4 + rng.randf_range(-0.4, 0.4)
		var reach = lerpf(0.75, 0.2, f) * rng.randf_range(0.7, 1.2)
		var end = (
			from
			+ Vector3(cos(angle) * reach, reach * rng.randf_range(0.35, 0.95), sin(angle) * reach)
		)
		mesh.tube([from, end], [0.022, 0.005], 3, [BIRCH_TWIG, BIRCH_TWIG])
		var hang = end + Vector3(cos(angle) * 0.18, -0.16, sin(angle) * 0.18)
		mesh.spike(end, hang, 0.025, BIRCH_TWIG)
		_spray(mesh, rng, end, 0.3, int(30 * leaves), BIRCH_LEAF, 0.115)
		_spray(mesh, rng, from.lerp(end, 0.55), 0.2, int(10 * leaves), BIRCH_LEAF, 0.11)


static func _spray(
	mesh, rng, centre: Vector3, radius: float, count: int, colour: Color, size: float
):
	"""a loose cloud of single-triangle leaves, shaded as a ball"""
	for i in range(count):
		var offset = Vector3(rng.randfn(0.0, 0.45), rng.randfn(0.0, 0.38), rng.randfn(0.0, 0.45))
		offset = offset.limit_length(1.2) * radius
		var at = centre + offset
		var leaf = FloraMesh.vary(rng, colour, 0.2)
		var turn = rng.randf() * TAU
		var a = Vector3(cos(turn), rng.randf_range(-0.5, 0.5), sin(turn)) * size
		var b = Vector3(-a.z, rng.randf_range(-0.04, 0.04), a.x) * 0.6
		var normal = (offset.normalized() * 0.8 + Vector3.UP * 0.7).normalized()
		mesh.tri(at + a, at - a * 0.4 + b, at - a * 0.4 - b, leaf, normal)


static func shrub(mesh: FloraMesh, rng: RandomNumberGenerator, opts: Dictionary):
	"""opts: height, spread, stems, leaves (per stem, 0 for a dead one), leaf (colour)"""
	var height = opts["height"]
	var spread = opts.get("spread", 0.4)
	var leaves = opts.get("leaves", 14)
	var leaf = opts.get("leaf", BIRCH_LEAF)
	var stems = opts.get("stems", 7)
	var wood = STEM if leaves > 0 else DRY_STEM
	for s in range(stems):
		var angle = TAU * s / stems + rng.randf_range(-0.4, 0.4)
		var out = Vector3(cos(angle), 0.0, sin(angle))
		var reach = spread * rng.randf_range(0.45, 1.1)
		var mid = out * reach * 0.4 + Vector3.UP * height * rng.randf_range(0.4, 0.75)
		var end = out * reach + Vector3.UP * height * rng.randf_range(0.55, 1.15)
		var colour = FloraMesh.vary(rng, wood, 0.15)
		mesh.spike(Vector3.ZERO, mid, 0.05, colour.darkened(0.3), colour)
		mesh.spike(mid - Vector3.UP * 0.03, end, 0.03, colour)
		if leaves == 0:
			for i in range(3):
				var tip = (
					mid.lerp(end, rng.randf())
					+ Vector3(
						rng.randf_range(-0.2, 0.2),
						rng.randf_range(0.0, 0.22),
						rng.randf_range(-0.2, 0.2)
					)
				)
				mesh.spike(mid.lerp(end, rng.randf()), tip, 0.022, colour, colour.lightened(0.2))
		else:
			_spray(mesh, rng, end - Vector3.UP * 0.04, height * 0.3, leaves, leaf, 0.1)
			_spray(mesh, rng, mid, height * 0.28, leaves / 2, leaf.darkened(0.3), 0.1)
