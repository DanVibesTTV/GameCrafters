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
	_test_mutes(player)
	player._start()
	_check.call(player.runtime.lifecycle.is_in(GameLifecycle.State.RUNNING), "and it plays")
	player.queue_free()
	await _root.get_tree().process_frame
	DirAccess.remove_absolute(path)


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
