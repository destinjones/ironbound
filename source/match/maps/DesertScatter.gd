extends RefCounted

# Scatters woods, reeds, undergrowth, rocks and grass over a generated desert map using one
# MultiMeshInstance3D per model. Props are purely visual: movement is blocked by the map's
# obstacle colliders, so blocking props are only placed inside obstacle circles. The plants
# are built in code (source/match/environment/flora/) and placed with their own random
# numbers, so the rocks and pebbles do not move when a wood changes.

const Flora = preload("res://source/match/environment/flora/Flora.gd")
const MODELS_DIR = "res://assets/models/ironbound/env/"
# The map generator's three kinds of wood, by the names map files use, as weighted mixes:
# "pine" is a black spruce wood, "acacia" a birch wood gone to deadfall, "mixed" both.
const WOODS = {
	&"pine":
	{
		"spruce_a": 22,
		"spruce_b": 18,
		"spruce_c": 14,
		"spruce_d": 14,
		"pine_a": 7,
		"pine_b": 5,
		"pine_c": 5,
		"spruce_dry": 6,
		"dead_a": 4,
		"dead_b": 3,
	},
	&"acacia":
	{
		"birch_a": 11,
		"birch_b": 9,
		"birch_c": 7,
		"spruce_a": 16,
		"spruce_b": 14,
		"spruce_d": 12,
		"pine_b": 8,
		"spruce_dry": 6,
		"dead_a": 7,
		"dead_c": 5,
		"dead_d": 5,
	},
	&"mixed":
	{
		"spruce_a": 18,
		"spruce_b": 14,
		"spruce_c": 12,
		"spruce_d": 10,
		"pine_a": 14,
		"pine_c": 10,
		"spruce_dry": 6,
		"dead_c": 7,
		"dead_a": 5,
		"birch_a": 4,
	},
}
# under the trees, inside the obstacle circle
const UNDERGROWTH = {
	"fern_a": 5,
	"fern_b": 4,
	"fern_brown": 3,
	"juniper": 4,
	"spruce_young": 4,
	"bush_b": 2,
	"bush_dry": 1,
	"log_a": 1,
	"log_b": 1,
	"stump_a": 1,
}
# outside the circle units walk, so nothing there stands above a man's knee or so
const SKIRT = {
	"grass_a": 3,
	"grass_b": 4,
	"grass_c": 3,
	"grass_dead": 2,
	"fern_a": 4,
	"fern_b": 4,
	"fern_brown": 3,
	"bush_b": 2,
	"bush_dry": 2,
	"spruce_young": 1,
	"stump_a": 1,
	"log_b": 1,
}
# the flattened dead grass that may lie where a start zone has to stay clear
const LITTER_FROM_SPAWN = 5.0
const GRASS = {"grass_a": 5, "grass_b": 3, "grass_c": 4, "grass_dead": 4}
const FERNS = {"fern_a": 4, "fern_b": 4, "fern_brown": 4}
const SHRUBS = {"bush_a": 3, "bush_b": 3, "bush_dry": 4, "bush_rust": 1, "juniper": 2}
const SNAGS = {"dead_a": 2, "dead_b": 3, "dead_d": 4}
const STUMPS = {"stump_a": 1, "stump_b": 1}
const LOGS = {"log_a": 1, "log_b": 2}
# the woods beyond the playable area, seen from further off
const FAR_WOODS = {"far_spruce_a": 10, "far_spruce_b": 8, "far_dead": 2}
const DISTANT_WOODS = {"far_spruce_low": 18, "far_dead": 2}
const FULL_WOOD_REACH = 9.0  # m past the edge with full trees; further out the light ones
const DISTANT_WOOD_REACH = 35.0  # m past the edge where only the widest zoom ever looks

var _map = null
var _rng = RandomNumberGenerator.new()
var _flora = RandomNumberGenerator.new()
var _patches = FastNoiseLite.new()  # where grass, ferns and clearings gather
var _transforms = {}  # model name -> [Transform3D]
var _mesh_cache = {}


func populate(map):
	_map = map
	_rng.seed = map.map_seed * 7919 + 13
	_flora.seed = map.map_seed * 104729 + 7
	_patches.seed = map.map_seed * 53 + 11
	_patches.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_patches.frequency = 0.085
	_scatter_forests()
	_scatter_lake_shores()
	_scatter_outcrops()
	_scatter_open_ground()
	_scatter_ground_cover()
	_scatter_outer_area()
	_scatter_outer_woods()
	_scatter_pebbles()
	_build_multimeshes()


