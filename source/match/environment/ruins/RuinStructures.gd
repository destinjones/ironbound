extends RefCounted

# What is left of the buildings and the power line: broken concrete walls with their brick and
# rebar showing, a collapsed corner of a block, and a lattice pylon that came down.
# Ivy has had years to climb them.

const Mesher = preload("res://source/match/environment/ruins/RuinMesh.gd")

const CONCRETE = Color(0.60, 0.59, 0.53)
const PLASTER = Color(0.66, 0.63, 0.52)
const TRIM = Color(0.70, 0.69, 0.63)
const BRICK = Color(0.50, 0.25, 0.17)
const REBAR = Color(0.24, 0.16, 0.11)
const TIMBER = Color(0.33, 0.27, 0.20)
const GALVANISED = Color(0.62, 0.66, 0.64)
const PORCELAIN = Color(0.26, 0.40, 0.38)
const IVY = [Color(0.25, 0.35, 0.14), Color(0.36, 0.43, 0.17), Color(0.46, 0.32, 0.14)]


static func _height_at(profile: Array, x: float) -> float:
	for i in range(profile.size() - 1):
		var a = profile[i]
		var b = profile[i + 1]
		if x <= b.x:
			return lerpf(a.y, b.y, clampf((x - a.x) / maxf(b.x - a.x, 0.001), 0.0, 1.0))
	return profile[profile.size() - 1].y


static func wall(m, profile: Array, openings: Array, thickness: float, color: Color):
	"""a wall along +x from x = 0, its broken top given by (x, height) points; openings are
	Rect2 in (x, height). Returns the jagged top as [x, height] pairs"""
	var length = profile[profile.size() - 1].x
	var marks = [0.0, length]
	for opening in openings:
		marks.append(opening.position.x)
		marks.append(opening.end.x)
	marks.sort()
	var edges = [0.0]
	for i in range(marks.size() - 1):
		var span = marks[i + 1] - marks[i]
		var parts = int(ceil(span / 0.19))
		for part in range(1, parts + 1):
			edges.append(marks[i] + span * part / parts)
	var tops = []
	for x in edges:
		var bite = m.rng.randf_range(-0.09, 0.08)
		if m.rng.randf() < 0.14:
			bite -= m.rng.randf_range(0.1, 0.24)
		tops.append(maxf(0.12, _height_at(profile, x) + bite))
	var half = thickness / 2.0
	m.use(color, Mesher.CONCRETE)
	for i in range(edges.size() - 1):
		var x0 = edges[i]
		var x1 = edges[i + 1]
		if x1 - x0 < 0.002:
			continue
		var middle = (x0 + x1) / 2.0
		var floor_height = -0.05
		var opening = null
		for candidate in openings:
			if middle > candidate.position.x and middle < candidate.end.x:
				opening = candidate
		if opening != null:
			var sill = minf(opening.position.y, minf(tops[i], tops[i + 1]))
			if sill > 0.02:
				_column(m, x0, x1, -0.05, sill, sill, half)
			floor_height = opening.end.y
		if minf(tops[i], tops[i + 1]) > floor_height + 0.03:
			_column(m, x0, x1, floor_height, tops[i], tops[i + 1], half)
	var jagged = []
	for i in range(edges.size()):
		jagged.append(Vector2(edges[i], tops[i]))
	# sills and lintels around what were windows
	m.use(TRIM, Mesher.CONCRETE)
	for opening in openings:
		var center = opening.get_center().x
		if opening.position.y > 0.1:
			m.box(
				Vector3(center, opening.position.y - 0.04, 0.02),
				Vector3(opening.size.x + 0.14, 0.08, thickness + 0.09),
				Vector3(0, 0, m.rng.randf_range(-0.03, 0.03)),
				0.016
			)
		if _height_at(profile, center) > opening.end.y + 0.2:
			m.box(
				Vector3(center, opening.end.y + 0.06, 0.0),
				Vector3(opening.size.x + 0.24, 0.12, thickness + 0.05),
				Vector3.ZERO,
				0.016
			)
		# what is left of the frame
		m.use(TIMBER, Mesher.WOOD)
		var top = opening.end.y
		for x in [opening.position.x + 0.035, opening.end.x - 0.035]:
			var reach = minf(top, _height_at(profile, x) - 0.05)
			if reach > opening.position.y + 0.1:
				var high = Vector3(x, reach, 0.0)
				m.tube([Vector3(x, opening.position.y, 0.0), high], 0.03, 4)
		if opening.position.y > 0.1:
			m.tube(
				[
					Vector3(center, opening.position.y, 0.0),
					Vector3(center + 0.07, opening.position.y + opening.size.y * 0.55, 0.02)
				],
				0.022,
				4
			)
		m.use(TRIM, Mesher.CONCRETE)
	return jagged


