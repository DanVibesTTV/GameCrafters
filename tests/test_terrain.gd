extends RefCounted
## Terrain block tests: steel, brick and spike blocks, being crushed, waves
## that pass blocks or wait for the ship, and painting blocks in the editor.
## run_tests.gd runs every test_* method here with its own check() and the
## scene tree root.

const STILL := {"x": 0.0, "y": 0.0, "fire": false}
const UP := {"x": 0.0, "y": -1.0, "fire": false}
const FIRE := {"x": 0.0, "y": 0.0, "fire": true}

var check: Callable
var root: Node


func run(p_check: Callable, p_root: Node, set_current: Callable) -> void:
	check = p_check
	root = p_root
	for m in get_method_list():
		var name: String = m["name"]
		if name.begins_with("test_"):
			set_current.call(name)
			await call(name)


func _def(rules: Array = []) -> Dictionary:
	var def := ArcadeFormat.default_definition()
	def["rules"] = rules
	return def


## A row of blocks across the level at [param at], leaving out the columns in [param gap].
func _wall(def: Dictionary, type: String, at: int, gap: Array = []) -> void:
	for col in 15:
		if not col in gap:
			def["blocks"].append({"type": type, "x": col * 16, "at": at})


func _sim(def: Dictionary) -> ShooterSim:
	var errors := ArcadeFormat.validate_definition(def)
	check.call(errors.is_empty(), "test level is valid: %s" % ", ".join(errors))
	var sim := ShooterSim.new()
	sim.setup(def, BlockCompiler.new(ShooterBlocks.library()).compile(def["rules"]).program)
	return sim


## Steps up to [param ticks] times, or until [param until] returns true. Returns the event names.
func _run(sim: ShooterSim, ticks: int, controls: Dictionary, until := Callable()) -> Array:
	var seen := []
	for t in ticks:
		if sim.is_over() or (until.is_valid() and until.call()):
			break
		sim.step(controls)
		for ev in sim.events:
			seen.append(String(ev.type))
		sim.events.clear()
	return seen


func test_v6_design_migrates() -> void:
	var doc := ArcadeFormat.new_document("Old")
	doc["format_version"] = 6
	doc["definition"].erase("blocks")
	var wave := ShooterBlocks.default_wave("w1", "Row")
	wave.erase("terrain")
	wave.erase("wait_at")
	doc["definition"]["waves"] = [wave]
	var r := ArcadeFormat.prepare(doc)
	check.call(r.ok() and r.from_version == 6, "v6 design upgrades: %s" % ", ".join(r.errors))
	var def: Dictionary = r.document["definition"]
	check.call(def["blocks"] == [], "it gets an empty block list")
	check.call(def["waves"][0]["terrain"] == "blocked" and def["waves"][0]["wait_at"] == 0, "waves get the default terrain settings")


func test_block_validation() -> void:
	var def := _def()
	def["blocks"] = [
		{"type": "lava", "x": 0, "at": 320}, {"type": "steel", "x": 5, "at": 320}, {"type": "steel", "x": 240, "at": 320},
		{"type": "steel", "x": 0, "at": 320}, {"type": "brick", "x": 0, "at": 320}, {"type": "steel", "x": 112, "at": 16},
	]
	var errors := "\n".join(ArcadeFormat.validate_definition(def))
	for bit in ["Block 1 has an unknown type", "Block 2 is not on the grid", "Block 3 is not on the grid", "share the same place (block 5)", "ship starts inside a block"]:
		check.call(errors.contains(bit), "reports: %s" % bit)
	def = _def()
	var wave := ShooterBlocks.default_wave("w1", "Row")
	wave.merge({"terrain": "melt", "wait_at": -5}, true)
	def["waves"] = [wave]
	errors = "\n".join(ArcadeFormat.validate_definition(def))
	check.call(errors.contains("unknown setting for blocks") and errors.contains("wait for a distance"), "broken wave settings reported: %s" % errors)


