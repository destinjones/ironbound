extends RefCounted

# Vehicles the pulse killed where they stood: an army truck and an eight-wheeled armoured
# carrier, built part by part. +X is the front; the camera sees the +Z side when a hulk is not
# turned. They are sized against the battle tank (2.95 m long, 1.14 wide, 1.26 high).

const Mesher = preload("res://source/match/environment/ruins/RuinMesh.gd")

const CHASSIS = Color(0.28, 0.23, 0.19)
const RUBBER = Color(0.17, 0.17, 0.16)
const RIM = Color(0.52, 0.38, 0.27)
const DARK = Color(0.09, 0.08, 0.075)
const GLASS_FRAME = Color(0.24, 0.20, 0.16)
const PLANK = Color(0.52, 0.43, 0.30)
const CANVAS = Color(0.64, 0.57, 0.39)


static func wheel(m, center: Vector3, radius: float, width: float, flat = false, turned = 0.0):
	"""axle along z; a flat one has sagged onto its rim"""
	var floor_before = m.floor_y
	if flat:
		m.floor_y = maxf(floor_before, 0.03)
		center.y = radius * 0.78
	m.push(center, Vector3(PI / 2.0, turned, 0.0))
	var half = width / 2.0
	m.use(RUBBER, Mesher.RUBBER)
	(
		m
		. lathe(
			[
				Vector2(radius * 0.56, -half * 0.8),
				Vector2(radius * 0.82, -half),
				Vector2(radius * 0.96, -half * 0.8),
				Vector2(radius * 0.97, half * 0.8),
				Vector2(radius * 0.82, half),
				Vector2(radius * 0.56, half * 0.8),
			],
			14
		)
	)
	for i in range(14):
		if m.rng.randf() < 0.12:
			continue
		var angle = TAU * i / 14.0
		m.box(
			Vector3(cos(angle), 0.0, sin(angle)) * radius * 0.975,
			Vector3(radius * 0.11, width * 0.86, radius * 0.2),
			Vector3(0.0, -angle, 0.0),
			0.0
		)
	m.use(RIM, Mesher.STEEL)
	for side in [-1.0, 1.0]:
		var profile = [
			Vector2(radius * 0.58, half * 0.78),
			Vector2(radius * 0.48, half * 0.3),
			Vector2(radius * 0.2, half * 0.34),
			Vector2(radius * 0.17, half * 0.82),
			Vector2(0.0, half * 0.82),
		]
		if side < 0.0:
			profile.reverse()
			profile = profile.map(func(point): return Vector2(point.x, -point.y))
		m.lathe(profile, 10)
		m.use(DARK, Mesher.STEEL)
		for i in range(5):
			var angle = TAU * i / 5.0 + 0.3
			m.box(
				Vector3(cos(angle) * radius * 0.34, side * half * 0.34, sin(angle) * radius * 0.34),
				Vector3(radius * 0.12, 0.03, radius * 0.12),
				Vector3.ZERO,
				0.0
			)
		m.use(RIM, Mesher.STEEL)
	m.pop()
	m.floor_y = floor_before


static func _pane_wall(m, origin: Vector3, along: Vector3, size: Vector2, holes: Array):
	"""a sheet-metal wall with window holes: `along` is its horizontal direction from its lower
	left corner `origin`; holes are Rect2 in (along, up), left to right"""
	var thickness = 0.045
	var yaw = atan2(-along.z, along.x)
	var strips = []
	var at = 0.0
	for hole in holes:
		strips.append(Rect2(at, 0.0, hole.position.x - at, size.y))
		strips.append(Rect2(hole.position.x, 0.0, hole.size.x, hole.position.y))
		strips.append(Rect2(hole.position.x, hole.end.y, hole.size.x, size.y - hole.end.y))
		at = hole.end.x
	strips.append(Rect2(at, 0.0, size.x - at, size.y))
	for strip in strips:
		if strip.size.x <= 0.005 or strip.size.y <= 0.005:
			continue
		var center = strip.get_center()
		m.box(
			origin + along * center.x + Vector3.UP * center.y,
			Vector3(strip.size.x, strip.size.y, thickness),
			Vector3(0.0, yaw, 0.0),
			0.012
		)


