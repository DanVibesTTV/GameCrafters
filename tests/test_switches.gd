extends RefCounted
## Story switches: what they decide in a level, and characters that move on. And
## walking back through the levels of a beat 'em up. run_tests.gd runs every
## test_* method.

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


static func _rule(event: String, block: String, params := {}, condition = null) -> Dictionary:
	var out := {"event": event, "actions": [{"block": block, "params": params}]}
	if condition != null:
		out["condition"] = condition
	return out


## Levels with an exit to the next one. Nothing else happens in them.
static func _game(scroll: String, levels: int) -> Dictionary:
	var doc := ArcadeFormat.new_document("Switches", scroll)
	var def: Dictionary = doc["definition"]
	def["rules"].clear()
	for i in levels - 1:
		GameLevels.add(def)
	for i in levels:
		GameLevels.open_level(def, "level-%d" % (i + 1))
		def["waves"].clear()
		if scroll == ScrollFrame.NONE:
			def["waves"] = [ShooterBlocks.default_arena_wave("wave-1", "Wave 1").merged({"delay": 60}, true)]
		elif scroll == ScrollFrame.WALK:
			def["props"].clear()
			def["waves"] = [BrawlerBlocks.default_wave("wave-1", "Wave 1", def["segments"][0]["id"]).merged({"delay": 60}, true)]
		if levels > 1:
			LevelExits.add(def, Vector2(200, 150))
			def["exits"][0].merge({"open": true, "to": "level-%d" % (i + 2) if i + 1 < levels else "level-1"}, true)
	GameLevels.open_level(def, "level-1")
	return doc


func _runtime(document: Dictionary, start := {}, level := "") -> ShooterRuntime:
	var rt := ShooterRuntime.new()
	root.add_child(rt)
	rt.start_with = start
	rt.start_level = level
	var errors := rt.load_game(document["definition"], GameSession.new("test", true))
	check.call(errors.is_empty(), "the game loads: %s" % errors)
	rt.start()
	rt.set_physics_process(false)
	return rt


## Through the first exit and over the map.
static func _take_exit(rt: ShooterRuntime) -> void:
	for i in 30:
		if not rt.sim.is_over():
			rt.sim.player_pos = rt.sim.exit_pos(rt.sim.exits[0])
			rt.step_once({"y": -1.0})
	_over_the_map(rt)


static func _over_the_map(rt: ShooterRuntime) -> void:
	for i in 400:
		if rt.sim.is_over():
			rt.step_once({"fire": i % 2 == 0})


static func _there(rt: ShooterRuntime) -> Array:
	return rt.sim.npcs.list.map(func(n): return n["npc"])


# --- Story switches -------------------------------------------------------------------