func test_closed_path_hint() -> void:
	var def := _def()
	_wall(def, "steel", 640)
	check.call(ArcadeFormat.blocked_at(def) == 640, "a full steel wall closes the path (got %d)" % ArcadeFormat.blocked_at(def))
	check.call("\n".join(ArcadeFormat.hints(def)).contains("near 640"), "and is shown as a hint")
	check.call(ArcadeFormat.validate_definition(def).is_empty(), "but it is not an error")
	def["blocks"][7]["type"] = "brick"
	check.call(ArcadeFormat.blocked_at(def) == -1, "one brick opens it")
	def = _def()
	_wall(def, "steel", 480, [0])
	_wall(def, "spikes", 512, [14])
	check.call(ArcadeFormat.blocked_at(def) == -1, "two gaps with a corridor between them are open")
	_wall(def, "steel", 496, [0])
	check.call(ArcadeFormat.blocked_at(def) == 512, "filling the corridor closes it (got %d)" % ArcadeFormat.blocked_at(def))


func test_steel_stops_ship_without_damage() -> void:
	var def := _def()
	_wall(def, "steel", 160)
	var sim := _sim(def)
	var seen := _run(sim, 120, UP)
	var bottom := sim.distance + 320.0 - 160.0
	check.call(is_equal_approx(snappedf(sim.player_pos.y, 0.01), snappedf(bottom + ShooterSim.PLAYER_HALF, 0.01)), "ship rests against the wall (y %s, wall %s)" % [sim.player_pos.y, bottom])
	check.call(sim.player_lives == 3 and not "player_hit" in seen, "touching steel costs nothing")
	_run(sim, 30, {"x": 1.0, "y": -1.0, "fire": true})
	check.call(sim.player_pos.x > 150 and sim.blocks.size() == 15, "ship slides along it, and shots do not break it")
	# Sideways: a block next to the ship.
	def = _def()
	def["blocks"] = [{"type": "steel", "x": 144, "at": 16}, {"type": "steel", "x": 144, "at": 32}]
	sim = _sim(def)
	_run(sim, 20, {"x": 1.0, "y": 0.0})
	check.call(is_equal_approx(sim.player_pos.x, 144 - ShooterSim.PLAYER_HALF), "stopped from the side (x %s)" % sim.player_pos.x)


func test_ship_fits_through_a_one_block_gap() -> void:
	var def := _def()
	_wall(def, "steel", 160, [7])
	var sim := _sim(def)
	_run(sim, 150, UP)
	check.call(sim.player_pos.y < 100 and sim.player_lives == 3, "flew through the gap (y %s)" % sim.player_pos.y)


func test_crushed_at_bottom() -> void:
	var def := _def()
	_wall(def, "steel", 160)
	var sim := _sim(def)
	sim.shield = true
	var seen := _run(sim, 60 * 6, STILL, func(): return sim.player_lives < 3)
	check.call("player_hit" in seen and sim.player_lives == 2 and not sim.shield, "crushing costs a life even with a shield")
	check.call(sim.distance > 140 and sim.distance < 160, "when the wall reaches the bottom (at %s)" % sim.distance)
	check.call(sim._blocks_under(sim.player_pos, ShooterSim.PLAYER_HALF).is_empty() and sim.player_pos.y < 300, "ship restarts in a free spot (%s)" % sim.player_pos)
	_run(sim, 60 * 4, STILL)
	check.call(sim.player_lives == 2, "and is not crushed again by the same wall")


func test_crushed_when_no_room_is_left() -> void:
	# A field full of steel: no free spot to restart, so lives run out one at a time.
	var def := _def()
	for row in range(4, 60):
		_wall(def, "steel", row * 16)
	var sim := _sim(def)
	_run(sim, 60 * 20, STILL, func(): return sim.player_lives < 3)
	var first := sim.tick
	_run(sim, 60 * 20, STILL, func(): return sim.player_lives < 2)
	check.call(sim.tick - first >= ShooterSim.INVULNERABLE_TICKS, "no instant second death (%d ticks later)" % (sim.tick - first))
	_run(sim, 60 * 20, STILL)
	check.call(sim.outcome == "lose", "the game ends")


