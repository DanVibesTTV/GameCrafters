extends RefCounted
## Tests for games with several levels and the map between them (arcade format
## v16): the format, what goes along to the next level, the runtime, the map and
## the editor. run_tests.gd runs every test_* method here.

const EDITOR := preload("res://studios/arcade/editor/arcade_editor.gd")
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


## A game with [param count] levels, the first one open.
static func _game(scroll: String, count: int) -> Dictionary:
	var doc := ArcadeFormat.new_document("Levels", scroll)
	var def: Dictionary = doc["definition"]
	for i in count - 1:
		GameLevels.add(def)
	GameLevels.open_level(def, "level-1")
	return doc


static func _runtime(doc: Dictionary, parent: Node, start := "") -> ShooterRuntime:
	var rt := ShooterRuntime.new()
	rt.controls_provider = func(): return {}
	rt.start_level = start
	parent.add_child(rt)
	rt.assets = doc.get("assets", {})
	var errors := rt.load_game(doc["definition"], GameSession.new("levels", true))
	if not errors.is_empty():
		printerr(errors)
	rt.start()
	rt.set_physics_process(false)
	return rt


## Wins the level now running and waits for the map or the end.
static func _win(rt: ShooterRuntime) -> void:
	rt.sim._end("win")
	for i in ShooterRuntime.LEVEL_END_TICKS + 1:
		if rt.map == null and rt.lifecycle.is_in(GameLifecycle.State.RUNNING):
			rt.step_once({})


## Two presses on the map: past the walk, and into the level.
static func _go_on(rt: ShooterRuntime) -> void:
	for fire in [false, true, false, true]:
		rt.step_once({"fire": fire})


# --- Format -------------------------------------------------------------------------

func test_one_level_is_stored_as_before() -> void:
	for scroll in SCROLLS:
		var doc := ArcadeFormat.new_document("Old", scroll)
		doc["format_version"] = 15
		var result := ArcadeFormat.prepare(doc)
		check.call(result.ok() and result.document["definition"] == doc["definition"], "a v15 game opens unchanged (%s)" % scroll)
		check.call(GameLevels.level_definition(doc["definition"], "level-1") == doc["definition"], "its only level is the game itself")
		check.call(GameLevels.label(doc["definition"], 0) == "Level 1" and GameLevels.next_of(doc["definition"], "level-1") == "", "and nothing follows")


func test_levels_survive_saving() -> void:
	for scroll in SCROLLS:
		var doc := _game(scroll, 3)
		var def: Dictionary = doc["definition"]
		var result := ArcadeFormat.prepare(doc)
		check.call(result.ok(), "three levels are valid (%s): %s" % [scroll, result.errors])
		check.call(ArcadeFormat.hints(def).size() <= 1, "without strange hints (%s): %s" % [scroll, ArcadeFormat.hints(def)])
		GameLevels.open_level(def, "level-3")
		def["player"]["x"] = 77
		def["levels"][2]["name"] = "The end"
		var errors := PackedStringArray()
		var back := ArcadeFormat.prepare(GamePackage.from_bytes(GamePackage.to_bytes(GameLevels.saved(doc)), errors))
		check.call(errors.is_empty() and back.ok(), "they survive saving (%s): %s" % [scroll, back.errors])
		var again: Dictionary = back.document["definition"]
		check.call(GameLevels.open_id(again) == "level-1" and GameLevels.open_id(def) == "level-3", "a file starts with the first level, and the editor stays where it is")
		check.call(int(again["player"]["x"]) != 77 and int(GameLevels.level_definition(again, "level-3")["player"]["x"]) == 77, "each level has a start of its own")
		check.call(again["levels"][2]["name"] == "The end", "and its name")


func test_numbers() -> void:
	var def: Dictionary = _game(ScrollFrame.UP, 5)["definition"]
	var numbers := func(): return range(5).map(func(i): return GameLevels.number(def, i))
	check.call(numbers.call() == ["1-1", "1-2", "1-3", "2-1", "2-2"], "worlds of three")
	def["map"]["per_world"] = 9
	check.call(numbers.call() == ["1-1", "1-2", "1-3", "1-4", "1-5"], "worlds of nine")
	def["map"]["numbering"] = "plain"
	check.call(numbers.call() == ["1", "2", "3", "4", "5"], "plain numbers")
	def["levels"][1]["name"] = "Harbor"
	check.call(GameLevels.label(def, 1) == "Level 2: Harbor", "with a name")