func _add(model_name, pos: Vector2, scale_range = Vector2(0.85, 1.2), sink = 0.0):
	if _is_drowned(model_name, pos):
		return
	var height = _map.get_height(pos) - sink
	var basis = Basis(Vector3.UP, _rng.randf() * TAU).scaled(
		Vector3.ONE * _rng.randf_range(scale_range.x, scale_range.y)
	)
	if not model_name in _transforms:
		_transforms[model_name] = []
	_transforms[model_name].append(Transform3D(basis, Vector3(pos.x, height, pos.y)))


func _plant(model_name, pos: Vector2, scale_range = Vector2(0.85, 1.15), sink = 0.0, lean = 0.05):
	"""_add for a plant: a little off plumb, and no two of the same height"""
	if _is_drowned(model_name, pos):
		return
	var girth = _flora.randf_range(scale_range.x, scale_range.y)
	var tall = girth * _flora.randf_range(0.86, 1.16)
	var basis = Basis(Vector3.UP, _flora.randf() * TAU).scaled(Vector3(girth, tall, girth))
	var tip_over = Vector3.RIGHT.rotated(Vector3.UP, _flora.randf() * TAU)
	basis = Basis(tip_over, _flora.randf() * lean) * basis
	if not model_name in _transforms:
		_transforms[model_name] = []
	var height = _map.get_height(pos) - sink
	_transforms[model_name].append(Transform3D(basis, Vector3(pos.x, height, pos.y)))


func _weighted(table: Dictionary) -> String:
	var total = 0.0
	for weight in table.values():
		total += weight
	var roll = _flora.randf() * total
	for model_name in table:
		roll -= table[model_name]
		if roll <= 0.0:
			return model_name
	return table.keys()[-1]


func _around(centre: Vector2, radius: float) -> Vector2:
	"""a random spot in a disc"""
	var angle = _flora.randf() * TAU
	return centre + Vector2.from_angle(angle) * sqrt(_flora.randf()) * radius


func _open_spot(pos: Vector2) -> bool:
	return not _map.is_obstructed(pos) and not _map.is_reserved(pos)


func _drift(table: Dictionary, centre: Vector2, count: int, spread: float):
	"""a few of a kind grown together, as ground cover does"""
	var roomy = not _map.is_obstructed(centre, spread) and not _map.is_reserved(centre, spread)
	for i in range(count):
		var pos = _around(centre, spread)
		if i == 0:
			pos = centre  # the one spot the caller has already found clear
		if i == 0 or roomy or _open_spot(pos):
			_plant(_weighted(table), pos, Vector2(0.7, 1.3), 0.02, 0.12)


func _is_drowned(model_name, pos: Vector2) -> bool:
	"""props stay on land; reeds may stand in lakes and shallows but not out at sea"""
	var water = _map.water
	if water == null or not water.has_more_than_lakes():
		return false
	if model_name.begins_with("reeds"):
		return water.depth_fast(pos) == water.Depth.DEEP and water.deep_distance(pos, false) < 0.0
	return water.depth_fast(pos) != water.Depth.LAND


func _pick(names):
	return names[_rng.randi() % names.size()]


func _scatter_forests():
	for forest in _map.forests:
		var trunks = []
		for circle in forest.circles:
			for _i in range(int(PI * pow(circle.radius + 0.3, 2.0) * 1.4)):
				var out = sqrt(_flora.randf())
				var angle = _flora.randf() * TAU
				var pos = circle.center + Vector2.from_angle(angle) * out * (circle.radius + 0.15)
				if trunks.any(func(other): return other.distance_squared_to(pos) < 1.0):
					continue
				trunks.append(pos)
				# tall in the heart of the wood, low at its edge: the clump reads as one mass
				var size = lerpf(1.1, 0.68, out * out)
				_plant(_weighted(WOODS[forest.kind]), pos, Vector2(size * 0.86, size * 1.12), 0.05)
			for _i in range(int(circle.radius * circle.radius * 2.4)):
				var pos = _around(circle.center, circle.radius + 0.3)
				_plant(_weighted(UNDERGROWTH), pos, Vector2(0.7, 1.25), 0.03, 0.1)
			for _i in range(int(circle.radius * 14.0)):
				var angle = _flora.randf() * TAU
				var beyond = 0.1 + pow(_flora.randf(), 1.6) * 3.2
				var pos = circle.center + Vector2.from_angle(angle) * (circle.radius + beyond)
				if not _open_spot(pos):
					continue
				var kind = _weighted(SKIRT)
				var small = Vector2(0.4, 0.6) if kind == "spruce_young" else Vector2(0.7, 1.2)
				_plant(kind, pos, small, 0.02, 0.1)


