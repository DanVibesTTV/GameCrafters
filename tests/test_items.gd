extends RefCounted
## The game's own items: finding, carrying and using them, exits that need one,
## the inventory and the editor's list. run_tests.gd runs every test_* method.

const SCROLLS := [ScrollFrame.UP, ScrollFrame.RIGHT, ScrollFrame.NONE, ScrollFrame.WALK]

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


## A game with an item "item-1" (Key).
static func _game(scroll: String, levels := 1) -> Dictionary:
	var doc := ArcadeFormat.new_document("Items", scroll)
	var def: Dictionary = doc["definition"]
	GameItems.add(def)
	for i in levels - 1:
		GameLevels.add(def)
	GameLevels.open_level(def, "level-1")
	return doc


func _runtime(document: Dictionary) -> ShooterRuntime:
	var rt := ShooterRuntime.new()
	root.add_child(rt)
	var errors := rt.load_game(document["definition"], GameSession.new("test", true))
	check.call(errors.is_empty(), "the game loads: %s" % errors)
	rt.start()
	rt.set_physics_process(false)
	return rt


static func _rule(event: String, block: String, params := {}, condition = null) -> Dictionary:
	var out := {"event": event, "actions": [{"block": block, "params": params}]}
	if condition != null:
		out["condition"] = condition
	return out


func test_placed_items() -> void:
	for scroll in SCROLLS:
		var doc := _game(scroll)
		var def: Dictionary = doc["definition"]
		GameItems.place(def, "item-1", Vector2(60, 200))
		def["rules"].append(_rule("item_taken", "add_score", {"amount": 30}, {"block": "own_item_is", "params": {"item": "item-1"}}))
		def["rules"].append(_rule("every_second", "add_score", {"amount": 500}, {"block": "has_own_item", "params": {"item": "item-1", "count": 1}}))
		var ready := ArcadeFormat.prepare(GamePackage.from_bytes(GamePackage.to_bytes(doc), PackedStringArray()))
		check.call(ready.ok(), "an item can lie in the level (%s): %s" % [scroll, ready.errors])
		var rt := _runtime(ready.document)
		var sim := rt.sim
		rt.step_once({})
		check.call(sim.placed.size() == 1 and sim.items.is_empty(), "it waits there (%s)" % scroll)
		sim.player_pos = sim.item_pos(sim.placed[0])
		rt.step_once({})
		check.call(sim.placed.is_empty() and sim.items == {"item-1": 1} and sim.score == 30, "touching it picks it up (%s)" % scroll)
		for i in 60:
			rt.step_once({})
		check.call(sim.score == 530, "rules know that the player has it (%s)" % scroll)
		rt.restart()
		check.call(rt.sim.placed.size() == 1 and rt.sim.items.is_empty(), "a new game puts it back (%s)" % scroll)
		rt.free()


func test_giving_dropping_and_taking() -> void:
	for scroll in SCROLLS:
		var doc := _game(scroll)
		var def: Dictionary = doc["definition"]
		def["items"][0]["max"] = 3
		def["rules"].append(_rule("game_start", "give_own_item", {"item": "item-1", "count": 5}))
		def["rules"].append(_rule("every_second", "take_own_item", {"item": "item-1", "count": 2}))
		def["rules"].append(_rule("every_second", "drop_own_item", {"item": "item-1"}))
		var rt := _runtime(doc)
		var sim := rt.sim
		check.call(sim.items["item-1"] == 3, "a rule gives as many as fit (%s)" % scroll)
		sim._drop_powerup("item-1", sim.player_pos)
		sim.pickups[0]["pos"] = sim.player_pos
		rt.step_once({})
		check.call(sim.pickups.size() == 1, "more stay where they are (%s)" % scroll)
		for i in 59:
			rt.step_once({})
		check.call(sim.items["item-1"] <= 2 and sim.items["item-1"] >= 1, "a rule takes some away (%s): %s" % [scroll, sim.items])
		check.call(sim.pickups.any(func(p): return p["kind"] == "item-1"), "and drops one (%s)" % scroll)
		rt.free()