static func _column(m, x0, x1, low, high0, high1, half):
	m.solid(
		[
			Vector3(x0, low, -half),
			Vector3(x1, low, -half),
			Vector3(x1, low, half),
			Vector3(x0, low, half),
			Vector3(x0, high0, -half),
			Vector3(x1, high1, -half),
			Vector3(x1, high1, half),
			Vector3(x0, high0, half)
		]
	)


static func rebar(m, from: Vector3, length: float, lean: Vector3):
	m.use(REBAR, Mesher.STEEL)
	var bend = Vector3(m.rng.randf_range(-0.1, 0.1), length * 0.55, m.rng.randf_range(-0.1, 0.1))
	var tip = from + bend + (lean + Vector3.UP).normalized() * length * 0.55
	tip.x += m.rng.randf_range(-0.14, 0.14)
	tip.z += m.rng.randf_range(-0.14, 0.14)
	m.tube([from - Vector3(0, 0.05, 0), from + bend, tip], 0.016, 3)


static func _rebar_along(m, jagged: Array, chance: float):
	for point in jagged:
		if m.rng.randf() < chance and point.y > 0.35:
			var z = m.rng.randf_range(-0.05, 0.05)
			rebar(
				m, Vector3(point.x, point.y - 0.04, z), m.rng.randf_range(0.18, 0.5), Vector3.ZERO
			)


static func brick_patch(m, area: Rect2, face: float, jagged: Array):
	"""where the render has fallen off the face at z = `face`, the courses show"""
	var rows = int(area.size.y / 0.095)
	for row in range(rows):
		var y = area.position.y + row * 0.095
		var shift = 0.11 if row % 2 == 1 else 0.0
		var x = area.position.x + shift
		while x < area.end.x:
			var inside = Vector2(x, y).distance_to(area.get_center()) < area.size.length() * 0.42
			var held = 0.0
			for point in jagged:
				if absf(point.x - x) < 0.12:
					held = point.y if held == 0.0 else minf(held, point.y)
			if inside and y < held - 0.07 and m.rng.randf() < 0.88:
				m.use(BRICK, Mesher.BRICK)
				m.shade(BRICK, 0.28)
				m.box(
					Vector3(x, y, face),
					Vector3(0.2, 0.076, 0.03),
					Vector3(0, 0, m.rng.randf_range(-0.04, 0.04)),
					0.008
				)
			x += 0.22


static func ivy(m, start: Vector3, out: Vector3, height: float, strands: int):
	"""creepers up a face whose outward direction is `out`"""
	var across = out.cross(Vector3.UP).normalized()
	for _strand in range(strands):
		var point = start + across * m.rng.randf_range(-0.35, 0.35)
		# mostly green, one strand in five turned brown
		var tone = IVY[2] if m.rng.randf() < 0.2 else IVY[m.rng.randi() % 2]
		var stem = [point]
		var reach = height * m.rng.randf_range(0.45, 1.0)
		while point.y < start.y + reach and stem.size() < 14:
			point += across * m.rng.randf_range(-0.14, 0.14) + Vector3.UP * 0.16
			stem.append(point)
		m.use(Color(0.20, 0.16, 0.10), Mesher.WOOD)
		m.tube(stem, 0.012, 3, false)
		for i in range(stem.size()):
			var fill = 7 if i < stem.size() * 0.6 else 4
			for _leaf in range(fill):
				m.use(tone, Mesher.LEAF)
				m.shade(tone, 0.25)
				var offset = across * m.rng.randf_range(-0.16, 0.16)
				offset.y = m.rng.randf_range(-0.11, 0.11)
				var lift = out * m.rng.randf_range(0.02, 0.07)
				var tilt = out + Vector3(0, m.rng.randf_range(0.1, 0.9), 0)
				m.leaf(stem[i] + offset + lift, tilt.normalized(), m.rng.randf_range(0.08, 0.14))