func test_changing_the_list() -> void:
	var def: Dictionary = _game(ScrollFrame.UP, 3)["definition"]
	var ids := func(): return def["levels"].map(func(l): return l["id"])
	def["enemies"].append({"type": "tank", "x": 40, "at": 500})
	GameLevels.move(def, "level-1", 1)
	check.call(GameLevels.next_of(def, ids.call()[0]) == "level-1" and def["enemies"].size() == 1, "a moved level keeps its content")
	GameLevels.open_level(def, "level-1")
	var made := GameLevels.copy(def)
	check.call(ids.call().find(made) == ids.call().find("level-1") + 1 and def["enemies"].size() == 1, "a copy comes right after its level")
	def["enemies"].clear()
	GameLevels.open_level(def, "level-1")
	check.call(def["enemies"].size() == 1, "and is independent of it")
	check.call(GameLevels.check_shape(def).is_empty(), "the levels are still one line")
	for id in ids.call().filter(func(i): return i != "level-1"):
		GameLevels.remove(def, id)
	check.call(not def.has("levels") and not def.has("map") and def["enemies"].size() == 1, "the last level left is a normal game again")
	GameLevels.add(def)
	GameLevels.remove(def, GameLevels.open_id(def))
	check.call(not def.has("levels") and def["enemies"].size() == 1, "also when the open level is removed")
	for i in GameLevels.MAX_LEVELS + 3:
		GameLevels.add(def)
	check.call(def["levels"].size() == GameLevels.MAX_LEVELS, "there is a limit")


func test_broken_levels_are_refused() -> void:
	var broken := {
		"levels that are no list": func(d): d["levels"] = {},
		"no levels": func(d): d["levels"] = [],
		"two open levels": func(d): d["levels"][1].erase("data"),
		"no open level": func(d): d["levels"][0]["data"] = d["levels"][1]["data"],
		"two levels with one id": func(d): d["levels"][1]["id"] = "level-1",
		"a loop": func(d): d["levels"][2]["next"] = ["level-1"],
		"a gap": func(d): d["levels"][0]["next"] = [],
		"no map settings": func(d): d.erase("map"),
		"an unknown numbering": func(d): d["map"]["numbering"] = "roman",
		"ten levels in a world": func(d): d["map"]["per_world"] = 10,
		"a level without a start": func(d): d["levels"][1]["data"].erase("start"),
		"a level without rules": func(d): d["levels"][1]["data"].erase("rules"),
		"a level of another genre": func(d): d["levels"][1]["data"]["field"]["scroll"] = "right",
		"a level without enemies": func(d): d["levels"][1]["data"].erase("enemies"),
		"a level that is too short": func(d): d["levels"][1]["data"]["field"]["level_length"] = 10,
	}
	for what in broken:
		var doc := _game(ScrollFrame.UP, 3)
		broken[what].call(doc["definition"])
		check.call(not ArcadeFormat.prepare(doc).ok(), "%s is refused" % what)
	var doc := _game(ScrollFrame.UP, 3)
	doc["definition"]["levels"][1]["data"]["field"]["level_length"] = 10
	check.call(ArcadeFormat.prepare(doc).errors[0].begins_with("Level 1-2: "), "a problem names its level")
	doc["definition"]["player"]["lives"] = 0
	check.call(Array(ArcadeFormat.prepare(doc).errors).filter(func(e): return e.contains("life")).size() == 1, "a problem of the whole game is said once")


func test_rules_belong_to_the_game_or_a_level() -> void:
	var def: Dictionary = _game(ScrollFrame.UP, 1)["definition"]
	var shared: int = def["rules"].size()
	def["waves"].append(ShooterBlocks.default_wave("wave-1", "First"))
	def["enemies"].append({"type": "grunt", "x": 100, "at": 400, "wave": "wave-1"})
	def["rules"].push_front({"event": "wave_destroyed", "condition": {"block": "not", "children": [{"block": "wave_is", "params": {"wave": "wave-1"}}]},
		"actions": [{"block": "add_score", "params": {"amount": 5}}]})
	def["rules"].push_front({"event": "level_start", "level_only": true, "actions": [{"block": "add_score", "params": {"amount": 7}}]})
	GameLevels.add(def)
	check.call(def["rules"].size() == shared, "a new level has the game's rules, not those of the level before")
	check.call(ArcadeFormat.validate_definition(def).is_empty(), "and is valid: %s" % ArcadeFormat.validate_definition(def))
	def["rules"][0]["actions"][0]["params"]["amount"] = 12345
	GameLevels.open_level(def, "level-1")
	check.call(def["rules"].size() == shared + 2 and def["rules"][0]["actions"][0]["params"]["amount"] == 12345, "a change to a game rule counts everywhere")
	check.call(def["rules"][-2].get("level_only", false) and def["rules"][-1]["event"] == "wave_destroyed", "the level's own rules come after them, in their order")
	GameLevels.open_level(def, "level-2")
	def["rules"].append({"event": "game_start", "level_only": true, "actions": [{"block": "add_lives", "params": {"amount": 1}}]})
	check.call("\n".join(ArcadeFormat.hints(def)).contains("Level 1-2: \"Game starts\""), "\"Game starts\" in a later level is a hint")


