extends RefCounted
## Scroll direction (arcade format 13): side-scrollers in the runtime, the view
## and the editor. run_tests.gd runs every test_* method here with its own
## check() and the scene tree root.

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


func _runtime(scroll: String) -> ShooterRuntime:
	var def := ArcadeFormat.default_definition(scroll)
	def["enemies"] = [{"type": "zigzag", "x": 60, "at": 330}, {"type": "tank", "x": 180, "at": 330}]
	def["blocks"] = [{"type": "brick", "x": 112, "at": 400}]
	var rt := ShooterRuntime.new()
	root.add_child(rt)
	rt.set_physics_process(false)
	var errors := rt.load_game(def, GameSession.new("test", true))
	check.call(errors.is_empty(), "loads: %s" % ", ".join(errors))
	rt.start()
	return rt


func test_older_games_keep_scrolling_up() -> void:
	var doc := ArcadeFormat.new_document()
	doc["format_version"] = 12
	doc["definition"]["field"].erase("scroll")
	var r := ArcadeFormat.prepare(doc)
	check.call(r.ok() and r.document["definition"]["field"]["scroll"] == "up", "format 12 becomes an up game: %s" % ", ".join(r.errors))
	check.call(not ArcadeFormat.new_document()["definition"]["field"]["scroll"] == "right", "new games scroll up unless asked")
	for bad in ["left", "", 3, null]:
		doc = ArcadeFormat.new_document("Test", "right")
		check.call(ArcadeFormat.prepare(doc).ok(), "a side-scroller is valid")
		doc["definition"]["field"]["scroll"] = bad
		r = ArcadeFormat.prepare(doc)
		check.call(not r.ok() and "scroll direction" in r.errors[0], "scroll %s is refused" % [bad])


func test_controls_and_screen_are_turned_together() -> void:
	var frame := ScrollFrame.new({"field": {"scroll": "right"}})
	check.call(frame.screen_size() == Vector2(320, 240), "a wide screen")
	# Moving the stick moves the ship the same way on screen, in both games.
	for scroll in ["up", "right"]:
		for dir in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
			var rt := _runtime(scroll)
			rt.sim.player_pos = Vector2(120, 160)
			var before := rt.frame.to_screen(rt.sim.player_pos)
			rt.step_once({"x": dir.x, "y": dir.y, "fire": false})
			var moved := rt.frame.to_screen(rt.sim.player_pos) - before
			check.call(moved.normalized().is_equal_approx(dir), "%s: stick %s moves the ship %s" % [scroll, dir, moved])
			rt.queue_free()


func test_side_scroller_flies_right() -> void:
	var rt := _runtime("right")
	check.call(rt.viewport.size == Vector2i(320, 240), "the screen is 320 x 240")
	check.call(rt.frame.to_screen(rt.sim.player_pos) == Vector2(30, 120), "the ship starts at the left")
	var block := rt.frame.rect_to_screen(Rect2(112, rt.sim._block_top(25), 16, 16))
	for i in 60:
		rt.step_once({"fire": true})
	check.call(rt.frame.to_screen(rt.sim.enemies[0]["pos"]).x > 280, "enemies come in from the right")
	var shot: Dictionary = rt.sim.player_bullets[0]
	check.call(rt.frame.to_screen(shot["pos"]).x > 40 and is_equal_approx(rt.frame.to_screen(shot["pos"]).y, 120), "shots fly to the right")
	var now := rt.frame.rect_to_screen(Rect2(112, rt.sim._block_top(25), 16, 16))
	check.call(now.size == Vector2(16, 16) and now.position.y == 112 and now.position.x < block.position.x - 25, "blocks move to the left")
	rt.queue_free()


## The same design plays the same in both directions: only the screen turns.
func test_both_directions_play_alike() -> void:
	var up := _runtime("up")
	var right := _runtime("right")
	for i in 600:
		var side := 1.0 if (i / 50) % 2 == 0 else -1.0
		up.step_once({"x": side, "y": -0.2, "fire": true})
		right.step_once({"x": 0.2, "y": side, "fire": true})
	check.call(up.sim.player_pos.is_equal_approx(right.sim.player_pos), "same place")
	check.call(up.sim.score == right.sim.score and up.sim.score > 0 and up.sim.player_lives == right.sim.player_lives, "same score and lives")
	up.queue_free()
	right.queue_free()