## Daniel's example: X is met in level 1, is gone when the player comes back, and
## stands in level 2 from then on.
func test_a_character_moves_on() -> void:
	for scroll in SCROLLS:
		var doc := _game(scroll, 2)
		var def: Dictionary = doc["definition"]
		GameNpcs.add(def)
		def["npcs"][0]["name"] = "Rosa"
		GameNpcs.place(def, "npc-1", Vector2(100, 200))
		var id := GameSwitches.move_on(def, def["placed_npcs"][0])
		check.call(GameSwitches.names(def) == {id: "Rosa has left 1-1"} and GameSwitches.moves_on(def["placed_npcs"][0]), "one click makes the switch (%s)" % [def["switches"]])
		GameLevels.open_level(def, "level-2")
		GameNpcs.place(def, "npc-1", Vector2(100, 200))
		GameSwitches.set_when(def["placed_npcs"][0], [{"switch": id, "on": true}])
		GameLevels.open_level(def, "level-1")
		var result := ArcadeFormat.prepare(JSON.parse_string(JSON.stringify(GameLevels.saved(doc))))
		check.call(result.ok(), "it can be saved and loaded (%s): %s" % [scroll, result.errors])
		check.call(not "\n".join(ArcadeFormat.hints(def)).contains("switch"), "and has no hint (%s): %s" % [scroll, ArcadeFormat.hints(def)])
		var rt := _runtime(result.document)
		check.call(_there(rt) == ["npc-1"], "the first one is there (%s)" % scroll)
		_take_exit(rt)
		check.call(rt.level_id == "level-2" and _there(rt).is_empty(), "without having met, it is not in level 2 (%s)" % scroll)
		_take_exit(rt)
		check.call(rt.level_id == "level-1" and _there(rt) == ["npc-1"], "and still in level 1 (%s)" % scroll)
		rt.sim.player_pos = rt.sim.npcs.list[0]["pos"] + Vector2(16, 0)
		rt.step_once({})
		check.call(rt.sim.npcs.was_met("npc-1") and _there(rt) == ["npc-1"] and rt.sim.switches.is_empty(), "it does not vanish while the player looks (%s)" % scroll)
		_take_exit(rt)
		check.call(rt.level_id == "level-2" and _there(rt) == ["npc-1"] and rt.sim.switches == {id: true}, "it went on to level 2 (%s)" % scroll)
		_take_exit(rt)
		check.call(rt.level_id == "level-1" and _there(rt).is_empty(), "and is gone from level 1 (%s)" % scroll)
		rt.restart()
		check.call(rt.sim.switches.is_empty() and _there(rt) == ["npc-1"], "a new game forgets it (%s)" % scroll)
		rt.start_with = {"switches": {id: true}}
		rt.restart()
		check.call(_there(rt).is_empty(), "a host can start with switches on (%s)" % scroll)
		rt.free()


func test_items_and_texts_depend_on_switches() -> void:
	for scroll in SCROLLS:
		var doc := _game(scroll, 1)
		var def: Dictionary = doc["definition"]
		var a := GameSwitches.add(def, "Told about it")
		var b := GameSwitches.add(def)
		GameItems.add(def)
		GameItems.place(def, "item-1", Vector2(60, 200))
		GameStory.add(def)
		GameStory.place(def, "story-1", Vector2(200, 200))
		def["placed_items"][0]["when"] = [{"switch": a, "on": true}, {"switch": b, "on": false}]
		def["story_spots"][0]["when"] = [{"switch": a, "on": true}]
		def["rules"] = [_rule("item_taken", "set_switch", {"switch": b, "to": "on"}), _rule("item_taken", "set_switch", {"switch": a, "to": "off"}),
			_rule("level_start", "add_score", {"amount": 5}, {"block": "switch_is", "params": {"switch": a, "state": "on"}}),
			_rule("level_start", "add_score", {"amount": 1}, {"block": "switch_is", "params": {"switch": a, "state": "off"}})]
		var rt := _runtime(doc)
		check.call(rt.sim.placed.is_empty() and rt.sim.spots.is_empty() and rt.sim.score == 1, "nothing is there at first (%s)" % scroll)
		rt.start_with = {"switches": {a: true, b: true}}
		rt.restart()
		check.call(rt.sim.placed.is_empty() and rt.sim.spots.size() == 1 and rt.sim.score == 5, "every condition counts (%s)" % scroll)
		rt.start_with = {"switches": {a: true}}
		rt.restart()
		check.call(rt.sim.placed.size() == 1, "now the item is there (%s)" % scroll)
		rt.sim.player_pos = rt.sim.item_pos(rt.sim.placed[0])
		rt.step_once({})
		check.call(rt.sim.switches == {b: true}, "rules turn switches on and off (%s): %s" % [scroll, rt.sim.switches])
		check.call(rt.start_with == {"switches": {a: true}}, "the host's own list stays as it is (%s)" % scroll)
		rt.free()


