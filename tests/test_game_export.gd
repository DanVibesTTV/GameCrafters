extends RefCounted
## Exporting a pinball table as a game: the zip, its page, the dialog, and the
## player that shows the table on its own.

const CONFIG := {"executable": "index", "args": [], "fileSizes": {"index.wasm": 3.0}}

var _check: Callable
var _root: Node


func run(check: Callable, root: Node, name: Callable) -> void:
	_check = check
	_root = root
	name.call("game_export_zip")
	_test_zip()
	name.call("game_export_page")
	_test_page()
	name.call("game_export_dialog")
	await _test_dialog()
	name.call("game_export_player")
	await _test_player()
	name.call("game_export_stage")
	await _test_stage()
	name.call("game_export_final")
	await _test_final()
	name.call("game_export_tap")
	await _test_tap()


func _test_zip() -> void:
	var doc := StarterTable.new_document("classic")
	doc["manifest"]["author"] = "Dana"
	var bytes := GameExport.to_zip(doc, CONFIG, {"index.wasm": PackedByteArray([1, 2, 3]), "index.js": PackedByteArray([4])})
	var path := OS.get_temp_dir().path_join("gamecrafters_export_test.zip")
	FileAccess.open(path, FileAccess.WRITE).store_buffer(bytes)
	var zip := ZIPReader.new()
	_check.call(zip.open(path) == OK, "the export is a zip")
	for file in ["index.html", "index.js", "index.wasm", GameExport.GAME_FILE, "GODOT_LICENSE.txt"]:
		_check.call(zip.file_exists(file), "%s is at the top of the zip" % file)
	_check.call(zip.read_file("index.wasm") == PackedByteArray([1, 2, 3]), "the engine is unchanged")
	var errors := PackedStringArray()
	var game := GamePackage.from_bytes(zip.read_file(GameExport.GAME_FILE), errors)
	zip.close()
	DirAccess.remove_absolute(path)
	var result := PinballFormat.prepare(game)
	_check.call(errors.is_empty() and result.ok(), "the table inside opens: %s" % " ".join(result.errors))
	_check.call(game["manifest"]["author"] == "Dana" and game["manifest"]["game_id"] == doc["manifest"]["game_id"], "its maker and id are kept")
	_check.call(game["assets"]["songs"].size() == 1, "the song comes along")


func _test_page() -> void:
	var doc := StarterTable.new_document("empty")
	doc["manifest"]["title"] = "</title><script>alert(\"$CONFIG\")</script>"
	doc["manifest"]["game_id"] = "it's </script>"
	var html := GameExport.page(doc, CONFIG)
	_check.call(html.count("<script>") == 2 and html.count("</script>") == 3, "a title can't add code to the page")
	_check.call(html.contains("&lt;script&gt;alert(&quot;$CONFIG&quot;)"), "it shows as it was typed")
	_check.call(html.contains("\"gamecrafters-game-it_s___script_\""), "the best score has a database of the game's own")
	_check.call(html.contains("src=\"index.js\""), "the page starts the engine")
	var line := html.substr(html.find("const GODOT_CONFIG = ") + 21)
	var config: Dictionary = JSON.parse_string(line.left(line.find(";\n")))
	_check.call(config["fileSizes"] == CONFIG["fileSizes"], "with the settings of the running build")
	_check.call(GameExport.game_path(PackedStringArray(config["args"].slice(1))) == "/" + GameExport.GAME_FILE, "and tells it which game to play")
	_check.call(GameExport.game_path(PackedStringArray(["test_x"])) == "", "without a game the editor opens")
	_check.call(CONFIG["args"].is_empty(), "the running build's settings stay as they were")