## Without an inventory, an item with a use is like a power-up.
func test_items_with_a_use() -> void:
	for scroll in SCROLLS:
		for bag in [false, true]:
			var doc := _game(scroll)
			var def: Dictionary = doc["definition"]
			def["items"][0]["use"] = "life"
			def["inventory"] = bag
			def["rules"].append(_rule("item_used", "add_score", {"amount": 7}))
			GameItems.place(def, "item-1", Vector2(60, 200))
			var rt := _runtime(doc)
			var sim := rt.sim
			sim.player_pos = sim.item_pos(sim.placed[0])
			rt.step_once({"bag": false})
			var lives: int = def["player"]["lives"]
			if not bag:
				check.call(sim.player_lives == lives + 1 and sim.items.is_empty() and sim.score == 7, "it works at once (%s)" % scroll)
				rt.step_once({"bag": true})
				check.call(rt.bag == null, "and there is no bag (%s)" % scroll)
				rt.free()
				continue
			check.call(sim.player_lives == lives and sim.items["item-1"] == 1, "it is kept for later (%s)" % scroll)
			rt.step_once({"bag": true})
			var tick := sim.tick
			for i in 30:
				rt.step_once({"bag": true})
			check.call(rt.bag != null and sim.tick == tick, "the game waits while the bag is open (%s)" % scroll)
			rt.step_once({"fire": true})
			check.call(rt.bag == null and sim.player_lives == lives + 1 and sim.items["item-1"] == 0 and sim.score == 7, "the fire button uses it (%s)" % scroll)
			rt.step_once({"fire": true})
			check.call(sim.player_bullets.is_empty() and not (sim is BrawlerSim and sim.player_state == "attack"), "without firing (%s)" % scroll)
			rt.step_once({"bag": true})
			rt.step_once({})
			rt.step_once({"bag": true})
			check.call(rt.bag == null, "the same button closes an empty bag (%s)" % scroll)
			rt.free()


func test_choosing_in_the_bag() -> void:
	var def: Dictionary = _game(ScrollFrame.UP)["definition"]
	for i in 6:
		GameItems.add(def)
	var bag := BagView.new()
	var counts := {}
	for item in def["items"]:
		counts[item["id"]] = 1
	counts["item-2"] = 0
	bag.setup(def, GameArt.new(def), Vector2(240, 320), counts)
	check.call(bag._ids.size() == 6 and bag.selected() == "item-1", "it shows what the player has")
	bag.step({})
	bag.step({"x": 1.0})
	bag.step({"x": 1.0})
	check.call(bag.selected() == "item-3", "one press is one step")
	bag.step({})
	bag.step({"y": 1.0})
	check.call(bag.selected() == "item-3", "no step into nothing")
	bag.step({"x": -1.0})
	bag.step({"y": 1.0})
	check.call(bag.selected() == "item-7", "down goes to the next row")
	bag.step({"fire": true})
	check.call(not bag.done and bag.used == "", "a key cannot be used by hand")
	bag.free()


func test_exits_that_need_an_item() -> void:
	for scroll in SCROLLS:
		for keeps in [false, true]:
			var doc := _game(scroll, 3)
			var def: Dictionary = doc["definition"]
			LevelExits.add(def, Vector2(100, 150))
			def["exits"][0].merge({"open": false, "needs": "item-1", "keeps": keeps, "to": "level-2"}, true)
			GameLevels.open_level(def, "level-2")
			LevelExits.add(def, Vector2(100, 150))
			def["exits"][0]["to"] = "level-1"
			GameLevels.open_level(def, "level-1")
			check.call("\n".join(ArcadeFormat.hints(def)).contains("players cannot find one"), "a key nobody can find is a hint (%s)" % scroll)
			GameItems.place(def, "item-1", Vector2(60, 200))
			check.call(ArcadeFormat.prepare(doc).ok() and not "\n".join(ArcadeFormat.hints(def)).contains("cannot find"), "a placed one is fine (%s)" % scroll)
			var rt := _runtime(doc)
			var said := []
			rt.game_event.connect(func(e): said.append(e.data.get("text", "")))
			_push(rt)
			check.call(not rt.sim.is_over() and said.count("NEEDS KEY") == 1, "a locked exit says what it needs (%s): %s" % [scroll, said])
			rt.sim.player_pos = rt.sim.item_pos(rt.sim.placed[0])
			rt.step_once({})
			_push(rt)
			check.call(rt.sim.exit_to == "level-2" and rt.sim.items["item-1"] == int(keeps), "the key opens it (%s, %s)" % [scroll, keeps])
			_to_next(rt)
			check.call(rt.level_id == "level-2" and rt.sim.items["item-1"] == int(keeps), "items go along (%s)" % scroll)
			_push(rt)
			_to_next(rt)
			check.call(rt.level_id == "level-1" and rt.sim.exits[0]["open"] and rt.sim.placed.is_empty(), "back there, the exit is still open and the key gone (%s)" % scroll)
			rt.restart()
			check.call(not rt.sim.exits[0]["open"] and rt.sim.placed.size() == 1, "a new game locks it again (%s)" % scroll)
			rt.free()


## Takes the player to the first exit and into it.
static func _push(rt: ShooterRuntime) -> void:
	for i in 20:
		if not rt.sim.is_over():
			rt.sim.player_pos = rt.sim.exit_pos(rt.sim.exits[0])
			rt.sim.player_invulnerable = 10
			rt.step_once({"y": -1.0 if rt.frame.walking else 0.0})