func test_switch_checks() -> void:
	var doc := _game(ScrollFrame.WALK, 2)
	var def: Dictionary = doc["definition"]
	check.call(not def.has("switches") and ArcadeFormat.prepare(doc).ok(), "a game needs no switches")
	var id := GameSwitches.add(def, "Bridge is down")
	GameNpcs.add(def)
	GameNpcs.place(def, "npc-1", Vector2(100, 200))
	var piece: Dictionary = def["placed_npcs"][0]
	piece["when"] = [{"switch": id, "on": true}]
	check.call("\n".join(ArcadeFormat.hints(def)).contains("Nothing turns on the story switch \"Bridge is down\""), "a switch nothing turns on is pointed out")
	piece["when"].append({"switch": id, "on": false})
	check.call("\n".join(ArcadeFormat.hints(def)).contains("can never be there"), "and so is a piece that can never be there")
	GameLevels.open_level(def, "level-2")
	def["rules"].append(_rule("level_start", "set_switch", {"switch": id, "to": "on"}))
	check.call(ArcadeFormat.prepare(doc).ok(), "all of it is valid: %s" % ArcadeFormat.prepare(doc).errors)
	GameSwitches.remove(def, id)
	check.call(not piece.has("when"), "a removed switch is gone from every level")
	check.call("\n".join(ArcadeFormat.prepare(doc).errors).contains("story switch"), "rules that name it are pointed out: %s" % ArcadeFormat.prepare(doc).errors)
	def["rules"].clear()
	for broken in [[{"switch": "nope", "on": true}], [{"switch": 5}], "x", [1]]:
		piece["when"] = broken
		check.call(not ArcadeFormat.prepare(doc).ok(), "broken conditions are refused: %s" % [broken])
	piece.erase("when")
	for broken in ["x", [1], [{"id": "", "name": ""}], [{"id": "a", "name": "A"}, {"id": "a", "name": "B"}]]:
		def["switches"] = broken
		check.call(not ArcadeFormat.prepare(doc).ok(), "a broken list is refused: %s" % [broken])
	def.erase("switches")
	for broken in ["x", {"start": 1}, {"enemies": "no"}]:
		def["walk_back"] = broken
		check.call(not ArcadeFormat.prepare(doc).ok(), "broken settings for walking back are refused: %s" % [broken])


func test_moving_on_is_sent_once() -> void:
	for scroll in [ScrollFrame.UP, ScrollFrame.WALK]:
		var doc := _game(scroll, 1)
		var def: Dictionary = doc["definition"]
		def["waves"].clear()
		def["rules"] = [_rule("moved_on", "add_score", {"amount": 3}), _rule("moved_on", "win_game"), _rule("level_complete", "win_game")]
		var rt := _runtime(doc)
		if scroll == ScrollFrame.UP:
			rt.sim.distance = rt.sim.level_length - 5.0
		for i in 1500:
			rt.step_once({"x": 1.0})
		check.call(rt.sim.outcome == "win" and rt.sim.score == 3, "once at the end (%s): %s %d" % [scroll, rt.sim.outcome, rt.sim.score])
		def["rules"] = [_rule("moved_on", "add_score", {"amount": 3}), _rule("level_start", "lose_game")]
		rt.free()
		rt = _runtime(doc)
		check.call(rt.sim.outcome == "lose" and rt.sim.score == 0, "but not after losing (%s)" % scroll)
		rt.free()


# --- Walking back ---------------------------------------------------------------------

## Beat 'em up levels with one enemy per segment: a street of two segments, then an alley.
static func _street(levels := 3, back = {"start": true}) -> Dictionary:
	var doc := ArcadeFormat.new_document("Back", ScrollFrame.WALK)
	var def: Dictionary = doc["definition"]
	def["rules"] = [_rule("level_complete", "win_game"), _rule("segment_started", "add_score", {"amount": 1}), _rule("segment_cleared", "add_score", {"amount": 100})]
	if back != null:
		def["walk_back"] = back
	for i in levels - 1:
		GameLevels.add(def)
	for i in levels:
		GameLevels.open_level(def, GameLevels.list(def)[i]["id"])
		def["segments"] = [BrawlerBlocks.default_segment("a", "A"), BrawlerBlocks.default_segment("b", "B"), BrawlerBlocks.default_segment("c", "C", "alley")]
		def["props"] = [{"type": "crate", "x": 700, "y": 150, "holds": ""}, {"type": "crate", "x": 1300, "y": 150, "holds": ""}]
		def["waves"] = ["a", "b", "c"].map(func(s): return BrawlerBlocks.default_wave("wave-" + s, s, s).merged({"delay": 0, "groups": [{"type": "thug", "count": 1}]}, true))
	GameLevels.open_level(def, GameLevels.list(def)[0]["id"])
	return doc


