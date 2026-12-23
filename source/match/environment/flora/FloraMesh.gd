extends RefCounted

# Collects the triangles of one plant and makes an ArrayMesh of them. Every vertex carries
# its own colour (sRGB; flora.gdshader converts) and a hand-set normal: foliage shades by the
# shape of the whole bough or clump, not by the tilt of each small triangle, and both faces
# of a triangle light alike, so winding does not matter.

var vertices = PackedVector3Array()
var normals = PackedVector3Array()
var colors = PackedColorArray()


func corner(position: Vector3, normal: Vector3, colour: Color):
	vertices.append(position)
	normals.append(normal)
	colors.append(colour)


func tri(a: Vector3, b: Vector3, c: Vector3, colour: Color, normal = Vector3.UP):
	corner(a, normal, colour)
	corner(b, normal, colour)
	corner(c, normal, colour)


func shaded(points: Array, colours: Array, normal = Vector3.UP):
	"""one triangle with a colour of its own at each corner"""
	for i in range(3):
		corner(points[i], normal, colours[i])


func tube(points: Array, radii: Array, sides: int, colours: Array, turn = 0.0):
	"""a tapered round bar through `points`; `colours` has one entry per point"""
	var rings = []
	for i in range(points.size()):
		var along = points[min(i + 1, points.size() - 1)] - points[max(i - 1, 0)]
		along = along.normalized()
		var side = along.cross(Vector3.RIGHT if absf(along.x) < 0.9 else Vector3.FORWARD)
		side = side.normalized()
		var across = along.cross(side).normalized()
		var ring = []
		for k in range(sides):
			var angle = TAU * k / sides + turn
			ring.append(side * cos(angle) + across * sin(angle))
		rings.append(ring)
	for i in range(points.size() - 1):
		for k in range(sides):
			var j = (k + 1) % sides
			var a = points[i] + rings[i][k] * radii[i]
			var b = points[i] + rings[i][j] * radii[i]
			var c = points[i + 1] + rings[i + 1][j] * radii[i + 1]
			var d = points[i + 1] + rings[i + 1][k] * radii[i + 1]
			corner(a, rings[i][k], colours[i])
			corner(b, rings[i][j], colours[i])
			corner(c, rings[i + 1][j], colours[i + 1])
			if radii[i + 1] > 0.0:
				corner(a, rings[i][k], colours[i])
				corner(c, rings[i + 1][j], colours[i + 1])
				corner(d, rings[i + 1][k], colours[i + 1])


func spike(base: Vector3, tip: Vector3, width: float, colour: Color, tip_colour = null):
	"""a thin pointed sliver: a twig, a splinter, a blade of grass"""
	var along = tip - base
	var side = along.cross(Vector3(0.35, 0.2, 0.9)).normalized() * width * 0.5
	var normal = (Vector3.UP + along.normalized() * 0.3).normalized()
	shaded(
		[base - side, base + side, tip],
		[colour, colour, colour if tip_colour == null else tip_colour],
		normal
	)


func triangles() -> int:
	return vertices.size() / 3


func commit(material: Material) -> ArrayMesh:
	var arrays = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material)
	return mesh


static func vary(rng: RandomNumberGenerator, colour: Color, amount = 0.12) -> Color:
	"""the same colour, a little lighter or darker and a little warmer or colder"""
	var light = 1.0 + rng.randf_range(-amount, amount)
	var warm = rng.randf_range(-amount, amount) * 0.35
	return Color(
		clampf(colour.r * (light + warm), 0.0, 1.0),
		clampf(colour.g * light, 0.0, 1.0),
		clampf(colour.b * (light - warm), 0.0, 1.0)
	)
