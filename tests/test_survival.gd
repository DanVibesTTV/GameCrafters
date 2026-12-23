extends RefCounted
## Wave Survival (arcade format 14): the arena simulation, its rules and format,
## the runtime with the mouse, and the editor. run_tests.gd runs every test_*
## method here with its own check() and the scene tree root.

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


## A definition with one wave per entry: a list of [type, count].
func _definition(waves: Array, settings: Dictionary = {}) -> Dictionary:
	var def := ArcadeFormat.default_definition("none")
	def["waves"] = []
	for i in waves.size():
		var w := ShooterBlocks.default_arena_wave("wave-%d" % (i + 1), "Wave %d" % (i + 1))
		w["groups"] = waves[i].map(func(g): return {"type": g[0], "count": g[1]})
		w["delay"] = 0
		w["gap"] = 0.0
		w.merge(settings, true)
		def["waves"].append(w)
	return def


func _sim(def: Dictionary) -> ArenaSim:
	var errors := ArcadeFormat.validate_definition(def)
	check.call(errors.is_empty(), "the test game is valid: %s" % ", ".join(errors))
	var sim := ArenaSim.new()
	sim.setup(def, BlockCompiler.new(ShooterBlocks.library_for(def)).compile(def["rules"]).program)
	return sim


## Steps until [param done] is true or the time is up. Returns the events.
func _run(sim: ArenaSim, seconds: float, done := Callable(), controls := {}) -> Array:
	var events := []
	for i in int(seconds * 60):
		if sim.is_over() or (done.is_valid() and done.call()):
			break
		sim.step(controls)
		events.append_array(sim.events)
		sim.events.clear()
	return events


func _kill_all(sim: ArenaSim) -> void:
	for e in sim.enemies:
		e["hp"] = 0
	sim.step({})


func _names(events: Array, type: StringName) -> Array:
	return events.filter(func(e): return e.type == type)


# --- Format ---------------------------------------------------------------------

func test_format() -> void:
	var doc := ArcadeFormat.new_document("Arena", "none")
	var r := ArcadeFormat.prepare(doc)
	check.call(r.ok() and doc["manifest"]["genre"] == "arcade.survival", "a new arena is valid: %s" % ", ".join(r.errors))
	var errors := PackedStringArray()
	var back := ArcadeFormat.prepare(GamePackage.from_bytes(GamePackage.to_bytes(doc), errors))
	check.call(errors.is_empty() and back.ok() and ArcadeFormat.is_arena(back.document["definition"]), "it survives saving")
	var sim := ArenaSim.new()
	var def: Dictionary = back.document["definition"]
	sim.setup(def, BlockCompiler.new(ShooterBlocks.library_for(def)).compile(def["rules"]).program)
	_run(sim, 5)
	check.call(sim.wave_number == 1 and not sim.enemies.is_empty(), "and plays after it")
	# A design from the released editor keeps everything it had.
	var old := ArcadeFormat.new_document()
	old["format_version"] = 13
	var up := ArcadeFormat.prepare(old)
	check.call(up.ok() and up.document["definition"] == old["definition"], "format 13 designs do not change")