func _scatter_lake_shores():
	"""reed beds and drowned timber in the shallows, sedge and scrub on the bank. The water
	line runs at about 1.2 lake radii (see the map generator)"""
	for lake in _map.lakes:
		var circumference = TAU * lake.radius * 1.2
		for _i in range(int(circumference * 3.0)):
			var direction = Vector2.from_angle(_flora.randf() * TAU)
			var radius = _map._lake_radius_at(lake, lake.center + direction * lake.radius)
			var rim = direction * radius
			var shore = _flora.randf()
			if shore < 0.48:
				if _patches.get_noise_2dv((lake.center + rim) * 3.0) > -0.1:
					var pos = lake.center + rim * _flora.randf_range(1.07, 1.22)
					_plant(_pick_of(["reeds_a", "reeds_b"]), pos, Vector2(0.7, 1.2), 0.05)
			elif shore < 0.53:
				var pos = lake.center + rim * _flora.randf_range(1.0, 1.16)
				var drowned = _pick_of(["dead_a", "dead_b", "dead_c", "dead_d"])
				_plant(drowned, pos, Vector2(0.65, 0.95), 0.1, 0.2)
			elif shore < 0.555:
				var pos = lake.center + rim * _flora.randf_range(1.14, 1.24)
				_plant(_weighted(LOGS), pos, Vector2(0.8, 1.2), 0.08, 0.1)
			else:
				var pos = lake.center + rim * _flora.randf_range(1.18, 1.55)
				if _map.is_reserved(pos):
					continue
				if shore < 0.74:
					_plant(_weighted(GRASS), pos, Vector2(0.8, 1.4), 0.02, 0.12)
				elif shore < 0.84:
					_plant(_weighted(SHRUBS), pos, Vector2(0.6, 1.0), 0.02)
				elif shore < 0.92:
					_plant(_weighted(FERNS), pos, Vector2(0.7, 1.2), 0.02)
				elif shore < 0.95:
					# birches stand on the bank, not in the shallows
					pos = lake.center + rim * _flora.randf_range(1.24, 1.36)
					if not _map.is_reserved(pos):
						_plant(_pick_of(["birch_a", "birch_b", "birch_c"]), pos, Vector2(0.6, 0.85))


func _pick_of(names):
	return names[_flora.randi() % names.size()]


func _scatter_outcrops():
	for outcrop in _map.outcrops:
		_add(
			_pick(["rock_spire_a", "rock_spire_b"]),
			outcrop.center,
			Vector2(outcrop.radius * 0.55, outcrop.radius * 0.75)
		)
		for _i in range(int(outcrop.radius * 3.0)):
			var pos = (
				outcrop.center
				+ (
					Vector2.from_angle(_rng.randf() * TAU)
					* outcrop.radius
					* _rng.randf_range(0.5, 1.0)
				)
			)
			_add(_pick(["boulder_a", "boulder_b", "boulder_c"]), pos, Vector2(0.6, 1.3), 0.1)
		for _i in range(4):
			var pos = (
				outcrop.center
				+ (
					Vector2.from_angle(_rng.randf() * TAU)
					* (outcrop.radius + _rng.randf_range(0.5, 2.5))
				)
			)
			if not _map.is_obstructed(pos) and not _map.is_reserved(pos):
				_add("rock_slabs", pos, Vector2(0.3, 0.6), 0.05)


func _scatter_open_ground():
	var cell = 3.0
	var x = 0.0
	while x < _map.size.x:
		var z = 0.0
		while z < _map.size.y:
			var pos = Vector2(x + _rng.randf() * cell, z + _rng.randf() * cell)
			z += cell
			if _map.is_obstructed(pos, 0.6) or _map.is_reserved(pos, 0.5):
				continue
			var roll = _rng.randf()
			if roll < 0.025:
				_add(_pick(["boulder_a", "boulder_b", "boulder_c"]), pos, Vector2(0.15, 0.35), 0.05)
			elif roll < 0.033:
				_add("rock_slabs", pos, Vector2(0.25, 0.45), 0.05)
		x += cell