static func _window_bars(m, origin: Vector3, along: Vector3, holes: Array):
	for hole in holes:
		var corners = [
			origin + along * hole.position.x + Vector3.UP * hole.position.y,
			origin + along * hole.end.x + Vector3.UP * hole.position.y,
			origin + along * hole.end.x + Vector3.UP * hole.end.y,
			origin + along * hole.position.x + Vector3.UP * hole.end.y,
		]
		corners.append(corners[0])
		m.tube(corners, 0.018, 4, false)


static func _dented_plate(m, from: Vector3, size: Vector2, depth: float, dent: Vector2):
	"""a roof or bonnet lid caved in around `dent` (in 0..1 of the plate)"""
	var steps = 6
	var points = []
	for j in range(steps + 1):
		for i in range(steps + 1):
			var u = float(i) / steps
			var w = float(j) / steps
			var sink = depth * maxf(0.0, 1.0 - Vector2(u, w).distance_to(dent) * 2.1)
			var crown = 0.045 * sin(PI * u) * sin(PI * w)
			var jitter = m.rng.randf_range(-0.008, 0.008)
			points.append(from + Vector3(size.x * u, crown - sink + jitter, size.y * w))
	for j in range(steps):
		for i in range(steps):
			var a = j * (steps + 1) + i
			m.quad(points[a], points[a + steps + 1], points[a + steps + 2], points[a + 1])
	var edge = []
	for i in range(steps + 1):
		edge.append(points[i])
	for j in range(1, steps + 1):
		edge.append(points[j * (steps + 1) + steps])
	for i in range(steps - 1, -1, -1):
		edge.append(points[steps * (steps + 1) + i])
	for j in range(steps - 1, -1, -1):
		edge.append(points[j * (steps + 1)])
	m.tube(edge, 0.028, 4, false)


static func truck(m, paint: Color, canvas_left: bool):
	m.push(Vector3(0.0, -0.05, 0.0), Vector3(deg_to_rad(4.5), 0.0, deg_to_rad(-1.5)))
	_chassis(m)
	_cab(m, paint)
	_nose(m, paint)
	_bed(m, paint, canvas_left)
	m.pop()
	# the wheel that came off, lying by the empty hub
	m.floor_y = 0.0
	m.push(Vector3(1.35, 0.1, 1.02), Vector3(PI / 2.0 - 0.12, 0.4, 0.0))
	wheel(m, Vector3.ZERO, 0.31, 0.2)
	m.pop()
	wheel(m, Vector3(-0.62, 0.31, 0.55), 0.32, 0.22, true)
	wheel(m, Vector3(-1.27, 0.31, 0.55), 0.32, 0.22)
	wheel(m, Vector3(-0.62, 0.31, -0.55), 0.32, 0.22)
	wheel(m, Vector3(-1.27, 0.31, -0.55), 0.32, 0.22, true)
	wheel(m, Vector3(1.12, 0.31, -0.55), 0.32, 0.22, true, 0.22)
	m.floor_y = -100.0