func test_broken_arenas_are_refused() -> void:
	var cases := {
		"no waves": func(d): d["waves"] = [],
		"only cued waves": func(d): d["waves"][0]["on_cue"] = true,
		"no groups": func(d): d["waves"][0].erase("groups"),
		"empty wave": func(d): d["waves"][0]["groups"] = [],
		"unknown enemy": func(d): d["waves"][0]["groups"][0]["type"] = "ghost",
		"group is text": func(d): d["waves"][0]["groups"][0] = "grunt",
		"count 0": func(d): d["waves"][0]["groups"][0]["count"] = 0,
		"count 1000": func(d): d["waves"][0]["groups"][0]["count"] = 1000,
		"unknown place": func(d): d["waves"][0]["spawn"] = "below",
		"a scrolling path": func(d): d["waves"][0]["path"] = "loop",
		"straight down": func(d): d["waves"][0]["fire"] = "down",
		"no break": func(d): d["waves"][0]["delay"] = null,
		"no arena": func(d): d.erase("arena"),
		"growth": func(d): d["arena"]["growth"] = "lots",
		"aim": func(d): d["player"]["aim"] = "eyes",
		"ship outside": func(d): d["player"]["x"] = 900,
		"placed enemies": func(d): d["enemies"] = [{"type": "grunt", "x": 1, "at": 1}],
		"block outside": func(d): d["blocks"] = [{"type": "steel", "x": 0, "at": 288}],
		"scroll rule": func(d): d["rules"].append({"event": "every_second", "actions": [{"block": "set_scroll_speed", "params": {"speed": 9}}]}),
		"another genre's map": func(d): d.merge(ArcadeFormat.default_definition("up"), true),
	}
	for name in cases:
		var doc := ArcadeFormat.new_document("Arena", "none")
		cases[name].call(doc["definition"])
		check.call(not ArcadeFormat.prepare(doc).ok(), "%s is refused" % name)
	var shooter := ArcadeFormat.new_document()
	shooter["definition"]["rules"].append({"event": "wave_started", "actions": [{"block": "win_game"}]})
	check.call(not ArcadeFormat.prepare(shooter).ok(), "scrolling games do not get the arena's blocks")


func test_blocks_offered() -> void:
	var arena := ShooterBlocks.library_for({"field": {"scroll": "none"}})
	var shooter := ShooterBlocks.library_for({"field": {"scroll": "up"}})
	check.call(shooter == ShooterBlocks.library() and shooter.events.has("section_passed") and not shooter.events.has("wave_started"), "shooters keep their blocks")
	check.call(arena.events.has("wave_started") and arena.conditions.has("wave_number") and not arena.events.has("enemy_escaped"), "the arena has its own")
	check.call("down" in shooter.actions["fire_bullets"]["params"]["pattern"]["values"] and not "down" in arena.actions["fire_bullets"]["params"]["pattern"]["values"], "without \"straight down\"")
	for id in arena.events:
		check.call(RuleRow.can_show({"event": id, "actions": [{"block": "win_game"}]}, arena), "%s shows" % id)


# --- Waves ------------------------------------------------------------------------

func test_waves_follow_each_other_and_win() -> void:
	var sim := _sim(_definition([[["grunt", 3]], [["diver", 2], ["tank", 1]]]))
	sim.player_invulnerable = 1 << 20
	var events := _run(sim, 5, func(): return sim.enemies.size() == 3)
	check.call(sim.enemies.size() == 3 and sim.wave_number == 1, "the first wave is in")
	check.call(_names(events, &"wave_started").size() == 1, "\"Wave begins\" is sent once")
	_kill_all(sim)
	events = _run(sim, 5, func(): return sim.enemies.size() == 3)
	check.call(_names(events, &"wave_destroyed").size() == 1 and sim.wave_number == 2, "the second wave comes when the first is gone")
	check.call(sim.enemies.map(func(e): return e["type"]) == ["diver", "diver", "tank"], "groups come in their order")
	_kill_all(sim)
	events = _run(sim, 5)
	check.call(_names(events, &"level_complete").size() == 1 and sim.outcome == "win", "clearing all waves wins")
	check.call(sim.results()["wave"] == 2, "the results name the wave")


func test_break_gap_and_time_limit() -> void:
	var def := _definition([[["grunt", 3]], [["grunt", 1]]], {"gap": 1.0})
	def["waves"][0]["delay"] = 2
	def["waves"][0]["next_after"] = 6
	var sim := _sim(def)
	sim.player_invulnerable = 1 << 20
	_run(sim, 1.9)
	check.call(sim.wave_number == 0 and sim.seconds_to_wave() == 1, "the break comes first")
	_run(sim, 0.2)
	check.call(sim.wave_number == 1 and sim.arriving.size() == 1, "then one enemy")
	_run(sim, 1.0)
	check.call(sim.enemies.size() + sim.arriving.size() == 2, "and one more each second")
	_run(sim, 4.8)
	check.call(sim.wave_number == 1, "the next wave still waits")
	_run(sim, 0.4)
	check.call(sim.wave_number == 2 and sim.enemies.size() >= 3, "the time limit sends it although enemies are left")