func test_songs_per_level() -> void:
	var doc := _game(ScrollFrame.UP, 1)
	var def: Dictionary = doc["definition"]
	MusicPanel.apply_default(doc)
	GameLevels.add(def)
	MusicPanel._set_song(doc, BuiltinSongs.pixel_cafe())
	check.call(doc["assets"]["songs"].size() == 2, "each level can have its own song")
	check.call(ArcadeFormat.prepare(doc).ok(), "a game rule may play a section only one song has: %s" % ArcadeFormat.prepare(doc).errors)
	def["rules"].append({"event": "level_start", "level_only": true, "actions": [{"block": "play_music_section", "params": {"section": "victory", "switch": "now"}}]})
	check.call("\n".join(ArcadeFormat.prepare(doc).errors).contains("Level 1-2: Rule"), "a rule of the level may not")
	def["rules"].pop_back()
	def["rules"][0]["actions"] = [{"block": "play_music_section", "params": {"section": "nowhere", "switch": "now"}}]
	check.call("\n".join(ArcadeFormat.prepare(doc).errors).contains("Rule 1 plays music section \"nowhere\""), "a section no song has is reported")
	def["rules"].pop_front()
	var rt := _runtime(doc, root)
	check.call(rt.music.song["title"] == "Neon Run", "the first level plays its song")
	_win(rt)
	_go_on(rt)
	check.call(rt.music.song["title"] == "Pixel Café" and rt.music.current_section == "intro", "the second one its own")
	rt.restart()
	rt.start()
	check.call(rt.music.song["title"] == "Neon Run", "and a new game the first again")
	rt.free()
	GameLevels.remove(def, "level-2")
	MusicPanel.drop_unused(doc)
	check.call(doc["assets"]["songs"].size() == 1, "a deleted level takes its song along")


# --- Playing ------------------------------------------------------------------------

func test_playing_through_the_levels() -> void:
	for scroll in SCROLLS:
		var doc := _game(scroll, 3)
		var def: Dictionary = doc["definition"]
		def["rules"].append({"event": "game_start", "actions": [{"block": "add_var", "params": {"var": "games", "value": 1}}]})
		def["rules"].append({"event": "level_start", "actions": [{"block": "add_var", "params": {"var": "levels", "value": 1}}]})
		var rt := _runtime(doc, root)
		var over := []
		rt.finished.connect(func(r): over.append(r))
		var types := []
		rt.game_event.connect(func(e): types.append(e.type))
		rt.sim.score = 1200
		rt.sim.player_lives = 2
		rt.sim.weapon = "double"
		_win(rt)
		check.call(rt.map != null and over.is_empty() and not rt.view.visible, "the map comes after a level (%s)" % scroll)
		check.call(&"level_over" in types and not &"game_over" in types, "and the game is not over")
		rt.step_once({"fire": true})
		check.call(not rt.map.arrived(), "a button held since the level does nothing")
		_go_on(rt)
		check.call(rt.map == null and rt.level_id == "level-2" and rt.view.visible, "fire starts the next level (%s)" % scroll)
		check.call(rt.sim.score == 1200 and rt.sim.player_lives == 2 and rt.sim.weapon == "double", "score, lives and weapon go along")
		check.call(rt.sim.interpreter.variables == {"games": 1.0, "levels": 2.0}, "so do variables, and the game starts once: %s" % rt.sim.interpreter.variables)
		_win(rt)
		for i in LevelMapView.WAIT + LevelMapView.WAY:
			rt.step_once({})
		check.call(rt.map.arrived(), "the player walks by itself")
		rt.step_once({"fire": true})
		check.call(rt.level_id == "level-3", "then one press is enough")
		_win(rt)
		check.call(over.size() == 1 and over[0]["outcome"] == "win" and over[0]["level"] == "1-3" and rt.map == null, "the last level ends the game (%s)" % scroll)
		rt.restart()
		rt.start()
		check.call(rt.level_id == "level-1" and rt.sim.score == 0 and rt.sim.interpreter.variables == {"games": 1.0, "levels": 1.0}, "a new game starts at the beginning")
		rt.sim._end("lose")
		rt.step_once({})
		check.call(over.size() == 2 and over[1]["outcome"] == "lose" and over[1]["level"] == "1-1", "losing ends it at once")
		rt.free()