static func _chassis(m):
	m.use(CHASSIS, Mesher.STEEL)
	for z in [-0.28, 0.28]:
		m.box(Vector3(-0.1, 0.42, z), Vector3(3.0, 0.11, 0.08))
	for x in [-1.5, -0.95, -0.25, 0.45, 1.3]:
		m.box(Vector3(x, 0.42, 0.0), Vector3(0.08, 0.07, 0.52))
	for x in [1.12, -0.62, -1.27]:
		m.tube([Vector3(x, 0.3, -0.55), Vector3(x, 0.3, 0.55)], 0.05, 6)
		m.box(Vector3(x, 0.3, 0.0), Vector3(0.2, 0.18, 0.2), Vector3.ZERO, 0.06)
		for z in [-0.34, 0.34]:
			var spring = [Vector3(x - 0.3, 0.4, z), Vector3(x, 0.33, z), Vector3(x + 0.3, 0.4, z)]
			m.tube(spring, 0.022, 4)
	# the bare drum where the front wheel was
	m.use(RIM, Mesher.STEEL)
	m.tube([Vector3(1.12, 0.3, 0.45), Vector3(1.12, 0.3, 0.58)], 0.15, 10)
	m.use(CHASSIS, Mesher.STEEL)
	m.tube(
		[
			Vector3(0.6, 0.38, -0.2),
			Vector3(-0.2, 0.34, -0.18),
			Vector3(-1.2, 0.3, -0.2),
			Vector3(-1.75, 0.16, -0.24)
		],
		0.035,
		6
	)
	# fuel tank and its straps
	m.tube([Vector3(-0.32, 0.46, 0.5), Vector3(0.2, 0.46, 0.5)], 0.15, 10)
	m.use(DARK, Mesher.STEEL)
	for x in [-0.22, 0.1]:
		m.tube([Vector3(x - 0.02, 0.46, 0.5), Vector3(x + 0.02, 0.46, 0.5)], 0.162, 10)


static func _cab(m, paint: Color):
	m.use(paint, Mesher.PAINT)
	m.box(Vector3(0.66, 0.55, 0.0), Vector3(0.78, 0.08, 1.18))
	# back wall
	var back = Vector3(0.28, 0.55, 0.6)
	var back_holes = [Rect2(0.34, 0.5, 0.52, 0.26)]
	_pane_wall(m, back, Vector3.FORWARD, Vector2(1.2, 0.92), back_holes)
	# windscreen, two panes, leaning back a little
	var front = Vector3(1.05, 0.55, 0.6)
	var front_holes = [Rect2(0.08, 0.48, 0.48, 0.34), Rect2(0.64, 0.48, 0.48, 0.34)]
	m.push(Vector3.ZERO)
	_pane_wall(m, front, Vector3.FORWARD, Vector2(1.2, 0.92), front_holes)
	# the far side keeps its door, the near one hangs open
	var side_holes = [Rect2(0.13, 0.48, 0.5, 0.33)]
	_pane_wall(m, Vector3(0.28, 0.55, -0.6), Vector3.RIGHT, Vector2(0.77, 0.92), side_holes)
	m.box(Vector3(0.3, 1.01, 0.6), Vector3(0.07, 0.92, 0.05))
	m.box(Vector3(1.03, 1.01, 0.6), Vector3(0.07, 0.92, 0.05))
	m.box(Vector3(0.66, 1.44, 0.6), Vector3(0.78, 0.07, 0.05))
	m.shade(paint, 0.12)
	m.push(Vector3(1.04, 0.55, 0.63), Vector3(0.0, deg_to_rad(-52.0), deg_to_rad(-3.0)))
	_pane_wall(m, Vector3(-0.72, 0.0, 0.0), Vector3.RIGHT, Vector2(0.72, 0.86), side_holes)
	m.use(DARK, Mesher.STEEL)
	m.box(Vector3(-0.6, 0.38, 0.04), Vector3(0.12, 0.035, 0.03))
	m.pop()
	m.use(paint, Mesher.PAINT)
	_dented_plate(m, Vector3(0.24, 1.47, -0.63), Vector2(0.86, 1.26), 0.16, Vector2(0.62, 0.68))
	m.use(GLASS_FRAME, Mesher.STEEL)
	_window_bars(m, front + Vector3(0.026, 0.0, 0.0), Vector3.FORWARD, front_holes)
	_window_bars(m, Vector3(0.28, 0.55, -0.63), Vector3.RIGHT, side_holes)
	m.pop()
	# inside: what is left of the seats and the wheel
	m.use(DARK, Mesher.RUBBER)
	m.box(Vector3(0.45, 0.72, 0.0), Vector3(0.28, 0.16, 1.02), Vector3.ZERO, 0.05)
	m.box(Vector3(0.34, 0.95, 0.0), Vector3(0.09, 0.42, 1.02), Vector3(0, 0, 0.12), 0.04)
	m.box(Vector3(0.94, 0.95, 0.0), Vector3(0.14, 0.22, 1.1), Vector3.ZERO, 0.04)
	m.use(CHASSIS, Mesher.STEEL)
	var ring = []
	for i in range(13):
		var angle = TAU * i / 12.0
		ring.append(
			Vector3(0.78 + cos(angle) * 0.07, 1.04 + cos(angle) * 0.1, 0.25 + sin(angle) * 0.14)
		)
	m.tube(ring, 0.016, 4, false)
	m.tube([Vector3(0.78, 1.04, 0.25), Vector3(0.94, 0.9, 0.25)], 0.02, 4)
	# exhaust stack behind the cab
	m.tube(
		[Vector3(0.2, 0.4, -0.52), Vector3(0.18, 0.7, -0.66), Vector3(0.18, 1.68, -0.66)], 0.055, 7
	)
	m.use(DARK, Mesher.STEEL)
	m.tube([Vector3(0.18, 1.66, -0.66), Vector3(0.18, 1.78, -0.66)], 0.075, 7)


