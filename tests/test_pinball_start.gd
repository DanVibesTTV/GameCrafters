extends RefCounted
## What a new player of GameCrafters: Pinball meets first: the welcome dialog,
## the guided start, the example tables and the pre-made sprites and song, and
## how the app differs from GameCrafters: Arcade. run_tests.gd runs every test_*
## method here with its own check() and the scene tree root.

const EDITOR := preload("res://studios/pinball/editor/pinball_editor.gd")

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


func _editor() -> Control:
	var editor: Control = EDITOR.new()
	root.add_child(editor)
	editor.size = Vector2(1280, 690)
	await _frames(2)
	return editor


func _frames(n: int) -> void:
	for i in n:
		await root.get_tree().process_frame


func test_examples_open_as_own_copies() -> void:
	var editor := await _editor()
	for example: Dictionary in EDITOR.WELCOME["examples"]:
		var original := GamePackage.read_file(example["path"], PackedStringArray())
		editor._welcome.example_picked.emit(example)
		var manifest: Dictionary = editor.store.document["manifest"]
		check.call(manifest["title"] == "My " + example["title"], "%s opens (%s)" % [example["title"], editor._status.text])
		check.call(manifest["game_id"] != original["manifest"]["game_id"], "with an id of its own")
		check.call(not editor.store.dirty and PinballFormat.prepare(editor.store.document).ok(), "ready to play, nothing to save yet")
		check.call(ResourceLoader.exists(example["icon"]), "and it has a picture")
	editor.store.show_open_dialog()
	var list: ItemList = editor.store._open_list
	check.call(list.get_item_text(list.item_count - 2) == "Midnight Circuit   (example, opens a copy)", "the Open dialog lists them")
	list.select(list.item_count - 1)
	editor.store._open_selected()
	check.call(editor.store.title() == "My Storm Relay", "and opens them")
	editor.queue_free()


func test_a_new_player_is_welcomed_once() -> void:
	var editor := await _editor()
	editor.store._draft = "user://drafts/none.gwgame"
	editor.store._dir = "user://designs_welcome_test"
	DirAccess.make_dir_recursive_absolute(editor.store._dir)
	editor.start_session()
	check.call(editor._welcome.visible, "without a saved table the welcome dialog opens")
	editor._welcome.hide()
	editor.store.save()
	editor.start_session()
	check.call(not editor._welcome.visible, "with one, the table opens instead")
	DirAccess.remove_absolute(editor.store._path(editor.store.document["manifest"]["game_id"]))
	DirAccess.remove_absolute(editor.store._dir)
	editor.queue_free()


func test_guided_start_from_first_to_last_step() -> void:
	var editor := await _editor()
	editor.start_guide()
	var guide: GuidedStart = editor._guide
	await _frames(2)
	check.call(guide.visible and guide.step == 0, "starts, and does not run ahead")
	editor._toggle_playtest()
	await _frames(2)
	check.call(guide.step == 1 and guide.is_visible_in_tree(), "playtest started, the guide stays")
	editor._toggle_playtest()
	await _frames(2)
	check.call(guide.step == 2, "playtest stopped")
	editor._tool_buttons["bumper"].pressed.emit()
	await _frames(2)
	check.call(guide.step == 3, "bumper picked")
	for x in [60, 100]:
		editor._canvas.place("bumper", Vector2(x, 330))
	await _frames(2)
	check.call(guide.step == 4 and editor._canvas.tool == "select", "bumpers placed")
	var rule: Dictionary = editor._definition()["rules"][0]
	check.call(rule["event"] == PinballBlocks.EVENT_BUMPER and rule["actions"][0]["block"] == "add_score", "rule 1 is what the text says")
	var row: RuleRow = editor._rule_row_of(JSON.stringify(rule))
	check.call(row != null, "its row can be outlined")
	row.move_requested.emit(1)
	await _frames(2)
	check.call(guide.step == 4, "moving the rule is not changing it")
	rule["actions"][0]["params"]["amount"] = 999
	row.changed.emit()
	await _frames(2)
	check.call(guide.step == 5, "rule changed")
	editor._toggle_final()
	await _frames(3)
	check.call(guide.step == 5 and guide.is_visible_in_tree(), "the guide waits while the finished game plays")
	editor._toggle_final()
	await _frames(2)
	check.call(guide.step == 6, "seen in 3D")
	editor.store.save()
	await _frames(2)
	check.call(not guide.is_running() and not guide.visible, "saving ends the guide")
	DirAccess.remove_absolute(editor.store._path(editor.store.document["manifest"]["game_id"]))
	editor.start_guide()
	editor.store.open_example(EDITOR.WELCOME["examples"][0])
	check.call(not guide.is_running(), "opening another table closes the guide")
	editor.queue_free()