## Walks (1.0 or -1.0) and beats everyone at once, until [param done] says so.
static func _walk(rt: ShooterRuntime, side: float, done: Callable, ticks := 4000) -> bool:
	for i in ticks:
		if done.call():
			return true
		var sim: BrawlerSim = rt.sim
		sim.player_invulnerable = 99
		for e in sim.enemies.duplicate():
			if e["arrived"]:
				sim._beat(e, 1.0)
		rt.step_once({"x": side, "fire": sim.is_over() and i % 2 == 0})
	return false


static func _to_level(rt: ShooterRuntime, side: float, level: String) -> bool:
	return _walk(rt, side, func(): return rt.level_id == level)


func test_walking_back_to_the_level_before() -> void:
	var rt := _runtime(_street())
	var sim: BrawlerSim = rt.sim
	for i in 200:
		rt.step_once({"x": -1.0})
	check.call(sim.player_pos.x == 16.0 and sim.passage == "" and not sim.way_back_is_open(), "nothing is to the left of the first level")
	check.call(_to_level(rt, 1.0, "level-2"), "on to level 2")
	check.call(rt.sim.score == 303 and not rt.sim.beaten, "with the points of level 1 (%d)" % rt.sim.score)
	sim = rt.sim
	check.call(sim.way_back_is_open() and sim.player_pos.x == 60.0 and sim.player_facing == 1.0, "level 2 starts as usual, with the way back open")
	check.call(_walk(rt, -1.0, func(): return rt.map != null), "the player walks out to the left")
	check.call(rt._done == ["level-1"] and rt._walked == [["level-1", "level-2"]], "that does not count as finishing level 2")
	check.call(_to_level(rt, 0.0, "level-1"), "back in level 1")
	sim = rt.sim
	check.call(sim.beaten and sim.from_end and sim.passage == "in" and sim.distance == 1120.0 and sim.player_facing == -1.0, "at its right end: %s" % sim.distance)
	var fought := [false]
	var backwards := [true]
	var last := [sim.distance]
	var score := sim.score
	check.call(_walk(rt, -1.0, func():
		fought[0] = fought[0] or sim.fighting or not sim.enemies.is_empty()
		backwards[0] = backwards[0] and sim.distance <= last[0] + 0.01
		last[0] = sim.distance
		return sim.distance == 0.0 and sim.player_pos.x <= 16.0), "the player gets all the way to the start")
	check.call(not fought[0] and backwards[0] and sim.score == score, "without a fight, and rules about segments don't run again")
	check.call(sim.part_range() == Vector2(0, 960) and sim.props.size() == 1, "through both parts of the stage")
	check.call(_to_level(rt, 1.0, "level-2"), "and forward again to level 2")
	sim = rt.sim
	check.call(not sim.from_end and not sim.beaten and sim.score == score, "which has to be beaten as before")
	check.call(_walk(rt, 1.0, func(): return sim.fighting, 1500), "its enemies come")
	check.call(_to_level(rt, 1.0, "level-3"), "on to level 3")
	check.call(_walk(rt, 1.0, func(): return rt.lifecycle.state == GameLifecycle.State.FINISHED), "and the last level ends the game")
	rt.free()