static func _nose(m, paint: Color):
	m.use(paint, Mesher.PAINT)
	var rings = []
	for section in [[1.08, 0.46, 1.04], [1.3, 0.42, 1.0], [1.58, 0.37, 0.94]]:
		var x = section[0]
		var w = section[1]
		var top = section[2]
		rings.append(
			[
				Vector3(x, 0.55, -w),
				Vector3(x, top - 0.14, -w),
				Vector3(x, top, -w + 0.14),
				Vector3(x, top, w - 0.14),
				Vector3(x, top - 0.14, w),
				Vector3(x, 0.55, w)
			]
		)
	m.loft(rings)
	m.shade(paint, 0.15)
	# the engine lid stands open on its hinge, the block bare under it
	m.push(Vector3(1.12, 1.06, -0.06), Vector3(0.0, 0.0, deg_to_rad(38.0)))
	m.box(Vector3(0.2, 0.0, -0.14), Vector3(0.44, 0.035, 0.42), Vector3.ZERO, 0.012)
	m.pop()
	m.use(DARK, Mesher.STEEL)
	m.box(Vector3(1.34, 1.0, -0.2), Vector3(0.36, 0.05, 0.34), Vector3.ZERO, 0.012)
	m.use(CHASSIS, Mesher.STEEL)
	for x in [1.24, 1.34, 1.44]:
		m.tube([Vector3(x, 0.98, -0.3), Vector3(x, 1.09, -0.24)], 0.038, 7)
	m.tube([Vector3(1.2, 1.05, -0.1), Vector3(1.46, 1.05, -0.12)], 0.03, 6)
	# grille
	m.use(DARK, Mesher.STEEL)
	m.box(Vector3(1.59, 0.74, 0.0), Vector3(0.02, 0.34, 0.5))
	m.use(GLASS_FRAME, Mesher.STEEL)
	for i in range(7):
		if i == 4:
			continue
		m.box(Vector3(1.61, 0.74, -0.24 + i * 0.08), Vector3(0.035, 0.36, 0.028))
	m.box(Vector3(1.61, 0.93, 0.0), Vector3(0.05, 0.04, 0.56))
	m.box(Vector3(1.72, 0.5, 0.02), Vector3(0.1, 0.15, 1.24), Vector3(0.06, 0.0, 0.0), 0.03)
	for z in [-0.5, 0.5]:
		m.tube([Vector3(1.56, 0.6, z * 0.66), Vector3(1.72, 0.52, z * 0.66)], 0.028, 5)
		m.tube([Vector3(1.4, 0.82, z), Vector3(1.55, 0.82, z)], 0.085, 8)
		# bumper over-riders
		m.box(Vector3(1.79, 0.56, z * 0.9), Vector3(0.05, 0.22, 0.07))
	# mudguards over the front wheels
	m.use(paint, Mesher.PAINT)
	for z in [-0.57, 0.57]:
		var steps = 7
		for i in range(steps):
			var a = lerpf(0.05, PI - 0.05, float(i) / steps)
			var b = lerpf(0.05, PI - 0.05, float(i + 1) / steps)
			var p = Vector3(1.12 + cos(a) * 0.42, 0.34 + sin(a) * 0.42, z)
			var q = Vector3(1.12 + cos(b) * 0.42, 0.34 + sin(b) * 0.42, z)
			var middle = (p + q) / 2.0
			var tilt = atan2(q.y - p.y, q.x - p.x)
			m.box(middle, Vector3(p.distance_to(q) + 0.02, 0.035, 0.27), Vector3(0, 0, tilt), 0.01)
	m.box(Vector3(0.6, 0.4, -0.64), Vector3(0.5, 0.045, 0.2))
	m.box(Vector3(0.6, 0.4, 0.66), Vector3(0.5, 0.045, 0.2), Vector3(0.0, 0.0, -0.2))


