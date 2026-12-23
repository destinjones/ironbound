extends Node

# Rain reaches the ruins too: passes the weather's wetness, which Atmosphere lets soak in and
# dry out, on to their shared material. A child of the map's Scatter node.

const RuinFactory = preload("res://source/match/environment/ruins/RuinFactory.gd")
const CHECK_S = 0.25
const STEP = 0.01

var _since_check = CHECK_S
var _applied = -1.0


func _process(delta):
	_since_check += delta
	if _since_check < CHECK_S:
		return
	_since_check = 0.0
	var atmosphere = get_tree().get_first_node_in_group("atmosphere")
	var wetness = atmosphere.get_wetness() if atmosphere != null else 0.0
	if absf(wetness - _applied) >= STEP:
		_applied = wetness
		RuinFactory.material().set_shader_parameter("wetness", wetness)
