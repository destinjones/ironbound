extends RefCounted

# The small stuff: the heaps of broken masonry the ruins stand in, dead weeds and brush, and
# the things people left lying about - drums, tyres, fence posts, sleepers, scrap.
# Sizes go with the game's infantry, which stand about 0.85 m.

const Mesher = preload("res://source/match/environment/ruins/RuinMesh.gd")
const Structures = preload("res://source/match/environment/ruins/RuinStructures.gd")

const HEAP_RADIUS_M = 2.0
const DIRT = Color(0.30, 0.25, 0.17)
const RUBBLE = Color(0.53, 0.52, 0.47)
const BRICK = Color(0.49, 0.25, 0.17)
const PLANK = Color(0.58, 0.52, 0.41)
const TYRE = Color(0.22, 0.22, 0.21)
const DRUMS = [Color(0.66, 0.32, 0.14), Color(0.45, 0.58, 0.48), Color(0.82, 0.66, 0.20)]
const STRAW = [Color(0.60, 0.52, 0.30), Color(0.47, 0.41, 0.22), Color(0.40, 0.40, 0.20)]
const WEED = [Color(0.20, 0.27, 0.11), Color(0.29, 0.32, 0.12), Color(0.34, 0.24, 0.11)]
const TWIG = Color(0.42, 0.35, 0.25)


static func heap(m):
	"""a low, ragged mound of mud and broken masonry, HEAP_RADIUS_M across its middle"""
	var segments = 36
	var phases = [m.rng.randf() * TAU, m.rng.randf() * TAU]
	var rim = []
	for i in range(segments):
		var angle = TAU * i / segments
		var reach = 1.0 + 0.1 * sin(angle * 3.0 + phases[0]) + 0.07 * sin(angle * 7.0 + phases[1])
		rim.append(reach + m.rng.randf_range(-0.07, 0.07))
	var rings = [[0.0, 0.17, 0.0], [0.34, 0.19, 0.2], [0.68, 0.13, 0.55], [1.06, 0.012, 1.0]]
	var points = []
	for ring in rings:
		var row = []
		for i in range(segments):
			var angle = TAU * i / segments
			var radius = ring[0] * HEAP_RADIUS_M * rim[i]
			var height = ring[1] * (1.0 + m.rng.randf_range(-0.3, 0.3))
			row.append(Vector3(cos(angle) * radius, height, sin(angle) * radius))
		points.append(row)
	points[0].fill(Vector3(0.0, rings[0][1], 0.0))
	for r in range(rings.size() - 1):
		for i in range(segments):
			var j = (i + 1) % segments
			var a = points[r][i]
			var b = points[r][j]
			var c = points[r + 1][j]
			var d = points[r + 1][i]
			m.use(DIRT, Mesher.DIRT, rings[r][2])
			if r == 0:
				m.tri(a, c, d)
			else:
				_ramp(m, a, b, c, d, rings[r][2], rings[r + 1][2])
	for i in range(150):
		var distance = sqrt(m.rng.randf()) * HEAP_RADIUS_M * 0.94
		var angle = m.rng.randf() * TAU
		# the biggest lumps lie in a ragged ring, clear of whatever stands in the middle
		var out = clampf(1.0 - absf(distance / HEAP_RADIUS_M - 0.62) * 2.6, 0.0, 1.0)
		var size = lerpf(0.09, 0.27, out) * m.rng.randf_range(0.6, 1.35)
		var height = _surface(rings, distance / HEAP_RADIUS_M) + size * 0.16
		var at = Vector3(cos(angle) * distance, height, sin(angle) * distance)
		_rubble_piece(m, at, size)
	for i in range(14):
		var angle = TAU * (i + m.rng.randf_range(-0.3, 0.3)) / 14.0
		var reach = m.rng.randf_range(0.55, 1.6)
		var from = Vector3(cos(angle), 0.0, sin(angle)) * reach
		from.y = _surface(rings, reach / HEAP_RADIUS_M)
		var lean = Vector3(cos(angle), 0, sin(angle))
		Structures.rebar(m, from, m.rng.randf_range(0.35, 0.7), lean)