func test_endless_waves_grow() -> void:
	var def := _definition([[["grunt", 4]]])
	def["arena"] = {"endless": true, "growth": 50}
	var sim := _sim(def)
	sim.player_invulnerable = 1 << 20
	for expected in [4, 6, 8]:
		_run(sim, 5, func(): return sim.enemies.size() == expected)
		check.call(sim.enemies.size() == expected, "%d enemies in round %d (%d)" % [expected, sim.round_number, sim.enemies.size()])
		_kill_all(sim)
	check.call(sim.wave_number == 3 and not sim.is_over(), "the count goes on")


func test_big_waves_wait_for_room() -> void:
	var sim := _sim(_definition([[["grunt", 100], ["zigzag", 100]]]))
	sim.player_invulnerable = 1 << 20
	_run(sim, 2)
	check.call(sim.enemies.size() == ArenaSim.MAX_ON_MAP, "the map is full (%d)" % sim.enemies.size())
	_kill_all(sim)
	_run(sim, 2)
	check.call(sim.enemies.size() == 80, "the rest follows (%d)" % sim.enemies.size())
	_kill_all(sim)
	_run(sim, 2)
	check.call(sim.outcome == "win", "none is lost, so the wave ends")


func test_send_wave_and_spawn_rules() -> void:
	var def := _definition([[["grunt", 1]], [["tank", 2]]])
	def["waves"][1]["on_cue"] = true
	def["rules"] = [
		{"event": "wave_started", "actions": [{"block": "send_wave", "params": {"wave": "wave-2"}}]},
		{"event": "wave_destroyed", "condition": {"block": "wave_is", "params": {"wave": "wave-2"}},
			"actions": [{"block": "spawn_enemy", "params": {"type": "diver", "count": 3, "from": "left"}}]},
		{"event": "enemy_destroyed", "condition": {"block": "all", "children": [
			{"block": "enemy_type_is", "params": {"type": "diver"}}, {"block": "wave_number", "params": {"number": 1}}]},
			"actions": [{"block": "add_score", "params": {"amount": 10}}]},
	]
	var sim := _sim(def)
	sim.player_invulnerable = 1 << 20
	_run(sim, 3, func(): return sim.enemies.size() == 3)
	check.call(sim.enemies.size() == 3 and sim.wave_number == 1, "a cued wave comes along without counting")
	_kill_all(sim)
	_run(sim, 1, func(): return sim.arriving.size() == 3)
	check.call(sim.arriving.size() == 3 and sim.arriving.all(func(a): return a["pos"].x == 8.0), "spawned at the left edge")
	_run(sim, 1, func(): return sim.enemies.size() == 3)
	_kill_all(sim)
	_run(sim, 1)
	check.call(sim.outcome == "win" and sim.score == 30, "the game ends after the spawned ones (%d)" % sim.score)


# --- Where enemies appear -----------------------------------------------------------

func test_enemies_appear_around_the_ship() -> void:
	var quarters := {}
	var sim := _sim(_definition([[["grunt", 60]]]))
	_run(sim, 0.1)
	check.call(sim.arriving.size() == 60 and sim.enemies.is_empty(), "markers show first")
	for a in sim.arriving:
		var way: Vector2 = a["pos"] - sim.player_pos
		quarters[Vector2(signf(way.x), signf(way.y))] = true
		if way.length() < 80.0 or way.length() > 165.0:
			check.call(false, "an enemy appears %d px away" % way.length())
	check.call(quarters.size() == 4, "from every side")
	for from in {"top": Vector2(-1, 8), "bottom": Vector2(-1, 280), "left": Vector2(8, -1), "right": Vector2(280, -1)}.keys():
		var edge := _sim(_definition([[["grunt", 10]]], {"spawn": from}))
		_run(edge, 0.1)
		var want: Vector2 = {"top": Vector2(-1, 8), "bottom": Vector2(-1, 280), "left": Vector2(8, -1), "right": Vector2(280, -1)}[from]
		check.call(edge.arriving.all(func(a): return a["pos"].x == want.x or a["pos"].y == want.y), "%s edge" % from)