static func _to_next(rt: ShooterRuntime) -> void:
	for i in 400:
		if rt.sim.is_over():
			rt.step_once({"fire": i % 2 == 0})


func test_crates_hold_own_items() -> void:
	var doc := _game(ScrollFrame.WALK)
	var def: Dictionary = doc["definition"]
	def["props"].append({"type": "crate", "x": 100, "y": 190, "holds": "item-1"})
	check.call(ArcadeFormat.prepare(doc).ok(), "a crate can hold an own item")
	var rt := _runtime(doc)
	var sim: BrawlerSim = rt.sim
	sim._hit_prop(sim.props[0], 9)
	sim._freeze = 0
	sim.player_pos = Vector2(100, 190)
	rt.step_once({})
	check.call(sim.items == {"item-1": 1}, "smashing it gives it to the player")
	rt.free()
	GameItems.remove(def, "item-1")
	check.call(def["props"][-1]["holds"] == "" and ArcadeFormat.prepare(doc).ok(), "an item that is gone is in no crate")


## The map draws every crate, also one with an own item in it.
func test_crates_with_own_items_on_the_map() -> void:
	var editor: Control = load("res://studios/arcade/editor/arcade_editor.gd").new()
	root.add_child(editor)
	editor._new_document(ScrollFrame.WALK)
	editor._items.add_item()
	var doc: Dictionary = editor.document.duplicate(true)
	doc["definition"]["props"] = [{"type": "crate", "x": 100, "y": 190, "holds": "item-1"}, {"type": "barrel", "x": 140, "y": 190, "holds": "snack"}]
	var errors := ErrorCounter.new()
	OS.add_logger(errors)
	editor._open_document(doc, PackedStringArray(), "a game")
	editor._canvas.size = Vector2(700, 600)
	editor._canvas.queue_redraw()
	for i in 3:
		await root.get_tree().process_frame
	OS.remove_logger(errors)
	check.call(errors.texts.is_empty(), "a crate with an own item can be drawn: %s" % errors.texts)
	editor.free()


