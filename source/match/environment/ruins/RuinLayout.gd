extends RefCounted

# Where the ruins go. Every rock outcrop of the map becomes one scene that fills its circle
# (the circle is what blocks movement), and a thin litter of story debris is left on open
# ground, which blocks nothing. Placements are [model name, Transform3D] for DesertScatter,
# from random numbers of their own seeded by the map, so the map generator's numbers do not
# move. (The grass, bushes and pebbles do: the old outcrop rocks drew from their generator.)

const Water = preload("res://source/match/maps/WaterLayout.gd")

# the set pieces, and the smallest circle each one fits
const SCENES = [
	["corner", 2.0], ["truck", 1.5], ["pylon", 1.9], ["carrier", 1.5], ["hut", 1.5], ["walls", 1.5]
]
const HEAPS = ["ruin_heap_a", "ruin_heap_b"]
const TRUCKS = ["ruin_truck_a", "ruin_truck_b", "ruin_truck_c"]
const BOULDERS = ["boulder_a", "boulder_b", "boulder_c"]
const LITTER = [
	["debris_fence", 0.24],
	["debris_tyres", 0.18],
	["debris_sleepers", 0.16],
	["debris_scrap", 0.16],
	["debris_drums_a", 0.13],
	["debris_drums_b", 0.13]
]
const LITTER_CELL_M = 8.0
const LITTER_CHANCE = 0.5
const PEBBLE_SCALE = 0.12


static func outcrops(map) -> Array:
	var rng = RandomNumberGenerator.new()
	rng.seed = map.map_seed * 104729 + 71
	var used = {}
	for scene in SCENES:
		used[scene[0]] = 0
	var trucks = 0
	var placements = []
	for outcrop in map.outcrops:
		var radius = float(outcrop.radius)
		var pick = null
		for scene in SCENES:
			if radius >= scene[1] and (pick == null or used[scene[0]] < used[pick]):
				pick = scene[0]
		if pick == null:
			pick = "walls"
		used[pick] += 1
		var here = _Spot.new(map, outcrop.center, rng, placements)
		var heap = radius / 2.4
		# trodden flat under a hulk, so that the rubble does not hide its wheels
		var rise = sqrt(heap) * (0.55 if pick in ["truck", "carrier"] else 1.0)
		here.put(HEAPS[rng.randi() % 2], Vector2.ZERO, rng.randf() * TAU, Vector3(heap, rise, heap))
		match pick:
			"truck":
				_vehicle(here, TRUCKS[trucks % TRUCKS.size()], radius, 0.92)
				trucks += 1
			"carrier":
				_vehicle(here, "ruin_carrier", radius, 0.88)
			"corner":
				var size = clampf(radius / 2.45, 0.78, 1.05)
				here.put("ruin_corner", Vector2(-0.05, -0.1), rng.randf_range(-0.25, 0.3), size)
				if radius > 2.5:
					here.put("ruin_slabs", Vector2(0.55, 0.45) * radius, rng.randf() * TAU, 0.8)
			"hut":
				var size = clampf(radius / 1.75, 0.85, 1.15)
				here.put("ruin_hut", Vector2(-0.05, -0.1), rng.randf_range(-0.3, 0.35), size)
				if radius > 2.2:
					here.put("ruin_slabs", Vector2(0.45, 0.4) * radius, rng.randf() * TAU, 0.85)
					here.put("ruin_wall", Vector2(0.25, -0.65) * radius, -0.3, 0.8)
				here.put(
					"ruin_pole", Vector2(0.45, -0.15) * radius, rng.randf_range(-0.5, 0.5), 0.9
				)
			"pylon":
				var yaw = rng.randf_range(0.25, 0.6) * (1.0 if rng.randf() < 0.5 else -1.0)
				var size = clampf(radius / 2.8, 0.66, 1.0)
				here.put("ruin_pylon", Vector2(0.25, 0.0).rotated(-yaw) * size, yaw, size)
				if radius > 2.3:
					here.put("ruin_brick_wall", Vector2(0.22, -0.52) * radius, -0.2, 0.8)
					here.put("ruin_slabs", Vector2(-0.3, 0.55) * radius, rng.randf() * TAU, 0.65)
			"walls":
				var size = clampf(radius / 2.1, 0.8, 1.1)
				here.put(
					"ruin_wall", Vector2(0.1, -0.36) * radius, rng.randf_range(-0.2, 0.2), size
				)
				here.put("ruin_brick_wall", Vector2(-0.34, 0.2) * radius, 0.25, size)
				here.put("ruin_slabs", Vector2(0.36, 0.28) * radius, rng.randf() * TAU, 0.72 * size)
				here.put(
					"ruin_pole", Vector2(0.4, -0.35) * radius, rng.randf_range(-0.5, 0.5), 0.85
				)
		_overgrow(here, radius)
	return placements