## A closed room of steel around the ship: enemies must still be able to reach it.
func test_enemies_never_appear_out_of_reach() -> void:
	for from in ShooterBlocks.SPAWN_PLACES:
		var def := _definition([[["grunt", 20]]], {"spawn": from})
		for i in range(4, 14):
			for cell in [[i, 4], [i, 13], [4, i], [13, i]]:
				if not def["blocks"].any(func(b): return b["x"] == cell[0] * 16 and b["at"] == cell[1] * 16):
					def["blocks"].append({"type": "steel", "x": cell[0] * 16, "at": cell[1] * 16})
		var sim := _sim(def)
		_run(sim, 0.1)
		check.call(sim.arriving.size() == 20 and sim.arriving.all(func(a): return Rect2(80, 80, 128, 128).has_point(a["pos"])), "%s: inside the walls" % from)


# --- Movement -------------------------------------------------------------------------

## A wall with a detour: every kind of enemy gets to a ship that stands still.
func test_enemies_find_their_way_around_walls() -> void:
	for type in ["grunt", "zigzag", "diver", "tank", "giant"]:
		var def := _definition([[[type, 1]]], {"spawn": "top"})
		def["enemy_types"] = [{"id": "giant", "name": "Giant", "sprite": "s", "base": "grunt", "radius": 32, "width": 64, "height": 64}]
		def["player"]["y"] = 256
		# Two walls across the map with one gap each, at opposite ends.
		for col in 18:
			if col != 1:
				def["blocks"].append({"type": "steel", "x": col * 16, "at": 96})
			if col != 16:
				def["blocks"].append({"type": "spikes", "x": col * 16, "at": 160})
		var sim := _sim(def)
		sim.player_lives = 3
		_run(sim, 60, func(): return sim.player_lives < 3)
		check.call(sim.player_lives == 2, "%s reaches the ship" % type)


func test_bodies_stay_out_of_blocks_and_on_the_map() -> void:
	var def := _definition([[["grunt", 12], ["zigzag", 12], ["diver", 12], ["tank", 6]]])
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var used := {}
	for i in 60:
		var cell := Vector2i(rng.randi_range(0, 17), rng.randi_range(0, 17))
		if not used.has(cell) and Vector2(cell - Vector2i(9, 9)).length() > 3:
			used[cell] = true
			def["blocks"].append({"type": "steel", "x": cell.x * 16, "at": cell.y * 16})
	var sim := _sim(def)
	var bad := 0
	for i in 60 * 20:
		sim.player_invulnerable = 2
		sim.step({"x": sin(i * 0.03), "y": cos(i * 0.021)})
		sim.events.clear()
		if not sim._blocks_under(sim.player_pos, ShooterSim.PLAYER_HALF - 0.1).is_empty():
			bad += 1
		for e in sim.enemies:
			if not sim._blocks_under(e["pos"], ArenaSim._body(e) - 0.1).is_empty() or not Rect2(Vector2.ZERO, sim.field).has_point(e["pos"]):
				bad += 1
	check.call(bad == 0, "nothing is inside a block or off the map (%d)" % bad)


func test_enemies_keep_apart() -> void:
	var sim := _sim(_definition([[["grunt", 30]]]))
	sim.player_invulnerable = 1 << 20
	_run(sim, 1)
	for e in sim.enemies:
		e["pos"] = Vector2(40, 40)
	_run(sim, 1.5)
	var close := 0
	for a in sim.enemies:
		for b in sim.enemies:
			if a["id"] < b["id"] and a["pos"].distance_to(b["pos"]) < 4.0:
				close += 1
	check.call(close < 10, "a pile spreads out (%d pairs on top of each other)" % close)


