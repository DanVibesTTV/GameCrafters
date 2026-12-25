extends RefCounted
## The Storm Relay teaser: its table, its rules on the running table, and the
## teaser player with pinball in it.

const TABLE := "res://teasers/storm_relay/storm_relay.gwgame"

var _check: Callable
var _root: Node
var _music := []


func run(check: Callable, root: Node, name: Callable) -> void:
	_check = check
	_root = root
	name.call("storm_relay_table")
	var document := _test_table()
	if document.is_empty():
		return
	name.call("storm_relay_rules")
	await _test_rules(document)
	name.call("storm_relay_player")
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
	var frames := {}
	for section in ["standby", "charge", "core", "storm", "restored", "blackout"]:
		_check.call(section in SongFormat.section_names(song), "the song has %s" % section)
		frames[section] = SongFormat.section_frames(song, SongFormat.find_section(song, section), SongRenderer.SAMPLE_HZ)
	_check.call(frames["storm"] > frames["restored"], "the storm is a longer loop than the fanfare")
	var gwsong := SongLibrary.read_file("res://teasers/storm_relay/storm_relay.gwsong", errors)
	_check.call(errors.is_empty() and gwsong.get("song_id") == song["song_id"], "storm_relay.gwsong is the table's song")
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
	runtime.game_event.connect(func(e): if e.type == &"music": _music.append(e.data["section"]))
	runtime.start()
	var sim := runtime.sim
	await _ticks(sim, 2)

	# The reactor pays only while it is open.
	await _hit(sim, "Reactor", &"hole_entered", PinballBlocks.EVENT_HOLE)
	_check.call(sim.score == 0 and _lit(sim, "relays") == 0, "a closed reactor pays nothing (%d)" % sim.score)
	for i in 3:
		await _hit(sim, "Breaker %d" % (i + 1), &"target_hit", PinballBlocks.EVENT_TARGET)
	_check.call(sim.timers().has("Surge") and _music.back() == "core", "three breakers open the reactor (%s)" % [_music])
	var before := sim.score
	await _hit(sim, "Reactor", &"hole_entered", PinballBlocks.EVENT_HOLE)
	_check.call(sim.score == before + 50000 and _lit(sim, "relays") == 1, "a core jackpot lights a tower (%d)" % (sim.score - before))
	_check.call(_lit(sim, "charge") == 0, "a jackpot charges nothing")
	_check.call(_lit(sim, "shield") == 3 and sim.timers().has("Breakers"), "the breakers wait until the ball is out")
	sim._timers["Breakers"] = sim.tick + 1
	await _ticks(sim, 4)
	_check.call(_lit(sim, "shield") == 0 and not sim.timers().has("Surge"), "then they close")

	# Ramps charge the storm, and only outside of it.
	await _hit(sim, "West arc", &"ramp_made", PinballBlocks.EVENT_RAMP)
	await _hit(sim, "East arc", &"ramp_made", PinballBlocks.EVENT_RAMP)
	_check.call(_lit(sim, "charge") == 2 and _music.back() == "charge", "two bolts change the music (%s)" % [_music])
	await _hit(sim, "West arc", &"ramp_made", PinballBlocks.EVENT_RAMP)
	_check.call(sim.interpreter.variables.get("storm") == 1.0 and sim._to_launch == 2 and _music.back() == "storm", "the third bolt starts the storm")
	before = sim.score
	await _hit(sim, "East arc", &"ramp_made", PinballBlocks.EVENT_RAMP)
	_check.call(sim.score == before + 25000 and _lit(sim, "charge") == 0, "a ramp in the storm is a jackpot and charges nothing")
	await _ticks(sim, PinballSim.TICK_RATE + 10)
	_check.call(sim.interpreter.variables["storm"] == 1.0, "the storm waits for its balls")
	sim._to_launch = 0
	sim._timers.erase("Storm start")
	while sim.balls.size() > 1:
		sim.balls.pop_back().body.queue_free()
	await _ticks(sim, PinballSim.TICK_RATE + 10)
	_check.call(sim.interpreter.variables["storm"] == 0.0 and _music.back() == "standby", "the storm ends with one ball left")

	# Two more towers restore the grid, with an extra ball.
	var balls := sim.balls_left
	for i in 2:
		sim._timers["Surge"] = sim.tick + 1000
		await _hit(sim, "Reactor", &"hole_entered", PinballBlocks.EVENT_HOLE)
	_check.call(sim.balls_left == balls + 1 and _music.back() == "restored", "three towers give an extra ball")

	# Ball save runs out, a lost ball counts, and the last one ends the game.
	sim._save_until = 0
	sim.balls_left = 1
	sim.place_ball(sim.balls[0], Vector2(147, 575), Vector2(0, 50))
	await _ticks(sim, 6)
	_check.call(sim.balls_left == 0 and _music.back() == "blackout", "the last ball ends the music")
	for i in 300:
		if sim.is_over():
			break
		await _root.get_tree().physics_frame
	_check.call(sim.outcome == "lose", "and then the game")
	runtime.unload()
	runtime.queue_free()


