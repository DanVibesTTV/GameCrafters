class_name LevelBar
extends HBoxContainer
## The levels of a game with several, above the map: click one to edit it, add one,
## or open the level map's settings.

signal level_picked(id: String)
signal add_requested
signal map_requested

var _scroll := ScrollContainer.new()
var _chips := HBoxContainer.new()
var _add := Button.new()
var _map := Button.new()
## The button of the open level.
var _open: Button


func _init() -> void:
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_scroll.add_child(_chips)
	add_child(_scroll)
	_add.text = "+ Level"
	_add.tooltip_text = "Add a level after this one. The level map shows the way from one to the next."
	_add.focus_mode = Control.FOCUS_NONE
	_add.pressed.connect(func(): add_requested.emit())
	add_child(_add)
	_map.text = "Level map…"
	_map.tooltip_text = "Name, number, copy, move and delete levels, and see the map players get between them"
	_map.focus_mode = Control.FOCUS_NONE
	_map.pressed.connect(func(): map_requested.emit())
	add_child(_map)


func show_levels(definition: Dictionary) -> void:
	for c in _chips.get_children():
		_chips.remove_child(c)
		c.queue_free()
	var levels := GameLevels.list(definition)
	var open := GameLevels.open_id(definition)
	var group := ButtonGroup.new()
	for i in levels.size():
		var id: String = levels[i]["id"]
		var b := Button.new()
		b.text = GameLevels.label(definition, i)
		if levels.size() > 6 and id != open:
			b.text = GameLevels.number(definition, i)
		b.tooltip_text = "Edit %s" % GameLevels.label(definition, i)
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = id == open
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func():
			if id != GameLevels.open_id(definition):
				level_picked.emit(id))
		_chips.add_child(b)
		if id == open:
			_open = b
			_show_open.call_deferred()
	_add.disabled = levels.size() >= GameLevels.MAX_LEVELS


func _show_open() -> void:
	if _open.get_parent():
		_scroll.ensure_control_visible(_open)
