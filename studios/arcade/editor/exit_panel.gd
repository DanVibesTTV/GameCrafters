class_name ExitPanel
extends VBoxContainer
## The exits of the open level: a list with where each leads, and the settings
## of the selected one. Edits the definition's exits in place.

## A value changed.
signal changed
## An exit has a new name, which rules show.
signal name_changed
## The player clicked an exit in the list.
signal picked(index: int)
signal remove_requested(index: int)

var _definition: Dictionary = {}
var _rows := VBoxContainer.new()
var _settings := VBoxContainer.new()
var _hint := Label.new()
var _selected := -1
## The exit whose name is in the text field.
var _named := {}
## Ids of the exits shown.
var _shown := []
var _name := LineEdit.new()
var _to := OptionButton.new()
var _look := OptionButton.new()
var _opens := OptionButton.new()
var _keeps := CheckBox.new()
## What the picker for how it opens offers: "" (open), "rule", or the id of an item.
var _ways: Array = []
## The levels and looks in the pickers.
var _targets: Array = []
var _looks: Array = []


func _init() -> void:
	var title := Label.new()
	title.text = "Exits"
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", StudioTheme.CYAN)
	add_child(title)
	_hint.text = "None yet. Place shortcuts to other levels with the Exit tool."
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD
	_hint.add_theme_color_override("font_color", StudioTheme.MUTED)
	add_child(_hint)
	add_child(_rows)
	add_child(_settings)
	_name.max_length = LevelExits.MAX_NAME
	_name.tooltip_text = "Rules call the exit by this name"
	_name.text_changed.connect(func(t):
		_exit()["name"] = t if not t.strip_edges().is_empty() else "Exit"
		_show_rows()
		name_changed.emit())
	_settings.add_child(_name)
	_row("Leads to", _to).item_selected.connect(func(i):
		_exit()["to"] = _targets[i]
		_edited())
	_row("Looks like", _look).item_selected.connect(func(i):
		_exit()["look"] = _looks[i]
		_edited())
	_row("Opens", _opens).item_selected.connect(func(i): open_with(_ways[i]))
	_opens.tooltip_text = "Locked exits open by a rule with \"Open exit\", for example when a wave is beaten, or for a player who has an item"
	_keeps.text = "Player keeps the item"
	_keeps.tooltip_text = "Off: opening the exit uses the item up. The exit stays open for the whole game."
	_keeps.focus_mode = Control.FOCUS_NONE
	_keeps.toggled.connect(func(on):
		_exit()["keeps"] = on
		_edited())
	_settings.add_child(_keeps)


func _row(text: String, pick: OptionButton) -> OptionButton:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	pick.focus_mode = Control.FOCUS_NONE
	pick.fit_to_longest_item = false
	pick.custom_minimum_size.x = 120
	pick.clip_text = true
	row.add_child(pick)
	_settings.add_child(row)
	return pick


func _exit() -> Dictionary:
	return _definition["exits"][_selected]


## Sets how the selected exit opens: "" from the start, "rule", or an item's id.
func open_with(way: String) -> void:
	var exit := _exit()
	exit["open"] = way == ""
	if way in ["", "rule"]:
		exit.erase("needs")
		exit.erase("keeps")
	else:
		exit["needs"] = way
	select(_selected)
	_edited()


func _edited() -> void:
	_show_rows()
	changed.emit()


## Shows the open level's exits. True if there are others than before.
func show_exits(definition: Dictionary) -> bool:
	_definition = definition
	var ids: Array = definition.get("exits", []).map(func(e): return e["id"])
	var others := ids != _shown
	_shown = ids
	_hint.visible = ids.is_empty()
	select(_selected if _selected < ids.size() else -1)
	return others


func select(index: int) -> void:
	_selected = index
	_show_rows()
	_settings.visible = index >= 0
	if index < 0:
		return
	var exit := _exit()
	# Not while its name is being typed.
	if not _name.has_focus() or not is_same(exit, _named):
		_name.text = exit["name"]
	_named = exit
	var here := GameLevels.open_id(_definition)
	_targets.clear()
	_to.clear()
	for i in GameLevels.list(_definition).size():
		var id: String = GameLevels.list(_definition)[i]["id"]
		if id != here:
			_targets.append(id)
			_to.add_item(GameLevels.label(_definition, i))
	# A level that was deleted shows as no choice; the problems panel says why.
	_to.select(_targets.find(exit["to"]))
	_looks = LevelExits.looks(_definition).keys()
	_look.clear()
	for look in _looks:
		_look.add_item(LevelExits.looks(_definition)[look]["label"])
	_look.select(_looks.find(exit["look"]))
	_ways = ["", "rule"]
	_opens.clear()
	_opens.add_item("From the start")
	_opens.add_item("By a rule")
	for item in GameItems.of(_definition):
		_ways.append(item["id"])
		_opens.add_item("With: " + item["name"])
	# An item that was deleted shows as no choice.
	_opens.select(0 if exit["open"] else (1 if exit.get("needs", "") == "" else _ways.find(exit["needs"])))
	_keeps.visible = not exit["open"] and exit.get("needs", "") != ""
	_keeps.set_pressed_no_signal(exit.get("keeps", false))


func _show_rows() -> void:
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	var exits: Array = _definition.get("exits", [])
	for i in exits.size():
		var to := GameLevels.index_of(_definition, exits[i]["to"])
		var row := HBoxContainer.new()
		var pick := Button.new()
		pick.text = "%s: %s" % [exits[i]["name"], "to " + GameLevels.number(_definition, to) if to >= 0 else "nowhere"]
		pick.alignment = HORIZONTAL_ALIGNMENT_LEFT
		pick.clip_text = true
		pick.toggle_mode = true
		pick.button_pressed = i == _selected
		pick.focus_mode = Control.FOCUS_NONE
		pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pick.tooltip_text = "Show this exit and its settings"
		pick.pressed.connect(func(): picked.emit(i))
		row.add_child(pick)
		var gone := Button.new()
		gone.text = "x"
		gone.tooltip_text = "Delete this exit"
		gone.focus_mode = Control.FOCUS_NONE
		gone.pressed.connect(func(): remove_requested.emit(i))
		row.add_child(gone)
		_rows.add_child(row)