func test_bricks_break() -> void:
	var def := _def([{"event": "block_destroyed", "actions": [{"block": "add_score", "params": {"amount": 10}}]}])
	_wall(def, "brick", 160)
	var sim := _sim(def)
	var seen := _run(sim, 120, FIRE, func(): return sim.blocks.size() < 15)
	check.call("block_destroyed" in seen and not sim.blocks.has(Vector2i(7, 10)), "shots break the brick above the ship")
	check.call(sim.score == 10, "and the rule scores (got %d)" % sim.score)
	_run(sim, 120, UP)
	check.call(sim.player_pos.y < 100, "the ship flies through the hole")
	# A bomb breaks every brick on screen, and a rule may answer with another bomb.
	def["rules"] = [{"event": "block_destroyed", "actions": [{"block": "give_powerup", "params": {"kind": "bomb"}}]}]
	_wall(def, "brick", 800)
	sim = _sim(def)
	sim._apply_powerup("bomb")
	_run(sim, 1, STILL)
	check.call(sim.blocks.size() == 15 and sim.rule_errors.is_empty(), "bomb breaks bricks on screen only (left %d)" % sim.blocks.size())


func test_spikes_cost_a_life() -> void:
	var def := _def()
	_wall(def, "spikes", 160)
	var sim := _sim(def)
	_run(sim, 200, UP, func(): return sim.player_lives < 3)
	check.call(sim.player_lives == 2, "touching spikes costs a life")
	check.call(sim._blocks_under(sim.player_pos, ShooterSim.PLAYER_HALF).is_empty(), "and the ship is still stopped")
	_run(sim, ShooterSim.INVULNERABLE_TICKS - 5, UP)
	check.call(sim.player_lives == 2, "not again while the ship blinks")
	sim = _sim(def)
	sim.shield = true
	_run(sim, 200, UP, func(): return not sim.shield)
	check.call(sim.player_lives == 3, "a shield takes the hit")


func test_blocks_stop_shots() -> void:
	var def := _def()
	_wall(def, "steel", 160)
	var sim := _sim(def)
	sim._fire_pattern("down", Vector2(120, 100), 200)
	sim._fire_pattern("down", Vector2(40, 152), 200)
	_run(sim, 30, STILL)
	check.call(sim.enemy_bullets.size() <= 1 and sim.enemy_bullets.all(func(b): return b["pos"].x < 60), "steel stops enemy shots, except those fired inside it")
	check.call(sim.enemy_bullets.size() == 1, "a shot fired inside a block gets out")


func test_enemies_stopped_or_passing() -> void:
	for mode in ShooterBlocks.TERRAIN_MODES:
		for path in ["straight", "zigzag", "dive", "loop"]:
			var def := _def()
			_wall(def, "steel", 336)
			var w := ShooterBlocks.default_wave("w1", "Row")
			w.merge({"terrain": mode, "path": path, "speed": 150}, true)
			def["waves"] = [w]
			def["enemies"] = [{"type": "grunt", "x": 100, "at": 400, "wave": "w1"}]
			var sim := _sim(def)
			sim.player_invulnerable = 1 << 30
			var crossed := false
			for t in 60 * 9:
				sim.step({"x": -1.0, "y": 0.0})
				for e in sim.enemies:
					crossed = crossed or e["pos"].y > sim.distance + 320.0 - 336.0 + 4.0
			check.call(crossed == (mode == "pass"), "%s wave on path %s: crossed the wall = %s" % [mode, path, crossed])


func test_level_ends_with_enemy_behind_wall() -> void:
	var def := _def()
	def["field"]["level_length"] = 480
	_wall(def, "steel", 368, [0])
	def["enemies"] = [{"type": "tank", "x": 120, "at": 470}]
	var sim := _sim(def)
	sim.player_pos = Vector2(8, 300)
	sim.player_invulnerable = 1 << 30
	_run(sim, 60 * 60, STILL)
	check.call(sim.outcome == "win", "an enemy behind a wall cannot keep the level from ending (outcome '%s')" % sim.outcome)