func _scatter_ground_cover():
	"""dead grass in drifts, bracken where it is damp, scrub, the odd snag, stump and log.
	The map's obstruction test walks every wood, so it is asked only where something grows"""
	var cell = 2.3 / pow(_lavish(), 0.75)
	var x = 0.0
	while x < _map.size.x:
		var z = 0.0
		while z < _map.size.y:
			var pos = Vector2(x + _flora.randf() * cell, z + _flora.randf() * cell)
			z += cell
			var lush = _patches.get_noise_2dv(pos)
			var damp = _patches.get_noise_2dv(pos + Vector2(317.0, 91.0))
			var grass = 0.2 + maxf(lush, 0.0) * 1.3
			var ferns = maxf(damp - 0.2, 0.0) * 1.1
			var roll = _flora.randf()
			var rare = _flora.randf()
			var scrub = 0.05 + maxf(damp, 0.0) * 0.25
			if roll >= grass + ferns and rare >= scrub + 0.035:
				continue
			if _map.is_obstructed(pos, 0.3):
				continue
			if _map.is_reserved(pos, 0.3):
				_scatter_litter(pos)
				continue
			if roll < grass:
				_drift(GRASS, pos, _flora.randi_range(3, 7), 1.3)
			elif roll < grass + ferns:
				_drift(FERNS, pos, _flora.randi_range(1, 4), 1.0)
			if rare < 0.05:
				_plant(_weighted(SHRUBS), pos, Vector2(0.6, 1.1), 0.02)
			elif rare < scrub:
				_drift(SHRUBS, pos, _flora.randi_range(2, 4), 0.9)
			elif rare < scrub + 0.035:
				var debris = _pick_of([SNAGS, STUMPS, LOGS])
				_plant(_weighted(debris), pos, Vector2(0.65, 1.0), 0.05, 0.1)
			if rare > 0.99:
				_plant("spruce_young", pos, Vector2(0.5, 0.85), 0.03)
		x += cell


func _scatter_litter(pos: Vector2):
	"""start zones stay clear to build on, but not swept: a little trodden dead grass"""
	if _map.spawns.any(func(spawn): return pos.distance_to(spawn) < LITTER_FROM_SPAWN):
		return
	if _map.deposits.any(func(deposit): return pos.distance_to(deposit.center) < 3.5):
		return
	if _flora.randf() < 0.5:
		_plant("grass_dead", pos, Vector2(0.6, 1.05), 0.04, 0.1)


func _lavish() -> float:
	"""1 on a map of 130 m or less, thinning on larger ones: the whole scatter is drawn
	every frame, wherever the camera looks"""
	return clampf(130.0 / maxf(_map.size.x, _map.size.y), 0.65, 1.0)


func _scatter_pebbles():
	"""small stones in loose clusters: open ground reads as real ground, not a flat colour.
	They cost a whole boulder mesh each for a few pixels, so large maps get far fewer"""
	var cell = 1.8 / pow(_lavish(), 2.0)
	var x = 0.0
	while x < _map.size.x:
		var z = 0.0
		while z < _map.size.y:
			var pos = Vector2(x + _rng.randf() * cell, z + _rng.randf() * cell)
			z += cell
			if _rng.randf() > 0.2 or _map.is_obstructed(pos, 0.3) or _map.is_reserved(pos, 0.3):
				continue
			for i in range(_rng.randi_range(1, 4)):
				var offset = Vector2.from_angle(_rng.randf() * TAU) * _rng.randf() * 0.5
				_add(
					_pick(["boulder_a", "boulder_b", "boulder_c"]),
					pos + offset,
					Vector2(0.03, 0.09),
					0.01
				)
		x += cell


func _scatter_outer_area():
	var cell = 4.5
	var reach = _map.outer_margin * 0.9
	var x = -reach
	while x < _map.size.x + reach:
		var z = -reach
		while z < _map.size.y + reach:
			var pos = Vector2(x + _rng.randf() * cell, z + _rng.randf() * cell)
			z += cell
			var edge_distance = _map._distance_outside_playable_area(pos)
			if edge_distance < 1.5:
				continue
			var height = _map.get_height(pos)
			var mesa = height - _map._dune_height(pos) * smoothstep(3.0, 30.0, edge_distance)
			var roll = _rng.randf()
			if mesa > 1.5:
				if roll < 0.18:
					_add(
						_pick(["boulder_a", "boulder_b", "boulder_c"]), pos, Vector2(0.8, 2.2), 0.3
					)
				elif roll < 0.22:
					_add(_pick(["rock_spire_a", "rock_spire_b"]), pos, Vector2(0.8, 1.6), 0.3)
		x += cell


