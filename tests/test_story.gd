extends RefCounted
## Story texts: speech bubbles, tickers, the rules and places that show them, and
## writing them in the editor. run_tests.gd runs every test_* method.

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


## A game with a conversation of two lines ("story-1") and a ticker ("story-2").
static func _game(scroll: String) -> Dictionary:
	var doc := ArcadeFormat.new_document("Story", scroll)
	var def: Dictionary = doc["definition"]
	GameStory.add(def)
	def["story"][0]["lines"].append({"who": "", "name": "", "text": "Night falls."})
	GameStory.add(def)
	def["story"][1]["show"] = "top"
	return doc


func _runtime(document: Dictionary) -> ShooterRuntime:
	var rt := ShooterRuntime.new()
	root.add_child(rt)
	var errors := rt.load_game(document["definition"], GameSession.new("test", true))
	check.call(errors.is_empty(), "the game loads: %s" % errors)
	rt.start()
	rt.set_physics_process(false)
	return rt


static func _show(event: String, story: String) -> Dictionary:
	return {"event": event, "actions": [{"block": "show_story", "params": {"story": story}}]}


static func _press(rt: ShooterRuntime, button := "fire") -> void:
	rt.step_once({})
	rt.step_once({button: true})


func test_a_conversation_stops_the_game() -> void:
	for scroll in SCROLLS:
		var doc := _game(scroll)
		var def: Dictionary = doc["definition"]
		def["rules"].append(_show("game_start", "story-1"))
		def["rules"].append({"event": "story_ended", "condition": {"block": "story_is", "params": {"story": "story-1"}}, "actions": [{"block": "add_score", "params": {"amount": 50}}]})
		var ready := ArcadeFormat.prepare(GamePackage.from_bytes(GamePackage.to_bytes(doc), PackedStringArray()))
		check.call(ready.ok(), "a rule can show a text (%s): %s" % [scroll, ready.errors])
		var rt := _runtime(ready.document)
		for i in 100:
			rt.step_once({"fire": true, "x": 1.0})
		check.call(rt.talk != null and rt.sim.tick == 0, "the game waits, also with a held button (%s)" % scroll)
		check.call(rt.talk._speaker.has_area(), "the bubble points at the player (%s)" % scroll)
		_press(rt)
		check.call(rt.talk != null and rt.talk.line()["text"] == "Night falls." and not rt.talk._speaker.has_area(), "a press goes on to the narrator (%s)" % scroll)
		_press(rt, "click")
		check.call(rt.talk != null and rt.talk._tick == rt.talk._letters, "a click shows the whole line first (%s)" % scroll)
		_press(rt, "click")
		check.call(rt.talk == null and rt.sim.score == 50, "the last one ends it, and rules hear of it (%s)" % scroll)
		rt.step_once({"fire": true})
		check.call(rt.sim.tick == 1 and rt.sim.player_bullets.is_empty(), "the game goes on without firing (%s)" % scroll)
		rt.restart()
		rt.step_once({})
		check.call(rt.talk != null, "a new game begins with it again (%s)" % scroll)
		rt.free()


func test_a_ticker_runs_along() -> void:
	for scroll in SCROLLS:
		for show in ["top", "bottom"]:
			var doc := _game(scroll)
			var def: Dictionary = doc["definition"]
			def["story"][1].merge({"show": show, "speed": "fast"}, true)
			def["rules"].append(_show("game_start", "story-2"))
			def["rules"].append(_rule_score())
			var rt := _runtime(doc)
			rt.step_once({})
			check.call(rt.ticker != null and rt.sim.tick == 1 and (rt.view.lowered if show == "top" else rt.view.lifted) > 0, "the game goes on under a ticker (%s, %s)" % [scroll, show])
			for i in 400:
				rt.sim.player_invulnerable = 10
				rt.step_once({})
			check.call(rt.ticker == null and rt.view.lowered + rt.view.lifted == 0 and rt.sim.score == 50, "it leaves the screen (%s, %s)" % [scroll, show])
			rt.free()


static func _rule_score() -> Dictionary:
	return {"event": "story_ended", "condition": {"block": "story_is", "params": {"story": "story-2"}}, "actions": [{"block": "add_score", "params": {"amount": 50}}]}


func test_places_start_a_text() -> void:
	for scroll in SCROLLS:
		for again in [false, true]:
			var doc := _game(scroll)
			var def: Dictionary = doc["definition"]
			GameLevels.add(def)
			GameLevels.open_level(def, "level-1")
			GameStory.place(def, "story-1", {ScrollFrame.WALK: Vector2(200, 200), ScrollFrame.NONE: Vector2(60, 60)}.get(scroll, Vector2(60, 200)))
			def["story_spots"][0]["again"] = again
			var ready := ArcadeFormat.prepare(doc)
			check.call(ready.ok(), "a text can start at a place (%s): %s" % [scroll, ready.errors])
			var rt := _runtime(doc)
			for i in 5:
				rt.step_once({})
			check.call(rt.talk == null and rt.sim.tick == 5, "not before the player is there (%s)" % scroll)
			_go_there(rt, scroll)
			rt.step_once({})
			rt.step_once({})
			check.call(rt.talk != null, "then it shows (%s)" % scroll)
			for i in 8:
				_press(rt)
			var tick := rt.sim.tick
			rt.step_once({})
			check.call(rt.talk == null and rt.sim.tick == tick + 1, "only once (%s)" % scroll)
			# Back into the same level.
			rt.sim.exit_to = "level-1"
			rt._go_to_next_level()
			_go_there(rt, scroll)
			rt.step_once({})
			rt.step_once({})
			check.call((rt.talk != null) == again, "a second visit shows it if it should come again (%s, %s)" % [scroll, again])
			rt.free()