static func _surface(rings: Array, out: float) -> float:
	"""how high the heap is `out` radii from its middle"""
	for i in range(rings.size() - 1):
		if out <= rings[i + 1][0]:
			var t = (out - rings[i][0]) / (rings[i + 1][0] - rings[i][0])
			return lerpf(rings[i][1], rings[i + 1][1], t)
	return 0.0


static func _ramp(m, a, b, c, d, inner: float, outer: float):
	"""a ring quad of the heap whose UV2.y runs from `inner` to `outer`"""
	for corner in [[a, inner], [b, inner], [c, outer], [a, inner], [c, outer], [d, outer]]:
		m.corner(corner[0], corner[1])


static func _rubble_piece(m, at: Vector3, size: float):
	var turn = Vector3(
		m.rng.randf_range(-0.6, 0.6), m.rng.randf() * TAU, m.rng.randf_range(-0.6, 0.6)
	)
	var roll = m.rng.randf()
	if roll < 0.5:
		m.use(RUBBLE, Mesher.CONCRETE)
		m.shade(RUBBLE, 0.2)
		m.chunk(at, Vector3(size, size * 0.6, size * 0.85), 0.34, turn)
	elif roll < 0.76:
		m.use(BRICK, Mesher.BRICK)
		m.shade(BRICK, 0.25)
		turn.x *= 0.4
		turn.z *= 0.4
		m.box(at - Vector3(0, 0.02, 0), Vector3(0.17, 0.07, 0.085), turn, 0.0)
	elif roll < 0.86:
		m.use(RUBBLE, Mesher.STONE)
		m.rock(at, Vector3(size, size * 0.8, size), 4, 0.15, 0, turn)
	elif roll < 0.89:
		# a rusted length of pipe or a wheel rim
		m.use(Color(0.50, 0.33, 0.22), Mesher.STEEL)
		var along = Vector3(cos(turn.y), m.rng.randf_range(-0.2, 0.35), sin(turn.y)) * size * 1.6
		m.tube([at - along, at + along * 0.2, at + along], size * 0.2, 7)
	elif roll < 0.93:
		m.use(PLANK, Mesher.WOOD)
		turn.x *= 0.25
		turn.z *= 0.3
		m.box(at, Vector3(size * 3.0, 0.035, 0.09), turn, 0.0)
	else:
		Structures.sheet(m, at, Vector2(size * 1.6, size * 1.2), turn * Vector3(0.4, 1.0, 0.4))


static func slabs(m):
	"""floors pancaked on one another"""
	var lean = [
		[Vector3(-0.28, 0.2, 0.05), Vector3(0.06, 0.3, 0.07), Vector2(1.3, 0.95)],
		[Vector3(0.12, 0.42, -0.08), Vector3(-0.1, -0.35, -0.24), Vector2(1.15, 0.85)],
		[Vector3(0.5, 0.36, 0.3), Vector3(0.34, 0.95, 0.3), Vector2(0.85, 0.7)],
	]
	for entry in lean:
		var half = entry[2] / 2.0
		var outline = PackedVector2Array()
		for i in range(8):
			var angle = TAU * i / 8.0 + 0.4
			var corner = Vector2(cos(angle) * half.x, sin(angle) * half.y) * 1.2
			corner = corner.clamp(-half, half)
			outline.append(corner * m.rng.randf_range(0.82, 1.08))
		m.push(entry[0], entry[1])
		Structures._fallen_slab(m, outline, 0.14)
		m.pop()
	for i in range(16):
		var angle = m.rng.randf() * TAU
		var at = Vector3(cos(angle), 0.0, sin(angle) * 0.8) * m.rng.randf_range(0.5, 1.0)
		at.y = 0.07
		_rubble_piece(m, at, m.rng.randf_range(0.1, 0.24))


