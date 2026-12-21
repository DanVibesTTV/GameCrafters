class_name GameEvent
extends RefCounted
## An authoritative event produced by a game simulation ("enemy destroyed",
## "100 points earned"). Presentation only reacts to events; it never changes
## the simulation. This keeps score validation, standalone exports and later
## multiplayer simple.

var type: StringName
var tick: int
var data: Dictionary


func _init(p_type: StringName, p_tick: int, p_data: Dictionary = {}) -> void:
	type = p_type
	tick = p_tick
	data = p_data


func _to_string() -> String:
	return "GameEvent(%s @%d %s)" % [type, tick, data]
