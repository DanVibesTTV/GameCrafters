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
				var spots := LevelMapView.places(def, index, screen)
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