func _scatter_outer_woods():
	"""forest closing in on all sides of the playable area: dense at its edge, then thinner"""
	var cell = 2.5
	var reach = _map.outer_margin * 0.9
	var x = -reach
	while x < _map.size.x + reach:
		var z = -reach
		while z < _map.size.y + reach:
			var pos = Vector2(x + _flora.randf() * cell, z + _flora.randf() * cell)
			z += cell
			var away = _map._distance_outside_playable_area(pos)
			if away < 1.2 or _patches.get_noise_2dv(pos * 0.5) < -0.2:
				continue
			if away < FULL_WOOD_REACH * _lavish():
				if _flora.randf() < 0.75:
					_plant(_weighted(WOODS[&"mixed"]), pos, Vector2(0.75, 1.15), 0.15)
				else:
					_plant(_weighted(UNDERGROWTH), pos, Vector2(0.8, 1.3), 0.1, 0.1)
			elif (
				_flora.randf()
				< _lavish() * lerpf(0.5, 0.1, smoothstep(FULL_WOOD_REACH, reach, away))
			):
				var belt = FAR_WOODS if away < DISTANT_WOOD_REACH else DISTANT_WOODS
				_plant(_weighted(belt), pos, Vector2(0.8, 1.3), 0.25)
		x += cell


func _build_multimeshes():
	var root = Node3D.new()
	root.name = "Scatter"
	_map.add_child(root)
	for model_name in _transforms:
		var mesh = _load_mesh(model_name)
		var multimesh = MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = mesh
		multimesh.instance_count = _transforms[model_name].size()
		for i in range(multimesh.instance_count):
			multimesh.set_instance_transform(i, _transforms[model_name][i])
		var instance = MultiMeshInstance3D.new()
		instance.name = model_name
		instance.multimesh = multimesh
		if Flora.has_model(model_name) and not Flora.casts_shadow(model_name):
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(instance)


func _load_mesh(model_name):
	if model_name in _mesh_cache:
		return _mesh_cache[model_name]
	if Flora.has_model(model_name):
		_mesh_cache[model_name] = Flora.mesh(model_name)
		return _mesh_cache[model_name]
	var path = MODELS_DIR + model_name + ".glb"
	var mesh = null
	if ResourceLoader.exists(path):
		var scene = load(path).instantiate()
		mesh = merge_meshes(scene)
		scene.free()
	if mesh == null:
		mesh = _placeholder_mesh(model_name)
	_mesh_cache[model_name] = mesh
	return mesh


static func merge_meshes(root: Node3D) -> ArrayMesh:
	"""bakes every MeshInstance3D under 'root' into one ArrayMesh (one surface per source
	surface) so that a multi-part model can be drawn by a single MultiMesh"""
	var merged = ArrayMesh.new()
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var relative = _transform_relative_to(node, root)
		for surface in range(node.mesh.get_surface_count()):
			var arrays = node.mesh.surface_get_arrays(surface)
			var vertices = arrays[Mesh.ARRAY_VERTEX]
			for i in range(vertices.size()):
				vertices[i] = relative * vertices[i]
			arrays[Mesh.ARRAY_VERTEX] = vertices
			if arrays[Mesh.ARRAY_NORMAL] != null:
				var normals = arrays[Mesh.ARRAY_NORMAL]
				var normal_basis = relative.basis.inverse().transposed()
				for i in range(normals.size()):
					normals[i] = (normal_basis * normals[i]).normalized()
				arrays[Mesh.ARRAY_NORMAL] = normals
			arrays[Mesh.ARRAY_TANGENT] = null
			merged.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			var material = node.get_active_material(surface)
			merged.surface_set_material(merged.get_surface_count() - 1, material)
	return merged if merged.get_surface_count() > 0 else null


static func _transform_relative_to(node: Node3D, root: Node3D) -> Transform3D:
	var result = Transform3D.IDENTITY
	var current = node
	while current != null and current != root:
		if current is Node3D:
			result = current.transform * result
		current = current.get_parent()
	return result


func _placeholder_mesh(model_name):
	var material = StandardMaterial3D.new()
	var mesh = null
	if "tree" in model_name or "pine" in model_name or "palm" in model_name:
		mesh = CylinderMesh.new()
		mesh.top_radius = 0.0
		mesh.bottom_radius = 0.8
		mesh.height = 2.5
		material.albedo_color = Color(0.35, 0.42, 0.2)
	elif "bush" in model_name or "grass" in model_name or "reeds" in model_name:
		mesh = SphereMesh.new()
		mesh.radius = 0.3
		mesh.height = 0.4
		material.albedo_color = Color(0.55, 0.55, 0.3)
	else:
		mesh = SphereMesh.new()
		mesh.radius = 0.6
		mesh.height = 0.9
		material.albedo_color = Color(0.6, 0.42, 0.3)
	mesh.material = material
	return mesh