static func grass_clump(m):
	"""dead, last year's grass: pale straw that reads against the black mud"""
	for tuft in range(5):
		var center = Vector3.ZERO
		if tuft > 0:
			var angle = TAU * tuft / 4.0 + m.rng.randf_range(-0.5, 0.5)
			center = Vector3(cos(angle), 0.0, sin(angle)) * m.rng.randf_range(0.2, 0.42)
		var tone = STRAW[m.rng.randi() % STRAW.size()]
		var height = 0.46 if tuft == 0 else m.rng.randf_range(0.18, 0.34)
		for i in range(17 if tuft == 0 else 9):
			var angle = m.rng.randf() * TAU
			var out = Vector3(cos(angle), 0.0, sin(angle))
			var base = center + out * m.rng.randf_range(0.0, 0.07)
			var tip = base + out * m.rng.randf_range(0.06, 0.3)
			tip.y = height * m.rng.randf_range(0.55, 1.15)
			m.use(tone, Mesher.LEAF)
			m.shade(tone, 0.2)
			m.blade(base, tip, 0.032, 0.45)


static func tall_weeds(m):
	"""nettles and seed stalks gone tall and rank"""
	for stalk in range(11):
		var angle = m.rng.randf() * TAU
		var base = Vector3(cos(angle), 0.0, sin(angle)) * m.rng.randf_range(0.0, 0.32)
		var height = m.rng.randf_range(0.3, 0.72)
		var tip = (
			base + Vector3(m.rng.randf_range(-0.12, 0.12), height, m.rng.randf_range(-0.1, 0.1))
		)
		var tone = WEED[m.rng.randi() % WEED.size()]
		m.use(TWIG, Mesher.WOOD)
		m.tube([base, base.lerp(tip, 0.5) + Vector3(0.02, 0, 0.02), tip], 0.009, 3, false)
		for i in range(9):
			var t = (i + 1) / 9.5
			var turn = i * 2.4 + stalk
			var out = Vector3(cos(turn), 0.25, sin(turn)).normalized()
			m.use(tone, Mesher.LEAF)
			m.shade(tone, 0.2)
			var size = lerpf(0.17, 0.07, t)
			m.leaf(
				base.lerp(tip, t) + out * size * 0.45, Vector3(out.x * 0.3, 1.0, out.z * 0.3), size
			)


static func brush(m):
	"""a bush that died standing, all bare twigs"""
	for trunk in range(5):
		var angle = TAU * trunk / 5.0 + m.rng.randf_range(-0.4, 0.4)
		var out = Vector3(cos(angle), 0.0, sin(angle))
		var root = out * 0.05
		var fork = out * m.rng.randf_range(0.12, 0.26) + Vector3.UP * m.rng.randf_range(0.25, 0.45)
		m.use(TWIG, Mesher.WOOD)
		m.shade(TWIG, 0.2)
		m.tube([root, fork * 0.55 + Vector3(0, 0.04, 0), fork], 0.022, 3, false, 0.012)
		for branch in range(3):
			var spread = Vector3(
				m.rng.randf_range(-0.22, 0.22),
				m.rng.randf_range(0.12, 0.42),
				m.rng.randf_range(-0.22, 0.22)
			)
			var end = fork + out * 0.08 + spread
			m.use(TWIG, Mesher.WOOD)
			var elbow = fork.lerp(end, 0.55) + Vector3(spread.z, 0.0, -spread.x) * 0.25
			m.tube([fork, elbow, end], 0.011, 3, false, 0.004)
			m.tube([elbow, elbow + Vector3(spread.z * 0.7, 0.14, -spread.x * 0.7)], 0.006, 3, false)
			if m.rng.randf() < 0.45:
				for i in range(4):
					m.use(WEED[2], Mesher.LEAF)
					m.shade(WEED[2], 0.3)
					var at = (
						end
						+ Vector3(
							m.rng.randf_range(-0.07, 0.07),
							m.rng.randf_range(-0.08, 0.04),
							m.rng.randf_range(-0.07, 0.07)
						)
					)
					m.leaf(at, Vector3(0.0, 1.0, 0.4).normalized(), 0.07)


