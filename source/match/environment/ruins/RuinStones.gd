extends RefCounted

# Grey-green field stone in place of the old sandstone: boulders, pebbles, flat slabs and the
# tall crags on the high ground outside the map. ruin_surface.gdshader grows the moss.

const Mesher = preload("res://source/match/environment/ruins/RuinMesh.gd")

const STONE = Color(0.47, 0.49, 0.42)


static func boulder(m, variant: int):
	"""one big stone and the bits that split off it; about 1.7 across, and coarsely cut: there
	are hundreds on a map, most of them knee-high"""
	var sizes = [Vector3(1.5, 1.25, 1.35), Vector3(1.75, 1.05, 1.2), Vector3(1.3, 0.85, 1.4)]
	m.use(STONE, Mesher.STONE)
	m.rock(Vector3(0.0, sizes[variant].y * 0.22, 0.0), sizes[variant], 8, 0.16, 1)
	for i in range(3):
		var angle = TAU * i / 3.0 + variant
		var size = m.rng.randf_range(0.25, 0.55)
		var at = Vector3(cos(angle) * 0.72, size * 0.14, sin(angle) * 0.62)
		m.shade(STONE, 0.14)
		var turn = Vector3(0, m.rng.randf() * TAU, 0)
		m.rock(at, Vector3(size, size * 0.7, size * 0.85), 5, 0.15, 0, turn)


static func pebble(m, variant: int):
	"""a couple of dozen triangles: there are thousands of these on a map"""
	var sizes = [Vector3(1.7, 1.0, 1.4), Vector3(1.9, 0.9, 1.3), Vector3(1.4, 0.8, 1.5)]
	m.use(STONE, Mesher.STONE)
	m.rock(Vector3(0.0, 0.2, 0.0), sizes[variant], 4, 0.2, 0)


static func flags(m):
	"""flat stones half sunk in the ground, about 2.7 across"""
	for entry in [
		[0.0, 0.0, 1.25],
		[0.85, 0.45, 0.8],
		[-0.8, 0.5, 0.7],
		[-0.45, -0.75, 0.9],
		[0.7, -0.6, 0.55]
	]:
		m.use(STONE, Mesher.STONE)
		m.shade(STONE, 0.14)
		m.rock(
			Vector3(entry[0], 0.04, entry[1]),
			Vector3(entry[2], entry[2] * 0.24, entry[2] * 0.82),
			6,
			0.14,
			1,
			Vector3(m.rng.randf_range(-0.1, 0.1), m.rng.randf() * TAU, m.rng.randf_range(-0.1, 0.1))
		)


static func crag(m, variant: int):
	"""a weathered tor, about 3 high; scenery beyond the map's edge, so coarsely cut"""
	m.use(STONE, Mesher.STONE)
	var tall = 3.1 if variant == 0 else 2.3
	m.rock(Vector3(0.0, tall * 0.2, 0.0), Vector3(1.55, tall * 1.3, 1.4), 12, 0.2, 2)
	for i in range(4):
		var angle = TAU * i / 4.0 + variant * 0.8
		var size = m.rng.randf_range(0.8, 1.25)
		var at = Vector3(cos(angle) * 0.75, size * 0.2, sin(angle) * 0.62)
		m.shade(STONE, 0.12)
		var turn = Vector3(0, m.rng.randf() * TAU, 0)
		m.rock(at, Vector3(size, size * 1.15, size * 0.9), 7, 0.18, 1, turn)