static func _fallen_slab(m, outline: PackedVector2Array, thickness: float):
	"""a floor slab given in its own (x, forward) plane, lying flat around the origin"""
	m.use(CONCRETE, Mesher.CONCRETE)
	m.push(Vector3.ZERO, Vector3(-PI / 2.0, 0.0, 0.0))
	m.prism(outline, -thickness / 2.0, thickness / 2.0)
	m.pop()
	# the reinforcement pulled out of the broken edge
	for i in range(outline.size()):
		var a = outline[i]
		var b = outline[(i + 1) % outline.size()]
		var p = a.lerp(b, m.rng.randf_range(0.25, 0.75))
		var out = Vector2(b.y - a.y, a.x - b.x).normalized()
		if Geometry2D.is_polygon_clockwise(outline):
			out = -out
		m.use(REBAR, Mesher.STEEL)
		var root = Vector3(p.x, 0.0, -p.y)
		var mid = root + Vector3(out.x, 0.02, -out.y) * 0.18
		var tip = mid + Vector3(out.x, -0.35, -out.y) * m.rng.randf_range(0.1, 0.28)
		m.tube([root, mid, tip], 0.015, 3)


static func corner_block(m):
	"""two storeys of a corner: back and west wall still up, the floor down between them"""
	# back wall, facing the camera
	m.push(Vector3(-1.62, 0.0, -1.3))
	var back = wall(
		m,
		[
			Vector2(0.0, 2.85),
			Vector2(0.9, 2.95),
			Vector2(1.45, 2.25),
			Vector2(2.0, 2.4),
			Vector2(2.5, 1.35),
			Vector2(3.15, 0.55)
		],
		[Rect2(0.42, 0.62, 0.56, 0.74), Rect2(0.42, 1.82, 0.56, 0.6), Rect2(1.62, 0.6, 0.56, 0.78)],
		0.24,
		PLASTER
	)
	_rebar_along(m, back, 0.3)
	brick_patch(m, Rect2(0.95, 0.15, 0.85, 1.55), 0.122, back)
	brick_patch(m, Rect2(2.2, 0.12, 0.7, 0.7), 0.122, back)
	# the edge of the upper floor, still keyed into the wall
	m.use(CONCRETE, Mesher.CONCRETE)
	m.box(Vector3(0.72, 1.58, 0.2), Vector3(1.4, 0.13, 0.24), Vector3(0, 0, -0.02), 0.02)
	for x in [1.5, 1.66, 1.82]:
		rebar(m, Vector3(x - 0.1, 1.55, 0.2), 0.36, Vector3(1.6, -1.2, 0.4))
	ivy(m, Vector3(0.16, 0.0, 0.14), Vector3(0, 0, 1), 2.6, 3)
	ivy(m, Vector3(2.45, 0.0, 0.14), Vector3(0, 0, 1), 1.2, 2)
	m.pop()
	# west wall, running towards the camera
	m.push(Vector3(-1.62, 0.0, -1.3), Vector3(0.0, -PI / 2.0, 0.0))
	var west = wall(
		m,
		[
			Vector2(0.0, 2.8),
			Vector2(0.75, 2.5),
			Vector2(1.3, 1.45),
			Vector2(1.9, 1.15),
			Vector2(2.7, 0.3)
		],
		[Rect2(0.4, 0.72, 0.52, 0.76), Rect2(0.4, 1.8, 0.52, 0.55)],
		0.24,
		PLASTER
	)
	_rebar_along(m, west, 0.26)
	brick_patch(m, Rect2(1.0, 0.1, 0.9, 0.9), -0.122, west)
	ivy(m, Vector3(1.75, 0.0, -0.14), Vector3(0, 0, -1), 1.3, 3)
	m.pop()
	# the corner pillar stands above both walls
	m.use(TRIM, Mesher.CONCRETE)
	m.box(Vector3(-1.62, 1.45, -1.3), Vector3(0.36, 2.95, 0.36), Vector3.ZERO, 0.03)
	for offset in [[-0.11, -0.11], [0.11, -0.11], [0.11, 0.11], [-0.11, 0.11]]:
		rebar(m, Vector3(-1.62 + offset[0], 2.95, -1.3 + offset[1]), 0.5, Vector3.ZERO)
	# a broken pillar out in front of the fallen end
	m.use(TRIM, Mesher.CONCRETE)
	m.chunk(Vector3(1.45, 0.45, -1.22), Vector3(0.34, 0.96, 0.34), 0.08)
	for offset in [[-0.09, -0.08], [0.09, 0.07], [0.08, -0.09]]:
		rebar(m, Vector3(1.45 + offset[0], 0.9, -1.22 + offset[1]), 0.55, Vector3(0.6, -0.2, 0.3))
	# the upper floor, one end still resting on the west wall's stump
	m.push(Vector3(-0.55, 0.72, -0.42), Vector3(deg_to_rad(21.0), 0.08, deg_to_rad(16.0)))
	_fallen_slab(
		m,
		PackedVector2Array(
			[
				Vector2(-0.95, -0.55),
				Vector2(0.45, -0.72),
				Vector2(0.95, -0.3),
				Vector2(0.62, 0.02),
				Vector2(0.9, 0.5),
				Vector2(-0.1, 0.58),
				Vector2(-0.4, 0.82),
				Vector2(-1.0, 0.7)
			]
		),
		0.15
	)
	m.pop()


