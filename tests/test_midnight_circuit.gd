extends RefCounted
## The Midnight Circuit teaser: its table, its rules on the running table, and
## the teaser player around it, tilted in 3D.

const TABLE := "res://teasers/midnight_circuit/midnight_circuit.gwgame"
const SECTIONS := ["Street", "Pursuit", "Breach", "Pulse", "Broadcast", "On Air", "Rooftop", "Signal Lost"]

var _check: Callable
var _root: Node
var _music := []
var _messages := []


func run(check: Callable, root: Node, name: Callable) -> void:
	_check = check
	_root = root
	name.call("midnight_circuit_table")
	var document := _test_table()
	if document.is_empty():
		return
	name.call("midnight_circuit_rules")
	await _test_rules(document)
	name.call("midnight_circuit_player")
	await _test_player()


func _test_table() -> Dictionary:
	var errors := PackedStringArray()
	var result := PinballFormat.prepare(GamePackage.read_file(TABLE, errors))
	_check.call(errors.is_empty() and result.ok(), "the table is valid: %s %s" % [" ".join(errors), " ".join(result.errors)])
	if not result.ok():
		return {}
	_check.call(not result.was_migrated(), "saved at the current format")
	var def: Dictionary = result.document["definition"]
	_check.call(PinballFormat.hints(def).is_empty(), "no editor hints: %s" % ", ".join(PinballFormat.hints(def)))
	_check.call(def["rules"].all(func(r): return RuleRow.can_show(r, PinballBlocks.library())), "the editor shows every rule")
	var song: Dictionary = result.document["assets"]["songs"][def["music"]["song"]]
	for section in SECTIONS:
		_check.call(section in SongFormat.section_names(song), "the song has %s" % section)
	var gwsong := SongLibrary.read_file(TABLE.get_basename() + ".gwsong", errors)
	_check.call(errors.is_empty() and gwsong == song, "midnight_circuit.gwsong is the table's song")
	return result.document


## Plays the table without its music. Tests raise the hits themselves.
func _test_rules(document: Dictionary) -> void:
	var def: Dictionary = document["definition"].duplicate(true)
	def["music"] = {"song": "", "start_section": ""}
	def["sounds"] = {"moments": {}, "background": ""}
	var runtime := PinballRuntime.new()
	runtime.assets = document["assets"]
	_root.add_child(runtime)
	runtime.controls_provider = func(): return {}
	_check.call(runtime.load_game(def, GameSession.new("test", true)).is_empty(), "the table loads")
	runtime.game_event.connect(func(e):
		if e.type == &"music": _music.append(e.data["section"])
		elif e.type == &"message": _messages.append(e.data["text"]))
	runtime.start()
	var sim := runtime.sim
	var vars: Dictionary = sim.interpreter.variables
	await _ticks(sim, 2)
	_check.call(vars["Job"] == 1.0 and vars["Need"] == 12.0, "the first job is Boot")

	# Job by job, with the music that belongs to each.
	for i in 12:
		await _hit(sim, "Bumper 1", &"bumper_hit", PinballBlocks.EVENT_BUMPER)
	await _second(sim)
	_check.call(vars["Job"] == 2.0, "12 bumper hits end Boot")
	vars["Need"] = 0.0
	await _second(sim)
	_check.call(vars["Job"] == 3.0 and _music.back() == "Pursuit", "Skyrun plays Pursuit (%s)" % [_music])
	await _hit(sim, "Fire escape", &"ramp_made", PinballBlocks.EVENT_RAMP)
	_check.call(_music.back() == "Rooftop", "the rooftop has its own music")
	await _second(sim)
	_check.call(vars["Job"] == 4.0, "a ramp ends Skyrun")
	vars["Need"] = 0.0
	await _second(sim)
	_check.call(vars["Job"] == 5.0 and _music.back() == "Breach", "Breach plays Breach")

	# The vault pays and counts only with the wall down.
	var pot: float = vars["Pot"]
	await _hit(sim, "Broadcast vault", &"hole_entered", PinballBlocks.EVENT_HOLE)
	_check.call(vars["Pot"] == pot and vars["Need"] > 0.0, "a locked vault keeps the jackpot")
	for i in 3:
		await _hit(sim, "ICE %d" % (i + 1), &"target_hit", PinballBlocks.EVENT_TARGET)
	await _hit(sim, "Broadcast vault", &"hole_entered", PinballBlocks.EVENT_HOLE)
	_check.call(vars["Pot"] == 10000.0 and vars["Need"] == 0.0, "an open vault pays it and ends Breach")
	await _second(sim)
	_check.call(vars["Job"] == 6.0 and _music.back() == "Pulse", "the magnet job plays Pulse")
	await _hit(sim, "Relay magnet", &"magnet_caught", PinballBlocks.EVENT_MAGNET)
	await _second(sim)
	_check.call(vars["Job"] == 7.0 and vars["Need"] == 3.0 and _music.back() == "Broadcast", "the finale wants three shots")
	for i in 3:
		await _hit(sim, "Skyway", &"ramp_made", PinballBlocks.EVENT_RAMP)
	await _second(sim)
	_check.call(vars["Job"] == 8.0 and _music.back() == "On Air", "three ramps win it")

	# The multiplier stops at ten.
	for i in 20:
		sim._raise(PinballBlocks.EVENT_GROUP, {"group": "group-1"})
		await _ticks(sim, 4)
	_check.call(sim.multiplier == 10.0 and vars["Mult"] == 10.0, "the multiplier stops at 10 (%s)" % sim.multiplier)
	_check.call("MULTIPLIER X10 IS MAX" in _messages, "and the display says so")

	# The last ball.
	sim._save_until = 0
	sim._to_launch = 0
	sim.balls_left = 1
	while sim.balls.size() > 1:
		sim.balls.pop_back().body.queue_free()
	sim.place_ball(sim.balls[0], Vector2(147, 575), Vector2(0, 50))
	await _ticks(sim, 6)
	_check.call(_music.back() == "Signal Lost" and "SIGNAL LOST" in _messages, "the last ball ends the music (%s)" % [_music])
	runtime.unload()
	runtime.queue_free()


func _test_player() -> void:
	var scene: Node = load("res://teasers/midnight_circuit/midnight_circuit.tscn").instantiate()
	_root.add_child(scene)
	for i in 6:
		await _root.get_tree().process_frame
	_check.call(scene.screen == scene.Screen.TITLE, "title screen after loading (%s)" % scene._small.text)
	_check.call(scene.runtime is PinballRuntime and scene.runtime.tilted_view, "the table is tilted")
	scene.size = Vector2(960, 720)
	_check.call(scene._guide.visible and scene._guide.get_line_count() * scene._guide.get_line_height() <= 720, "the whole guide fits beside the table")
	scene._start()
	_check.call(scene.runtime.music.current_section == "Street", "the game starts in the street")
	scene.queue_free()
	await _root.get_tree().process_frame


func _index(sim: PinballSim, part: String) -> int:
	return sim.parts.find_custom(func(p): return p["name"] == part)


## What the simulation does when a ball hits a part, and the rules after it.
func _hit(sim: PinballSim, part: String, type: StringName, event: String) -> void:
	sim._part_event(type, event, _index(sim, part))
	await _ticks(sim, 4)


## Long enough for the rules that look once a second.
func _second(sim: PinballSim) -> void:
	await _ticks(sim, PinballSim.TICK_RATE + 10)


func _ticks(sim: PinballSim, count: int) -> void:
	var until := sim.tick + count
	while sim.tick < until and not sim.is_over():
		await _root.get_tree().physics_frame
