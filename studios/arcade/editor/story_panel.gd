class_name StoryPanel
extends VBoxContainer
## The game's story texts: a list to open one for writing or to place it on the
## map, and the setting of the selected place. See [GameStory].

## A value changed.
signal changed
## There are other texts than before.
signal texts_changed
signal edit_requested(id: String)
## The player wants to place this text on the map.
signal picked(id: String)
signal removed(id: String)

## Shared with the tools, so one is active at a time.
var tool_group: ButtonGroup

var _definition: Dictionary = {}
var _spot: Dictionary = {}
var _hint := Label.new()
var _rows := VBoxContainer.new()
var _add := Button.new()
var _spot_box := VBoxContainer.new()
var _spot_title := Label.new()
var _again := CheckBox.new()


func _init() -> void:
	var title := Label.new()
	title.text = "Story"
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", StudioTheme.CYAN)
	add_child(title)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD
	_hint.add_theme_color_override("font_color", StudioTheme.MUTED)
	_hint.add_theme_font_size_override("font_size", 12)
	add_child(_hint)
	add_child(_rows)
	_add.text = "+ Add text"
	_add.tooltip_text = "A conversation in speech bubbles, or a ticker across the screen"
	_add.focus_mode = Control.FOCUS_NONE
	_add.pressed.connect(add_text)
	add_child(_add)
	_spot_title.add_theme_color_override("font_color", StudioTheme.GOLD)
	_spot_title.clip_text = true
	_spot_box.add_child(_spot_title)
	_again.text = "Every time in this level"
	_again.tooltip_text = "Off: it starts here once in a game, also if the player comes back to this level"
	_again.focus_mode = Control.FOCUS_NONE
	_again.toggled.connect(func(on):
		_spot["again"] = on
		changed.emit())
	_spot_box.add_child(_again)
	add_child(_spot_box)
	show_spot({})


func show_texts(definition: Dictionary) -> void:
	_definition = definition
	var list := GameStory.of(definition)
	_hint.text = "None yet. Add conversations and tickers." if list.is_empty() else "Click a text to write it. \"Place\" starts it where the player gets to a point. Rules can show it, too."
	_add.disabled = list.size() >= GameStory.MAX_STORIES
	var active: String = tool_group.get_pressed_button().get_meta("story", "") if tool_group and tool_group.get_pressed_button() else ""
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	for s in list:
		var row := HBoxContainer.new()
		var open := _button(s["name"], "%s. Click to write it." % GameStory.SHOWS[s["show"]], func(): edit_requested.emit(s["id"]))
		open.alignment = HORIZONTAL_ALIGNMENT_LEFT
		open.clip_text = true
		open.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(open)
		var pick := _button("Place", "Then click on the map where the text starts", func(): picked.emit(s["id"]))
		pick.toggle_mode = true
		pick.button_group = tool_group
		pick.set_meta("story", s["id"])
		pick.set_pressed_no_signal(s["id"] == active)
		row.add_child(pick)
		row.add_child(_button("x", "Take this text out of the game", remove_text.bind(s["id"])))
		_rows.add_child(row)


func _button(text: String, tip: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_press)
	return b


func add_text() -> void:
	var id := GameStory.add(_definition)
	if id != "":
		texts_changed.emit()
		edit_requested.emit(id)


func remove_text(id: String) -> void:
	GameStory.remove(_definition, id)
	removed.emit(id)
	texts_changed.emit()


## Shows the settings of the selected place, or none ({}).
func show_spot(spot: Dictionary) -> void:
	_spot = spot
	_spot_box.visible = not spot.is_empty()
	if not spot.is_empty():
		_spot_title.text = "Here: " + GameStory.names(_definition).get(spot["story"], "?")
		_again.set_pressed_no_signal(spot["again"])
