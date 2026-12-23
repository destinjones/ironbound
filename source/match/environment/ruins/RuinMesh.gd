@tool
extends RefCounted

# A small mesh builder for the ruins and wrecks: chamfered boxes, extruded outlines, lofted
# hulls, tubes, turned shapes and rocks, all collected into one vertex-coloured surface that
# ruin_surface.gdshader weathers. UV2.x names what a face is made of, UV2.y is a free value
# (for the dirt mound it is 0 in the middle and 1 at the rim, where the shader frays it).
#
# Triangles are given counter-clockwise as seen from outside. Parts are placed with a stack of
# transforms (push/pop), and nothing goes below floor_y, which squashes flat tyres onto the
# ground.

const PAINT = 0
const STEEL = 1
const CONCRETE = 2
const STONE = 3
const RUBBER = 4
const WOOD = 5
const LEAF = 6
const BRICK = 7
const DIRT = 8

static var _spheres = {}

var rng = RandomNumberGenerator.new()
var floor_y = -100.0

var _vertices = PackedVector3Array()
var _normals = PackedVector3Array()
var _colors = PackedColorArray()
var _uv2 = PackedVector2Array()
var _color = Color.WHITE
var _data = Vector2.ZERO
var _xf = Transform3D.IDENTITY
var _turn = Basis.IDENTITY  # takes normals through _xf
var _stack = []
var _pending = []


func _init(seed_value = 1):
	rng.seed = seed_value


func use(color: Color, kind: int, extra = 0.0):
	_color = color
	_data = Vector2(kind, extra)


func shade(color: Color, spread = 0.08):
	"""the current material in a slightly lighter or darker tone, part by part"""
	var factor = 1.0 + rng.randf_range(-spread, spread)
	_color = Color(color.r * factor, color.g * factor, color.b * factor)


func push(position: Vector3, euler = Vector3.ZERO, scale = Vector3.ONE):
	_stack.append(_xf)
	_xf = _xf * Transform3D(Basis.from_euler(euler).scaled_local(scale), position)
	_turn = _xf.basis.inverse().transposed()


func pop():
	_xf = _stack.pop_back()
	_turn = _xf.basis.inverse().transposed()


func tri(a: Vector3, b: Vector3, c: Vector3):
	var p = _xf * a
	var q = _xf * b
	var r = _xf * c
	p.y = maxf(p.y, floor_y)
	q.y = maxf(q.y, floor_y)
	r.y = maxf(r.y, floor_y)
	var normal = (q - p).cross(r - p)
	if normal.length_squared() < 1e-12:
		return
	normal = normal.normalized()
	_vertices.push_back(p)
	_vertices.push_back(r)
	_vertices.push_back(q)
	_normals.push_back(normal)
	_normals.push_back(normal)
	_normals.push_back(normal)
	_paint_three()


func corner(at: Vector3, extra: float):
	"""one upward-facing vertex with its own UV2.y; every three make a face, wound as tri()"""
	_data.y = extra
	_pending.append([_xf * at, _data])
	if _pending.size() < 3:
		return
	for i in [0, 2, 1]:
		_vertices.push_back(_pending[i][0])
		_uv2.push_back(_pending[i][1])
		_normals.push_back(Vector3.UP)
		_colors.push_back(_color)
	_pending.clear()


func tri_smooth(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3):
	var p = _xf * a
	var q = _xf * b
	var r = _xf * c
	p.y = maxf(p.y, floor_y)
	q.y = maxf(q.y, floor_y)
	r.y = maxf(r.y, floor_y)
	_vertices.push_back(p)
	_vertices.push_back(r)
	_vertices.push_back(q)
	_normals.push_back((_turn * na).normalized())
	_normals.push_back((_turn * nc).normalized())
	_normals.push_back((_turn * nb).normalized())
	_paint_three()


func _paint_three():
	_colors.push_back(_color)
	_colors.push_back(_color)
	_colors.push_back(_color)
	_uv2.push_back(_data)
	_uv2.push_back(_data)
	_uv2.push_back(_data)


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3):
	tri(a, b, c)
	tri(a, c, d)


func two_sided(a: Vector3, b: Vector3, c: Vector3, d: Vector3):
	quad(a, b, c, d)
	quad(d, c, b, a)


func _outward(a: Vector3, b: Vector3, c: Vector3, center: Vector3):
	"""a face of a convex solid: wound so that it looks away from the solid's middle"""
	if (b - a).cross(c - a).dot((a + b + c) / 3.0 - center) < 0.0:
		tri(a, c, b)
	else:
		tri(a, b, c)