func test_pausing_and_leaving_the_map() -> void:
	var rt := _runtime(_game(ScrollFrame.UP, 2), root)
	_win(rt)
	check.call(rt.pause() and rt.map != null and rt.resume(), "the map can be paused")
	check.call(rt.restart() and rt.map == null and rt.view.visible, "a restart leaves the map")
	rt.start()
	_win(rt)
	rt.unload()
	check.call(rt.map == null and rt.lifecycle.is_in(GameLifecycle.State.UNLOADED), "so does unloading")
	rt.free()


func test_starting_at_a_level() -> void:
	var rt := _runtime(_game(ScrollFrame.WALK, 3), root, "level-3")
	check.call(rt.level_id == "level-3" and rt.sim.last_level, "a playtest can start at any level")
	rt.free()


func test_places_on_the_map() -> void:
	for scroll in SCROLLS:
		var doc := _game(scroll, 9)
		var def: Dictionary = doc["definition"]
		var screen := ScrollFrame.new(def).screen_size()
		for per_world in range(1, 10):
			def["map"]["per_world"] = per_world
			for index in 9:
				var spots := LevelMapView.places(def, index, screen).values()
				var inside := Rect2(Vector2.ZERO, screen)
				check.call(spots.size() > index % per_world and spots.all(func(s): return inside.encloses(Rect2(s - LevelMapView.TILE / 2.0, LevelMapView.TILE))), "every level is on the screen (%s, %d)" % [scroll, per_world])
				for i in spots.size() - 1:
					check.call(absf(spots[i].x - spots[i + 1].x) >= LevelMapView.TILE.x or absf(spots[i].y - spots[i + 1].y) >= LevelMapView.TILE.y + 4, "and none covers the next")


# --- Editor -------------------------------------------------------------------------

func _editor(scroll: String) -> Control:
	var editor: Control = EDITOR.new()
	root.add_child(editor)
	editor.size = Vector2(1280, 690)
	await _frames(2)
	editor._new_document(scroll)
	await _frames(2)
	return editor


func _frames(n: int) -> void:
	for i in n:
		await root.get_tree().process_frame


func _rows(editor: Control) -> Array:
	return editor._rules_box.get_children().filter(func(r): return not r.is_queued_for_deletion())


func test_editor() -> void:
	for scroll in SCROLLS:
		var editor := await _editor(scroll)
		var def: Dictionary = editor.document["definition"]
		check.call(not editor._level_bar.visible and editor._first_add.is_visible_in_tree(), "one level needs no bar, only \"+ Level\" (%s)" % scroll)
		var before: Dictionary = def["field"].duplicate()
		var waves: int = def["waves"].size()
		editor._add_level()
		await _frames(2)
		check.call(editor.dirty and editor._level_bar._chips.get_child_count() == 2 and editor._level_bar.visible and not editor._first_add.visible, "\"+ Level\" adds one (%s)" % scroll)
		check.call(editor._validate().is_empty(), "both levels are ready to play (%s): %s" % [scroll, editor._validate()])
		editor._open_level("level-1")
		check.call(def["field"] == before and def["waves"].size() == waves, "the first one is as it was")
		editor._open_level("level-2")
		editor._toggle_playtest()
		check.call(editor._runtime != null and editor._runtime.level_id == "level-2" and not editor._level_bar.visible, "a playtest starts at the open level")
		await _frames(2)
		check.call(editor._playtest_info.text.contains("Level 1-2"), "and shows which one it is")
		editor._toggle_playtest()
		check.call(editor._level_bar.visible, "the levels are back after it")
		editor._level_map.open(editor.document)
		await _frames(2)
		check.call(editor._level_map._rows.get_child_count() == 2, "the level map lists both")
		editor._copy_level("level-1")
		check.call(def["levels"].size() == 3 and def["waves"].size() == waves and editor._level_map._rows.get_child_count() == 3, "a level can be copied")
		editor._remove_level("level-2")
		editor._remove_level(GameLevels.open_id(def))
		check.call(not GameLevels.has_levels(def) and not editor._level_map.visible and editor._validate().is_empty(), "back to one level (%s)" % scroll)
		editor.queue_free()
		await _frames(1)