func test_midnight_circuit_assets_are_pre_made() -> void:
	var table := GamePackage.read_file(BuiltinSprites.SOURCE, PackedStringArray())
	var sprites := BuiltinSprites.all()
	check.call(sprites.size() == table["assets"]["sprites"].size(), "all of its sprites (%d)" % sprites.size())
	check.call(BuiltinSongs.by_id(BuiltinSongs.MIDNIGHT_CIRCUIT_ID).get("title") == "Midnight Circuit", "and its song")
	sprites[0]["title"] = "Changed"
	check.call(BuiltinSprites.all()[0]["title"] != "Changed", "edits stay out of the originals")
	var editor := await _editor()
	editor.store.start_new(StarterTable.new_document("empty"))
	var bumper: Dictionary = editor._canvas.place("bumper", Vector2(147, 200))
	await _frames(1)
	var panel: PartPanel = editor._part_panel
	var at: int = panel._sprites.find_custom(func(e): return e["sprite"]["sprite_id"] == "drone")
	check.call(at >= 0 and panel._sprites[at]["builtin"], "a part can wear one")
	panel.use_sprite(panel._sprites[at]["sprite"])
	check.call(bumper["sprite"] == "drone" and editor.store.document["assets"]["sprites"].has("drone"), "it travels with the table")
	check.call(PinballFormat.prepare(editor.store.document).ok(), "which stays valid")
	# In the table it came from, a sprite is listed once.
	var own := SpriteLibrary.list_all(table["assets"]["sprites"]).filter(func(e): return e["sprite"]["sprite_id"] == "drone")
	check.call(own.size() == 1 and not own[0]["builtin"], "the game's own version comes first")
	editor.queue_free()
	var pixel := PixelEditor.new()
	root.add_child(pixel)
	pixel._show_open_dialog()
	var last: Dictionary = pixel._open_list.get_item_metadata(pixel._open_list.item_count - 1)
	check.call(pixel._open_list.get_item_text(pixel._open_list.item_count - 1).contains("pre-made") and not BuiltinSprites.all().any(func(s): return s["sprite_id"] == last["sprite_id"]), "PixelStudio opens them as copies")
	pixel.queue_free()


func test_the_pinball_edition() -> void:
	Edition.pinball = true
	var view := SubViewport.new()
	view.size = Vector2i(1280, 720)
	root.add_child(view)
	var host: Control = load("res://app/main.tscn").instantiate()
	view.add_child(host)
	await _frames(3)
	check.call(host._current == host.PINBALL and host._studio_buttons[host.PINBALL].button_pressed, "it opens on Pinball")
	var arcade: Button = host._studio_buttons[0]
	check.call(not arcade.toggle_mode and not arcade.disabled and not arcade.pressed.is_connected(host.show_studio), "Arcade is a link to its own page")
	var pixel: PixelEditor = host._studios[2]
	host.show_studio(2)
	await _frames(2)
	check.call(not pixel._use_pick.is_visible_in_tree() and not pixel._states_box.is_visible_in_tree(), "PixelStudio leaves out what tables don't use")
	check.call(pixel._problems.text.contains("table"), "and says where sprites go")
	pixel._open_sprite(BuiltinSprites.all().filter(func(s): return s["frames"].size() == 4)[0], "")
	await _frames(2)
	check.call(pixel._problems.get_global_rect().end.x <= 1280, "a sprite with four frames leaves room for the right panel")
	pixel._help.open()
	check.call(pixel._help._topics.item_count == 2, "its help is about tables")
	view.free()
	var intro: Control = load("res://app/intro/intro.tscn").instantiate()
	root.add_child(intro)
	check.call(intro.code_label.text.contains("GameCrafters: Pinball"), "the intro names the edition")
	intro.free()
	Edition.pinball = false