static func _vehicle(here, name: String, radius: float, size: float):
	var rng = here.rng
	# broadside to the camera, give or take, nose either way
	var yaw = rng.randf_range(-0.5, 0.5) + (PI if rng.randf() < 0.5 else 0.0)
	var grown = size * clampf(radius / 2.2, 0.95, 1.12)
	here.put(name, Vector2(0.0, 0.08), yaw, grown, 0.07)
	# whatever else there is stands well back and to one side: the hulk's outline comes first
	var side = -1.0 if rng.randf() < 0.5 else 1.0
	var behind = Vector2(0.28 * side, -0.62) * radius
	# the one tall thing on it, so that the place still reads from high up
	var pole_at = Vector2(-0.36 * side, -0.4) * radius
	here.put("ruin_pole", pole_at, rng.randf_range(-0.5, 0.5), 0.85 + 0.08 * radius)
	if radius > 2.2:
		here.put("ruin_brick_wall", behind, 0.15, 0.8)
		here.put("ruin_slabs", Vector2(0.62 * -side, 0.42) * radius, rng.randf() * TAU, 0.6)
		here.put("debris_drums_a", Vector2(-0.66 * -side, 0.45) * radius, rng.randf() * TAU, 1.0)
		here.put("debris_tyres", Vector2(-0.62 * side, -0.5) * radius, rng.randf() * TAU, 1.0)
	elif radius > 1.75:
		# off one end, never in front of the wheels
		here.put("debris_drums_a", Vector2(-0.78 * side, 0.22) * radius, rng.randf() * TAU, 0.9)
		here.put("debris_scrap", behind * 0.7, rng.randf() * TAU, 0.85)


static func _overgrow(here, radius: float):
	"""stones, dead grass, nettles and brush round the rim; only low growth on the near side"""
	var rng = here.rng
	for _i in range(int(1.0 + radius)):
		var angle = rng.randf() * TAU
		var at = Vector2.from_angle(angle) * radius * rng.randf_range(0.66, 0.86)
		here.put(BOULDERS[rng.randi() % 3], at, rng.randf() * TAU, rng.randf_range(0.2, 0.45))
	var clumps = int(5.0 + radius * 5.0)
	for i in range(clumps):
		var angle = TAU * (i + rng.randf_range(-0.35, 0.35)) / clumps
		var at = Vector2.from_angle(angle) * radius * rng.randf_range(0.62, 0.86)
		var near_side = sin(angle) > 0.35
		var roll = rng.randf()
		var name = "weed_grass"
		if not near_side and roll > 0.45:
			name = "weed_nettles" if roll < 0.73 else "weed_brush"
		elif roll > 0.82:
			name = "weed_nettles"
		here.put(name, at, rng.randf() * TAU, rng.randf_range(0.7, 1.15))


static func litter(map) -> Array:
	var rng = RandomNumberGenerator.new()
	rng.seed = map.map_seed * 15485863 + 5
	var placements = []
	var x = 3.0
	while x < map.size.x - 3.0 - LITTER_CELL_M:
		var z = 3.0
		while z < map.size.y - 3.0 - LITTER_CELL_M:
			var pos = Vector2(x, z) + Vector2(rng.randf(), rng.randf()) * LITTER_CELL_M
			z += LITTER_CELL_M
			if rng.randf() > LITTER_CHANCE:
				continue
			var roll = rng.randf()
			var yaw = rng.randf() * TAU
			var name = LITTER[0][0]
			for entry in LITTER:
				name = entry[0]
				roll -= entry[1]
				if roll <= 0.0:
					break
			if map.is_obstructed(pos, 1.8) or map.is_reserved(pos, 2.0):
				continue
			if map.water != null and map.water.depth_fast(pos) != Water.Depth.LAND:
				continue
			var here = _Spot.new(map, pos, rng, placements)
			here.put(name, Vector2.ZERO, yaw, rng.randf_range(0.9, 1.05))
			for _i in range(rng.randi_range(1, 3)):
				var offset = Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.4, 1.1)
				here.put("weed_grass", offset, rng.randf() * TAU, rng.randf_range(0.5, 0.85))
		x += LITTER_CELL_M
	return placements


static func split_pebbles(transforms: Dictionary):
	"""the scatter draws its pebbles with the boulder names at a few percent of their size;
	they get meshes of a fraction of the triangles instead"""
	for letter in ["a", "b", "c"]:
		var name = "boulder_" + letter
		if not name in transforms:
			continue
		var big = []
		var small = []
		for transform in transforms[name]:
			if transform.basis.get_scale().x < PEBBLE_SCALE:
				small.append(transform)
			else:
				big.append(transform)
		transforms[name] = big
		if big.is_empty():
			transforms.erase(name)
		if not small.is_empty():
			transforms["pebble_" + letter] = small


class _Spot:
	"""one place on the map that props are set down around"""

	var rng
	var _map
	var _center
	var _placements

	func _init(map, center: Vector2, random, placements: Array):
		_map = map
		_center = center
		rng = random
		_placements = placements

	func put(name: String, offset: Vector2, yaw: float, size, lift = 0.0):
		var scale = size if size is Vector3 else Vector3.ONE * size
		var pos = _center + offset
		var basis = Basis(Vector3.UP, yaw) * Basis.from_scale(scale)
		var height = _map.get_height(pos) + lift
		_placements.append([name, Transform3D(basis, Vector3(pos.x, height, pos.y))])