func test_ways_of_moving() -> void:
	var far := {}
	for path in ShooterBlocks.ARENA_PATHS:
		var sim := _sim(_definition([[["grunt", 1]]], {"path": path, "fire": "none"}))
		sim.player_invulnerable = 1 << 20
		_run(sim, 1, func(): return sim.enemies.size() == 1)
		var from: Vector2 = sim.enemies[0]["pos"]
		_run(sim, 6)
		far[path] = sim.enemies[0]["pos"].distance_to(sim.player_pos)
		check.call(sim.enemies[0]["pos"] != from, "%s moves" % path)
	check.call(far["default"] < 20 and far["chase"] < 20 and far["weave"] < 40, "chasers get to the ship (%s)" % far)
	check.call(far["keep_away"] > 70 and far["keep_away"] < 130, "\"Keep away\" stays at a distance (%d)" % far["keep_away"])


# --- Ship -------------------------------------------------------------------------------

func test_aiming() -> void:
	var def := _definition([[["grunt", 1]]])
	for weapon in ShooterBlocks.WEAPONS:
		def["player"]["weapon"] = weapon
		var sim := _sim(def)
		sim.step({"x": -1.0, "aim_x": 30.0, "aim_y": 0.0, "fire": true})
		var flight := Vector2.ZERO
		for b in sim.player_bullets:
			flight += b["vel"]
		check.call(sim.player_pos.x < 144 and flight.normalized().is_equal_approx(Vector2.RIGHT), "%s: flies left, shoots right" % weapon)
	def["player"]["weapon"] = "single"
	def["player"]["aim"] = "move"
	var mover := _sim(def)
	mover.step({"y": 1.0, "aim_x": 30.0, "fire": true})
	mover.step({"fire": false})
	check.call(mover.aim == Vector2.DOWN and mover.player_bullets[0]["vel"].y > 0, "\"Where it flies\" ignores the pointer and keeps the direction")
	def["player"]["aim"] = "auto"
	var auto := _sim(def)
	auto.player_invulnerable = 1 << 20
	_run(auto, 0.5)
	check.call(auto.player_bullets.is_empty(), "no shots without enemies")
	_run(auto, 20, func(): return auto.is_over())
	check.call(auto.outcome == "win", "the ship aims and fires by itself")


func test_power_ups_stay_and_vanish() -> void:
	var def := _definition([[["grunt", 1]]], {"delay": 60})
	def["blocks"] = [{"type": "steel", "x": 32, "at": 32}]
	def["rules"] = [{"event": "game_start", "actions": [{"block": "drop_powerup", "params": {"kind": "shield"}}]}]
	var sim := _sim(def)
	check.call(sim.pickups.size() == 1, "a rule without a place drops one somewhere")
	var at: Vector2 = sim.pickups[0]["pos"]
	_run(sim, 9.5)
	check.call(sim.pickups.size() == 1 and sim.pickups[0]["pos"] == at, "it stays there")
	_run(sim, 1)
	check.call(sim.pickups.is_empty(), "and vanishes after ten seconds")
	sim._drop_powerup("shield", Vector2(40, 248))
	check.call(not sim.blocks.has(sim._cell_at(sim.pickups[0]["pos"])), "never inside a block")
	sim.pickups[0]["pos"] = sim.player_pos
	_run(sim, 0.1)
	check.call(sim.shield, "the ship picks it up")


func test_same_controls_same_game() -> void:
	var ends := []
	for i in 2:
		var def := ArcadeFormat.default_definition("none")
		StarterArena.fill(def)
		var sim := _sim(def)
		for t in 60 * 30:
			sim.step({"x": sin(t * 0.02), "y": cos(t * 0.03), "aim_x": sin(t * 0.05), "aim_y": cos(t * 0.05), "fire": true})
			sim.events.clear()
		ends.append([sim.tick, sim.score, sim.player_pos, sim.enemies.map(func(e): return e["pos"])])
	check.call(ends[0] == ends[1], "replays match")


# --- Runtime and editor -------------------------------------------------------------------