static func corner_hut(m):
	"""what is left of a small house: a doorway, a window and half a side"""
	m.push(Vector3(-1.2, 0.0, -0.85))
	var back = wall(
		m,
		[
			Vector2(0.0, 1.9),
			Vector2(0.55, 2.3),
			Vector2(1.1, 2.0),
			Vector2(1.7, 1.55),
			Vector2(2.4, 1.1)
		],
		[Rect2(0.3, 0.6, 0.5, 0.66), Rect2(1.35, -0.1, 0.6, 1.3)],
		0.2,
		Color(0.55, 0.58, 0.52)
	)
	_rebar_along(m, back, 0.2)
	brick_patch(m, Rect2(0.0, 0.1, 0.6, 0.7), 0.102, back)
	brick_patch(m, Rect2(1.9, 0.2, 0.5, 0.8), 0.102, back)
	ivy(m, Vector3(1.1, 0.0, 0.12), Vector3(0, 0, 1), 1.9, 3)
	m.pop()
	m.push(Vector3(-1.2, 0.0, -0.85), Vector3(0.0, -PI / 2.0, 0.0))
	var west = wall(
		m,
		[Vector2(0.0, 1.85), Vector2(0.5, 1.5), Vector2(1.0, 0.75), Vector2(1.7, 0.35)],
		[Rect2(0.3, 0.6, 0.42, 0.6)],
		0.2,
		Color(0.55, 0.58, 0.52)
	)
	_rebar_along(m, west, 0.2)
	brick_patch(m, Rect2(0.7, 0.05, 0.8, 0.6), -0.102, west)
	m.pop()
	# roof beams that fell in
	m.use(TIMBER, Mesher.WOOD)
	m.box(Vector3(-0.35, 0.78, -0.15), Vector3(0.1, 0.11, 2.0), Vector3(deg_to_rad(40), 0.5, 0))
	m.box(Vector3(0.25, 0.42, 0.05), Vector3(0.1, 0.11, 1.8), Vector3(deg_to_rad(17), -0.35, 0))
	m.box(Vector3(0.0, 0.3, 0.35), Vector3(1.7, 0.09, 0.1), Vector3(0, 0.28, deg_to_rad(9)))
	# and the sheets that were on them
	sheet(m, Vector3(0.42, 0.56, -0.36), Vector2(0.95, 0.78), Vector3(deg_to_rad(28), -0.3, 0.1))
	sheet(m, Vector3(-0.5, 0.2, 0.55), Vector2(0.8, 0.6), Vector3(deg_to_rad(6), 0.7, -0.08))


