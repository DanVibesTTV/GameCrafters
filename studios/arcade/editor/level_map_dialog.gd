class_name LevelMapDialog
extends AcceptDialog
## Settings of the level map: how levels are counted, and the list of levels to
## name, copy, move and delete. Beside it is the map as players see it. On a grid,
## levels are dragged to their places there, and each one says where it leads.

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
var _layout_pick := OptionButton.new()
## Settings of the shown level on a grid.
var _place_box := VBoxContainer.new()
var _place_title := Label.new()
var _next_pick := OptionButton.new()
var _page := SpinBox.new()
var _first := Button.new()
## The levels in _next_pick.
var _next_ids: Array = []
var _dragging := false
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
	hint.text = "After each level, the map shows the way to the next one. Score, lives, weapon and variables go along. \"Win the game\" ends a level. Exits you place in a level are shortcuts to others."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# A known width, or the window is made far too high for it.
	hint.custom_minimum_size.x = 480
	hint.add_theme_color_override("font_color", StudioTheme.MUTED)
	left.add_child(hint)
	var layout_row := HBoxContainer.new()
	layout_row.add_child(_label("Map"))
	_layout_pick.add_item("One line")
	_layout_pick.add_item("Grid of 3 x 3")
	_layout_pick.tooltip_text = "One line: each level leads to the one after it.\nGrid: put levels where you like and choose where each one leads."
	_layout_pick.focus_mode = Control.FOCUS_NONE
	_layout_pick.item_selected.connect(func(i):
		GameLevels.set_layout(_document["definition"], GameLevels.LAYOUTS[i])
		_edited())
	layout_row.add_child(_layout_pick)
	left.add_child(layout_row)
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
	_preview.gui_input.connect(_on_preview_input)
	var right := VBoxContainer.new()
	right.add_child(_preview)
	right.add_child(_build_place_box())
	columns.add_child(right)
	visibility_changed.connect(func():
		_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if visible else SubViewport.UPDATE_DISABLED
		if not visible:
			_drop_map())


func _build_place_box() -> Control:
	_place_title.add_theme_color_override("font_color", StudioTheme.CYAN)
	_place_box.add_child(_place_title)
	var hint := _label("Drag levels on the map to move them.")
	hint.add_theme_color_override("font_color", StudioTheme.MUTED)
	_place_box.add_child(hint)
	var next_row := HBoxContainer.new()
	next_row.add_child(_label("Winning it leads to"))
	_next_pick.focus_mode = Control.FOCUS_NONE
	_next_pick.item_selected.connect(func(i):
		_level()["next"] = [] if i == 0 else [_next_ids[i]]
		_edited())
	next_row.add_child(_next_pick)
	_place_box.add_child(next_row)
	var page_row := HBoxContainer.new()
	page_row.add_child(_label("World on the map"))
	_page.min_value = 1
	_page.max_value = GameLevels.MAX_PAGES
	_page.value_changed.connect(_move_to_page)
	page_row.add_child(_page)
	_place_box.add_child(page_row)
	_first.text = "Start the game here"
	_first.focus_mode = Control.FOCUS_NONE
	_first.pressed.connect(func():
		var id: String = _level()["id"]
		GameLevels.make_first(_document["definition"], id)
		_shown = 0
		_edited())
	_place_box.add_child(_first)
	return _place_box


## The level the map shows.
func _level() -> Dictionary:
	return _document["definition"]["levels"][_shown]


## Puts the shown level into another world, on the same place if that is free.
func _move_to_page(page: float) -> void:
	var def: Dictionary = _document["definition"]
	var wanted := (int(page) - 1) * GameLevels.PAGE + int(_level()["place"]) % GameLevels.PAGE
	var taken: Array = def["levels"].map(func(l): return int(l["place"]))
	for i in GameLevels.PAGE:
		var place := (int(page) - 1) * GameLevels.PAGE + (wanted + i) % GameLevels.PAGE
		if not place in taken:
			GameLevels.set_place(def, _level()["id"], place)
			break
	_edited()


## On a grid: a click shows a level, a drag puts it on another place.
func _on_preview_input(event: InputEvent) -> void:
	var def: Dictionary = _document["definition"]
	if not GameLevels.is_grid(def) or not event is InputEventMouse:
		return
	var screen := Vector2(_viewport.size)
	var at: Vector2 = event.position * screen / _preview.size
	var near := 0
	for i in GameLevels.PAGE:
		if LevelMapView.spot(i, screen).distance_to(at) < LevelMapView.spot(near, screen).distance_to(at):
			near = i
	var place := GameLevels.page_of(def, _shown) * GameLevels.PAGE + near
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = false
		var hit: int = def["levels"].find_custom(func(l): return int(l["place"]) == place)
		if event.pressed and hit >= 0:
			_dragging = true
			_shown = hit
			_show_map()
	elif event is InputEventMouseMotion and _dragging and place != int(_level()["place"]):
		GameLevels.set_place(def, _level()["id"], place)
		_edited()


func open(document: Dictionary) -> void:
	refresh(document)
	popup_centered(Vector2i(940, 560))


## Shows the document's levels again, after one was added, copied or removed.
func refresh(document: Dictionary) -> void:
	_document = document
	var def: Dictionary = document["definition"]
	_count_pick.select(GameLevels.NUMBERINGS.find(def["map"]["numbering"]))
	_layout_pick.select(GameLevels.LAYOUTS.find(def["map"].get("layout", "line")))
	_per_world.set_value_no_signal(def["map"]["per_world"])
	_shown = GameLevels.index_of(def, GameLevels.open_id(def))
	_rebuild()


func _edited() -> void:
	_rebuild()
	changed.emit()


func _rebuild() -> void:
	var def: Dictionary = _document["definition"]
	_per_world_row.visible = GameLevels.in_worlds(def) and not GameLevels.is_grid(def)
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
	up.visible = not GameLevels.is_grid(def)
	row.add_child(up)
	var down := _button("Down", _move.bind(id, 1), "Play this level later")
	down.disabled = i == levels.size() - 1
	down.visible = not GameLevels.is_grid(def)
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
	_show_place()


func _show_place() -> void:
	var def: Dictionary = _document["definition"]
	_place_box.visible = GameLevels.is_grid(def)
	if not _place_box.visible:
		return
	var levels := GameLevels.list(def)
	_place_title.text = GameLevels.label(def, _shown) + (" (the game starts here)" if _shown == 0 else "")
	_first.disabled = _shown == 0
	_page.set_value_no_signal(GameLevels.page_of(def, _shown) + 1)
	_next_pick.clear()
	_next_pick.add_item("End of the game")
	_next_ids = [""]
	for i in levels.size():
		if i != _shown:
			_next_pick.add_item(GameLevels.label(def, i))
			_next_ids.append(levels[i]["id"])
	_next_pick.select(_next_ids.find(GameLevels.next_of(def, levels[_shown]["id"])))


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
