class_name ShooterSounds
extends Node
## Gives the shooter its sound effects: turns the simulation's events into the
## sounds the design picked, and keeps its loops going. Presentation only, like
## [ShooterView]; it never changes the simulation.

## At most this many enemy types are heard moving at once.
const MAX_ENEMY_LOOPS := 4

var player := SoundPlayer.new()
var _settings: Dictionary = ArcadeFormat.no_sounds()
## The background loop now playing (rules can change it).
var _background := ""
var _walking := false


func _init() -> void:
	add_child(player)


## Renders the sounds the design uses. Returns readable problems.
func setup(definition: Dictionary, assets: Dictionary) -> PackedStringArray:
	_settings = definition["sounds"]
	_walking = ScrollFrame.is_walking(definition)
	_background = _settings["background"]
	var ids := []
	for use in ArcadeFormat.sound_uses(definition):
		if not use["sound"] in ids:
			ids.append(use["sound"])
	return player.load_sounds(assets, ids)


func reset() -> void:
	player.reset()
	_background = _settings["background"]


func start() -> void:
	player.start()
	player.set_loop("background", _background)


func on_event(event: GameEvent) -> void:
	if event.type == &"sound":
		if event.data["op"] == "play":
			player.play(event.data["sound"])
		else:
			_background = event.data["sound"]
		return
	var moment := BrawlerBlocks.moment_of(event) if _walking else moment_of(event)
	play_moment(moment)
	if event.type == &"game_over":
		player.stop_loops()


## Plays what the game has for a moment, if anything.
func play_moment(moment: String) -> void:
	if _settings["moments"].has(moment):
		player.play(_settings["moments"][moment])


## The entry of ShooterBlocks.SOUND_MOMENTS an event stands for, or "".
static func moment_of(event: GameEvent) -> String:
	match event.type:
		&"player_fired": return "shot_%s" % event.data["weapon"]
		&"enemy_fired": return "enemy_shot"
		&"enemy_damaged": return "enemy_hit"
		&"explosion":
			# The ship's own explosion is "player_hit".
			if not event.data.has("enemy_type"):
				return ""
			return "boss_destroyed" if event.data["boss"] else "enemy_destroyed"
		&"powerup_collected", &"item_taken", &"item_used", &"exit_opened", &"exit_taken", &"npc_helped": return "powerup"
		&"npc_hurt": return "player_hit" if event.data["lost"] else "enemy_hit"
		&"npc_healed": return "enemy_healed"
		&"game_over": return event.data["outcome"]
		&"block_hit", &"block_destroyed", &"player_hit", &"shield_lost", &"bomb", &"enemy_healed": return event.type
	return ""


## Nobody in the game moves for a while: a cutscene plays.
func stop_moving() -> void:
	player.set_loop("ship", _settings["ship"], false)
	for type in _settings["enemies"]:
		player.set_loop("enemy:%s" % type, _settings["enemies"][type], false)


## Counts the tick and switches the loops to match the game.
func after_tick(sim: ShooterSim) -> void:
	player.advance()
	if sim.is_over():
		return
	player.set_loop("background", _background, _background != "")
	player.set_loop("ship", _settings["ship"], sim.player_moving)
	if _settings["enemies"].is_empty():
		return
	var heard := {}
	for e in sim.enemies:
		if e["arrived"] and not e["waiting"] and _settings["enemies"].has(e["type"]) and heard.size() < MAX_ENEMY_LOOPS:
			heard[e["type"]] = true
	for type in _settings["enemies"]:
		player.set_loop("enemy:%s" % type, _settings["enemies"][type], heard.has(type))
