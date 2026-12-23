extends RefCounted

# What covers the ground between the trees: ferns, tufts of dead grass and reed beds.

const FloraMesh = preload("res://source/match/environment/flora/FloraMesh.gd")

const REED = Color(0.42, 0.47, 0.27)
const REED_DRY = Color(0.74, 0.66, 0.42)
const CATTAIL = Color(0.21, 0.13, 0.08)
const ROOT = Color(0.13, 0.13, 0.08)


static func fern(mesh: FloraMesh, rng: RandomNumberGenerator, opts: Dictionary):
	"""opts: size, colour, tip, fronds"""
	var size = opts["size"]
	var fronds = opts.get("fronds", 8)
	var colour = opts["colour"]
	var tip_colour = opts["tip"]
	for i in range(fronds):
		var angle = TAU * i / fronds + rng.randf_range(-0.35, 0.35)
		var out = Vector3(cos(angle), 0.0, sin(angle))
		var side = Vector3(-out.z, 0.0, out.x)
		var length = size * rng.randf_range(0.7, 1.2)
		var lift = rng.randf_range(1.4, 2.2)
		var deep = FloraMesh.vary(rng, colour, 0.16)
		var light = FloraMesh.vary(rng, tip_colour, 0.18)
		var normal = (out * 0.45 + Vector3.UP).normalized()
		var rib = []
		for k in range(5):
			var t = k / 4.0
			rib.append(out * length * t + Vector3.UP * length * lift * (t - 0.75 * t * t))
		for k in range(1, 4):
			var wide = length * 0.24 * (1.0 - k * 0.2)
			var shade = deep.lerp(light, k / 4.0)
			var root = rib[k - 1].lerp(rib[k], 0.4)
			var fore = rib[k].lerp(rib[k + 1], 0.35)
			for s in [-1.0, 1.0]:
				var barb = rib[k] + side * s * wide + out * wide * 0.5 + Vector3.DOWN * wide * 0.3
				mesh.shaded([root, barb, fore], [deep, light, shade], normal)
		mesh.shaded(
			[rib[3] + side * length * 0.05, rib[4], rib[3] - side * length * 0.05],
			[deep, light, deep],
			normal
		)
		mesh.spike(Vector3.ZERO, rib[1], 0.035, deep.darkened(0.3), deep)


static func grass(mesh: FloraMesh, rng: RandomNumberGenerator, opts: Dictionary):
	"""13 blades of three triangles. opts: height, spread, colour, tip, flat (share of blades
	lying down)"""
	var height = opts["height"]
	var spread = opts.get("spread", 0.16)
	var colour = opts["colour"]
	var tip_colour = opts["tip"]
	var combed = Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU) * height * 0.3
	for i in range(13):
		var angle = rng.randf() * TAU
		var out = Vector3(cos(angle), 0.0, sin(angle))
		var base = out * rng.randf_range(0.0, spread) + out.cross(Vector3.UP) * spread * 0.5
		var tall = height * rng.randf_range(0.35, 1.3)
		var reach = tall * rng.randf_range(0.1, 0.65)
		if rng.randf() < opts.get("flat", 0.2):
			reach = tall * 1.1
			tall *= 0.18
		_blade(
			mesh,
			base,
			base + out * reach * 0.4 + Vector3.UP * tall * 0.75,
			(
				base
				+ out * reach
				+ combed * (tall / height)
				+ Vector3.UP * tall * rng.randf_range(0.55, 1.0)
			),
			0.07,
			FloraMesh.vary(rng, colour, 0.18),
			FloraMesh.vary(rng, tip_colour, 0.18)
		)


static func _blade(mesh, base, bend, tip, width, colour: Color, tip_colour: Color):
	var along = bend - base
	var side = Vector3(-along.z, 0.0, along.x)
	side = side.normalized() if side.length_squared() > 0.0001 else Vector3.RIGHT
	side *= width * 0.5
	# nearly straight up: a tuft takes the light the ground takes and reads by its colour
	var normal = (Vector3.UP * 3.0 + Vector3(along.x, 0.0, along.z).normalized()).normalized()
	var mid = colour.lerp(tip_colour, 0.55)
	var root = colour.darkened(0.22)
	mesh.shaded([base - side, base + side, bend + side * 0.7], [root, root, mid], normal)
	mesh.shaded([base - side, bend + side * 0.7, bend - side * 0.7], [root, mid, mid], normal)
	mesh.shaded([bend - side * 0.7, bend + side * 0.7, tip], [mid, mid, tip_colour], normal)


static func reeds(mesh: FloraMesh, rng: RandomNumberGenerator, opts: Dictionary):
	"""opts: height, blades, heads (cattails)"""
	var height = opts["height"]
	for i in range(opts.get("blades", 18)):
		var angle = rng.randf() * TAU
		var out = Vector3(cos(angle), 0.0, sin(angle))
		var base = out * rng.randf_range(0.0, 0.38)
		var tall = height * rng.randf_range(0.45, 1.1)
		var reach = tall * rng.randf_range(0.05, 0.4)
		var dry = rng.randf() < 0.55
		_blade(
			mesh,
			base,
			base + out * reach * 0.35 + Vector3.UP * tall * 0.65,
			base + out * reach + Vector3.UP * tall,
			0.075,
			FloraMesh.vary(rng, REED_DRY.darkened(0.25) if dry else REED, 0.16),
			FloraMesh.vary(rng, REED_DRY if dry else REED.lightened(0.15), 0.16)
		)
	for i in range(opts.get("heads", 4)):
		var angle = rng.randf() * TAU
		var base = Vector3(cos(angle), 0.0, sin(angle)) * rng.randf_range(0.0, 0.3)
		var top = (
			base
			+ Vector3(
				rng.randf_range(-0.1, 0.1),
				height * rng.randf_range(0.8, 1.15),
				rng.randf_range(-0.1, 0.1)
			)
		)
		mesh.spike(base, top, 0.035, ROOT, REED_DRY)
		var low = base.lerp(top, 0.74)
		var high = base.lerp(top, 0.93)
		mesh.tube([low, high], [0.038, 0.032], 4, [CATTAIL, CATTAIL.lightened(0.12)])
		mesh.spike(high, top + Vector3.UP * 0.12, 0.018, REED_DRY)