static func drum(m, at: Vector3, euler: Vector3, color: Color):
	m.use(color, Mesher.PAINT)
	m.push(at, euler)
	var r = 0.16
	m.lathe(
		[
			Vector2(0.0, -0.22),
			Vector2(r * 0.96, -0.22),
			Vector2(r * 1.07, -0.2),
			Vector2(r, -0.18),
			Vector2(r, -0.09),
			Vector2(r * 1.07, -0.07),
			Vector2(r, -0.05),
			Vector2(r, 0.07),
			Vector2(r * 1.07, 0.09),
			Vector2(r, 0.11),
			Vector2(r, 0.2),
			Vector2(r * 1.07, 0.22),
			Vector2(r * 0.9, 0.22),
			Vector2(r * 0.88, 0.19),
			Vector2(0.0, 0.19)
		],
		14
	)
	m.use(TYRE, Mesher.STEEL)
	m.tube([Vector3(0.07, 0.19, 0.02), Vector3(0.07, 0.215, 0.02)], 0.028, 7)
	m.pop()


static func drum_group(m, variant: int):
	if variant == 0:
		drum(m, Vector3(0.0, 0.2, 0.0), Vector3(0.05, 0.4, -0.06), DRUMS[0])
		drum(m, Vector3(0.38, 0.13, 0.14), Vector3(PI / 2.0, 0.9, 0.0), DRUMS[1])
		drum(m, Vector3(-0.3, 0.16, 0.2), Vector3(-0.3, 0.0, 0.16), DRUMS[0])
	else:
		drum(m, Vector3(0.0, 0.13, 0.0), Vector3(PI / 2.0, -0.3, 0.0), DRUMS[2])
		drum(m, Vector3(-0.5, 0.11, 0.3), Vector3(PI / 2.0 + 0.1, 0.8, 0.0), DRUMS[0])
	# the stain where they leaked
	m.use(Color(0.06, 0.055, 0.04), Mesher.RUBBER)
	for i in range(9):
		var a = TAU * i / 9.0
		var b = TAU * (i + 1) / 9.0
		var reach = 0.42 + 0.13 * sin(a * 3.0)
		var far = 0.42 + 0.13 * sin(b * 3.0)
		m.tri(
			Vector3(0.1, 0.012, 0.1),
			Vector3(0.1 + cos(b) * far, 0.01, 0.1 + sin(b) * far * 0.8),
			Vector3(0.1 + cos(a) * reach, 0.01, 0.1 + sin(a) * reach * 0.8)
		)


static func tyre(m, at: Vector3, euler: Vector3, radius = 0.24):
	m.use(TYRE, Mesher.RUBBER)
	m.push(at, euler)
	var w = radius * 0.3
	m.lathe(
		[
			Vector2(radius * 0.6, -w * 0.7),
			Vector2(radius * 0.84, -w),
			Vector2(radius * 0.97, -w * 0.7),
			Vector2(radius * 0.98, w * 0.7),
			Vector2(radius * 0.84, w),
			Vector2(radius * 0.6, w * 0.7),
			Vector2(radius * 0.56, 0.0),
			Vector2(radius * 0.6, -w * 0.7)
		],
		16
	)
	for i in range(16):
		var angle = TAU * i / 16.0
		m.box(
			Vector3(cos(angle), 0.0, sin(angle)) * radius * 0.985,
			Vector3(radius * 0.08, w * 1.5, radius * 0.2),
			Vector3(0.0, -angle, 0.0),
			0.0
		)
	m.pop()