func _test_dialog() -> void:
	var editor: Control = load("res://studios/pinball/editor/pinball_editor.gd").new()
	_root.add_child(editor)
	await _root.get_tree().process_frame
	editor.store.start_new(StarterTable.new_document("empty"))
	var dialog: ExportDialog = editor._export_dialog
	var manifest: Dictionary = editor.store.document["manifest"]
	editor._ask_export()
	_check.call(dialog.visible and dialog._author.text == "" and dialog.get_ok_button().disabled, "outside the browser the dialog opens, but can't export")
	dialog.apply()
	_check.call(not editor.store.dirty and not manifest.has("author"), "nothing typed changes nothing")
	dialog._author.text = " Dana "
	dialog._guide.text = "x".repeat(500)
	dialog.apply()
	_check.call(manifest["author"] == "Dana" and manifest["guide"].length() == ExportDialog.MAX_GUIDE and editor.store.dirty, "the texts are kept in the table")
	dialog.hide()
	editor._ask_export()
	_check.call(dialog._author.text == "Dana", "and are there the next time")
	_check.call(dialog._look.selected == 0 and not manifest.has("view"), "a table is tilted unless its maker says otherwise")
	dialog._look.select(1)
	dialog.apply()
	_check.call(manifest["view"] == "flat" and not GamePackage.is_tilted(manifest), "the flat look can be chosen")
	dialog._look.select(0)
	dialog.apply()
	_check.call(GamePackage.is_tilted(manifest), "and taken back")
	dialog.hide()
	editor.store.document["definition"]["rules"] = [{"event": "nope", "actions": []}]
	editor._ask_export()
	_check.call(not dialog.visible, "a table with problems can't be exported")
	editor.store.dirty = false
	editor.queue_free()
	await _root.get_tree().process_frame


func _test_player() -> void:
	var doc := StarterTable.new_document("empty")
	doc["manifest"].merge({"title": "My table", "author": "Dana", "guide": "line\n".repeat(40)}, true)
	doc["definition"]["music"] = {"song": "", "start_section": ""}
	var path := OS.get_temp_dir().path_join("gamecrafters_player_test.gwgame")
	GamePackage.write_file(path, doc)
	var player: Control = load("res://app/teaser/teaser_player.gd").new()
	player.design_path = path
	player.teaser = false
	_root.add_child(player)
	player.set_anchors_preset(Control.PRESET_TOP_LEFT)
	player.size = Vector2(1280, 720)
	for i in 120:
		await _root.get_tree().process_frame
		if player.screen != player.Screen.LOADING:
			break
	_check.call(player.screen == player.Screen.TITLE and player._big.text == "MY TABLE", "the game opens on its title")
	_check.call(player._small.text.begins_with("BY DANA\n"), "with its maker")
	_check.call(not player._side.text.contains("Coming soon") and player._side.text.contains("GameCrafters: Pinball"), "and a small credit instead of the teaser's text")
	_check.call(player._guide.text == doc["manifest"]["guide"] and player._guide.visible and player._guide.get_line_count() * player._guide.get_line_height() <= player.size.y, "a long guide gets smaller letters")
	_check.call(is_equal_approx(player._guide.size.y, player.size.y), "and stays centered beside the table")
	_check.call(player.runtime.stage != null, "an exported game shows the table tilted")
	_test_mutes(player)
	await _test_turn(player)
	player._start()
	_check.call(player.runtime.lifecycle.is_in(GameLifecycle.State.RUNNING), "and it plays")
	player.queue_free()
	await _root.get_tree().process_frame
	DirAccess.remove_absolute(path)


func _tilted(slope: int, look := "classic", ramp := []) -> PinballRuntime:
	var doc := StarterTable.new_document(look)
	doc["definition"]["table"]["gravity"] = slope
	for part in doc["definition"]["parts"]:
		if part["type"] == "ramp" and not ramp.is_empty():
			part["points"] = ramp
	var runtime := PinballRuntime.new()
	runtime.tilted_view = true
	_root.add_child(runtime)
	runtime.load_game(PinballFormat.prepare(doc).document["definition"], GameSession.new("slope", true))
	return runtime