static func _bed(m, paint: Color, canvas_left: bool):
	m.use(PLANK, Mesher.WOOD)
	for i in range(8):
		if i == 5:
			continue
		m.shade(PLANK, 0.22)
		var z = -0.56 + i * 0.16
		var length = 1.82 if i != 6 else 1.2
		m.box(
			Vector3(-0.72 - (1.82 - length) / 2.0, 0.66, z),
			Vector3(length, 0.05, 0.145),
			Vector3(m.rng.randf_range(-0.02, 0.02), m.rng.randf_range(-0.012, 0.012), 0.0),
			0.01
		)
	m.use(paint, Mesher.PAINT)
	for z in [-0.62, 0.62]:
		m.box(Vector3(-0.72, 0.64, z), Vector3(1.88, 0.11, 0.05))
		for x in [-1.62, -1.18, -0.72, -0.27, 0.17]:
			m.box(Vector3(x, 0.88, z), Vector3(0.06, 0.44, 0.06))
	# the far side still has its boards; the near side has lost or dropped some
	for level in [0.79, 0.93, 1.05]:
		m.shade(paint, 0.2)
		m.box(Vector3(-0.72, level, -0.62), Vector3(1.86, 0.11, 0.035), Vector3.ZERO, 0.01)
	m.shade(paint, 0.2)
	m.box(Vector3(-0.72, 0.79, 0.62), Vector3(1.86, 0.11, 0.035), Vector3.ZERO, 0.01)
	m.box(Vector3(-1.16, 0.93, 0.63), Vector3(0.93, 0.11, 0.035), Vector3(0, 0, -0.02), 0.01)
	m.shade(paint, 0.2)
	m.box(Vector3(-0.3, 0.78, 0.7), Vector3(0.95, 0.11, 0.035), Vector3(0.25, 0, -0.42), 0.01)
	# headboard and the tailgate hanging from one side
	m.shade(paint, 0.15)
	m.box(Vector3(0.18, 0.93, 0.0), Vector3(0.05, 0.46, 1.24))
	m.box(Vector3(-1.72, 0.5, 0.06), Vector3(0.045, 0.42, 1.18), Vector3(0.09, 0.0, -0.34))
	# hoops that carried the canvas
	m.use(CHASSIS, Mesher.STEEL)
	var hoops = [-1.6, -1.15, -0.62, -0.12]
	for i in range(hoops.size()):
		var x = hoops[i]
		var lean = [0.0, -0.05, 0.16, 0.02][i]
		var drop = [0.0, 0.03, 0.2, 0.0][i]
		var path = [
			Vector3(x, 0.66, -0.62),
			Vector3(x + lean * 0.4, 1.34 - drop * 0.3, -0.62),
			Vector3(x + lean, 1.62 - drop, -0.46),
			Vector3(x + lean, 1.68 - drop, 0.0),
			Vector3(x + lean, 1.62 - drop, 0.46),
			Vector3(x + lean * 0.4, 1.34 - drop * 0.3, 0.62),
			Vector3(x, 0.66, 0.62)
		]
		if i == 2:
			path = path.slice(0, 4)
		m.tube(path, 0.024, 5)
	if canvas_left:
		_torn_canvas(m, Vector3(-1.66, 0.0, 0.0), 1.16)
	else:
		_cargo(m)