static func tyre_pile(m):
	tyre(m, Vector3(0.0, 0.07, 0.0), Vector3(0.06, 0.0, 0.04))
	tyre(m, Vector3(0.05, 0.2, 0.02), Vector3(-0.07, 0.5, 0.05))
	tyre(m, Vector3(0.36, 0.14, 0.16), Vector3(0.0, -0.5, deg_to_rad(64.0)))
	tyre(m, Vector3(-0.42, 0.05, 0.3), Vector3(0.0, 1.0, 0.09), 0.2)


static func fence(m):
	"""a run of posts along x, leaning every way, the wire still strung between some"""
	var tops = []
	for i in range(5):
		var x = -1.6 + i * 0.8 + m.rng.randf_range(-0.08, 0.08)
		var lean = Vector3(m.rng.randf_range(-0.16, 0.16), 0.0, m.rng.randf_range(-0.2, 0.24))
		if i == 3:
			lean = Vector3(0.1, 0.0, 1.15)
		var basis = Basis.from_euler(lean)
		var height = m.rng.randf_range(0.6, 0.72)
		m.use(PLANK, Mesher.WOOD)
		m.shade(PLANK, 0.2)
		m.box(basis * Vector3(x, height / 2.0 - 0.04, 0.0), Vector3(0.09, height, 0.09), lean, 0.02)
		m.box(basis * Vector3(x + 0.015, height - 0.02, 0.0), Vector3(0.05, 0.08, 0.05), lean, 0.01)
		tops.append(basis * Vector3(x, height - 0.12, 0.05))
	m.use(Color(0.48, 0.33, 0.22), Mesher.STEEL)
	for level in [0.0, -0.22]:
		for i in range(tops.size() - 1):
			var a = tops[i] + Vector3(0, level, 0)
			var b = tops[i + 1] + Vector3(0, level, 0)
			if i == 2 and level < 0.0:
				b = a.lerp(b, 0.4)
				b.y = 0.02
			var sag = a.lerp(b, 0.5) - Vector3(0, 0.07, 0)
			sag.y = maxf(sag.y, 0.02)
			m.tube([a, sag, b], 0.012, 3, false)


static func sleepers(m):
	"""railway sleepers thrown down with a length of rail"""
	var lay = [
		[Vector3(-0.3, 0.06, -0.05), 0.08, 0.0],
		[Vector3(0.0, 0.06, 0.03), -0.05, 0.0],
		[Vector3(0.3, 0.06, -0.02), 0.14, 0.0],
		[Vector3(0.02, 0.17, 0.02), PI / 2.0 - 0.35, 0.05],
		[Vector3(0.7, 0.05, 0.25), 0.75, 0.0],
	]
	for entry in lay:
		m.use(Color(0.47, 0.38, 0.28), Mesher.WOOD)
		m.shade(Color(0.47, 0.38, 0.28), 0.2)
		m.box(entry[0], Vector3(0.19, 0.11, 1.15), Vector3(entry[2], entry[1], 0.0), 0.016)
		m.use(Color(0.36, 0.22, 0.13), Mesher.STEEL)
		for z in [-0.34, 0.34]:
			var offset = Vector3(0.0, 0.065, z).rotated(Vector3.UP, entry[1])
			m.box(entry[0] + offset, Vector3(0.12, 0.025, 0.09), Vector3(0, entry[1], 0), 0.006)
	m.use(Color(0.42, 0.24, 0.13), Mesher.STEEL)
	var from = Vector3(-0.85, 0.05, 0.62)
	var to = Vector3(0.95, 0.19, 0.3)
	var yaw = atan2(from.z - to.z, to.x - from.x)
	var tilt = atan2(to.y - from.y, Vector2(to.x - from.x, to.z - from.z).length())
	var middle = (from + to) / 2.0
	var length = from.distance_to(to)
	for part in [[0.0, 0.03, 0.09], [0.04, 0.05, 0.025], [0.085, 0.035, 0.05]]:
		m.box(
			middle + Vector3(0, part[0], 0),
			Vector3(length, part[1], part[2]),
			Vector3(0, yaw, tilt),
			0.006
		)