func solid(corners: Array):
	"""any six-sided block: corners 0..3 the bottom ring, 4..7 the top ring above them"""
	var center = Vector3.ZERO
	for corner in corners:
		center += corner / 8.0
	for face in [
		[0, 1, 2, 3], [4, 5, 6, 7], [0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]
	]:
		_outward(corners[face[0]], corners[face[1]], corners[face[2]], center)
		_outward(corners[face[0]], corners[face[2]], corners[face[3]], center)


func box(center: Vector3, size: Vector3, euler = Vector3.ZERO, bevel = 0.02):
	"""a box with chamfered edges, so that every edge catches some light"""
	push(center, euler)
	var half = size / 2.0
	var cut = minf(bevel, minf(half.x, minf(half.y, half.z)) * 0.6)
	if cut <= 0.0:
		var corners = []
		for y in [-half.y, half.y]:
			for side in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
				corners.append(Vector3(half.x * side[0], y, half.z * side[1]))
		solid(corners)
		pop()
		return
	var points = {}  # [sx, sy, sz] -> the corner's point on the x, the y and the z face
	for sx in [-1, 1]:
		for sy in [-1, 1]:
			for sz in [-1, 1]:
				var full = Vector3(sx * half.x, sy * half.y, sz * half.z)
				var inner = Vector3(sx * (half.x - cut), sy * (half.y - cut), sz * (half.z - cut))
				points[Vector3i(sx, sy, sz)] = [
					Vector3(full.x, inner.y, inner.z),
					Vector3(inner.x, full.y, inner.z),
					Vector3(inner.x, inner.y, full.z)
				]
	for corner in points:
		var p = points[corner]
		_outward(p[0], p[1], p[2], Vector3.ZERO)
	var around = [Vector2i(-1, -1), Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1)]
	for axis in range(3):
		var u = (axis + 1) % 3
		var w = (axis + 2) % 3
		for side in [-1, 1]:
			var face = []
			for turn in around:
				var key = Vector3i.ZERO
				key[axis] = side
				key[u] = turn.x
				key[w] = turn.y
				face.append(points[key][axis])
			_outward(face[0], face[1], face[2], Vector3.ZERO)
			_outward(face[0], face[2], face[3], Vector3.ZERO)
		# the four chamfers running along this axis
		for su in [-1, 1]:
			for sw in [-1, 1]:
				var low = Vector3i.ZERO
				low[axis] = -1
				low[u] = su
				low[w] = sw
				var high = low
				high[axis] = 1
				_outward(points[low][u], points[high][u], points[high][w], Vector3.ZERO)
				_outward(points[low][u], points[high][w], points[low][w], Vector3.ZERO)
	pop()


func chunk(center: Vector3, size: Vector3, jitter = 0.3, euler = Vector3.ZERO):
	"""a broken lump: a box with every corner pulled somewhere else"""
	push(center, euler)
	var half = size / 2.0
	var corners = []
	for y in [-half.y, half.y]:
		for side in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
			var corner = Vector3(half.x * side[0], y, half.z * side[1])
			corner.x *= 1.0 + rng.randf_range(-jitter, jitter)
			corner.y *= 1.0 + rng.randf_range(-jitter, jitter) * 1.5
			corner.z *= 1.0 + rng.randf_range(-jitter, jitter)
			corners.append(corner)
	solid(corners)
	pop()


func prism(outline: PackedVector2Array, z0: float, z1: float):
	"""an (x, y) outline, concave allowed, pushed through from z0 to z1"""
	var points = outline.duplicate()
	if Geometry2D.is_polygon_clockwise(points):
		points.reverse()
	var indices = Geometry2D.triangulate_polygon(points)
	for i in range(0, indices.size(), 3):
		var a = points[indices[i]]
		var b = points[indices[i + 1]]
		var c = points[indices[i + 2]]
		if (b - a).cross(c - a) < 0.0:
			var swap = b
			b = c
			c = swap
		tri(Vector3(a.x, a.y, z1), Vector3(b.x, b.y, z1), Vector3(c.x, c.y, z1))
		tri(Vector3(a.x, a.y, z0), Vector3(c.x, c.y, z0), Vector3(b.x, b.y, z0))
	for i in range(points.size()):
		var p = points[i]
		var q = points[(i + 1) % points.size()]
		quad(
			Vector3(p.x, p.y, z1),
			Vector3(p.x, p.y, z0),
			Vector3(q.x, q.y, z0),
			Vector3(q.x, q.y, z1)
		)