static func sheet(m, center: Vector3, size: Vector2, euler: Vector3):
	"""a sheet of rusted corrugated iron"""
	m.use(Color(0.47, 0.34, 0.24), Mesher.STEEL)
	m.push(center, euler)
	var ribs = int(size.x / 0.07)
	var bend = m.rng.randf_range(-0.12, 0.12)
	for i in range(ribs):
		var x0 = -size.x / 2.0 + size.x * i / ribs
		var x1 = -size.x / 2.0 + size.x * (i + 1) / ribs
		var y0 = 0.022 if i % 2 == 0 else -0.022
		var y1 = -y0
		var near = size.y / 2.0 - absf(m.rng.randf_range(0.0, 0.07))
		var far = -size.y / 2.0 + (0.14 if i == ribs - 1 else 0.0)
		var lift = bend * float(i) / ribs
		m.two_sided(
			Vector3(x0, y0 + lift, near),
			Vector3(x1, y1 + lift, near),
			Vector3(x1, y1, far),
			Vector3(x0, y0, far)
		)
	m.pop()


static func free_wall(m):
	"""a stretch of garden wall with one window, the rest of it in the grass"""
	m.push(Vector3(-1.25, 0.0, 0.0))
	var top = wall(
		m,
		[
			Vector2(0.0, 0.55),
			Vector2(0.45, 1.25),
			Vector2(1.15, 1.75),
			Vector2(1.55, 1.6),
			Vector2(1.9, 0.9),
			Vector2(2.5, 0.45)
		],
		[Rect2(0.72, 0.55, 0.52, 0.66)],
		0.22,
		CONCRETE
	)
	_rebar_along(m, top, 0.22)
	brick_patch(m, Rect2(1.3, 0.1, 0.75, 0.9), 0.112, top)
	ivy(m, Vector3(0.34, 0.0, 0.13), Vector3(0, 0, 1), 1.0, 3)
	m.pop()
	# the piece that fell out of it
	m.push(Vector3(0.75, 0.16, 0.52), Vector3(deg_to_rad(8.0), -0.4, deg_to_rad(-6.0)))
	_fallen_slab(
		m,
		PackedVector2Array(
			[
				Vector2(-0.55, -0.35),
				Vector2(0.4, -0.42),
				Vector2(0.55, 0.12),
				Vector2(0.1, 0.4),
				Vector2(-0.5, 0.25)
			]
		),
		0.2
	)
	m.pop()


static func brick_wall(m):
	"""the last courses of a brick outbuilding, in an L"""
	m.push(Vector3(-1.0, 0.0, -0.45))
	var long_side = wall(
		m,
		[Vector2(0.0, 1.35), Vector2(0.6, 1.05), Vector2(1.1, 0.55), Vector2(2.0, 0.3)],
		[],
		0.22,
		PLASTER
	)
	brick_patch(m, Rect2(0.0, 0.0, 2.0, 1.3), 0.112, long_side)
	_rebar_along(m, long_side, 0.12)
	m.pop()
	m.push(Vector3(-1.0, 0.0, -0.45), Vector3(0.0, -PI / 2.0, 0.0))
	var short_side = wall(
		m, [Vector2(0.0, 1.3), Vector2(0.55, 0.85), Vector2(1.2, 0.3)], [], 0.22, PLASTER
	)
	brick_patch(m, Rect2(0.0, 0.0, 1.2, 1.25), -0.112, short_side)
	m.pop()


static func _strut(m, a: Vector3, b: Vector3, radius: float):
	m.tube([a, b], radius, 3, false)


static func _lattice(m, from: Vector3, to: Vector3, half_from: float, half_to: float, bays: int):
	"""one length of tower: four legs, a frame at every joint and crossed bracing"""
	var along = (to - from).normalized()
	var side = along.cross(Vector3.UP).normalized()
	var up = side.cross(along).normalized()
	var frames = []
	for i in range(bays + 1):
		var t = float(i) / bays
		var center = from.lerp(to, t)
		var half = lerpf(half_from, half_to, t)
		frames.append(
			[
				center - side * half - up * half,
				center + side * half - up * half,
				center + side * half + up * half,
				center - side * half + up * half
			]
		)
	for i in range(bays + 1):
		for j in range(4):
			_strut(m, frames[i][j], frames[i][(j + 1) % 4], 0.022)
	for i in range(bays):
		for j in range(4):
			var k = (j + 1) % 4
			m.tube([frames[i][j], frames[i + 1][j]], 0.042, 4, false)
			_strut(m, frames[i][j], frames[i + 1][k], 0.019)
			if m.rng.randf() < 0.75:
				_strut(m, frames[i][k], frames[i + 1][j], 0.019)