## The tilted view follows the simulation, which knows nothing about it.
func _test_stage() -> void:
	for look in ["classic", "decks", "space"]:
		var result := PinballFormat.prepare(StarterTable.new_document(look))
		var definition: Dictionary = result.document["definition"]
		var runtime := PinballRuntime.new()
		runtime.tilted_view = true
		_root.add_child(runtime)
		var errors := runtime.load_game(definition, GameSession.new("stage", true))
		_check.call(errors.is_empty() and runtime.stage != null, "%s loads with the tilted view" % look)
		runtime.start()
		runtime.set_physics_process(false)
		var stage := runtime.stage
		var sim := runtime.sim
		stage._process(0.0)
		_check.call(stage._balls.filter(func(b): return b.visible).size() == sim.balls.size(), "%s: every ball shows" % look)
		var camera := stage._camera
		var seen := Rect2(Vector2(0, runtime.display_bottom()), Vector2(runtime.screen.x, runtime.screen.y - runtime.display_bottom())).grow(1.0)
		var zoom := float(runtime.viewport.size.x) / runtime.screen.x
		var corners := [Vector2.ZERO, Vector2(320, 0), Vector2(0, 560), Vector2(320, 560)]
		_check.call(corners.all(func(c): return seen.has_point(camera.unproject_position(SolidMesh.at(c, 0.0)) / zoom)), "%s: the whole table is in the picture, below the display" % look)
		for solid in stage._solids:
			var part: Dictionary = definition["parts"][solid.part]
			if part["type"] == "target" and part["drop"]:
				sim.lamps[solid.part] = PinballParts.Lamp.LIT
				stage._process(0.0)
				_check.call(not solid.node.visible, "%s: a hit drop target is down" % look)
				break
		if look == "space":
			var bumper: PinballStage.Solid = stage._solids.filter(func(s): return definition["parts"][s.part]["type"] == "bumper")[0]
			var before := bumper.node.mesh
			sim.colors[bumper.part] = "green"
			stage._process(0.0)
			_check.call(bumper.node.mesh != before and bumper.look.begins_with("green"), "a rule's color reaches the solid part")
		if look == "decks":
			var ball: PinballSim.Ball = sim.balls[0]
			var ramp: int = stage._ramps.keys()[0]
			var path: RampPath = stage._ramps[ramp]
			_check.call(stage.ramp_height(ramp, 0.0) == 0.0 and stage.ramp_height(ramp, path.length) > PinballStage.FLOOR_HEIGHT and stage.ramp_height(ramp, path.climb_length) > PinballStage.FLOOR_HEIGHT, "a ramp climbs to the upper floor")
			ball.level = 1
			stage._process(0.0)
			_check.call(is_equal_approx(stage._balls[0].position.y, PinballStage.FLOOR_HEIGHT + PinballParts.BALL_RADIUS), "a ball on the upper floor is higher")
			ball.level = 0
			stage._process(0.05)
			var falling := stage._balls[0].position.y
			stage._process(1.0)
			_check.call(falling > PinballParts.BALL_RADIUS and stage._balls[0].position.y == PinballParts.BALL_RADIUS, "and falls back to the table")
		# Flat, every place is where the flat view draws it, or the two could not fade.
		runtime.set_depth(0.0)
		runtime.set_picture_size(Vector2(runtime.screen) * 2.0)
		_check.call(corners.all(func(c): return camera.unproject_position(SolidMesh.at(c, 0.0)).distance_to((c + Vector2(0, 40)) * 2.0) < 1.0), "%s: the flat view matches" % look)
		runtime.set_depth(1.0)
		runtime.set_picture_size(Vector2(runtime.screen) * 3.0)
		_check.call(runtime.viewport.size == runtime.screen * 3, "%s: the picture is as sharp as the window" % look)
		runtime.unload()
		runtime.queue_free()
		await _root.get_tree().process_frame


	var lean := {}
	for slope in [50, 100, 200]:
		var runtime := _tilted(slope)
		lean[slope] = 90.0 + rad_to_deg(runtime.stage._camera.rotation.x)
		var fits := [Vector2.ZERO, Vector2(320, 0), Vector2(0, 560), Vector2(320, 560)].all(func(c):
			var at := runtime.stage._camera.unproject_position(SolidMesh.at(c, 0.0)) * runtime.screen.x / runtime.viewport.size.x
			return at.x >= -1.0 and at.x <= 321.0 and at.y >= runtime.display_bottom() - 1.0 and at.y <= runtime.screen.y + 1.0)
		_check.call(fits, "the whole table shows at a slope of %d%%" % slope)
		runtime.unload()
		runtime.queue_free()
	_check.call(is_equal_approx(lean[100], PinballStage.MAX_TILT) and is_equal_approx(lean[50], lean[100] / 2.0) and is_equal_approx(lean[200], lean[100]), "the slope sets the tilt, 100% is the most")
	for slope in [50, 100]:
		var runtime := _tilted(slope, "decks", [[230, 400], [280, 60], [200, 14], [120, 20], [110, 90]])
		var stage := runtime.stage
		var clear := true
		for i in stage._ramps:
			var path: RampPath = stage._ramps[i]
			for k in 21:
				var s := path.length * k / 20.0
				var ball := SolidMesh.at(path.point(s), stage.ramp_height(i, s) + PinballParts.BALL_RADIUS * 2.0)
				clear = clear and stage._camera.unproject_position(ball).y * runtime.screen.x / runtime.viewport.size.x >= runtime.display_bottom() - 1.0
		_check.call(clear, "a ball on a ramp along the top edge stays below the score at a slope of %d%%" % slope)
		_check.call(runtime.display_bottom() < runtime.screen.y / 4.0 and runtime.view.get_viewport() != runtime.viewport, "which is on the backbox")
		runtime.unload()
		runtime.queue_free()
	await _root.get_tree().process_frame


