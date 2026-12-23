@tool
extends RefCounted

# Every code-built prop of the scatter by name: mesh(name) is what DesertScatter asks before
# it loads a .glb, and null means "not one of mine". Meshes are built once per run, from
# their own seeds, on the CPU (so headless runs have them too), and share one material:
# ruin_surface.gdshader over a small noise texture made here.

const Mesher = preload("res://source/match/environment/ruins/RuinMesh.gd")
const Vehicles = preload("res://source/match/environment/ruins/RuinVehicles.gd")
const Structures = preload("res://source/match/environment/ruins/RuinStructures.gd")
const Clutter = preload("res://source/match/environment/ruins/RuinClutter.gd")
const Stones = preload("res://source/match/environment/ruins/RuinStones.gd")
const SurfaceShader = preload("res://source/shaders/3d/ruin_surface.gdshader")

const NOISE_SIZE = 256
# drab army paint: nothing near a bright team colour, so that a hulk is never taken for a unit
const OLIVE = Color(0.52, 0.58, 0.34)
const GREY = Color(0.43, 0.44, 0.39)
const KHAKI = Color(0.55, 0.47, 0.32)
const CARRIER_GREEN = Color(0.47, 0.57, 0.40)

static var _meshes = {}
static var _material = null


static func mesh(name: String) -> ArrayMesh:
	if name in _meshes:
		return _meshes[name]
	var m = Mesher.new(hash(name))
	match name:
		"ruin_truck_a":
			Vehicles.truck(m, OLIVE, true)
		"ruin_truck_b":
			Vehicles.truck(m, GREY, false)
		"ruin_truck_c":
			Vehicles.truck(m, KHAKI, false)
		"ruin_carrier":
			Vehicles.carrier(m, CARRIER_GREEN)
		"ruin_corner":
			Structures.corner_block(m)
		"ruin_hut":
			Structures.corner_hut(m)
		"ruin_wall":
			Structures.free_wall(m)
		"ruin_brick_wall":
			Structures.brick_wall(m)
		"ruin_pylon":
			Structures.pylon(m)
		"ruin_heap_a", "ruin_heap_b":
			Clutter.heap(m)
		"ruin_slabs":
			Clutter.slabs(m)
		"ruin_pole":
			Clutter.pole(m)
		"weed_grass":
			Clutter.grass_clump(m)
		"weed_nettles":
			Clutter.tall_weeds(m)
		"weed_brush":
			Clutter.brush(m)
		"debris_drums_a":
			Clutter.drum_group(m, 0)
		"debris_drums_b":
			Clutter.drum_group(m, 1)
		"debris_tyres":
			Clutter.tyre_pile(m)
		"debris_fence":
			Clutter.fence(m)
		"debris_sleepers":
			Clutter.sleepers(m)
		"debris_scrap":
			Clutter.scrap(m)
		"boulder_a", "boulder_b", "boulder_c":
			Stones.boulder(m, "abc".find(name.right(1)))
		"pebble_a", "pebble_b", "pebble_c":
			Stones.pebble(m, "abc".find(name.right(1)))
		"rock_slabs":
			Stones.flags(m)
		"rock_spire_a", "rock_spire_b":
			Stones.crag(m, "ab".find(name.right(1)))
		_:
			return null
	_meshes[name] = m.commit(material())
	return _meshes[name]


static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = SurfaceShader
		_material.set_shader_parameter("grime", _grime_texture())
	return _material


static func _grime_texture() -> ImageTexture:
	"""four kinds of tiling noise packed into one image: blotches, patches, grain and cells"""
	var layers = []
	for setting in [
		[FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.018, 4],
		[FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.05, 4],
		[FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.2, 2],
		[FastNoiseLite.TYPE_CELLULAR, 0.07, 1],
	]:
		var noise = FastNoiseLite.new()
		noise.seed = 977 + layers.size()
		noise.noise_type = setting[0]
		noise.frequency = setting[1]
		noise.fractal_octaves = setting[2]
		var image = noise.get_seamless_image(NOISE_SIZE, NOISE_SIZE)
		image.convert(Image.FORMAT_L8)
		layers.append(image.get_data())
	var packed = PackedByteArray()
	packed.resize(NOISE_SIZE * NOISE_SIZE * 4)
	for channel in range(4):
		var layer = layers[channel]
		for i in range(NOISE_SIZE * NOISE_SIZE):
			packed[i * 4 + channel] = layer[i]
	var rgba = Image.create_from_data(NOISE_SIZE, NOISE_SIZE, false, Image.FORMAT_RGBA8, packed)
	rgba.generate_mipmaps()
	return ImageTexture.create_from_image(rgba)