func test_walking_back_inside_a_level() -> void:
	var rt := _runtime(_street(1))
	var sim: BrawlerSim = rt.sim
	check.call(_walk(rt, 1.0, func(): return sim._part_first == 2 and sim.passage == ""), "into the alley")
	sim.props[0]["hp"] = 1
	sim._hit_prop(sim.props[0], 1)
	check.call(_walk(rt, -1.0, func(): return sim._part_first == 0 and sim.passage == ""), "and back out into the street")
	check.call(sim.distance == 640.0 and sim.player_facing == -1.0 and sim.leaving and sim.props.size() == 1, "at its right end, with its crate: %s" % sim.distance)
	check.call(_walk(rt, -1.0, func(): return sim.distance == 0.0) and not sim.fighting and not sim.way_is_open(), "the street is empty up to the start")
	var score := sim.score
	check.call(_walk(rt, 1.0, func(): return sim.fighting) and sim._part_first == 2 and sim.score == score, "the fight in the alley is still to come (%d, %d)" % [sim.score, score])
	check.call(sim.props.is_empty(), "and a broken crate stays broken")
	for i in 60:
		sim.player_pos.x = sim.distance + 20
		rt.step_once({"x": -1.0})
	check.call(sim.fighting and sim.passage == "" and sim.distance == 1120.0, "nobody leaves in the middle of a fight")
	check.call(_walk(rt, 0.0, func(): return sim._all_cleared), "after the last fight")
	for i in 200:
		rt.step_once({})
	check.call(not sim.is_over(), "the level waits for the player")
	check.call(_walk(rt, -1.0, func(): return sim._part_first == 0), "who can still walk back")
	check.call(_walk(rt, 1.0, func(): return sim.outcome == "win"), "or finish by walking off to the right")
	rt.free()


func test_enemies_can_come_again() -> void:
	var rt := _runtime(_street(2, {"start": true, "enemies": true}))
	_to_level(rt, 1.0, "level-2")
	_to_level(rt, -1.0, "level-1")
	var sim: BrawlerSim = rt.sim
	var fights := []
	check.call(_walk(rt, -1.0, func():
		if sim.fighting and not sim.segment in fights:
			fights.append(sim.segment)
		return sim.distance == 0.0 and sim._all_cleared), "the player fights through from the right")
	check.call(fights == [2, 1, 0], "one segment after the other (%s)" % [fights])
	check.call(sim.level_complete_sent and not sim.is_over(), "the stage is cleared then")
	check.call(_to_level(rt, 1.0, "level-2"), "and the way to level 2 is free")
	_to_level(rt, -1.0, "level-1")
	check.call(_walk(rt, 0.0, func(): return rt.sim._cleared.has(2)), "after only the first fight")
	check.call(_to_level(rt, 1.0, "level-2"), "the player can turn around")
	rt.free()


func test_rules_allow_walking_back() -> void:
	var rt := _runtime(_street(2, null))
	_to_level(rt, 1.0, "level-2")
	check.call(not _walk(rt, -1.0, func(): return rt.sim.is_over(), 300), "without a rule nobody can walk back")
	rt.free()
	var doc := _street(3, null)
	var def: Dictionary = doc["definition"]
	GameLevels.open_level(def, "level-2")
	# The rule of the whole game that wins the level comes first.
	def["rules"].append(_rule("level_complete", "set_walk_back", {"walk": "on"}).merged({"level_only": true}))
	def["rules"].append(_rule("level_start", "show_message", {"text": "HI"}, {"block": "level_was_beaten"}).merged({"level_only": true}))
	GameLevels.open_level(def, "level-1")
	check.call(ArcadeFormat.prepare(doc).ok(), "the rules are fine: %s" % ArcadeFormat.prepare(doc).errors)
	rt = _runtime(doc)
	_to_level(rt, 1.0, "level-2")
	check.call(not rt.sim.walk_back, "not yet")
	_to_level(rt, 1.0, "level-3")
	check.call(rt.sim.walk_back, "beating level 2 allows it, for later levels too")
	check.call(_to_level(rt, -1.0, "level-2") and _to_level(rt, -1.0, "level-1"), "back through two levels")
	rt.sim.walk_back = false
	check.call(_to_level(rt, 1.0, "level-2"), "a rule that forbids it again leaves the way on open")
	rt.free()