static func _go_there(rt: ShooterRuntime, scroll: String) -> void:
	var sim := rt.sim
	match scroll:
		ScrollFrame.WALK, ScrollFrame.NONE: sim.player_pos = sim.item_pos(sim.spots[0]) if not sim.spots.is_empty() else Vector2(200, 200)
		_: sim.player_pos.y = 100


## "Level complete: show a text" and "Win the game" are both kept.
func test_a_text_at_the_end() -> void:
	var doc := _game(ScrollFrame.UP)
	var def: Dictionary = doc["definition"]
	def["rules"].push_front(_show("level_complete", "story-1"))
	var rt := _runtime(doc)
	rt.sim._pending.clear()
	rt.sim.distance = rt.sim.level_length
	rt.step_once({})
	check.call(rt.sim.outcome == "win" and rt.lifecycle.is_in(GameLifecycle.State.RUNNING), "the end waits for the text")
	rt.step_once({})
	check.call(rt.talk != null, "which shows")
	for i in 8:
		_press(rt)
	check.call(rt.lifecycle.is_in(GameLifecycle.State.FINISHED), "and then the game is over")
	rt.free()


func test_speakers() -> void:
	var doc := _game(ScrollFrame.WALK)
	var rt := _runtime(doc)
	var sim: BrawlerSim = rt.sim
	check.call(not rt.view.speaker_rect("thug").has_area(), "an enemy that is not there has no bubble to point at it")
	sim._spawn_now("thug") if sim.has_method("_spawn_now") else sim._actions()["spawn_enemy"].call({"type": "thug", "count": 1, "from": "right"}, {})
	for e in sim.enemies:
		e["pos"] = Vector2(200, 190)
	check.call(sim.enemies.is_empty() or rt.view.speaker_rect("thug").has_point(Vector2(200, 170)), "it points at an enemy on the screen")
	rt.free()


func test_long_texts_are_broken_into_rows() -> void:
	var rows := StoryView.break_text("The quick brown fox jumps over the lazy dog and Donaudampfschifffahrtsgesellschaft", 100)
	check.call(rows.size() > 4 and Array(rows).all(func(r): return StoryView._wide(r) <= 100), "every row fits: %s" % rows)
	check.call("".join(rows).replace(" ", "") == "ThequickbrownfoxjumpsoverthelazydogandDonaudampfschifffahrtsgesellschaft", "and no letter is lost")


func test_broken_texts_are_refused() -> void:
	var broken := {
		"a list that is none": func(d): d["story"] = {},
		"two texts with one id": func(d): d["story"].append(d["story"][0]),
		"an unknown way to show": func(d): d["story"][0]["show"] = "poster",
		"a text without lines": func(d): d["story"][0]["lines"] = [],
		"a line without a text": func(d): d["story"][0]["lines"][0].erase("text"),
		"a very long line": func(d): d["story"][0]["lines"][0]["text"] = "a".repeat(500),
		"an unknown speaker": func(d): d["story"][0]["lines"][0]["who"] = "nobody-here",
		"an unknown text at a place": func(d): d["story_spots"][0]["story"] = "story-9",
		"a place without a point": func(d): d["story_spots"][0].erase("at"),
		"a place far away": func(d): d["story_spots"][0]["at"] = 99999,
		"a rule about an unknown text": func(d): d["rules"].append(_show("game_start", "story-9")),
	}
	for what in broken:
		var doc := _game(ScrollFrame.UP)
		GameStory.place(doc["definition"], "story-1", Vector2(60, 200))
		check.call(ArcadeFormat.prepare(doc).ok(), "fine before: %s" % ArcadeFormat.prepare(doc).errors)
		broken[what].call(doc["definition"])
		check.call(not ArcadeFormat.prepare(doc).ok(), "%s is refused" % what)
	var doc := _game(ScrollFrame.UP)
	check.call("\n".join(ArcadeFormat.hints(doc["definition"])).contains("Nothing shows the story text"), "a text that never shows is a hint")


func test_places_move_with_the_street() -> void:
	var def: Dictionary = _game(ScrollFrame.WALK)["definition"]
	StarterStage.fill(def)
	var second := BrawlerFormat.segment_start(def, 1)
	GameStory.place(def, "story-1", Vector2(second + 40, 200))
	BrawlerFormat.set_segment_length(def, 0, int(def["segments"][0]["length"]) + 100)
	check.call(def["story_spots"][0]["x"] == second + 140, "a longer segment moves the place")
	BrawlerFormat.remove_segment(def, 1)
	check.call(def["story_spots"].is_empty(), "a removed one takes it along")