static func _insulator(m, top: Vector3, towards: Vector3):
	var along = (towards - top).normalized()
	m.use(REBAR, Mesher.STEEL)
	m.tube([top, top + along * 0.46], 0.012, 3)
	m.use(PORCELAIN, Mesher.CONCRETE)
	for i in range(4):
		var at = top + along * (0.14 + i * 0.085)
		m.tube([at - along * 0.02, at + along * 0.02], 0.052, 7)


static func pylon(m):
	"""a lattice pylon on its side, its head held up off the ground by its own cross arms"""
	m.floor_y = 0.015
	var foot = Vector3(-2.25, 0.5, 0.05)
	var knee = Vector3(0.1, 0.82, -0.05)
	var head = Vector3(2.35, 0.3, 0.12)
	m.use(GALVANISED, Mesher.STEEL)
	_lattice(m, foot, knee, 0.52, 0.34, 4)
	m.use(GALVANISED, Mesher.STEEL)
	_lattice(m, knee + Vector3(0.07, -0.03, 0.02), head, 0.33, 0.17, 5)
	# cross arms: the near one dug into the ground, the far one in the air
	for station in [[0.62, 0.72, 1.15], [1.78, 0.45, 0.85]]:
		var root = Vector3(station[0], station[1], 0.02)
		var reach = station[2]
		for side in [-1.0, 1.0]:
			var tip = root + Vector3(0.05, side * reach * 0.5 - 0.1, side * reach)
			tip.y = maxf(tip.y, 0.06)
			m.use(GALVANISED, Mesher.STEEL)
			for offset in [Vector3(-0.24, 0.16, side * 0.2), Vector3(0.24, 0.16, side * 0.2)]:
				m.tube([root + offset, tip], 0.03, 4, false)
				m.tube([root + offset * Vector3(1, -1, 1), tip], 0.026, 3, false)
			for t in [0.33, 0.66]:
				var a = (root + Vector3(-0.24, 0.16, side * 0.2)).lerp(tip, t)
				var b = (root + Vector3(0.24, 0.16, side * 0.2)).lerp(tip, t)
				_strut(m, a, b, 0.018)
			var hang = tip + Vector3(0.1, -0.5, side * 0.12)
			if side > 0.0:
				hang = tip + Vector3(0.4, -0.02, 0.16)
			_insulator(m, tip, hang)
			# the line it carried, snapped and coiled on the ground
			m.use(Color(0.13, 0.12, 0.11), Mesher.STEEL)
			var start = tip + (hang - tip).normalized() * 0.46
			var cable = [start, start.lerp(Vector3(start.x - 0.4, 0.02, start.z + side * 0.2), 0.7)]
			var at = Vector3(start.x - 0.55, 0.025, start.z + side * 0.25)
			var heading = m.rng.randf() * TAU
			for _i in range(6):
				cable.append(at)
				heading += m.rng.randf_range(-0.9, 0.9)
				at += Vector3(cos(heading), 0.0, sin(heading)) * 0.3
				at.x = clampf(at.x, -2.0, 2.3)
				at.z = clampf(at.z, -1.5, 1.6)
			m.tube(cable, 0.014, 3, false)
	# the footing it tore off, tipped over, with the leg stubs bent out of it
	m.floor_y = -100.0
	m.use(CONCRETE, Mesher.CONCRETE)
	m.chunk(Vector3(-2.7, 0.18, 0.55), Vector3(0.66, 0.5, 0.66), 0.08, Vector3(0.1, 0.4, -0.45))
	m.chunk(Vector3(-2.65, 0.1, -0.6), Vector3(0.55, 0.3, 0.55), 0.08, Vector3(0.0, -0.2, 0.1))
	m.use(GALVANISED, Mesher.STEEL)
	m.tube([Vector3(-2.66, 0.35, 0.55), Vector3(-2.45, 0.66, 0.5)], 0.045, 4)
	m.tube([Vector3(-2.62, 0.2, -0.6), Vector3(-2.55, 0.52, -0.62)], 0.045, 4)