func test_rules_in_the_editor() -> void:
	var editor := await _editor(ScrollFrame.UP)
	var def: Dictionary = editor.document["definition"]
	editor._add_level()
	editor._open_level("level-1")
	var rows := _rows(editor)
	var own: Array = rows.filter(func(r): return r.level_fixed)
	check.call(own.size() == 2 and own[0].index == rows.size() - 2, "rules about a wave or section are the level's own")
	check.call(rows[editor._shared_shown - 1]._down.disabled and own[0]._up.disabled and not own[0]._down.disabled, "rules cannot be moved between both groups")
	var rule: Dictionary = rows[0].rule
	rows[0].level_only_toggled.emit(true)
	await _frames(2)
	check.call(is_same(def["rules"][-1], rule) or def["rules"].any(func(r): return is_same(r, rule)) and def["rules"].find(rule) >= editor._shared_shown, "a rule can be made the level's own")
	editor._open_level("level-2")
	check.call(not def["rules"].has(rule), "then the others do not have it")
	editor._add_rule()
	check.call(_rows(editor).size() == def["rules"].size(), "a new rule shows up")
	editor.queue_free()
	await _frames(1)


func test_own_types_leave_every_level() -> void:
	var editor := await _editor(ScrollFrame.UP)
	var def: Dictionary = editor.document["definition"]
	var sprite := SpriteFormat.new_sprite("Slime")
	var img := SpriteFormat.new_image(16, 16)
	img.fill(Color.GREEN)
	SpriteFormat.set_images(sprite, [img])
	var id: String = editor._sprite_panel.add_role(sprite, "enemy", "tank")
	def["enemies"].append({"type": id, "x": 100, "at": 700})
	editor._add_level()
	editor._sprite_panel.remove_type("enemy_types", id)
	editor._open_level("level-1")
	check.call(def["enemies"][-1]["type"] == "tank" and editor._validate().is_empty(), "an own enemy also leaves the levels that are not open: %s" % editor._validate())
	editor.queue_free()
	await _frames(1)


func test_the_draft_keeps_the_levels() -> void:
	var editor := await _editor(ScrollFrame.WALK)
	editor._add_level()
	editor._write_draft()
	editor._restore_draft()
	var def: Dictionary = editor.document["definition"]
	check.call(def["levels"].size() == 2 and GameLevels.open_id(def) == "level-1", "a draft brings all levels back")
	editor.dirty = false
	editor.queue_free()
	await _frames(1)
	DirAccess.remove_absolute(EDITOR.DRAFT_FILE)


func test_a_level_opens_at_its_start() -> void:
	var editor := await _editor(ScrollFrame.WALK)
	editor._add_level()
	editor._open_level("level-1")
	await _frames(2)
	check.call(editor._canvas.max_view_bottom() > 500 and editor._canvas.view_bottom == 0, "a longer level than the last one shows its start: %s" % editor._canvas.view_bottom)
	editor.queue_free()
	await _frames(1)


# --- Exits and the grid ---------------------------------------------------------------

## A game with four levels and an exit from the first to the third one.
static func _exit_game(scroll: String, open := true) -> Dictionary:
	var doc := _game(scroll, 4)
	var def: Dictionary = doc["definition"]
	LevelExits.add(def, Vector2(100, 150) if scroll != ScrollFrame.NONE else Vector2(40, 40))
	def["exits"][0]["open"] = open
	def["exits"][0]["to"] = "level-3"
	return doc


## Takes the player to the first exit and into it.
static func _leave(rt: ShooterRuntime, ticks := 20) -> void:
	var exit: Dictionary = rt.sim.exits[0]
	rt.sim.player_pos = rt.sim.exit_pos(exit)
	for i in ticks:
		if not rt.sim.is_over():
			rt.step_once({"y": (-1.0 if exit["top"] else 1.0) if rt.frame.walking else 0.0})


func test_exits_lead_to_another_level() -> void:
	for scroll in SCROLLS:
		var doc := _exit_game(scroll)
		var def: Dictionary = doc["definition"]
		def["rules"].append({"event": "exit_taken", "condition": {"block": "exit_is", "params": {"exit": "exit-1"}}, "actions": [{"block": "add_score", "params": {"amount": 70}}]})
		var result := ArcadeFormat.prepare(doc)
		check.call(result.ok(), "a level can have an exit (%s): %s" % [scroll, result.errors])
		var errors := PackedStringArray()
		var back := ArcadeFormat.prepare(GamePackage.from_bytes(GamePackage.to_bytes(GameLevels.saved(doc)), errors))
		check.call(back.ok() and back.document["definition"]["exits"][0]["to"] == "level-3", "that survives saving (%s): %s" % [scroll, back.errors])
		var rt := _runtime(back.document, root)
		_leave(rt)
		check.call(rt.sim.outcome == "win" and rt.sim.score == 70, "the player leaves through it, and a rule can count that (%s)" % scroll)
		for i in ShooterRuntime.EXIT_TICKS:
			rt.step_once({})
		check.call(rt.map != null and rt.map._shortcuts == [["level-1", "level-3"]], "the map shows the shortcut (%s)" % scroll)
		_go_on(rt)
		check.call(rt.level_id == "level-3" and rt.sim.score == 70 and rt.sim.exits.is_empty(), "and leads to the third level (%s)" % scroll)
		_win(rt)
		_go_on(rt)
		check.call(rt.level_id == "level-4" and rt._done == ["level-1", "level-3"], "from there the game goes on")
		rt.restart()
		check.call(rt._done.is_empty() and rt.level_id == "level-1", "a new game forgets the way")
		rt.start()
		_win(rt)
		_go_on(rt)
		check.call(rt.level_id == "level-2", "winning still leads to the second level")
		rt.free()


