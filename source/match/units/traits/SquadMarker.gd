extends Node3D

# Keeps an infantry squad findable on busy ground and under trees: a soft disc and rim in
# the team colour under its feet, and a flat team-colour outline of its figures wherever
# something stands between them and the camera. Both follow the unit's own visibility, so
# fog of war hides them with it.

const GroundShader = preload("res://source/match/units/traits/squad_ground.gdshader")
const SilhouetteShader = preload("res://source/match/units/traits/squad_silhouette.gdshader")

const STENCIL_SQUAD = 1  # screen pixels where a squad's figure is in plain sight
const SILHOUETTE_ALPHA = 0.62
const MARGIN_M = 0.3  # the disc reaches this far past the outermost figure
const MIN_RADIUS_M = 0.6
const MAX_RADIUS_M = 1.4
const HEIGHT_M = 0.04  # under the selection circle, which lies at 0.05

# one material per team colour; one copy per (figure material or mesh, team colour)
static var _silhouettes = {}
static var _copies = {}


func _ready():
	var unit = get_parent()
	var geometry = unit.find_child("Geometry", true, false)
	if geometry == null:
		return
	var meshes = geometry.find_children("*", "MeshInstance3D", true, false).filter(
		func(mesh): return mesh.mesh != null and mesh.is_visible_in_tree()
	)
	for mesh in meshes:
		_outline(mesh, unit.color)
	_add_disc(unit.color, _radius_of(unit, meshes))


func _outline(mesh, colour):
	"""a surface override stays an override, and a material of the mesh itself is replaced in a
	copy of the mesh: MatchSetupCheck reads overrides as the team-coloured surfaces"""
	var overrides = []
	for surface in range(mesh.mesh.get_surface_count()):
		overrides.append(mesh.get_surface_override_material(surface))
	mesh.mesh = _outlined_mesh(mesh.mesh, colour)
	for surface in range(overrides.size()):
		if overrides[surface] != null:
			mesh.set_surface_override_material(surface, _outlined(overrides[surface], colour))


func _outlined_mesh(mesh, colour):
	var key = [mesh.get_instance_id(), colour]
	if not key in _copies:
		var copy = mesh.duplicate()
		for surface in range(copy.get_surface_count()):
			var material = copy.surface_get_material(surface)
			if material != null:
				copy.surface_set_material(surface, _outlined(material, colour))
		_copies[key] = copy
	return _copies[key]


func _outlined(material, colour):
	"""the material with a stencil mark and the silhouette as its next pass"""
	if not material is BaseMaterial3D or material.has_meta("without_outline"):
		return material
	var key = [material.get_instance_id(), colour]
	if not key in _copies:
		var copy = material.duplicate()
		copy.stencil_mode = BaseMaterial3D.STENCIL_MODE_CUSTOM
		copy.stencil_flags = BaseMaterial3D.STENCIL_FLAG_WRITE
		copy.stencil_compare = BaseMaterial3D.STENCIL_COMPARE_ALWAYS
		copy.stencil_reference = STENCIL_SQUAD
		copy.next_pass = _silhouette(colour)
		copy.set_meta("without_outline", material)  # Wreck.gd dresses the fallen in it
		_copies[key] = copy
	return _copies[key]


func _silhouette(colour):
	if not colour in _silhouettes:
		var material = ShaderMaterial.new()
		material.shader = SilhouetteShader
		material.set_shader_parameter("tint", Color(colour, SILHOUETTE_ALPHA))
		material.render_priority = 1
		_silhouettes[colour] = material
	return _silhouettes[colour]


func _radius_of(unit, meshes):
	var to_unit = unit.global_transform.affine_inverse()
	var reach = 0.0
	for mesh in meshes:
		var box = to_unit * mesh.global_transform * mesh.mesh.get_aabb()
		for corner in [box.position, box.end]:
			reach = maxf(reach, maxf(absf(corner.x), absf(corner.z)))
	return clampf(reach + MARGIN_M, MIN_RADIUS_M, MAX_RADIUS_M)


func _add_disc(colour, radius):
	var plane = PlaneMesh.new()
	plane.size = Vector2.ONE * radius * 2.0
	var material = ShaderMaterial.new()
	material.shader = GroundShader
	material.set_shader_parameter("tint", colour)
	var disc = MeshInstance3D.new()
	disc.name = "Disc"
	disc.mesh = plane
	disc.material_override = material
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	disc.position.y = HEIGHT_M
	disc.set_meta("no_hit_flash", true)  # the flash would light up the whole square
	add_child(disc)