static func scrap(m):
	"""a car door, a sheet of iron and a burst crate"""
	Structures.sheet(m, Vector3(0.0, 0.06, 0.0), Vector2(0.8, 0.6), Vector3(0.07, 0.5, -0.05))
	m.use(Color(0.34, 0.42, 0.42), Mesher.PAINT)
	m.push(Vector3(0.6, 0.06, 0.3), Vector3(0.09, -0.8, 0.06))
	m.box(Vector3(0.0, 0.0, 0.12), Vector3(0.52, 0.035, 0.26), Vector3.ZERO, 0.012)
	m.box(Vector3(-0.23, 0.0, -0.14), Vector3(0.05, 0.035, 0.28), Vector3.ZERO, 0.012)
	m.box(Vector3(0.21, 0.0, -0.14), Vector3(0.05, 0.035, 0.28), Vector3(0, 0.2, 0), 0.012)
	m.box(Vector3(0.0, 0.0, -0.28), Vector3(0.5, 0.035, 0.05), Vector3.ZERO, 0.012)
	m.pop()
	for i in range(5):
		m.use(PLANK, Mesher.WOOD)
		m.shade(PLANK, 0.25)
		var at = Vector3(-0.55 + m.rng.randf_range(-0.15, 0.2), 0.04 + i * 0.012, 0.2)
		at.z += m.rng.randf_range(-0.15, 0.2)
		m.box(at, Vector3(0.44, 0.03, 0.08), Vector3(0, m.rng.randf() * TAU, 0), 0.008)


static func pole(m):
	"""a timber pole of the line that fed this place, leaning, its wires snapped"""
	var lean = Vector3(0.09, 0.0, -0.17)
	var basis = Basis.from_euler(lean)
	var top = basis * Vector3(0.0, 3.0, 0.0)
	m.use(Color(0.40, 0.33, 0.24), Mesher.WOOD)
	m.tube([Vector3(0, -0.1, 0), top * 0.5 + Vector3(0.02, 0, 0), top], 0.085, 9, true, 0.06)
	var arm = basis * Vector3(0.0, 2.82, 0.0)
	var across = basis * Vector3(1.0, 0.0, 0.0)
	m.box(arm, Vector3(0.95, 0.07, 0.07), lean + Vector3(0, 0, 0.07), 0.012)
	m.box(arm - Vector3(0, 0.32, 0), Vector3(0.62, 0.06, 0.06), lean + Vector3(0, 0, -0.16), 0.012)
	m.use(Color(0.24, 0.19, 0.14), Mesher.STEEL)
	for side in [-1.0, 1.0]:
		m.tube([arm + across * side * 0.34, arm - Vector3(0, 0.34, 0)], 0.012, 3, false)
	for x in [-0.42, -0.2, 0.42]:
		var seat = arm + across * x + Vector3(0, 0.04, 0)
		m.use(Color(0.30, 0.46, 0.42), Mesher.CONCRETE)
		m.tube([seat, seat + Vector3(0, 0.09, 0)], 0.028, 7)
		m.use(Color(0.12, 0.11, 0.10), Mesher.STEEL)
		var head = seat + Vector3(0, 0.07, 0)
		var drop = head + Vector3(x * 0.45, -1.1, 0.25)
		var end = Vector3(head.x + x * 0.7 + 0.15, 0.03, 0.35 + x * 0.2)
		if x == -0.2:
			m.tube(
				[head, head + Vector3(-0.12, -0.45, 0.06), head + Vector3(-0.1, -1.1, 0.05)],
				0.01,
				3
			)
		else:
			m.tube([head, head.lerp(drop, 0.5) - Vector3(0, 0.25, 0), drop, end], 0.01, 3)