func test_the_last_level_can_have_an_exit() -> void:
	var doc := _game(ScrollFrame.UP, 2)
	var def: Dictionary = doc["definition"]
	GameLevels.open_level(def, "level-2")
	LevelExits.add(def, Vector2(60, 100))
	var rt := _runtime(doc, root, "level-2")
	_leave(rt)
	for i in ShooterRuntime.EXIT_TICKS:
		rt.step_once({})
	_go_on(rt)
	check.call(rt.level_id == "level-1", "an exit leads back from the last level")
	rt.free()


func test_locked_exits() -> void:
	for scroll in SCROLLS:
		var doc := _exit_game(scroll, false)
		doc["definition"]["rules"].append({"event": "every_second", "actions": [{"block": "open_exit", "params": {"exit": "exit-1"}}]})
		var rt := _runtime(doc, root)
		var types := []
		rt.game_event.connect(func(e): types.append(e.type))
		_leave(rt)
		check.call(not rt.sim.is_over() and rt.sim.exit_to == "", "a locked exit keeps the player in (%s)" % scroll)
		for i in 40:
			rt.step_once({})
		check.call(types.count(&"exit_opened") == 1, "a rule opens it (%s)" % scroll)
		_leave(rt)
		check.call(rt.sim.exit_to == "level-3", "then it leads out (%s)" % scroll)
		rt.free()


## An exit that the last fight opens can still be taken.
func test_exits_after_the_last_fight() -> void:
	for scroll in SCROLLS:
		for take in [true, false]:
			var doc := _exit_game(scroll, false)
			var def: Dictionary = doc["definition"]
			def["rules"].assign([{"event": "level_complete", "actions": [{"block": "win_game"}]}, {"event": "level_complete", "actions": [{"block": "open_exit", "params": {"exit": "exit-1"}}]}])
			def["enemies"].clear()
			def["waves"].clear()
			if scroll == ScrollFrame.WALK:
				def["segments"].resize(1)
				BrawlerFormat.set_segment_length(def, 0, 320)
			elif scroll == ScrollFrame.NONE:
				def["waves"].append(ShooterBlocks.default_arena_wave("wave-1", "One"))
			else:
				def["exits"][0]["at"] = int(def["field"]["level_length"]) - 100
			var ready := ArcadeFormat.prepare(doc)
			var sim: ShooterSim = _runtime(doc, root).sim
			for i in 60 * 90:
				if sim.finish_ticks >= 0:
					break
				sim.player_invulnerable = 100
				for e in sim.enemies:
					sim._damage(e, 999)
				sim.step({})
			check.call(ready.ok() and not sim.is_over() and sim.finish_ticks > 0, "the beaten level waits for the player (%s): %s" % [scroll, ready.errors])
			if take:
				sim.player_pos = sim.exit_pos(sim.exits[0])
			for i in 60 * 9:
				if not sim.is_over():
					sim.step({"y": -1.0} if take else {"x": 1.0})
			check.call(sim.outcome == "win" and sim.exit_to == ("level-3" if take else ""), "it ends through the exit or without it (%s, %s)" % [scroll, take])


func test_crates_block_an_exit() -> void:
	for y in [150, 225]:
		var doc := _game(ScrollFrame.WALK, 3)
		var def: Dictionary = doc["definition"]
		LevelExits.add(def, Vector2(100, y))
		var foot := LevelExits.foot(def["exits"][0])
		def["props"].append({"type": "crate", "x": 104, "y": int(foot.y) + (12 if y == 150 else -12), "holds": ""})
		var rt := _runtime(doc, root)
		var sim: BrawlerSim = rt.sim
		_leave(rt)
		check.call(not sim.is_over() and not sim.can_leave(sim.exits[0]), "a crate blocks the exit (%d)" % y)
		while not sim.props.is_empty():
			sim._hit_prop(sim.props[0], 1)
		rt.sim.player_pos = foot
		for i in 30:
			rt.step_once({"x": 1.0})
		check.call(not sim.is_over(), "walking past an exit does not take it")
		_leave(rt, 40)
		check.call(sim.is_over() and sim.exit_to != "", "without the crate it is free (%d)" % y)
		rt.free()