## The editor's second playtest is the exported game's own player.
func _test_final() -> void:
	var editor: Control = load("res://studios/pinball/editor/pinball_editor.gd").new()
	editor.size = Vector2(1280, 690)
	_root.add_child(editor)
	await _root.get_tree().process_frame
	editor.store.start_new(StarterTable.new_document("empty"))
	editor.store.document["manifest"]["author"] = "Dana"
	editor.store.dirty = false
	var title := _root.get_window().title
	editor._toggle_final()
	for i in 120:
		await _root.get_tree().process_frame
		if editor._final.screen != editor._final.Screen.LOADING:
			break
	var player: Control = editor._final
	_check.call(player.screen == player.Screen.TITLE and player._small.text.begins_with("BY DANA\n"), "the final playtest opens on the game's title")
	_check.call(player.runtime.stage != null and not editor._canvas.visible and editor._final_area.visible, "tilted, in place of the editor")
	_check.call(_root.get_window().title == title, "the window keeps its title")
	var middle: Vector2 = editor._final_area.get_global_rect().get_center()
	_tap(middle)
	_check.call(player.runtime.lifecycle.is_in(GameLifecycle.State.RUNNING) and player._touch.is_empty(), "a tap starts it")
	var score := Vector2(middle.x, player._view.get_global_rect().position.y + 10)
	_tap(score)
	_check.call(player.screen == player.Screen.PAUSED, "a tap on the score pauses")
	_tap(score)
	_check.call(player.screen == player.Screen.PLAYING, "and a second one goes on")
	player._mutes[&"Music"].button_pressed = true
	editor._toggle_playtest()
	_check.call(editor._final == null and editor._runtime != null and editor._runtime.stage == null, "F5 switches to the flat playtest")
	_check.call(not AudioServer.is_bus_mute(AudioServer.get_bus_index(&"Music")), "a mute ends with the final playtest")
	editor._toggle_final()
	_check.call(editor._runtime == null and editor._final != null, "and F6 back")
	for visit in 3:
		for i in 120:
			await _root.get_tree().process_frame
			if editor._final.screen != editor._final.Screen.LOADING:
				break
		player = editor._final
		_check.call(player.size == editor._final_area.size and player.size.x > 600.0 and player._view.size.y > 300.0, "opened again (%d), it fills its place" % visit)
		player._start()
		_check.call(player.runtime.lifecycle.is_in(GameLifecycle.State.RUNNING), "and plays again")
		editor._toggle_final()
		await _root.get_tree().process_frame
		editor.store.start_new(StarterTable.new_document(["classic", "decks", "space"][visit]))
		editor.store.dirty = false
		editor._toggle_final()
	editor.studio_hidden()
	_check.call(editor._final == null and editor._canvas.visible and not editor.store.dirty, "leaving the studio stops it, and the table is unchanged")
	editor.queue_free()
	await _root.get_tree().process_frame


## A tap as the browser sends it: the click that Godot makes of it comes first.
func _tap(at: Vector2) -> void:
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.device = InputEvent.DEVICE_ID_EMULATION
		click.button_index = MOUSE_BUTTON_LEFT
		var tap := InputEventScreenTouch.new()
		for event: InputEvent in [click, tap]:
			event.position = at
			event.pressed = pressed
			_root.push_input(event, true)