func loft(rings: Array, cap_start = true, cap_end = true):
	"""skins a row of convex rings with equally many points each"""
	var middle = []
	for ring in rings:
		var center = Vector3.ZERO
		for point in ring:
			center += point / ring.size()
		middle.append(center)
	for i in range(rings.size() - 1):
		var center = (middle[i] + middle[i + 1]) / 2.0
		for j in range(rings[i].size()):
			var k = (j + 1) % rings[i].size()
			_outward(rings[i][j], rings[i][k], rings[i + 1][k], center)
			_outward(rings[i][j], rings[i + 1][k], rings[i + 1][j], center)
	if cap_start:
		for j in range(1, rings[0].size() - 1):
			_outward(rings[0][0], rings[0][j], rings[0][j + 1], middle[1])
	if cap_end:
		var last = rings.size() - 1
		for j in range(1, rings[last].size() - 1):
			_outward(rings[last][0], rings[last][j], rings[last][j + 1], middle[last - 1])


func tube(path: Array, radius: float, sides = 5, cap = true, end_radius = -1.0):
	"""a pipe, bar, cable or branch along the points of `path`"""
	if path.size() < 2:
		return
	var rings = []
	var directions = []
	var up = Vector3.ZERO
	for i in range(path.size()):
		var along = (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		if up == Vector3.ZERO:
			up = Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT
		up = (up - along * up.dot(along)).normalized()
		var across = along.cross(up)
		var thickness = radius
		if end_radius >= 0.0:
			thickness = lerpf(radius, end_radius, float(i) / (path.size() - 1))
		var ring = []
		var out = []
		for j in range(sides):
			var angle = TAU * (j + 0.5) / sides
			var direction = up * cos(angle) + across * sin(angle)
			ring.append(path[i] + direction * thickness)
			out.append(direction)
		rings.append(ring)
		directions.append(out)
	for i in range(path.size() - 1):
		for j in range(sides):
			var k = (j + 1) % sides
			var a = rings[i][j]
			var b = rings[i][k]
			var c = rings[i + 1][k]
			var d = rings[i + 1][j]
			var na = directions[i][j]
			var nb = directions[i][k]
			var nc = directions[i + 1][k]
			var nd = directions[i + 1][j]
			if sides < 5:
				quad(a, b, c, d)
			else:
				tri_smooth(a, b, c, na, nb, nc)
				tri_smooth(a, c, d, na, nc, nd)
	if cap:
		var last = path.size() - 1
		for j in range(1, sides - 1):
			_outward(rings[0][0], rings[0][j], rings[0][j + 1], path[1])
			_outward(rings[last][0], rings[last][j], rings[last][j + 1], path[last - 1])


func lathe(profile: Array, segments: int):
	"""turns (radius, height) points about the y axis, listed from the bottom centre outwards,
	up and back to the top centre; smooth around, creased between the points"""
	for i in range(profile.size() - 1):
		var low = profile[i]
		var high = profile[i + 1]
		var side = Vector2(high.y - low.y, low.x - high.x).normalized()
		for j in range(segments):
			var a0 = TAU * j / segments
			var a1 = TAU * (j + 1) / segments
			var d0 = Vector3(cos(a0), 0, sin(a0))
			var d1 = Vector3(cos(a1), 0, sin(a1))
			var a = d0 * low.x + Vector3.UP * low.y
			var b = d0 * high.x + Vector3.UP * high.y
			var c = d1 * high.x + Vector3.UP * high.y
			var d = d1 * low.x + Vector3.UP * low.y
			var n0 = d0 * side.x + Vector3.UP * side.y
			var n1 = d1 * side.x + Vector3.UP * side.y
			if high.x > 0.001:
				tri_smooth(a, b, c, n0, n0, n1)
			if low.x > 0.001:
				tri_smooth(a, c, d, n0, n1, n1)


func blade(base: Vector3, tip: Vector3, width: float, sag = 0.3):
	"""a two-sided blade of grass or strap of torn cloth, bent half way up"""
	var side = (tip - base).cross(Vector3.UP)
	if side.length_squared() < 1e-6:
		side = Vector3.RIGHT
	side = side.normalized().rotated(Vector3.UP, rng.randf_range(-1.0, 1.0)) * width / 2.0
	var middle = base.lerp(tip, 0.55) + Vector3.UP * (tip - base).length() * sag * 0.4
	two_sided(base - side, base + side, middle + side * 0.7, middle - side * 0.7)
	tri(middle - side * 0.7, middle + side * 0.7, tip)
	tri(tip, middle + side * 0.7, middle - side * 0.7)


func leaf(center: Vector3, normal: Vector3, size: float):
	var u = normal.cross(Vector3.UP)
	if u.length_squared() < 1e-6:
		u = Vector3.RIGHT
	u = u.normalized().rotated(normal.normalized(), rng.randf() * TAU) * size / 2.0
	var w = normal.cross(u).normalized() * size * 0.38
	# broad near the stalk, drawn out to a point
	two_sided(center - u, center - u * 0.3 - w, center + u * 1.25, center - u * 0.3 + w)


func rock(center: Vector3, size: Vector3, cuts = 7, rough = 0.18, detail = 2, euler = Vector3.ZERO):
	"""a ball of the given size, sheared flat along random planes and roughened: edges stay
	sharp where faces meet at an angle and smooth where they do not"""
	push(center, euler)
	var sphere = _sphere(detail)
	var noise = FastNoiseLite.new()
	noise.seed = rng.randi()
	noise.frequency = 1.1
	var planes = []
	for _i in range(cuts):
		var axis = Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.4, 1), rng.randf_range(-1, 1))
		planes.append([axis.normalized(), rng.randf_range(0.62, 0.86)])
	var points = []
	for direction in sphere[0]:
		var point = direction * (1.0 + noise.get_noise_3dv(direction * 1.7) * rough * 2.2)
		for plane in planes:
			var over = point.dot(plane[0]) - plane[1]
			if over > 0.0:
				point -= plane[0] * over * 0.92
		point.y = maxf(point.y, -0.45)
		points.append(point * size / 2.0)
	var faces = sphere[1]
	var face_normals = []
	var touching = []
	touching.resize(points.size())
	for i in range(points.size()):
		touching[i] = []
	for i in range(faces.size()):
		var f = faces[i]
		var normal = (points[f.y] - points[f.x]).cross(points[f.z] - points[f.x])
		face_normals.append(normal.normalized())
		for corner in [f.x, f.y, f.z]:
			touching[corner].append(i)
	for i in range(faces.size()):
		var f = faces[i]
		var normals = []
		for corner in [f.x, f.y, f.z]:
			var sum = Vector3.ZERO
			for other in touching[corner]:
				if face_normals[other].dot(face_normals[i]) > 0.8:
					sum += face_normals[other]
			normals.append(sum.normalized() if sum.length_squared() > 0.0 else face_normals[i])
		tri_smooth(points[f.x], points[f.y], points[f.z], normals[0], normals[1], normals[2])
	pop()