func test_wave_waits_for_ship() -> void:
	var def := _def()
	var w := ShooterBlocks.default_wave("w1", "Ambush")
	w.merge({"wait_at": 200, "fire": "aimed", "gap": 0.5}, true)
	def["waves"] = [w]
	def["enemies"] = [{"type": "grunt", "x": 40, "at": 340, "wave": "w1"}, {"type": "grunt", "x": 200, "at": 340, "wave": "w1"}]
	var sim := _sim(def)
	_run(sim, 60 * 5, STILL)
	check.call(sim.enemies.size() == 2 and sim.enemies.all(func(e): return e["waiting"]), "both enemies wait")
	check.call(is_equal_approx(snappedf(sim.enemies[0]["pos"].y, 0.1), snappedf(sim.distance + 320.0 - 340.0, 0.1)), "at their place on the map")
	check.call(sim.enemy_bullets.is_empty(), "without shooting")
	_run(sim, 60 * 3, UP, func(): return sim.ship_reach >= 200.0)
	_run(sim, 5, STILL)
	check.call(sim.enemies.filter(func(e): return e["waiting"]).size() == 1, "passing the line lets the first go")
	_run(sim, 30, STILL)
	check.call(not sim.enemies.any(func(e): return e["waiting"]), "and the second after the gap")
	# A distance past the level end still lets them go when the level ends.
	w["wait_at"] = 99999
	def["field"]["level_length"] = 340
	sim = _sim(def)
	_run(sim, 60 * 60, {"x": 1.0, "y": 0.0})
	check.call(sim.outcome == "win", "the level can always finish")


func test_ship_passed_condition() -> void:
	var def := _def([{"event": "every_second", "condition": {"block": "ship_passed", "params": {"distance": 100}},
		"actions": [{"block": "send_wave", "params": {"wave": "w1"}}]}])
	var w := ShooterBlocks.default_wave("w1", "Late")
	w["on_cue"] = true
	def["waves"] = [w]
	def["enemies"] = [{"type": "grunt", "x": 40, "at": 900, "wave": "w1"}]
	var sim := _sim(def)
	_run(sim, 125, STILL)
	check.call(sim.enemies.is_empty(), "not sent before the ship is there")
	_run(sim, 60, STILL)
	check.call(sim.enemies.size() == 1, "sent once it has passed")


func test_canvas_paints_blocks() -> void:
	var canvas := LevelCanvas.new()
	canvas.size = Vector2(600, 700)
	root.add_child(canvas)
	var def := _def()
	canvas.set_definition(def)
	var changes := [0]
	canvas.changed.connect(func(): changes[0] += 1)
	canvas.tool = "steel"
	_drag(canvas, Vector2(8, 328), Vector2(232, 328))
	check.call(def["blocks"].size() == 15, "one fast drag paints a wall without holes (got %d)" % def["blocks"].size())
	canvas.tool = "brick"
	_drag(canvas, Vector2(120, 328), Vector2(121, 328))
	check.call(def["blocks"].size() == 15 and def["blocks"].filter(func(b): return b["type"] == "brick").size() == 1, "painting over a block replaces it")
	check.call(ArcadeFormat.validate_definition(def).is_empty(), "painted blocks are valid")
	changes[0] = 0
	_drag(canvas, Vector2(120, 328), Vector2(121, 328))
	check.call(changes[0] == 0, "painting the same block again changes nothing")
	canvas.tool = "erase"
	_drag(canvas, Vector2(8, 328), Vector2(72, 328))
	check.call(def["blocks"].size() == 10, "dragging the eraser removes blocks (left %d)" % def["blocks"].size())
	canvas.free()


func _drag(canvas: LevelCanvas, from: Vector2, to: Vector2) -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = canvas.level_to_screen(from.x, from.y)
	canvas._gui_input(press)
	var move := InputEventMouseMotion.new()
	move.button_mask = MOUSE_BUTTON_MASK_LEFT
	move.position = canvas.level_to_screen(to.x, to.y)
	canvas._gui_input(move)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.position = move.position
	canvas._gui_input(release)


func test_editor_opens_and_edits_blocks() -> void:
	var editor: Control = load("res://studios/arcade/editor/arcade_editor.gd").new()
	root.add_child(editor)
	await root.get_tree().process_frame
	check.call(editor._validate().is_empty(), "starter level with its wall is valid")
	check.call(ArcadeFormat.hints(editor.document["definition"]).is_empty(), "and has no hints: %s" % ", ".join(ArcadeFormat.hints(editor.document["definition"])))
	check.call(editor._enemy_count.text.contains("15 blocks"), "block count shown: %s" % editor._enemy_count.text)
	var bad: Dictionary = editor.document.duplicate(true)
	bad["definition"]["blocks"] = [{"type": "lava", "x": 0, "at": 0}]
	editor._open_document(bad, PackedStringArray())
	check.call(editor._status.text.begins_with("Could not open"), "a design with unknown blocks is refused, not shown broken")
	editor.queue_free()
	await root.get_tree().process_frame