## Texts show where the player passes them, not all at once at the right end.
func test_texts_on_the_way_back() -> void:
	var doc := _street(2)
	var def: Dictionary = doc["definition"]
	var id := GameSwitches.add(def)
	GameStory.add(def)
	GameStory.place(def, "story-1", Vector2(300, 190))
	def["story_spots"][0]["when"] = [{"switch": id, "on": true}]
	GameLevels.open_level(def, "level-2")
	def["rules"].append(_rule("level_start", "set_switch", {"switch": id, "to": "on"}).merged({"level_only": true}))
	GameLevels.open_level(def, "level-1")
	var rt := _runtime(doc)
	_to_level(rt, 1.0, "level-2")
	_to_level(rt, -1.0, "level-1")
	check.call(_walk(rt, -1.0, func(): return not rt._talks.is_empty()), "the new clue shows")
	check.call(absf(rt.sim.player_pos.x - 300.0) < 4.0, "where it is (%s)" % rt.sim.player_pos.x)
	rt.free()


func test_who_follows_comes_back_too() -> void:
	var doc := _street(2)
	GameNpcs.add(doc["definition"])
	doc["definition"]["npcs"][0]["move"] = "follow"
	GameNpcs.place(doc["definition"], "npc-1", Vector2(90, 190))
	var rt := _runtime(doc)
	_to_level(rt, 1.0, "level-2")
	_to_level(rt, -1.0, "level-1")
	_walk(rt, -1.0, func(): return rt.sim.distance < 800.0)
	check.call(rt.sim.npcs.list.size() == 1 and rt.sim.npcs.list[0]["pos"].distance_to(rt.sim.player_pos) < 60.0, "a follower stays with the player")
	rt.free()


func test_playtest_in_the_middle() -> void:
	var rt := _runtime(_street(), {}, "level-3")
	check.call(rt.sim.level_before, "a playtest that starts later can walk back")
	check.call(_to_level(rt, -1.0, "level-2") and rt.sim.beaten and rt.sim.level_before, "into levels that count as beaten")
	check.call(_to_level(rt, -1.0, "level-1") and not rt.sim.level_before, "up to the first one")
	rt.free()


## A branch: the way back is the way the player came.
func test_back_on_a_branching_map() -> void:
	var doc := _street(3)
	var def: Dictionary = doc["definition"]
	GameLevels.set_layout(def, "grid")
	def["levels"][0]["next"] = ["level-3"]
	def["levels"][1]["next"] = ["level-3"]
	def["levels"][2]["next"] = []
	GameLevels.open_level(def, "level-1")
	LevelExits.add(def, Vector2(200, 150))
	def["exits"][0].merge({"open": true, "to": "level-2"}, true)
	var rt := _runtime(doc)
	_take_exit(rt)
	check.call(rt.level_id == "level-2" and not rt.sim.level_before, "an exit is no way to walk back on")
	_to_level(rt, 1.0, "level-3")
	check.call(_to_level(rt, -1.0, "level-2"), "back to where the player came from, not to the first level that leads here")
	rt.free()


# --- The editor -----------------------------------------------------------------------

func test_another_text_in_another_place() -> void:
	for scroll in SCROLLS:
		var editor: Control = load("res://studios/arcade/editor/arcade_editor.gd").new()
		root.add_child(editor)
		editor.document = _game(scroll, 2)
		editor._load_into_ui("")
		var def: Dictionary = editor.document["definition"]
		GameNpcs.add(def)
		def["npcs"][0]["talk"] = GameStory.add(def)
		editor._canvas.npc = "npc-1"
		editor._on_types_changed()
		editor._canvas._add_npc(Vector2(100, 200))
		editor._switches.say(SwitchPanel.NEW_TEXT)
		editor._story_dialog.hide()
		check.call(def["placed_npcs"][0]["talk"] == "story-2" and def["story"][1]["lines"][0]["who"] == "npc-1" and editor._validate().is_empty(), "a new text for this place (%s): %s" % [scroll, editor._validate()])
		check.call("\n".join(ArcadeFormat.hints(def)).contains("Nothing shows the story text \"Text 1\""), "the usual one shows nowhere now (%s)" % scroll)
		editor._open_level("level-2")
		editor._canvas._add_npc(Vector2(100, 200))
		editor._open_level("level-1")
		var rt := _runtime(editor.document)
		var told := []
		for i in 2:
			rt.sim.player_pos = rt.sim.npcs.list[0]["pos"] + Vector2(16, 0)
			rt.step_once({})
			told.append_array(rt._talks.map(func(t): return t[1]))
			for k in 2000:
				if not rt._talks.is_empty():
					rt.step_once({"fire": k % 2 == 0})
			rt.step_once({})
			_take_exit(rt)
		check.call(told == ["story-2", "story-1"], "each place has its own text (%s): %s" % [scroll, told])
		rt.free()
		GameStory.remove(def, "story-2")
		check.call(not def["placed_npcs"][0].has("talk"), "without it, the usual one is back (%s)" % scroll)
		def["placed_npcs"][0]["talk"] = "nope"
		check.call(not ArcadeFormat.prepare(editor.document).ok(), "an unknown one is refused (%s)" % scroll)
		editor.queue_free()
		await root.get_tree().process_frame


