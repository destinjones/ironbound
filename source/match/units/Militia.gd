extends "res://source/match/units/Tank.gd"

# City militia: raised and commanded by the city's civil defense, not by the player.

const SquadMarker = preload("res://source/match/units/traits/SquadMarker.gd")

var home_position = null


func _ready():
	await super()
	var marker = SquadMarker.new()
	marker.name = "SquadMarker"
	add_child(marker)
