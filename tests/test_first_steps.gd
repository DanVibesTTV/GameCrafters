extends RefCounted
## What a new player meets first, and what keeps their work: the welcome dialog,
## the guided start, example games, drafts and imports. run_tests.gd runs every
## test_* method here with its own check() and the scene tree root.

const EDITOR := preload("res://studios/arcade/editor/arcade_editor.gd")

var check: Callable
var root: Node
var _made: PackedStringArray = []


func run(p_check: Callable, p_root: Node, set_current: Callable) -> void:
	check = p_check
	root = p_root
	for m in get_method_list():
		var name: String = m["name"]
		if name.begins_with("test_"):
			set_current.call(name)
			await call(name)
	for path in _made:
		DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(EDITOR.DRAFT_FILE)


func _editor() -> Control:
	var editor: Control = EDITOR.new()
	root.add_child(editor)
	editor.size = Vector2(1280, 690)
	await _frames(2)
	return editor


func _frames(n: int) -> void:
	for i in n:
		await root.get_tree().process_frame


func _save(editor: Control) -> String:
	editor._save()
	var path: String = editor._design_path(editor.document["manifest"]["game_id"])
	_made.append(path)
	return path


func test_examples_open_as_own_copies() -> void:
	var editor := await _editor()
	var ids := {}
	for example: Dictionary in WelcomeDialog.EXAMPLES:
		var original := GamePackage.read_file(example["path"], PackedStringArray())
		editor._open_example(example)
		var manifest: Dictionary = editor.document["manifest"]
		check.call(manifest["title"] == "My " + example["title"], "%s opens (%s)" % [example["title"], editor._status.text])
		check.call(manifest["game_id"] != original["manifest"]["game_id"], "with an id of its own")
		check.call(editor._validate().is_empty() and not editor.dirty, "ready to play, nothing to save yet")
		ids[manifest["game_id"]] = true
		editor._open_example(example)
		ids[editor.document["manifest"]["game_id"]] = true
	check.call(ids.size() == 2 * WelcomeDialog.EXAMPLES.size(), "opening an example again never reuses a copy")
	editor._show_open_dialog()
	var names := []
	for i in editor._open_list.item_count:
		names.append(editor._open_list.get_item_text(i))
	check.call(names.any(func(n): return n.begins_with("Static Hive   (example")), "the Open dialog lists them")
	editor.queue_free()


func test_draft_survives_a_restart() -> void:
	var editor := await _editor()
	editor._new_document("right")
	check.call(not EDITOR.has_draft(), "no draft without changes")
	editor._title_edit.text = "Half done"
	editor._title_edit.text_changed.emit("Half done")
	check.call(editor.has_unsaved(), "closing now would lose the change")
	editor._draft_due = 1
	await _frames(2)
	check.call(EDITOR.has_draft() and not editor.has_unsaved(), "the draft is written")
	var game_id: String = editor.document["manifest"]["game_id"]
	editor.free()

	editor = await _editor()
	editor.start_session()
	check.call(editor.document["manifest"]["title"] == "Half done" and editor.document["manifest"]["game_id"] == game_id, "the next start brings it back")
	check.call(editor.dirty and editor._sideways() and not editor._welcome.visible, "as unsaved work, without the welcome dialog")
	check.call(EDITOR.has_draft(), "and the draft stays until it is saved")
	_save(editor)
	check.call(not EDITOR.has_draft(), "saving clears the draft")
	editor.free()

	editor = await _editor()
	editor.start_session()
	check.call(editor.document["manifest"]["game_id"] == game_id and not editor.dirty, "then the saved design opens")
	# Changes made just before switching studios are kept too.
	editor.dirty = true
	editor.studio_hidden()
	check.call(EDITOR.has_draft(), "a hidden studio writes its draft first")
	editor._new_document()
	check.call(not EDITOR.has_draft(), "discarding clears the draft")
	editor.queue_free()


func test_broken_draft_is_not_fatal() -> void:
	var editor := await _editor()
	DirAccess.make_dir_recursive_absolute(EDITOR.DRAFT_FILE.get_base_dir())
	var f := FileAccess.open(EDITOR.DRAFT_FILE, FileAccess.WRITE)
	f.store_string("not a package")
	f.close()
	check.call(not editor._restore_draft() and not editor.document.is_empty(), "a broken draft is skipped")
	DirAccess.remove_absolute(EDITOR.DRAFT_FILE)
	editor.queue_free()


func test_import_never_replaces_a_saved_design() -> void:
	var editor := await _editor()
	editor._new_document()
	var bytes := GamePackage.to_bytes(editor.document)
	var id: String = editor.document["manifest"]["game_id"]
	editor._open_bytes(bytes, "new.gwgame")
	check.call(editor.document["manifest"]["game_id"] == id and editor.dirty, "a design from elsewhere keeps its id and is not saved yet")
	var path := _save(editor)
	editor._open_bytes(bytes, "again.gwgame")
	check.call(editor.document["manifest"]["game_id"] != id and editor.document["manifest"]["title"] == "Untitled shooter (imported)", "a second one is a copy")
	check.call(_save(editor) != path, "saved next to the first")
	editor._open_bytes("nonsense".to_utf8_buffer(), "bad.gwgame")
	check.call("Could not open bad.gwgame" in editor._status.text and not editor.dirty, "a bad file changes nothing")
	editor.queue_free()


func test_guided_start_from_first_to_last_step() -> void:
	var editor := await _editor()
	editor.start_guide()
	var guide: GuidedStart = editor._guide
	await _frames(2)
	check.call(guide.visible and guide.step == 0, "starts, and does not run ahead")
	editor._start_playtest()
	await _frames(2)
	check.call(guide.step == 1, "playtest started")
	editor._stop_playtest()
	await _frames(2)
	check.call(guide.step == 2, "playtest stopped")
	editor._tool_buttons["diver"].pressed.emit()
	await _frames(2)
	check.call(guide.step == 3, "enemy picked")
	var canvas: LevelCanvas = editor._canvas
	for i in 3:
		var at := canvas.level_to_screen(60 + i * 40, 360)
		check.call(Rect2(Vector2.ZERO, canvas.size).has_point(at), "the place to click is on screen")
		canvas._on_left_press(at, false)
		canvas._drag = LevelCanvas.Drag.NONE
	await _frames(2)
	check.call(guide.step == 4 and canvas.tool == "select", "enemies placed")
	var row: RuleRow = editor._first_rule_row()
	check.call(row.rule["condition"]["params"]["type"] == "grunt" and row.rule["actions"][0]["block"] == "add_score", "rule 1 is what the text says")
	row.move_requested.emit(1)
	await _frames(2)
	check.call(guide.step == 4 and editor._rule_row_of(row.rule) == row, "moving the rule is not changing it")
	row.move_requested.emit(-1)
	row.rule["actions"][0]["params"]["amount"] = 999
	row.changed.emit()
	await _frames(2)
	check.call(guide.step == 5, "rule changed")
	editor._start_playtest()
	await _frames(2)
	editor._stop_playtest()
	await _frames(2)
	check.call(guide.step == 6, "played again")
	_save(editor)
	await _frames(2)
	check.call(not guide.is_running() and not guide.visible, "saving ends the guide")
	# Skipping gets through too, and opening something else ends it.
	editor.start_guide()
	for i in 7:
		guide.next()
	check.call(not guide.is_running(), "every step can be skipped")
	editor.start_guide()
	editor._open_example(WelcomeDialog.EXAMPLES[0])
	check.call(not guide.is_running(), "opening another design closes the guide")
	editor.queue_free()