static func _torn_canvas(m, from: Vector3, length: float):
	"""the rotted cover, still draped over the back hoops and hanging in rags"""
	var profile = [
		Vector2(-0.67, 1.02),
		Vector2(-0.66, 1.36),
		Vector2(-0.5, 1.66),
		Vector2(-0.2, 1.73),
		Vector2(0.2, 1.71),
		Vector2(0.5, 1.64),
		Vector2(0.66, 1.34),
		Vector2(0.68, 1.02)
	]
	var steps = 7
	var grid = []
	for i in range(steps + 1):
		var column = []
		for j in range(profile.size()):
			var sag = 0.07 if i % 3 != 0 and j > 1 and j < profile.size() - 2 else 0.0
			var ragged = m.rng.randf_range(-0.05, 0.05)
			column.append(
				(
					from
					+ Vector3(
						length * i / steps + ragged * 0.6,
						profile[j].y - sag - absf(ragged) * 0.5,
						profile[j].x * (1.0 + ragged * 0.4)
					)
				)
			)
		grid.append(column)
	for i in range(steps):
		for j in range(profile.size() - 1):
			# holes, more of them towards the front and the near side
			var torn = 0.04 + 0.4 * float(i) / steps + (0.18 if j > 3 else 0.0)
			if m.rng.randf() < torn:
				continue
			m.use(CANVAS, Mesher.LEAF)
			m.shade(CANVAS, 0.14)
			m.two_sided(grid[i][j], grid[i][j + 1], grid[i + 1][j + 1], grid[i + 1][j])
			if j == 0 or j == profile.size() - 2:
				var hem = grid[i][0] if j == 0 else grid[i][j + 1]
				m.blade(hem, hem + Vector3(m.rng.randf_range(-0.1, 0.1), -0.3, 0.02), 0.13, -0.2)


static func _cargo(m):
	"""crates, drums and a spare left in the bed"""
	m.use(PLANK, Mesher.WOOD)
	m.box(Vector3(-0.2, 0.9, -0.28), Vector3(0.46, 0.4, 0.46), Vector3(0, 0.2, 0), 0.02)
	m.box(Vector3(-0.66, 0.86, -0.2), Vector3(0.34, 0.32, 0.5), Vector3(0, -0.35, 0.0), 0.02)
	m.use(CHASSIS, Mesher.WOOD)
	for offset in [-0.14, 0.14]:
		m.box(Vector3(-0.2 + offset, 0.9, -0.05), Vector3(0.05, 0.42, 0.02), Vector3(0, 0.2, 0))
	for spot in [[Vector3(-1.3, 0.7, -0.24), 0.0], [Vector3(-1.06, 0.84, 0.28), PI / 2.0]]:
		m.use(Color(0.42, 0.21, 0.10), Mesher.STEEL)
		m.push(spot[0], Vector3(spot[1], 0.4, 0.0))
		m.lathe(
			[
				Vector2(0.0, 0.0),
				Vector2(0.18, 0.0),
				Vector2(0.18, 0.16),
				Vector2(0.2, 0.18),
				Vector2(0.18, 0.2),
				Vector2(0.18, 0.36),
				Vector2(0.2, 0.38),
				Vector2(0.18, 0.4),
				Vector2(0.18, 0.5),
				Vector2(0.0, 0.5)
			],
			12
		)
		m.pop()


static func _hull_ring(x, low, middle, top, w_low, w_middle, w_top) -> Array:
	return [
		Vector3(x, low, -w_low),
		Vector3(x, middle, -w_middle),
		Vector3(x, top, -w_top),
		Vector3(x, top, w_top),
		Vector3(x, middle, w_middle),
		Vector3(x, low, w_low)
	]