func test_broken_exits_are_refused() -> void:
	var broken := {
		"an exit to a level that is gone": func(d): d["exits"][0]["to"] = "level-9",
		"an exit to its own level": func(d): d["exits"][0]["to"] = "level-1",
		"an exit that leads nowhere": func(d): d["exits"][0]["to"] = "",
		"an unknown look": func(d): d["exits"][0]["look"] = "hatch",
		"an exit without a place": func(d): d["exits"][0].erase("at"),
		"an exit far away": func(d): d["exits"][0]["at"] = 90000,
		"two exits with one id": func(d): d["exits"].append(d["exits"][0]),
		"exits that are no list": func(d): d["exits"] = {},
		"an exit on the ship": func(d): d["exits"][0].merge({"x": d["player"]["x"], "at": 320 - d["player"]["y"]}, true),
		"a rule about an exit that is gone": func(d): d["rules"].append({"event": "game_start", "actions": [{"block": "open_exit", "params": {"exit": "exit-7"}}]}),
	}
	for what in broken:
		var doc := _exit_game(ScrollFrame.UP)
		broken[what].call(doc["definition"])
		check.call(not ArcadeFormat.prepare(doc).ok(), "%s is refused" % what)
	var alone := ArcadeFormat.new_document("One", ScrollFrame.UP)
	alone["definition"]["exits"] = _exit_game(ScrollFrame.UP)["definition"]["exits"]
	check.call(not ArcadeFormat.prepare(alone).ok(), "a game with one level has no exits")


func test_exits_follow_their_level_and_stage() -> void:
	var def: Dictionary = _exit_game(ScrollFrame.WALK)["definition"]
	GameLevels.remove(def, "level-3")
	check.call(def["exits"][0]["to"] == "" and not GameLevels.check_exits(def).is_empty(), "an exit to a deleted level leads nowhere")
	GameLevels.open_level(def, "level-2")
	check.call(not def.has("exits"), "each level has its own exits")
	GameLevels.open_level(def, "level-1")
	def["segments"].append(BrawlerBlocks.default_segment("segment-2", "Two"))
	def["exits"][0]["x"] = BrawlerFormat.segment_start(def, 1) + 50
	BrawlerFormat.set_segment_length(def, 0, int(def["segments"][0]["length"]) + 100)
	check.call(def["exits"][0]["x"] == BrawlerFormat.segment_start(def, 1) + 50, "an exit moves with its segment")
	BrawlerFormat.remove_segment(def, 1)
	check.call(def["exits"].is_empty(), "and goes with it")


func test_the_grid() -> void:
	var doc := _game(ScrollFrame.UP, 5)
	var def: Dictionary = doc["definition"]
	GameLevels.set_layout(def, "grid")
	var numbers := func(): return range(def["levels"].size()).map(func(i): return GameLevels.number(def, i))
	check.call(numbers.call() == ["1-1", "1-2", "1-3", "1-6", "1-5"], "a grid counts its places from the lower left corner: %s" % [numbers.call()])
	check.call(ArcadeFormat.prepare(doc).ok() and ArcadeFormat.hints(def).is_empty(), "and is valid: %s %s" % [ArcadeFormat.prepare(doc).errors, ArcadeFormat.hints(def)])
	GameLevels.set_place(def, "level-2", 5)
	check.call(numbers.call()[1] == "1-6" and numbers.call()[3] == "1-2", "two levels swap places")
	GameLevels.set_place(def, "level-2", 9)
	check.call(numbers.call()[1] == "2-1", "a level can be in another world")
	GameLevels.open_level(def, "level-1")
	var made := GameLevels.add(def)
	check.call(GameLevels.next_of(def, "level-1") == made and GameLevels.number(def, 1) == "1-4", "a new level gets a free place beside the one before: %s" % GameLevels.number(def, 1))
	GameLevels.remove(def, made)
	check.call(GameLevels.next_of(def, "level-1") == GameLevels.list(def)[1]["id"], "a deleted level leaves no gap")
	def["levels"][0]["next"] = ["level-5"]
	var hints := "\n".join(ArcadeFormat.hints(def))
	check.call(ArcadeFormat.prepare(doc).ok() and hints.contains("Nothing leads to level"), "levels without a way to them are a hint")
	def["levels"][-1]["next"] = ["level-1"]
	check.call("\n".join(ArcadeFormat.hints(def)).contains("No level ends the game"), "so is a game without an end")
	var rt := _runtime(doc, root)
	_win(rt)
	_go_on(rt)
	check.call(rt.level_id == "level-5", "winning follows the ways of the grid")
	_win(rt)
	_go_on(rt)
	check.call(rt.level_id == "level-1", "even back")
	rt.free()
	GameLevels.make_first(def, "level-3")
	check.call(def["levels"][0]["id"] == "level-3" and ArcadeFormat.prepare(doc).ok(), "another level can be the first")
	GameLevels.set_layout(def, "line")
	check.call(ArcadeFormat.prepare(doc).ok() and not def["levels"][0].has("place"), "back to a line")
	GameLevels.set_layout(def, "grid")
	for wrong in [["place", 1], ["place", 99], ["next", ["nowhere"]], ["next", ["level-1", "level-2"]], ["next", ["level-3"]]]:
		var copy := doc.duplicate(true)
		copy["definition"]["levels"][0][wrong[0]] = wrong[1]
		check.call(not ArcadeFormat.prepare(copy).ok(), "a grid with %s is refused" % [wrong])
	while GameLevels.add(def) != "":
		pass
	check.call(def["levels"].size() == GameLevels.MAX_LEVELS and ArcadeFormat.prepare(doc).ok(), "a full game has a place for every level")