func _test_player() -> void:
	var scene: Node = load("res://teasers/storm_relay/storm_relay.tscn").instantiate()
	_root.add_child(scene)
	for i in 6:
		await _root.get_tree().process_frame
	_check.call(scene.screen == scene.Screen.TITLE, "title screen after loading (%s)" % scene._small.text)
	_check.call(scene.runtime is PinballRuntime and scene.runtime.music != null and scene.runtime.sounds != null, "table, music and sounds loaded")
	scene.size = Vector2(960, 720)
	_check.call(scene._view.size.y == 720.0 and scene._guide.visible and scene._side.visible, "wide: the table fills the height, with the guide beside it")
	scene.size = Vector2(390, 844)
	_check.call(scene._view.size.x == 390.0 and not scene._guide.visible, "phone: the table fills the width")
	var tap := InputEventScreenTouch.new()
	tap.position = Vector2(200, 300)
	tap.pressed = true
	_root.push_input(tap)
	var sim: PinballSim = scene.runtime.sim
	_check.call(scene.screen == scene.Screen.PLAYING and scene.runtime.music.current_section == "standby", "a tap starts the game, with music")

	_touch(scene, 0, Vector2(60, 600), true)
	_check.call(scene._pinball_controls()["launch"], "a finger pulls the plunger back")
	_touch(scene, 0, Vector2(60, 600), false)
	_check.call(not scene._pinball_controls()["launch"], "lifting it lets go")
	sim.place_ball(sim.balls[0], Vector2(147, 300), Vector2.ZERO)
	_touch(scene, 0, Vector2(60, 600), true)
	_touch(scene, 1, Vector2(330, 600), true)
	var controls: Dictionary = scene._pinball_controls()
	_check.call(controls["left"] and controls["right"] and not controls["launch"], "two fingers hold both flippers")
	_touch(scene, 0, Vector2(60, 600), false)
	_check.call(not scene._pinball_controls()["left"] and scene._pinball_controls()["right"], "each finger lets go of its own")
	_touch(scene, 2, Vector2(100, scene._view.position.y + 10), true)
	_check.call(scene.screen == scene.Screen.PAUSED and scene._touches.is_empty(), "a tap on the score pauses")
	scene.runtime.resume()
	_check.call(scene.screen == scene.Screen.PLAYING, "and the game goes on")

	sim._end("lose")
	for i in 30:
		await _root.get_tree().physics_frame
	_check.call(scene.runtime.lifecycle.is_in(GameLifecycle.State.FINISHED), "game over")
	scene._start()
	_check.call(scene.runtime.lifecycle.is_in(GameLifecycle.State.RUNNING) and scene.runtime.sim.score == 0 and scene.runtime.sim.balls_left == 3, "play again starts fresh")
	scene.queue_free()
	await _root.get_tree().process_frame
	_check.call(Engine.physics_ticks_per_second == 60, "closing it gives the engine its speed back")


## [param at]: a place on the scene, wherever that is in the window.
func _touch(scene: Node, finger: int, at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = finger
	event.position = scene.get_global_transform_with_canvas() * at
	event.pressed = pressed
	scene._input(event)


## What the simulation does when a ball hits a part, and the rules after it.
func _hit(sim: PinballSim, part: String, type: StringName, event: String) -> void:
	sim._part_event(type, event, sim.parts.find_custom(func(p): return p["name"] == part))
	await _ticks(sim, 4)


func _lit(sim: PinballSim, group: String) -> int:
	return sim._groups[group].filter(sim.is_lit).size()


func _ticks(sim: PinballSim, count: int) -> void:
	var until := sim.tick + count
	while sim.tick < until and not sim.is_over():
		await _root.get_tree().physics_frame