func test_story_in_the_editor() -> void:
	for scroll in SCROLLS:
		var editor: Control = load("res://studios/arcade/editor/arcade_editor.gd").new()
		root.add_child(editor)
		editor._new_document(scroll)
		await root.get_tree().process_frame
		var def: Dictionary = editor.document["definition"]
		var canvas: LevelCanvas = editor._canvas
		canvas.size = Vector2(700, 600)
		editor._story.add_text()
		var dialog: StoryDialog = editor._story_dialog
		check.call(def["story"].size() == 1 and dialog.visible, "a new text opens for writing (%s)" % scroll)
		dialog.add_line()
		await root.get_tree().process_frame
		var enemy: Dictionary = dialog._speakers[2]
		dialog.set_speaker(1, enemy)
		check.call(def["story"][0]["lines"][1]["who"] == enemy["who"] and def["story"][0]["lines"][1]["name"] == enemy["label"], "an enemy can answer, with its name (%s)" % scroll)
		var texts := dialog._rows.find_children("*", "TextEdit", true, false)
		texts[1].text = "x".repeat(300)
		texts[1].text_changed.emit()
		check.call(def["story"][0]["lines"][1]["text"].length() == GameStory.MAX_TEXT, "a line has a limit (%s)" % scroll)
		dialog._show_pick.item_selected.emit(1)
		check.call(def["story"][0]["show"] == "top" and dialog._view is TickerView and dialog._speed_box.visible, "a ticker shows as one (%s)" % scroll)
		dialog.hide()
		check.call(dialog._view == null, "a closed window shows nothing (%s)" % scroll)
		editor._story.picked.emit("story-1")
		var at: Vector2 = canvas.stage_to_screen(Vector2(130, 200)) if canvas is StageCanvas else canvas.level_to_screen(60, 60)
		_mouse(canvas, at, true)
		_mouse(canvas, at, false)
		check.call(def["story_spots"].size() == 1 and canvas.spot == 0 and editor._story._spot_box.visible and editor._validate().is_empty(), "a click places it (%s): %s" % [scroll, editor._validate()])
		editor._story._again.button_pressed = true
		check.call(def["story_spots"][0]["again"], "it can come every time (%s)" % scroll)
		editor._use_select_tool()
		var was: int = def["story_spots"][0]["x"]
		_mouse(canvas, at, true)
		var move := InputEventMouseMotion.new()
		move.position = at + Vector2(30, 25)
		move.button_mask = MOUSE_BUTTON_MASK_LEFT
		canvas._gui_input(move)
		_mouse(canvas, move.position, false)
		check.call(def["story_spots"][0]["x"] > was, "it can be dragged (%s)" % scroll)
		canvas.select_exit(-1)
		check.call(canvas.spot == -1 and not editor._story._spot_box.visible, "something else is selected (%s)" % scroll)
		var row: RuleRow = editor._rules_box.find_children("*", "RuleRow", true, false).filter(func(r): return not r.is_queued_for_deletion())[0]
		check.call(row.choices["story"] == [{"id": "story-1", "label": "Text 1"}], "rules can name it (%s)" % scroll)
		canvas.select_spot(0)
		canvas.delete_selected()
		check.call(def["story_spots"].is_empty(), "a place can be deleted (%s)" % scroll)
		GameStory.place(def, "story-1", Vector2(60, 200))
		editor._story.remove_text("story-1")
		check.call(def["story"].is_empty() and def["story_spots"].is_empty() and editor._validate().is_empty(), "a removed text leaves nothing (%s)" % scroll)
		editor.queue_free()
		await root.get_tree().process_frame


static func _mouse(canvas: Control, at: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = at
	event.pressed = down
	canvas._gui_input(event)


func test_own_sprites_can_speak() -> void:
	var editor: Control = load("res://studios/arcade/editor/arcade_editor.gd").new()
	root.add_child(editor)
	editor._new_document(ScrollFrame.UP)
	var sprite := SpriteFormat.new_sprite("Captain")
	var drawing := SpriteFormat.new_image(16, 16)
	drawing.fill(Color.RED)
	SpriteFormat.set_images(sprite, [drawing])
	editor._sprite_panel._saved = [sprite]
	editor._story.add_text()
	var dialog: StoryDialog = editor._story_dialog
	dialog.set_speaker(0, dialog._speakers[-1])
	var doc: Dictionary = editor.document
	check.call(doc["definition"]["story"][0]["lines"][0]["name"] == "Captain" and doc["assets"]["sprites"].has(sprite["sprite_id"]), "a sprite can speak and travels with the game")
	check.call(ArcadeFormat.prepare(doc).ok(), "and is valid: %s" % ArcadeFormat.prepare(doc).errors)
	dialog.set_speaker(0, dialog._speakers[1])
	check.call(not doc["assets"]["sprites"].has(sprite["sprite_id"]) and doc["definition"]["story"][0]["lines"][0]["name"] == "", "a sprite nothing uses is dropped")
	editor.queue_free()
	await root.get_tree().process_frame