func test_exits_in_the_editor() -> void:
	for scroll in SCROLLS:
		var editor := await _editor(scroll)
		check.call(not editor._tool_buttons["exit"].visible and not editor._exits.visible, "one level has no exits (%s)" % scroll)
		editor._add_level()
		editor._add_level()
		editor._open_level("level-1")
		await _frames(2)
		var def: Dictionary = editor.document["definition"]
		var canvas: LevelCanvas = editor._canvas
		canvas.tool = "exit"
		var at: Vector2 = canvas.stage_to_screen(Vector2(130, 150)) if canvas is StageCanvas else canvas.level_to_screen(60, 60)
		_mouse(canvas, at, true)
		_mouse(canvas, at, false)
		check.call(def["exits"].size() == 1 and def["exits"][0]["to"] == "level-3" and canvas.exit == 0, "a click places an exit that skips a level (%s)" % scroll)
		check.call(editor._validate().is_empty() and editor._exits._settings.visible, "it is ready, and its settings show: %s" % editor._validate())
		editor._exits._open.button_pressed = false
		check.call(not def["exits"][0]["open"], "it can be locked")
		var row: RuleRow = _rows(editor)[0]
		check.call(row.choices["exit"] == [{"id": "exit-1", "label": "Exit 1"}], "rules can name it")
		canvas.tool = "select"
		var was: int = def["exits"][0]["x"]
		at -= Vector2(0, 40) if canvas is StageCanvas else Vector2.ZERO
		_mouse(canvas, at, true)
		var move := InputEventMouseMotion.new()
		move.position = at + Vector2(40, 40)
		move.button_mask = MOUSE_BUTTON_MASK_LEFT
		canvas._gui_input(move)
		_mouse(canvas, at + Vector2(40, 40), false)
		check.call(def["exits"][0]["x"] > was, "it can be dragged (%s)" % scroll)
		canvas.delete_selected()
		check.call(def["exits"].is_empty() and not editor._exits._settings.visible and _rows(editor)[0].choices["exit"].is_empty(), "and deleted (%s)" % scroll)
		editor.queue_free()
		await _frames(1)


static func _mouse(canvas: Control, at: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = at
	event.pressed = down
	canvas._gui_input(event)


func test_the_grid_in_the_editor() -> void:
	var editor := await _editor(ScrollFrame.WALK)
	for i in 3:
		editor._add_level()
	var def: Dictionary = editor.document["definition"]
	var dialog: LevelMapDialog = editor._level_map
	dialog.open(editor.document)
	await _frames(2)
	check.call(not dialog._place_box.visible, "a line needs no places")
	dialog._layout_pick.item_selected.emit(1)
	await _frames(2)
	check.call(GameLevels.is_grid(def) and dialog._place_box.visible and editor._validate().is_empty(), "the map can be a grid")
	var screen := Vector2(dialog._viewport.size)
	var point := func(place: int) -> Vector2: return LevelMapView.spot(place, screen) * dialog._preview.size / screen
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = point.call(0)
	dialog._on_preview_input(press)
	var move := InputEventMouseMotion.new()
	move.position = point.call(7)
	dialog._on_preview_input(move)
	check.call(dialog._shown == 0 and int(def["levels"][0]["place"]) == 7, "a level is dragged to its place")
	dialog._next_pick.item_selected.emit(2)
	check.call(def["levels"][0]["next"] == [def["levels"][2]["id"]], "and says where it leads")
	dialog._page.value = 2
	check.call(GameLevels.number(def, 0) == "2-8", "it can move to another world: %s" % GameLevels.number(def, 0))
	dialog.hide()
	editor.queue_free()
	await _frames(1)