static func _sphere(detail) -> Array:
	"""[unit directions, faces wound outwards] of an icosahedron split `detail` times"""
	if detail in _spheres:
		return _spheres[detail]
	var t = (1.0 + sqrt(5.0)) / 2.0
	var points = []
	for v in [
		[-1, t, 0],
		[1, t, 0],
		[-1, -t, 0],
		[1, -t, 0],
		[0, -1, t],
		[0, 1, t],
		[0, -1, -t],
		[0, 1, -t],
		[t, 0, -1],
		[t, 0, 1],
		[-t, 0, -1],
		[-t, 0, 1]
	]:
		points.append(Vector3(v[0], v[1], v[2]).normalized())
	var faces = []
	for f in [
		[0, 11, 5],
		[0, 5, 1],
		[0, 1, 7],
		[0, 7, 10],
		[0, 10, 11],
		[1, 5, 9],
		[5, 11, 4],
		[11, 10, 2],
		[10, 7, 6],
		[7, 1, 8],
		[3, 9, 4],
		[3, 4, 2],
		[3, 2, 6],
		[3, 6, 8],
		[3, 8, 9],
		[4, 9, 5],
		[2, 4, 11],
		[6, 2, 10],
		[8, 6, 7],
		[9, 8, 1]
	]:
		faces.append(Vector3i(f[0], f[1], f[2]))
	for _level in range(detail):
		var halves = {}
		var split = []
		for f in faces:
			var mid = []
			for edge in [[f.x, f.y], [f.y, f.z], [f.z, f.x]]:
				var key = Vector2i(mini(edge[0], edge[1]), maxi(edge[0], edge[1]))
				if not key in halves:
					halves[key] = points.size()
					points.append((points[edge[0]] + points[edge[1]]).normalized())
				mid.append(halves[key])
			split.append(Vector3i(f.x, mid[0], mid[2]))
			split.append(Vector3i(f.y, mid[1], mid[0]))
			split.append(Vector3i(f.z, mid[2], mid[1]))
			split.append(Vector3i(mid[0], mid[1], mid[2]))
		faces = split
	_spheres[detail] = [points, faces]
	return _spheres[detail]


func commit(material: Material) -> ArrayMesh:
	var arrays = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_TEX_UV2] = _uv2
	var mesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material)
	return mesh
