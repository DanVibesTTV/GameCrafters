class_name CutscenePanel
extends VBoxContainer
## The list of the game's cutscenes beside the map. A click opens one in
## [CutsceneStudio].

signal scenes_changed
signal edit_requested(id: String)

var _definition: Dictionary = {}
var _hint := Label.new()
var _rows := VBoxContainer.new()
var _add := Button.new()


func _init() -> void:
	var title := Label.new()
	title.text = "Cutscenes"
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", StudioTheme.CYAN)
	add_child(title)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD
	_hint.add_theme_color_override("font_color", StudioTheme.MUTED)
	_hint.add_theme_font_size_override("font_size", 12)
	add_child(_hint)
	add_child(_rows)
	_add.text = "+ Add cutscene"
	_add.tooltip_text = "A scene in which characters walk, talk and come and go"
	_add.focus_mode = Control.FOCUS_NONE
	_add.pressed.connect(add_scene)
	add_child(_add)


func show_scenes(definition: Dictionary) -> void:
	_definition = definition
	var list := GameCutscenes.of(definition)
	_hint.text = "None yet. Let characters walk, talk and come and go." if list.is_empty() else "Click one to open it in CutSceneStudio. The rule action \"Play cutscene\" shows it."
	_add.disabled = list.size() >= GameCutscenes.MAX_SCENES
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	# The parts of a scene stand below each other.
	var ordered := []
	for s in list:
		if GameCutscenes.before(definition, s["id"]).is_empty():
			ordered.append_array(GameCutscenes.parts(definition, s["id"]))
	for s in ordered:
		var row := HBoxContainer.new()
		var open := Button.new()
		open.text = s["name"]
		open.tooltip_text = "Open in CutSceneStudio"
		var last := GameCutscenes.before(definition, s["id"])
		if not last.is_empty():
			open.text = "> " + s["name"]
			open.tooltip_text = "Follows \"%s\". Open in CutSceneStudio." % last["name"]
		open.alignment = HORIZONTAL_ALIGNMENT_LEFT
		open.clip_text = true
		open.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		open.focus_mode = Control.FOCUS_NONE
		open.pressed.connect(func(): edit_requested.emit(s["id"]))
		row.add_child(open)
		var x := Button.new()
		x.text = "x"
		x.tooltip_text = "Take this cutscene out of the game"
		x.focus_mode = Control.FOCUS_NONE
		x.pressed.connect(remove_scene.bind(s["id"]))
		row.add_child(x)
		_rows.add_child(row)


func add_scene() -> void:
	var id := GameCutscenes.add(_definition)
	if id != "":
		scenes_changed.emit()
		edit_requested.emit(id)


func remove_scene(id: String) -> void:
	GameCutscenes.remove(_definition, id)
	scenes_changed.emit()
