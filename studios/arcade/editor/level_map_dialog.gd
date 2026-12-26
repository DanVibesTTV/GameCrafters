class_name LevelMapDialog
extends AcceptDialog
## Settings of the level map: how levels are counted, and the list of levels to
## name, copy, move and delete. Beside it is the map as players see it.

## Names, numbers or the order changed.
signal changed
signal level_opened(id: String)
signal copy_requested(id: String)
signal remove_requested(id: String)

const PREVIEW_SCALE := 1.25

var _document: Dictionary
var _count_pick := OptionButton.new()
var _per_world_row := HBoxContainer.new()
var _per_world := SpinBox.new()
var _rows := VBoxContainer.new()
var _scroll := ScrollContainer.new()
var _viewport := SubViewport.new()
var _preview := TextureRect.new()
var _map: LevelMapView
## The level the preview walks to.
var _shown := 0


func _init() -> void:
	title = "Level map"
	ok_button_text = "Close"
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 16)
	add_child(columns)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 480
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(left)
	var hint := Label.new()
	hint.text = "After each level, the map shows the way to the next one. Score, lives, weapon and variables go along. \"Win the game\" ends a level, and the last one ends the game."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# A known width, or the window is made far too high for it.
	hint.custom_minimum_size.x = 480
	hint.add_theme_color_override("font_color", StudioTheme.MUTED)
	left.add_child(hint)
	var count_row := HBoxContainer.new()
	count_row.add_child(_label("Count levels as"))
	_count_pick.add_item("Level 1, 2, 3")
	_count_pick.add_item("Worlds: 1-1, 1-2, 2-1")
	_count_pick.focus_mode = Control.FOCUS_NONE
	_count_pick.item_selected.connect(func(i):
		_document["definition"]["map"]["numbering"] = GameLevels.NUMBERINGS[i]
		_edited())
	count_row.add_child(_count_pick)
	left.add_child(count_row)
	_per_world_row.add_child(_label("Levels in each world"))
	_per_world.min_value = 1
	_per_world.max_value = GameLevels.MAX_PER_WORLD
	_per_world.value_changed.connect(func(v):
		_document["definition"]["map"]["per_world"] = int(v)
		_edited())
	_per_world_row.add_child(_per_world)
	left.add_child(_per_world_row)
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_rows)
	left.add_child(_scroll)
	_viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport)
	_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_preview.tooltip_text = "The map as players see it"
	columns.add_child(_preview)
	visibility_changed.connect(func():
		_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if visible else SubViewport.UPDATE_DISABLED
		if not visible:
			_drop_map())


func open(document: Dictionary) -> void:
	refresh(document)
	popup_centered(Vector2i(940, 560))


## Shows the document's levels again, after one was added, copied or removed.
func refresh(document: Dictionary) -> void:
	_document = document
	var def: Dictionary = document["definition"]
	_count_pick.select(GameLevels.NUMBERINGS.find(def["map"]["numbering"]))
	_per_world.set_value_no_signal(def["map"]["per_world"])
	_shown = GameLevels.index_of(def, GameLevels.open_id(def))
	_rebuild()


func _edited() -> void:
	_rebuild()
	changed.emit()


func _rebuild() -> void:
	var def: Dictionary = _document["definition"]
	_per_world_row.visible = GameLevels.in_worlds(def)
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	var levels := GameLevels.list(def)
	for i in levels.size():
		_rows.add_child(_row(i, levels))
	_show_map()


func _row(i: int, levels: Array) -> Control:
	var def: Dictionary = _document["definition"]
	var id: String = levels[i]["id"]
	var row := HBoxContainer.new()
	var number := _button(GameLevels.number(def, i), func():
		_shown = i
		_show_map(), "Show the way to this level on the map")
	number.custom_minimum_size.x = 48
	row.add_child(number)
	var name := LineEdit.new()
	name.text = levels[i]["name"]
	name.placeholder_text = "Name (optional)"
	name.max_length = GameLevels.MAX_NAME
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name.text_changed.connect(func(t):
		levels[i]["name"] = t.strip_edges()
		_shown = i
		_show_map()
		changed.emit())
	row.add_child(name)
	row.add_child(_button("Edit", func():
		hide()
		level_opened.emit(id), "Open this level in the editor"))
	var up := _button("Up", _move.bind(id, -1), "Play this level earlier")
	up.disabled = i == 0
	row.add_child(up)
	var down := _button("Down", _move.bind(id, 1), "Play this level later")
	down.disabled = i == levels.size() - 1
	row.add_child(down)
	var copy := _button("Copy", func(): copy_requested.emit(id), "Add a copy after this level")
	copy.disabled = levels.size() >= GameLevels.MAX_LEVELS
	row.add_child(copy)
	row.add_child(_button("Delete", func(): remove_requested.emit(id), "Delete this level"))
	return row


func _move(id: String, by: int) -> void:
	var def: Dictionary = _document["definition"]
	GameLevels.move(def, id, by)
	_shown = GameLevels.index_of(def, id)
	_edited()


func _show_map() -> void:
	_drop_map()
	var def: Dictionary = _document["definition"]
	var screen := ScrollFrame.new(def).screen_size()
	_viewport.size = Vector2i(screen)
	_preview.custom_minimum_size = screen * PREVIEW_SCALE
	_preview.texture = _viewport.get_texture()
	_map = LevelMapView.new()
	_map.setup(def, GameArt.new(def, _document.get("assets", {})), screen, _shown - 1, _shown)
	_viewport.add_child(_map)


func _drop_map() -> void:
	# At once, or it would draw a level that is gone.
	if _map:
		_map.free()
	_map = null


func _physics_process(_delta: float) -> void:
	if _map and visible:
		_map.step({})


func _label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


func _button(text: String, on_press: Callable, tip: String) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_press)
	return b