static func carrier(m, paint: Color):
	m.push(Vector3(0.0, -0.03, 0.0), Vector3(deg_to_rad(3.0), 0.0, deg_to_rad(2.0)))
	m.use(paint, Mesher.PAINT)
	(
		m
		. loft(
			[
				_hull_ring(-1.68, 0.56, 0.76, 1.02, 0.40, 0.58, 0.42),
				_hull_ring(-1.45, 0.34, 0.72, 1.14, 0.42, 0.66, 0.50),
				_hull_ring(0.72, 0.34, 0.72, 1.14, 0.42, 0.66, 0.50),
				_hull_ring(1.3, 0.38, 0.70, 0.98, 0.40, 0.62, 0.45),
				_hull_ring(1.76, 0.60, 0.68, 0.74, 0.28, 0.42, 0.32),
			]
		)
	)
	# lips over the wheels, ribs and stowage along the sides
	for side in [-1.0, 1.0]:
		m.shade(paint, 0.12)
		m.box(Vector3(-0.1, 0.72, side * 0.68), Vector3(2.9, 0.055, 0.13), Vector3.ZERO, 0.016)
		m.shade(paint, 0.16)
		m.box(Vector3(-0.72, 0.87, side * 0.63), Vector3(0.62, 0.2, 0.13), Vector3.ZERO, 0.035)
		m.box(Vector3(0.06, 0.87, side * 0.62), Vector3(0.36, 0.2, 0.11), Vector3.ZERO, 0.035)
		m.use(DARK, Mesher.STEEL)
		for x in [-1.22, -0.26, 0.42]:
			m.tube([Vector3(x, 0.92, side * 0.57), Vector3(x, 0.92, side * 0.66)], 0.045, 8)
		for x in [0.86, 1.08]:
			m.box(
				Vector3(x, 1.0, side * 0.49),
				Vector3(0.12, 0.05, 0.06),
				Vector3(side * 0.6, 0, -0.3)
			)
		m.use(paint, Mesher.PAINT)
	# roof hatches, one blown open
	m.shade(paint, 0.14)
	m.box(Vector3(-1.05, 1.155, 0.19), Vector3(0.42, 0.04, 0.34), Vector3.ZERO, 0.016)
	m.box(Vector3(-1.05, 1.155, -0.2), Vector3(0.42, 0.04, 0.34), Vector3.ZERO, 0.016)
	m.box(Vector3(-0.62, 1.34, -0.34), Vector3(0.05, 0.44, 0.36), Vector3(0, 0.25, -0.5), 0.016)
	m.box(Vector3(0.92, 1.085, 0.2), Vector3(0.34, 0.04, 0.3), Vector3(0, 0, -0.27), 0.016)
	m.use(DARK, Mesher.STEEL)
	m.box(Vector3(-0.42, 1.146, -0.2), Vector3(0.36, 0.012, 0.3))
	# windscreen slits on the glacis, each under an open shutter
	for z in [-0.2, 0.2]:
		m.box(Vector3(1.29, 0.995, z), Vector3(0.08, 0.05, 0.3), Vector3(0, 0, -0.5))
		m.shade(paint, 0.1)
		m.box(Vector3(1.24, 1.075, z), Vector3(0.14, 0.022, 0.3), Vector3(0, 0, 0.45))
		m.use(DARK, Mesher.STEEL)
	# engine deck slats and the exhausts
	for i in range(6):
		m.box(
			Vector3(-1.52 + i * 0.03 - 0.02 * i, 1.09 - i * 0.012, 0.0), Vector3(0.018, 0.04, 0.6)
		)
	for z in [-0.48, 0.48]:
		m.use(CHASSIS, Mesher.STEEL)
		m.tube([Vector3(-1.5, 0.98, z), Vector3(-1.78, 0.95, z), Vector3(-1.86, 0.78, z)], 0.07, 8)
		# headlights in their guards
		m.tube([Vector3(1.66, 0.82, z * 0.62), Vector3(1.77, 0.8, z * 0.62)], 0.06, 8)
		m.tube(
			[
				Vector3(1.66, 0.75, z * 0.45),
				Vector3(1.82, 0.83, z * 0.45),
				Vector3(1.82, 0.9, z * 0.8),
				Vector3(1.64, 0.82, z * 0.82)
			],
			0.016,
			4
		)
	_turret(m, paint)
	_breach(m, paint)
	# tow cable slung along the near side, and a whip aerial bent over
	m.use(CHASSIS, Mesher.STEEL)
	var cable = []
	for i in range(11):
		var t = i / 10.0
		cable.append(Vector3(-1.5 + t * 2.6, 1.12 - sin(t * PI) * 0.34, 0.6 + sin(t * PI) * 0.12))
	m.tube(cable, 0.018, 4)
	m.tube(
		[
			Vector3(-1.4, 1.12, -0.42),
			Vector3(-1.48, 1.72, -0.44),
			Vector3(-1.72, 2.0, -0.46),
			Vector3(-2.02, 1.96, -0.47)
		],
		0.012,
		4
	)
	m.pop()
	m.floor_y = 0.0
	var spots = [-1.24, -0.6, 0.34, 0.98]
	for i in range(4):
		for side in [-1.0, 1.0]:
			if side > 0.0 and i == 1:
				continue
			var flat = (i + int(side)) % 3 == 0 or i == 3
			wheel(m, Vector3(spots[i], 0.3, side * 0.66), 0.3, 0.2, flat)
	m.push(Vector3(-0.42, 0.11, 1.08), Vector3(PI / 2.0 + 0.1, -0.5, 0.0))
	wheel(m, Vector3.ZERO, 0.3, 0.2)
	m.pop()
	m.use(CHASSIS, Mesher.STEEL)
	for x in spots:
		m.tube([Vector3(x, 0.3, -0.62), Vector3(x, 0.3, 0.6)], 0.045, 6)
	m.floor_y = -100.0