func test_runtime_aims_with_the_mouse() -> void:
	var rt := ShooterRuntime.new()
	root.add_child(rt)
	rt.set_physics_process(false)
	var errors := rt.load_game(_definition([[["grunt", 2]]]), GameSession.new("test", true))
	check.call(errors.is_empty() and rt.sim is ArenaSim and rt.get_genre() == "arcade.survival", "loads: %s" % ", ".join(errors))
	check.call(rt.viewport.size == Vector2i(288, 304), "a square map with a strip above it")
	rt.start()
	var stick := {"x": 0.0, "y": 0.0, "fire": false, "aim_x": 0.0, "aim_y": 0.0}
	rt.controls_provider = func(): return stick.duplicate()
	var mouse := {"pos": rt.frame.to_screen(rt.sim.player_pos) + Vector2(0, 50), "fire": true}
	rt.pointer_provider = func(): return mouse
	rt._physics_process(0.0)
	check.call(rt.sim.aim.is_equal_approx(Vector2.DOWN) and rt.sim.player_bullets.size() == 1, "aims at the mouse, and its button fires")
	stick["aim_x"] = 1.0
	rt._physics_process(0.0)
	stick["aim_x"] = 0.0
	rt._physics_process(0.0)
	check.call(rt.sim.aim.is_equal_approx(Vector2.RIGHT), "after the right stick, a resting mouse does not aim")
	mouse["pos"] += Vector2(0, 1)
	rt._physics_process(0.0)
	check.call(rt.sim.aim.y > 0.9, "until it moves")
	for i in 120:
		rt._physics_process(0.0)
	await root.get_tree().process_frame
	rt.queue_free()


func test_pointer_on_a_scaled_screen() -> void:
	var shown := TextureRect.new()
	shown.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	check.call(ArcadeControls.pointer_on(shown).is_empty(), "no picture, no pointer")
	shown.texture = ImageTexture.create_from_image(Image.create(288, 304, false, Image.FORMAT_RGBA8))
	root.add_child(shown)
	shown.size = Vector2(1000, 608)
	var mouse := shown.get_local_mouse_position()
	var got: Vector2 = ArcadeControls.pointer_on(shown)["pos"]
	check.call(got.is_equal_approx((mouse - Vector2(212, 0)) / 2.0), "the margins do not count (%s, %s)" % [mouse, got])
	shown.queue_free()


func test_editor_makes_an_arena() -> void:
	var editor: Control = load("res://studios/arcade/editor/arcade_editor.gd").new()
	root.add_child(editor)
	editor.size = Vector2(1280, 690)
	await root.get_tree().process_frame
	editor._new_document("none")
	for i in 3:
		await root.get_tree().process_frame
	var def: Dictionary = editor.document["definition"]
	var canvas: LevelCanvas = editor._canvas
	check.call(editor._validate().is_empty() and ArcadeFormat.hints(def).is_empty(), "the starter arena is ready to play: %s" % ", ".join(editor._validate()))
	check.call(not editor._tool_buttons["grunt"].visible and editor._tool_buttons["steel"].visible and editor._arena_waves.visible and not editor._make_wave_button.visible, "only what fits an arena shows")
	check.call(editor._rules_box.get_children().all(func(r): return RuleRow.can_show(r.rule, r.library)), "every rule can be edited")
	# The whole square shows, and the pointer paints where it is.
	var map := canvas.level_rect(0, 0, 288, 288)
	check.call(Rect2(Vector2.ZERO, canvas.size).encloses(map) and map.size.x == map.size.y, "the map fits (%s in %s)" % [map, canvas.size])
	canvas.tool = "steel"
	canvas._on_left_press(canvas.level_to_screen(24, 280), false)
	canvas._drag = LevelCanvas.Drag.NONE
	check.call(def["blocks"].back() == {"type": "steel", "x": 16, "at": 272}, "a block lands under the pointer (%s)" % def["blocks"].back())
	canvas.tool = "grunt"
	canvas._on_left_press(canvas.level_to_screen(100, 100), false)
	check.call(def["enemies"].is_empty(), "enemies are not placed on the map")
	# Waves: add, change, move, delete.
	var panel: ArenaWavesPanel = editor._arena_waves
	editor.dirty = false
	panel.add_wave()
	check.call(def["waves"].size() == 7 and editor.dirty and editor._validate().is_empty(), "a wave is added")
	var spin: SpinBox = panel._rows.get_child(7).find_children("*", "SpinBox", true, false)[0]
	spin.value = 9
	check.call(def["waves"][6]["groups"][0]["count"] == 9 and is_instance_valid(spin) and not spin.is_queued_for_deletion(), "its count changes without losing the field")
	panel.move_wave(6, -1)
	check.call(def["waves"][5]["id"] == "wave-7", "it moves up")
	panel.remove_wave(5)
	check.call(def["waves"].size() == 6 and editor._validate().is_empty(), "and goes away")
	editor._start_playtest()
	check.call(editor._runtime != null and editor._runtime.sim is ArenaSim and not editor._right_panel.visible, "playtest starts with a big screen")
	await root.get_tree().process_frame
	editor._stop_playtest()
	check.call(editor._right_panel.visible, "and the rules come back")
	# Save, open, and back to a scrolling game.
	var doc: Dictionary = GamePackage.from_bytes(GamePackage.to_bytes(editor.document), PackedStringArray())
	editor._new_document()
	check.call(editor._tool_buttons["grunt"].visible and not editor._arena_waves.visible and editor._canvas_scroll.visible and editor._validate().is_empty(), "an up game shows its own controls")
	check.call(editor._open_document(doc, PackedStringArray()) and editor._still(), "the arena opens again")
	doc["definition"]["waves"][0]["groups"] = "many"
	check.call(not editor._open_document(doc, PackedStringArray()), "a broken one is refused")
	editor.queue_free()


