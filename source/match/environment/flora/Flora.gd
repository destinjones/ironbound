@tool
extends RefCounted

# Every plant of the Zone, built in code: the catalogue of names the map scatter (and the
# timber stands) ask for. mesh(name) makes a plant once and hands the same ArrayMesh to
# everyone; all of them share one material, so Wind.gd copies it before bending a plant.
# @tool because the map generator is: in the editor a script without it never gets its
# static cache, and the map opens with no plants.

const FloraMesh = preload("res://source/match/environment/flora/FloraMesh.gd")
const Conifers = preload("res://source/match/environment/flora/Conifers.gd")
const Deadwood = preload("res://source/match/environment/flora/Deadwood.gd")
const Leafy = preload("res://source/match/environment/flora/Leafy.gd")
const GroundCover = preload("res://source/match/environment/flora/GroundCover.gd")
const FloraShader = preload("res://source/shaders/3d/flora.gdshader")

## name prefixes too small or too far off to be worth a place in the shadow pass
const NO_SHADOW = ["grass", "fern", "reeds", "far_"]

const STRAW = [Color(0.52, 0.46, 0.28), Color(0.88, 0.8, 0.54)]
const SEDGE = [Color(0.34, 0.4, 0.22), Color(0.63, 0.68, 0.38)]
const BRACKEN = [Color(0.44, 0.29, 0.14), Color(0.74, 0.53, 0.26)]
const FERN = [Color(0.22, 0.33, 0.17), Color(0.5, 0.62, 0.29)]

## name -> [builder, options]; each name is one MultiMesh on the map
const CATALOGUE = {
	"spruce_a": ["spruce", {"height": 4.0, "radius": 1.08, "whorls": 14}],
	"spruce_b": ["spruce", {"height": 3.3, "radius": 1.02, "whorls": 13, "gap": 0.14}],
	"spruce_c": ["spruce", {"height": 4.5, "radius": 0.92, "whorls": 15, "base": 0.8}],
	"spruce_d": ["spruce", {"height": 2.6, "radius": 0.95, "whorls": 11, "base": 0.22}],
	"spruce_dry":
	["spruce", {"height": 3.6, "radius": 0.8, "whorls": 11, "gap": 0.45, "rust": 0.5}],
	"spruce_young": ["spruce", {"height": 1.0, "radius": 0.42, "whorls": 5, "base": 0.12}],
	"pine_a": ["pine", {"height": 4.3, "spread": 1.0, "clumps": 7}],
	"pine_b": ["pine", {"height": 3.7, "spread": 1.15, "clumps": 6}],
	"pine_c": ["pine", {"height": 4.8, "spread": 0.85, "clumps": 6}],
	"dead_a": ["dead_tree", {"height": 3.4, "branches": 7}],
	"dead_b": ["dead_tree", {"height": 2.3, "branches": 5, "snapped": true}],
	"dead_c": ["dead_tree", {"height": 4.0, "branches": 8}],
	"dead_d": ["dead_tree", {"height": 1.7, "branches": 3, "snapped": true}],
	"birch_a": ["birch", {"height": 3.5}],
	"birch_b": ["birch", {"height": 3.0, "stems": 2}],
	"birch_c": ["birch", {"height": 3.8, "leaves": 0.45}],
	"bush_a": ["shrub", {"height": 0.55, "spread": 0.42}],
	"bush_b":
	["shrub", {"height": 0.45, "spread": 0.5, "leaf": Color(0.27, 0.34, 0.19), "leaves": 18}],
	"bush_dry": ["shrub", {"height": 0.6, "spread": 0.45, "leaves": 0, "stems": 9}],
	"bush_rust": ["shrub", {"height": 0.45, "spread": 0.38, "leaf": Color(0.47, 0.27, 0.13)}],
	"juniper": ["spruce", {"height": 0.75, "radius": 0.45, "whorls": 5, "base": 0.06}],
	"fern_a": ["fern", {"size": 0.66, "colour": FERN[0], "tip": FERN[1]}],
	"fern_b": ["fern", {"size": 0.5, "colour": FERN[0], "tip": FERN[1], "fronds": 7}],
	"fern_brown": ["fern", {"size": 0.6, "colour": BRACKEN[0], "tip": BRACKEN[1], "fronds": 7}],
	"grass_a": ["grass", {"height": 0.46, "colour": STRAW[0], "tip": STRAW[1]}],
	"grass_b": ["grass", {"height": 0.62, "spread": 0.12, "colour": SEDGE[0], "tip": SEDGE[1]}],
	"grass_c": ["grass", {"height": 0.3, "spread": 0.26, "colour": SEDGE[0], "tip": STRAW[1]}],
	"grass_dead": ["grass", {"height": 0.34, "flat": 0.6, "colour": STRAW[0], "tip": STRAW[1]}],
	"reeds_a": ["reeds", {"height": 1.6}],
	"reeds_b": ["reeds", {"height": 1.15, "blades": 22, "heads": 2}],
	"log_a": ["log", {"length": 2.3, "radius": 0.23, "moss": 0.6}],
	"log_b": ["log", {"length": 1.6, "radius": 0.18, "moss": 0.25}],
	"stump_a": ["stump", {"radius": 0.22, "height": 0.35}],
	"stump_b": ["stump", {"radius": 0.16, "height": 0.55}],
	"far_spruce_a": ["far_spruce", {"height": 3.8, "radius": 1.05}],
	"far_spruce_b": ["far_spruce", {"height": 3.0, "radius": 1.0}],
	"far_spruce_low": ["far_spruce", {"height": 3.4, "radius": 1.2, "whorls": 4, "blades": 6}],
	"far_dead": ["far_dead", {"height": 3.2}],
}

static var _meshes = {}
static var _material = null


static func has_model(model_name: String) -> bool:
	return model_name in CATALOGUE


static func casts_shadow(model_name: String) -> bool:
	return not NO_SHADOW.any(func(prefix): return model_name.begins_with(prefix))


static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = FloraShader
	return _material


static func mesh(model_name: String) -> ArrayMesh:
	if not model_name in _meshes:
		_meshes[model_name] = _build(model_name)
	return _meshes[model_name]


static func _build(model_name: String) -> ArrayMesh:
	var entry = CATALOGUE[model_name]
	var rng = RandomNumberGenerator.new()
	rng.seed = model_name.hash()
	var plant = FloraMesh.new()
	var makers = {
		"spruce": Conifers.spruce,
		"pine": Conifers.pine,
		"far_spruce": Conifers.far_spruce,
		"dead_tree": Deadwood.dead_tree,
		"far_dead": Deadwood.far_dead,
		"stump": Deadwood.stump,
		"log": Deadwood.fallen_log,
		"birch": Leafy.birch,
		"shrub": Leafy.shrub,
		"fern": GroundCover.fern,
		"grass": GroundCover.grass,
		"reeds": GroundCover.reeds,
	}
	makers[entry[0]].call(plant, rng, entry[1])
	return plant.commit(material())