class ErrorCounter extends Logger:
	var texts := PackedStringArray()

	func _log_error(_function: String, _file: String, _line: int, code: String, rationale: String, _editor_notify: bool, _error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		texts.append(rationale if rationale != "" else code)


## The last enemy may drop the key, so the level does not end at once.
func test_items_in_sight_at_the_end() -> void:
	for scroll in SCROLLS:
		for full in [false, true]:
			var doc := _game(scroll)
			if full:
				doc["definition"]["items"][0].merge({"start": 1, "max": 1}, true)
			var rt := _runtime(doc)
			var sim := rt.sim
			sim.placed.append({"id": "p", "item": "item-1", "x": 60, "y": 200, "at": 150})
			sim.level_complete_sent = true
			sim.distance = sim.level_length - 320 if sim is BrawlerSim else 0.0
			if sim is BrawlerSim:
				sim.placed[0]["x"] = int(sim.distance) + 60
			sim._win_by_rule()
			sim._finish()
			check.call(sim.is_over() == full, "the level waits for an item, unless the player has enough (%s, %s)" % [scroll, full])
			rt.free()


func test_items_at_the_start() -> void:
	var doc := _game(ScrollFrame.NONE)
	doc["definition"]["items"][0].merge({"start": 5, "max": 2}, true)
	var rt := _runtime(doc)
	check.call(rt.sim.items == {"item-1": 2}, "a game can begin with items")
	rt.free()


func test_broken_items_are_refused() -> void:
	var broken := {
		"a list that is none": func(d): d["items"] = {},
		"two items with one id": func(d): d["items"].append(d["items"][0]),
		"an unknown look": func(d): d["items"][0]["look"] = "sword",
		"an unknown use": func(d): d["items"][0]["use"] = "explode",
		"an item without a count": func(d): d["items"][0].erase("max"),
		"the id of a power-up": func(d): d["items"][0]["id"] = "bomb",
		"a broken inventory": func(d): d["inventory"] = 3,
		"an unknown item in the level": func(d): d["placed_items"][0]["item"] = "item-9",
		"an item without a place": func(d): d["placed_items"][0].erase("at"),
		"an item far away": func(d): d["placed_items"][0]["at"] = 99999,
		"a missing sprite": func(d): d["items"][0]["sprite"] = "nothing",
		"a rule about an unknown item": func(d): d["rules"].append(_rule("game_start", "give_own_item", {"item": "item-9", "count": 1})),
		"an exit with an unknown item": func(d): d["exits"][0]["needs"] = "item-9",
	}
	for what in broken:
		var doc := _game(ScrollFrame.UP, 2)
		GameItems.place(doc["definition"], "item-1", Vector2(60, 200))
		LevelExits.add(doc["definition"], Vector2(100, 150))
		check.call(ArcadeFormat.prepare(doc).ok(), "fine before: %s" % ArcadeFormat.prepare(doc).errors)
		broken[what].call(doc["definition"])
		check.call(not ArcadeFormat.prepare(doc).ok(), "%s is refused" % what)


func test_items_in_the_editor() -> void:
	for scroll in SCROLLS:
		var editor: Control = load("res://studios/arcade/editor/arcade_editor.gd").new()
		root.add_child(editor)
		editor._new_document(scroll)
		editor._add_level()
		editor._open_level("level-1")
		await root.get_tree().process_frame
		var def: Dictionary = editor.document["definition"]
		var canvas: LevelCanvas = editor._canvas
		canvas.size = Vector2(700, 600)
		editor._items.add_item()
		check.call(def["items"].size() == 1 and canvas.tool == "item" and canvas.item == "item-1", "a new item is ready to place (%s)" % scroll)
		var at: Vector2 = canvas.stage_to_screen(Vector2(130, 200)) if canvas is StageCanvas else canvas.level_to_screen(60, 60)
		_mouse(canvas, at, true)
		_mouse(canvas, at, false)
		check.call(def["placed_items"].size() == 1 and canvas.placed == 0 and editor._validate().is_empty(), "a click places it (%s): %s" % [scroll, editor._validate()])
		editor._use_select_tool()
		var was: int = def["placed_items"][0]["x"]
		_mouse(canvas, at - Vector2(0, 5), true)
		var move := InputEventMouseMotion.new()
		move.position = at + Vector2(30, 25)
		move.button_mask = MOUSE_BUTTON_MASK_LEFT
		canvas._gui_input(move)
		_mouse(canvas, move.position, false)
		check.call(def["placed_items"][0]["x"] > was, "it can be dragged (%s)" % scroll)
		LevelExits.add(def, Vector2(200, 150))
		canvas.changed.emit()
		canvas.select_exit(0)
		check.call(canvas.placed == -1, "one thing is selected at a time (%s)" % scroll)
		editor._exits.open_with("item-1")
		check.call(def["exits"][0]["needs"] == "item-1" and not def["exits"][0]["open"] and editor._exits._keeps.visible, "an exit can need it (%s)" % scroll)
		check.call(editor._exits._opens.get_item_text(editor._exits._opens.selected) == "With: Key", "and the panel says so (%s)" % scroll)
		var row: RuleRow = editor._rules_box.find_children("*", "RuleRow", true, false).filter(func(r): return not r.is_queued_for_deletion())[0]
		check.call(row.choices["item"] == [{"id": "item-1", "label": "Key"}], "rules can name it (%s)" % scroll)
		editor._items.select("item-1")
		editor._items._pick_look(3)
		check.call(def["items"][0]["name"] == "Key card" and def["items"][0]["look"] == "card", "the name goes with the look (%s)" % scroll)
		editor._items._inventory.button_pressed = true
		check.call(def["inventory"], "the inventory is one click (%s)" % scroll)
		editor._items.remove_item("item-1")
		check.call(def["items"].is_empty() and def["placed_items"].is_empty() and canvas.tool == "select", "a removed item is gone from the map (%s)" % scroll)
		check.call("\n".join(editor._validate()).contains("needs an item that no longer exists"), "an exit that needs it is a problem (%s)" % scroll)
		editor._exits.open_with("")
		check.call(editor._validate().is_empty(), "that is easy to fix (%s): %s" % [scroll, editor._validate()])
		editor.queue_free()
		await root.get_tree().process_frame


static func _mouse(canvas: Control, at: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = at
	event.pressed = down
	canvas._gui_input(event)


func test_own_sprites_as_items() -> void:
	var editor: Control = load("res://studios/arcade/editor/arcade_editor.gd").new()
	root.add_child(editor)
	editor._new_document(ScrollFrame.UP)
	editor._items.add_item()
	var sprite := SpriteFormat.new_sprite("Lamp")
	var drawing := SpriteFormat.new_image(16, 16)
	drawing.fill(Color.RED)
	SpriteFormat.set_images(sprite, [drawing])
	editor._sprite_panel._saved = [sprite]
	editor._items._show_settings()
	editor._items._pick_look(GameItems.LOOKS.size())
	var doc: Dictionary = editor.document
	check.call(doc["definition"]["items"][0]["sprite"] == sprite["sprite_id"] and doc["assets"]["sprites"].has(sprite["sprite_id"]), "an item can look like an own sprite, which travels with the game")
	check.call(ArcadeFormat.prepare(doc).ok(), "and is valid: %s" % ArcadeFormat.prepare(doc).errors)
	editor._items._pick_look(0)
	check.call(not doc["assets"]["sprites"].has(sprite["sprite_id"]), "a sprite nothing uses is dropped")
	editor.queue_free()
	await root.get_tree().process_frame
