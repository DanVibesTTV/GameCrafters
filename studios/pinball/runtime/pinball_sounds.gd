class_name PinballSounds
extends Node
## Gives a table its sound effects: turns the simulation's events into the
## sounds the design picked. Presentation only.

var player := SoundPlayer.new()
var _settings: Dictionary


func _init() -> void:
	add_child(player)


## Renders the sounds the design uses. Returns readable problems.
func setup(definition: Dictionary, assets: Dictionary) -> PackedStringArray:
	_settings = definition["sounds"]
	var ids := {}
	for use in PinballFormat.sound_uses(definition):
		ids[use["sound"]] = true
	return player.load_sounds(assets, ids.keys())


func start() -> void:
	player.start()
	player.set_loop("background", _settings["background"], _settings["background"] != "")


func on_event(event: GameEvent) -> void:
	if event.type == &"sound":
		player.play(event.data["sound"])
		return
	# Most events are named like their moment.
	var moment := String(event.data["outcome"] if event.type == &"game_over" else event.type)
	if _settings["moments"].has(moment):
		player.play(_settings["moments"][moment])
	if event.type == &"game_over":
		player.stop_loops()


## Call every simulation tick. The player counts 60 ticks a second.
func after_tick(tick: int) -> void:
	if tick % (PinballSim.TICK_RATE / 60) == 0:
		player.advance()