func test_own_enemies_in_waves() -> void:
	var editor: Control = load("res://studios/arcade/editor/arcade_editor.gd").new()
	root.add_child(editor)
	await root.get_tree().process_frame
	editor._new_document("none")
	var sprite := SpriteFormat.new_sprite("Slime")
	var picture := SpriteFormat.new_image(16, 16)
	picture.fill(Color.GREEN)
	SpriteFormat.set_images(sprite, [picture])
	var def: Dictionary = editor.document["definition"]
	var id: String = editor._sprite_panel.add_role(sprite, "enemy", "zigzag")
	check.call(editor._canvas.tool == "select", "an own enemy is not a map tool here")
	def["waves"][0]["groups"][0]["type"] = id
	check.call(editor._validate().is_empty(), "it can be in a wave: %s" % ", ".join(editor._validate()))
	editor._sprite_panel.remove_type("enemy_types", id)
	check.call(def["waves"][0]["groups"][0]["type"] == "zigzag" and editor._validate().is_empty(), "taking it out leaves the built-in type")
	editor.queue_free()


# --- Inertia and backgrounds (settings of every arcade game) -------------------------

func test_inertia() -> void:
	for scroll in ["up", "none"]:
		var def := ArcadeFormat.default_definition(scroll)
		def["enemies"] = []
		if scroll == "none":
			def["waves"][0]["delay"] = 60
		var after := {}
		for level in ShooterBlocks.INERTIA:
			def["player"]["inertia"] = level
			var errors := ArcadeFormat.validate_definition(def)
			check.call(errors.is_empty(), "inertia %s is valid: %s" % [level, ", ".join(errors)])
			var sim := ArenaSim.new() if scroll == "none" else ShooterSim.new()
			sim.setup(def, BlockCompiler.new(ShooterBlocks.library_for(def)).compile(def["rules"]).program)
			for i in 40:
				sim.step({"x": 1.0})
			var let_go := sim.player_pos.x
			for i in 120:
				sim.step({})
			after[level] = sim.player_pos.x - let_go
			var stopped := sim.player_pos
			sim.step({})
			check.call(sim.player_pos == stopped, "%s: the ship comes to rest (%s)" % [level, scroll])
			for i in 200:
				sim.step({"x": 1.0})
			var at_edge := sim.player_pos.x
			check.call(at_edge == sim.field.x - 6 and sim.player_velocity.x == 0.0, "%s: the edge stops it (%s)" % [level, scroll])
			if level != "none":
				sim.step({"x": -1.0})
				check.call(sim.player_pos.x < at_edge, "%s: it leaves the edge at once" % level)
		check.call(after["none"] == 0.0 and after["light"] > 5.0 and after["medium"] > after["light"] and after["strong"] > after["medium"], "more inertia drifts further: %s" % after)
	var broken := ArcadeFormat.default_definition()
	broken["player"]["inertia"] = "endless"
	check.call(not ArcadeFormat.validate_definition(broken).is_empty(), "unknown inertia is refused")