func test_own_enemies_come_in_from_fully_off_screen() -> void:
	for case in [["up", 10.0], ["right", 32.0]]:
		var def := ArcadeFormat.default_definition(case[0])
		def["enemy_types"] = [{"id": "worm", "name": "Worm", "sprite": "s", "base": "grunt", "radius": 7, "width": 64, "height": 20}]
		var sim := ShooterSim.new()
		sim.setup(def, BlockCompiler.new(ShooterBlocks.library()).compile(def["rules"]).program)
		check.call(sim._margin("worm") == case[1], "%s: starts %s px outside" % case)
	var def := ArcadeFormat.default_definition("right")
	def["enemy_types"] = [{"id": "worm", "name": "Worm", "sprite": "s", "base": "grunt", "radius": 7, "height": 20}]
	check.call(ShooterBlocks.enemy_catalog(def)["worm"]["length"] == 20, "without a width, the height counts")
	def["enemy_types"][0]["width"] = 900
	check.call(not ArcadeFormat.check_own_types(def).is_empty(), "a width out of range is refused")


func test_built_in_ships_face_sideways() -> void:
	var up := PixelSprites.make_image("player", 1)
	var right := PixelSprites.make_image("player", 1, true)
	var boss := PixelSprites.make_image("boss", 1, true)
	check.call(boss.get_size() == Vector2i(14, 23), "the turned boss is taller than wide")
	# The nose: one pixel in the middle of the upper edge, then of the right edge.
	check.call(up.get_pixel(3, 0).a == 1.0 and up.get_pixel(0, 0).a == 0.0, "nose up")
	check.call(right.get_pixel(6, 3).a == 1.0 and right.get_pixel(6, 0).a == 0.0 and right.get_pixel(0, 0).a == 1.0, "nose right")


func test_editor_makes_a_side_scroller() -> void:
	var editor: Control = load("res://studios/arcade/editor/arcade_editor.gd").new()
	root.add_child(editor)
	editor.size = Vector2(1280, 690)
	await root.get_tree().process_frame
	check.call(not editor._sideways() and editor._canvas_scroll.visible and not editor._canvas_scroll_sideways.visible, "opens with an up game")
	editor._new_document("right")
	await root.get_tree().process_frame
	await root.get_tree().process_frame
	var canvas: LevelCanvas = editor._canvas
	check.call(editor._sideways() and editor._validate().is_empty(), "the sideways starter level is ready to play")
	check.call(editor._canvas_scroll_sideways.visible and not editor._canvas_scroll.visible, "the scroll bar is under the map")
	# The level runs from left to right, and the whole field and the minimap fit.
	var start := canvas.level_to_screen(0, 0)
	var ahead := canvas.level_to_screen(0, 100)
	check.call(ahead.x > start.x and ahead.y == start.y, "the level runs to the right")
	check.call(canvas.screen_to_level(canvas.level_to_screen(40, 500)).is_equal_approx(Vector2(40, 500)), "map positions go both ways")
	check.call(canvas.level_to_screen(240, 0).y < canvas._minimap_rect().position.y and canvas._minimap_rect().end.y <= canvas.size.y, "field and minimap fit (%s)" % canvas.size)
	# Placing an enemy and painting a block put them where the pointer is.
	canvas.tool = "tank"
	var def: Dictionary = editor.document["definition"]
	canvas._on_left_press(canvas.level_to_screen(80, 340), false)
	canvas._drag = LevelCanvas.Drag.NONE
	check.call(def["enemies"].back() == {"type": "tank", "x": 80, "at": 340}, "an enemy lands under the pointer (%s)" % def["enemies"].back())
	canvas.tool = "steel"
	canvas._on_left_press(canvas.level_to_screen(24, 360), false)
	canvas._drag = LevelCanvas.Drag.NONE
	check.call(def["blocks"].back() == {"type": "steel", "x": 16, "at": 352}, "a block lands under the pointer (%s)" % def["blocks"].back())
	canvas._jump_minimap(canvas._minimap_rect().end)
	check.call(canvas.view_bottom == canvas.max_view_bottom() and editor._canvas_scroll_sideways.value == canvas.view_bottom, "the minimap jumps to the level's end")
	# It plays, and a new up game puts everything back.
	editor._start_playtest()
	check.call(editor._runtime != null and editor._runtime.viewport.size == Vector2i(320, 240), "playtest starts sideways")
	editor._stop_playtest()
	editor._new_document()
	check.call(not editor._sideways() and editor._canvas_scroll.visible and not editor._editor_area.vertical, "back to an up game")
	editor.queue_free()


func test_direction_names() -> void:
	check.call(ShooterBlocks.value_label("swoop_left") == "Swoop left" and ShooterBlocks.value_label("swoop_left", true) == "Swoop up", "swoops are named after the screen")
	check.call(ShooterBlocks.value_label("ring8", true) == "Ring 8", "other names stay")