func test_switches_in_the_editor() -> void:
	for scroll in SCROLLS:
		var editor: Control = load("res://studios/arcade/editor/arcade_editor.gd").new()
		root.add_child(editor)
		editor.document = _game(scroll, 2)
		editor._load_into_ui("")
		var def: Dictionary = editor.document["definition"]
		var panel: SwitchPanel = editor._switches
		check.call(not panel._piece_box.visible, "nothing is selected (%s)" % scroll)
		GameNpcs.add(def)
		editor._canvas.npc = "npc-1"
		editor._on_types_changed()
		editor._canvas._add_npc(Vector2(100, 200))
		var piece: Dictionary = def["placed_npcs"][0]
		check.call(panel._piece_box.visible and is_same(panel._piece, piece) and panel._moves_on.visible, "a placed NPC shows its conditions (%s)" % scroll)
		var rules: int = def["rules"].size()
		panel.move_on()
		check.call(piece["when"] == [{"switch": "switch-1", "on": false}] and def["rules"].size() == rules + 1 and not panel._moves_on.visible, "one click lets it move on (%s)" % scroll)
		check.call(editor._validate().is_empty() and RuleRow.can_show(def["rules"][-1], ShooterBlocks.library_for(def)), "with a rule the editor can show (%s): %s" % [scroll, editor._validate()])
		editor._open_level("level-2")
		check.call(not panel._piece_box.visible and GameSwitches.of(editor.document["definition"]).size() == 1, "the other level has the same switches (%s)" % scroll)
		editor._canvas.npc = "npc-1"
		editor._canvas._add_npc(Vector2(100, 200))
		panel.add_condition()
		piece = def["placed_npcs"][0]
		check.call(piece["when"] == [{"switch": "switch-1", "on": true}], "a new condition takes the first switch (%s)" % scroll)
		editor._start_playtest()
		check.call(editor._runtime.sim.npcs.list.is_empty(), "a playtest begins with all switches off (%s)" % scroll)
		editor._stop_playtest()
		panel._rows.get_child(0).get_child(0).button_pressed = true
		editor._start_playtest()
		check.call(editor._runtime.sim.npcs.list.size() == 1, "unless the maker ticks one (%s)" % scroll)
		editor._stop_playtest()
		panel.remove_switch("switch-1")
		check.call(panel.test_on.is_empty() and not piece.has("when"), "a removed switch is gone from the map (%s)" % scroll)
		editor.queue_free()
		await root.get_tree().process_frame


func test_walking_back_in_the_editor() -> void:
	var editor: Control = load("res://studios/arcade/editor/arcade_editor.gd").new()
	root.add_child(editor)
	editor.document = _street(2, null)
	editor._load_into_ui("")
	var def: Dictionary = editor.document["definition"]
	var boxes: Dictionary = editor._fighter._back
	check.call(not boxes["start"].button_pressed and not def.has("walk_back"), "off at first")
	boxes["start"].button_pressed = true
	boxes["enemies"].button_pressed = true
	check.call(def["walk_back"] == {"start": true, "enemies": true} and editor._validate().is_empty(), "both can be turned on")
	boxes["start"].button_pressed = false
	boxes["enemies"].button_pressed = false
	check.call(not def.has("walk_back"), "and off again")
	editor.queue_free()
	await root.get_tree().process_frame