## What the start scene of an exported game does, with a real tap.
func _test_tap() -> void:
	var path := OS.get_temp_dir().path_join("gamecrafters_tap_test.gwgame")
	var doc := StarterTable.new_document("empty")
	doc["definition"]["music"] = {"song": "", "start_section": ""}
	GamePackage.write_file(path, doc)
	var view := SubViewport.new()
	view.size = Vector2i(960, 720)
	_root.add_child(view)
	var window := _root.get_window()
	var scale_mode := window.content_scale_mode
	var start: Control = load("res://app/start.tscn").instantiate()
	start.arguments = PackedStringArray([GameExport.GAME_ARGUMENT + path])
	view.add_child(start)
	var player: Control = start.get_child(0)
	for i in 120:
		await _root.get_tree().process_frame
		if player.screen != player.Screen.LOADING:
			break
	_check.call(player.screen == player.Screen.TITLE, "the start scene opens the game it was given")
	var tap := InputEventScreenTouch.new()
	tap.position = Vector2(480, 300)
	tap.pressed = true
	view.push_input(tap)
	_check.call(player.screen == player.Screen.PLAYING, "a tap starts it")
	view.queue_free()
	window.content_scale_mode = scale_mode
	await _root.get_tree().process_frame
	DirAccess.remove_absolute(path)


## The button that turns the table between 3D and flat.
func _test_turn(player: Control) -> void:
	var table: PinballRuntime = player.runtime
	var tilted := table.screen
	var key := InputEventKey.new()
	key.physical_keycode = KEY_V
	key.pressed = true
	player._unhandled_input(key)
	_check.call(player._depth_button.button_pressed and player._turning.is_running() and table.depth == 1.0, "V starts turning it, without a jump")
	player._turning.custom_step(player.TURN_TIME / 2.0)
	_check.call(table.depth > 0.3 and table.depth < 0.7 and table.screen.y > tilted.y and table.screen.y < PinballRuntime.SCREEN.y, "halfway it is in between")
	player._turning.custom_step(player.TURN_TIME)
	_check.call(table.depth == 0.0 and table.screen == PinballRuntime.SCREEN and table.display_bottom() == PinballRuntime.DISPLAY_HEIGHT, "then it has the flat view's shape")
	_check.call(table.viewport.disable_3d and not table.stage.is_processing() and table._flat_picture.visible, "and the 3D view rests")
	_check.call(is_equal_approx(player._view.size.x / player._view.size.y, 320.0 / 600.0), "the player lays it out again")
	var cfg := ConfigFile.new()
	cfg.load(player.BEST_FILE)
	_check.call(cfg.get_value("flat", player._game_id, false), "the choice is kept for the next visit")
	player._depth_button.button_pressed = false
	player._turning.custom_step(player.TURN_TIME)
	_check.call(table.depth == 1.0 and table.screen == tilted and not table.viewport.disable_3d and not table._flat_picture.visible, "a second press brings 3D back")


func _test_mutes(player: Control) -> void:
	var muted := func(bus): return AudioServer.is_bus_mute(AudioServer.get_bus_index(bus))
	var music := MusicPlayer.new()
	music._ensure_player()
	var sounds := SoundPlayer.new()
	sounds._free_voice("")
	_check.call(music._player.bus == &"Music" and sounds._voices[0].bus == &"Sounds", "music and sounds have a bus each")
	music.free()
	sounds.free()
	player._mutes[&"Music"].button_pressed = true
	_check.call(muted.call(&"Music") and not muted.call(&"Sounds"), "one button mutes only the music")
	player._mutes[&"Music"].set_muted(false)
	player._load_mutes()
	_check.call(muted.call(&"Music"), "the choice is kept for the next visit")
	player._mutes[&"Music"].button_pressed = false
	_check.call(not muted.call(&"Music"), "a second press brings it back")
	for window: Vector2 in [Vector2(1280, 720), Vector2(412, 839), Vector2(360, 600)]:
		player.size = window
		player._show_mutes()
		var table: Rect2 = player._view.get_rect()
		var free: bool = player._mutes.values().all(func(b): return not b.get_rect().intersects(table))
		_check.call(free or window.x == 360, "at %s the buttons stay off the table" % window)
		player.screen = player.Screen.PLAYING
		player._show_mutes()
		_check.call(player._mutes[&"Music"].visible == free, "at %s they show during play only if they are" % window)
		player.screen = player.Screen.TITLE
	player.size = Vector2(1280, 720)
