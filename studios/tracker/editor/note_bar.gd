class_name NoteBar
extends VBoxContainer
## The settings below the piano roll: the instrument of the selected notes,
## and the effect on them or on the rows picked in the effect strip.

## Every effect: its name, what a fresh one starts with, and [label, factor,
## highest value] for each number in its value.
const EFFECTS := {
	"arp": ["Arpeggio", 0x47, [["2nd note", 16, 15], ["3rd note", 1, 15]]],
	"slide_up": ["Slide up", 0x08, [["How fast", 1, 255]]],
	"slide_down": ["Slide down", 0x08, [["How fast", 1, 255]]],
	"vibrato": ["Vibrato", 0x44, [["Speed", 16, 15], ["Depth", 1, 15]]],
	"volume": ["Volume", 0x20, [["How loud", 1, 64]]],
}

var _roll: PianoRoll
var _grid: PatternGrid
var _what: Label
var _instrument: OptionButton
var _effect: OptionButton
var _numbers := []
var _meaning: Label
## A slider being dragged is one undo step.
var _sliding := false
var _slid := false


func _init(roll: PianoRoll) -> void:
	_roll = roll
	_grid = roll.grid
	var top := HBoxContainer.new()
	add_child(top)
	_what = Label.new()
	_what.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_what.clip_text = true
	top.add_child(_what)
	_instrument = _pick(top, "The instrument that plays this note", _set_instrument)
	_effect = _pick(top, "An effect for this note, or for the rows picked in the strip above", _set_effect)
	_effect.add_item("No effect")
	for e in EFFECTS:
		_effect.add_item(EFFECTS[e][0])
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 26
	add_child(row)
	for i in 2:
		var l := Label.new()
		row.add_child(l)
		var slider := HSlider.new()
		slider.focus_mode = Control.FOCUS_NONE
		slider.custom_minimum_size.x = 90
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(slider)
		_numbers.append({"label": l, "slider": slider})
		slider.drag_started.connect(func():
			_sliding = true
			_slid = false)
		slider.drag_ended.connect(func(_changed): _sliding = false)
		slider.value_changed.connect(func(_v): _set_param())
	_meaning = Label.new()
	_meaning.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_meaning.clip_text = true
	_meaning.mouse_filter = Control.MOUSE_FILTER_PASS
	_meaning.add_theme_font_size_override("font_size", 12)
	_meaning.add_theme_color_override("font_color", Color("7ae582"))
	row.add_child(_meaning)
	_grid.view_changed.connect(refresh)


func refresh() -> void:
	if not is_visible_in_tree() or _grid.song.is_empty():
		return
	var keys := _roll.targets()
	var n := _roll.notes(keys[0].x).at(keys[0].y) if not keys.is_empty() else {}
	var rows := _roll.effect_rows()
	if keys.size() > 1:
		_what.text = "%d notes" % keys.size()
	elif _grid.cursor_field == 2:
		_what.text = "Row %02X" % rows.x if rows.x == rows.y else "Rows %02X to %02X" % [rows.x, rows.y]
	elif n.is_empty():
		_what.text = "Click in the roll to draw a note"
	else:
		var length: int = n["heard_end"] - n["row"]
		_what.text = "%s, %d row%s" % [SongFormat.note_name(n["note"]), length, "" if length == 1 else "s"]
	var instruments: Array = _grid.song["instruments"]
	_instrument.clear()
	for i in instruments.size():
		_instrument.add_item("%s  %s" % [SongFormat.hex2(i), instruments[i].get("name", "")])
	_instrument.disabled = n.is_empty()
	_instrument.select(-1 if n.is_empty() else int(n["inst"]))
	var found := _first_effect()
	_effect.select(EFFECTS.keys().find(found[0]) + 1)
	var numbers: Array = EFFECTS[found[0]][2] if found[0] != "" else []
	for i in _numbers.size():
		var used := i < numbers.size()
		_numbers[i]["label"].visible = used
		_numbers[i]["slider"].visible = used
		if used:
			_numbers[i]["label"].text = numbers[i][0]
			# From 0, or a smaller range cuts the last value down, which counts as a change by the player.
			_numbers[i]["slider"].set_value_no_signal(0)
			_numbers[i]["slider"].max_value = numbers[i][2]
			_numbers[i]["slider"].set_value_no_signal(_number(found[1], numbers[i]))
	_meaning.text = EffectDemo.describe(found[0], found[1], int(_grid.song["bpm"]), int(_grid.song["speed"])) if found[0] != "" else ""
	_meaning.tooltip_text = _meaning.text


## The first effect on the selected rows, as [effect, param].
func _first_effect() -> Array:
	for span in _roll.effect_spans():
		for r in range(span[1], span[2] + 1):
			var cell: Array = _grid.cells()[r][span[0]]
			if cell[2] != "":
				return [cell[2], cell[3]]
	return ["", 0]


static func _number(param: int, number: Array) -> int:
	return mini(param / int(number[1]) % 16 if number[2] < 16 else param, number[2])


func _set_instrument(index: int) -> void:
	var keys := _roll.targets()
	if keys.is_empty():
		return
	_grid.edit(func():
		for key in keys:
			_grid.cells()[key.y][key.x][1] = index)
	_roll.instrument_picked.emit(index)
	_grid.note_entered.emit(keys[0].x, _grid.cells()[keys[0].y][keys[0].x][0], index)


func _set_effect(index: int) -> void:
	var spans := _roll.effect_spans()
	var effect: String = EFFECTS.keys()[index - 1] if index > 0 else ""
	_grid.edit(func():
		for span in spans:
			_roll.notes(span[0]).set_effect(span[1], span[2], effect, EFFECTS[effect][1] if effect != "" else 0))


## Gives every picked row with this effect the sliders' value.
func _set_param() -> void:
	var effect: String = _first_effect()[0]
	if effect == "":
		return
	var param := 0
	var numbers: Array = EFFECTS[effect][2]
	for i in numbers.size():
		param += int(_numbers[i]["slider"].value) * int(numbers[i][1])
	if not _sliding or not _slid:
		_grid.about_to_edit.emit()
	_slid = true
	for span in _roll.effect_spans():
		for r in range(span[1], span[2] + 1):
			var cell: Array = _grid.cells()[r][span[0]]
			if cell[2] == effect:
				cell[3] = param
	_grid.edited.emit()
	_grid.refresh()


func _pick(parent: Control, tip: String, on_pick: Callable) -> OptionButton:
	var b := OptionButton.new()
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.x = 140
	b.item_selected.connect(on_pick)
	parent.add_child(b)
	return b