static func _turret(m, paint: Color):
	# knocked round and half off its ring
	m.push(Vector3(0.14, 1.13, 0.03), Vector3(deg_to_rad(-6.0), deg_to_rad(-22.0), 0.0))
	m.use(CHASSIS, Mesher.STEEL)
	m.lathe([Vector2(0.4, 0.0), Vector2(0.4, 0.04), Vector2(0.0, 0.04)], 14)
	m.shade(paint, 0.1)
	m.lathe([Vector2(0.37, 0.03), Vector2(0.36, 0.09), Vector2(0.24, 0.33), Vector2(0.0, 0.34)], 10)
	m.box(Vector3(0.3, 0.16, 0.0), Vector3(0.16, 0.18, 0.24), Vector3.ZERO, 0.045)
	m.box(Vector3(-0.08, 0.36, 0.08), Vector3(0.22, 0.04, 0.22), Vector3(0.5, 0, 0), 0.016)
	m.use(CHASSIS, Mesher.STEEL)
	m.tube([Vector3(0.36, 0.16, 0.0), Vector3(0.8, 0.09, 0.0), Vector3(1.28, -0.02, 0.0)], 0.038, 8)
	m.tube([Vector3(1.22, -0.008, 0.0), Vector3(1.4, -0.048, 0.0)], 0.055, 8)
	m.tube([Vector3(0.36, 0.2, 0.09), Vector3(0.62, 0.16, 0.09)], 0.016, 5)
	m.pop()


static func _breach(m, paint: Color):
	"""where the ammunition went: a black hole in the near side with the plate peeled back"""
	m.use(DARK, Mesher.STEEL)
	var rim = []
	var middle = Vector3(-1.06, 0.93, 0.612)
	for i in range(9):
		var angle = TAU * i / 9.0
		var reach = m.rng.randf_range(0.13, 0.22)
		rim.append(middle + Vector3(cos(angle) * reach * 1.2, sin(angle) * reach * 0.8, 0.012))
	for i in range(rim.size()):
		m.tri(middle + Vector3(0, 0, 0.012), rim[i], rim[(i + 1) % rim.size()])
	m.use(paint, Mesher.PAINT)
	for i in range(0, rim.size(), 2):
		var a = rim[i]
		var b = rim[(i + 1) % rim.size()]
		var tip = (a + b) / 2.0 + (a - middle) * 0.6 + Vector3(0, 0, m.rng.randf_range(0.05, 0.16))
		m.tri(a, tip, b)
		m.tri(b, tip, a)