func test_inertia_stops_at_blocks() -> void:
	var def := _definition([[["grunt", 1]]], {"delay": 60})
	def["player"]["inertia"] = "strong"
	def["blocks"] = [{"type": "steel", "x": 176, "at": 144}, {"type": "steel", "x": 176, "at": 128}]
	var sim := _sim(def)
	for i in 120:
		sim.step({"x": 1.0})
	check.call(sim.player_pos.x < 176.0 and sim.player_velocity.x == 0.0, "a drifting ship stops at a block")


func test_backgrounds() -> void:
	var def := ArcadeFormat.default_definition()
	def.erase("background")
	def["player"].erase("inertia")
	check.call(ArcadeFormat.validate_definition(def).is_empty() and GameBackground.new(def).is_standard(), "a game without the settings is valid and looks standard")
	for style in GameBackground.STYLES:
		def["background"] = {"style": style}
		check.call(ArcadeFormat.validate_definition(def).is_empty(), "%s is valid" % style)
		for layer in GameBackground.new(def)._layers(0) if style != "standard" else []:
			check.call(layer[0].get_image().get_used_rect().has_area(), "%s has a picture" % style)
	for wrong in ["grass", {"style": "lava"}, {"brightness": 0}, {"depth": 3}, {"sprite": 1}]:
		def["background"] = wrong
		check.call(not ArcadeFormat.validate_definition(def).is_empty(), "%s is refused" % str(wrong))
	def["background"] = {"sprite": "gone"}
	check.call(not AssetChecks.check_sprites({"definition": def}, ArcadeFormat.sprite_uses(def), "").is_empty(), "a missing background sprite is reported")


func test_background_in_editor() -> void:
	var editor: Control = load("res://studios/arcade/editor/arcade_editor.gd").new()
	root.add_child(editor)
	await root.get_tree().process_frame
	var sprite := SpriteFormat.new_sprite("Road")
	var picture := SpriteFormat.new_image(16, 8)
	picture.fill(Color.DIM_GRAY)
	SpriteFormat.set_images(sprite, [picture])
	for scroll in ["up", "right", "none"]:
		editor._new_document(scroll)
		var def: Dictionary = editor.document["definition"]
		editor._inertia_pick.item_selected.emit(2)
		check.call(def["player"]["inertia"] == "medium", "inertia is set (%s)" % scroll)
		editor._background_pick.item_selected.emit(1)
		check.call(def["background"]["style"] == "grass" and not editor._canvas.art.background.is_standard(), "grass is set (%s)" % scroll)
		editor._sprite_panel.add_role(sprite, "background", "")
		check.call(def["background"]["sprite"] == sprite["sprite_id"] and editor._background_pick.text == "My sprite" and editor._validate().is_empty(), "an own tile is used: %s" % ", ".join(editor._validate()))
		editor._start_playtest()
		check.call(editor._runtime != null, "it plays (%s)" % scroll)
		await root.get_tree().process_frame
		editor._stop_playtest()
		var doc: Dictionary = GamePackage.from_bytes(GamePackage.to_bytes(editor.document), PackedStringArray())
		check.call(editor._open_document(doc, PackedStringArray()) and editor._background_pick.text == "My sprite" and editor._inertia_pick.selected == 2, "both are saved (%s)" % scroll)
		editor._background_pick.item_selected.emit(6)
		def = editor.document["definition"]
		check.call(def["background"]["sprite"] == "" and def["background"]["style"] == "space" and editor.document["assets"]["sprites"].is_empty() \
				and editor._background_pick.item_count == GameBackground.STYLES.size(), "a built-in one replaces the own tile (%s)" % scroll)
	editor.queue_free()
