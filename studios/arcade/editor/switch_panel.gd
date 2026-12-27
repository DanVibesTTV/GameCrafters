class_name SwitchPanel
extends VBoxContainer
## The game's story switches, and what the selected NPC, item or story text on the
## map depends on ("Only here when..."). Edits the definition in place. See
## [GameSwitches].

## A value changed.
signal changed
## There are other switches than before, or one has a new name.
signal switches_changed
## The game has a new rule. [param text] says what it does.
signal rule_added(text: String)
## There is a new story text.
signal texts_changed
## The player wants to write this story text.
signal edit_requested(story: String)

## What the picker for a text offers besides the texts of the game.
const USUAL := ""
const NEW_TEXT := "+"

## Switches that are on when a playtest starts: id -> true. Not saved.
var test_on := {}

var _definition: Dictionary = {}
var _piece: Dictionary = {}
var _hint := Label.new()
var _rows := VBoxContainer.new()
var _add := Button.new()
var _piece_box := VBoxContainer.new()
var _piece_title := Label.new()
var _when := VBoxContainer.new()
var _more := Button.new()
var _moves_on := Button.new()
var _talk_row := HBoxContainer.new()
var _talk := OptionButton.new()
var _edit := Button.new()


func _init() -> void:
	var title := Label.new()
	title.text = "Story switches"
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", StudioTheme.CYAN)
	add_child(title)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD
	_hint.add_theme_color_override("font_color", StudioTheme.MUTED)
	_hint.add_theme_font_size_override("font_size", 12)
	add_child(_hint)
	add_child(_rows)
	_button(_add, "+ Add switch", "Something the game remembers, such as \"Bridge is down\". All switches are off in a new game.", add_switch)
	add_child(_add)
	_piece_title.add_theme_color_override("font_color", StudioTheme.GOLD)
	_piece_title.autowrap_mode = TextServer.AUTOWRAP_WORD
	_piece_box.add_child(_piece_title)
	_piece_box.add_child(_when)
	_button(_more, "+ Condition", "It is only in the level if all conditions are true when the level begins", add_condition)
	_piece_box.add_child(_more)
	_button(_moves_on, "Moves on after this level", "Once the player has met them and leaves the level, they are gone from here. Adds a switch and a rule. Place the NPC in a later level, too, and make it depend on that switch.", move_on)
	_piece_box.add_child(_moves_on)
	var says := Label.new()
	says.text = "Says here"
	_talk_row.add_child(says)
	_talk.tooltip_text = "What the NPC says in this place. The usual text is the one under NPCs."
	_talk.focus_mode = Control.FOCUS_NONE
	_talk.fit_to_longest_item = false
	_talk.clip_text = true
	_talk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_talk.item_selected.connect(func(i): say(([USUAL] + GameStory.names(_definition).keys() + [NEW_TEXT])[i]))
	_talk_row.add_child(_talk)
	_button(_edit, "Edit", "Write this text", func(): edit_requested.emit(_piece["talk"]))
	_talk_row.add_child(_edit)
	_piece_box.add_child(_talk_row)
	add_child(_piece_box)
	_show_piece()


func _button(b: Button, text: String, tip: String, on_press: Callable) -> Button:
	b.text = text
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_press)
	return b


func show_switches(definition: Dictionary) -> void:
	_definition = definition
	var list := GameSwitches.of(definition)
	_hint.text = "None yet. The game remembers something with them, such as whom the player has met. Rules turn them on." if list.is_empty() \
		else "Rules turn them on and off. Tick one to have it on when you playtest."
	_add.disabled = list.size() >= GameSwitches.MAX_SWITCHES
	for id in test_on.keys():
		if not GameSwitches.names(definition).has(id):
			test_on.erase(id)
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	for s in list:
		var row := HBoxContainer.new()
		var test := CheckBox.new()
		test.focus_mode = Control.FOCUS_NONE
		test.button_pressed = test_on.has(s["id"])
		test.tooltip_text = "On when a playtest starts. Only for trying things out, players always begin with it off."
		test.toggled.connect(func(on):
			if on:
				test_on[s["id"]] = true
			else:
				test_on.erase(s["id"]))
		row.add_child(test)
		var name := LineEdit.new()
		name.text = s["name"]
		name.max_length = GameSwitches.MAX_NAME
		name.tooltip_text = "Rules call the switch by this name: %s" % s["name"]
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var was: String = s["name"]
		name.text_changed.connect(func(t):
			s["name"] = t if not t.strip_edges().is_empty() else "Switch"
			changed.emit())
		# Rules and conditions follow when the player is done typing.
		name.focus_exited.connect(func():
			if s["name"] != was:
				switches_changed.emit.call_deferred())
		name.text_submitted.connect(func(_t): name.release_focus())
		row.add_child(name)
		row.add_child(_button(Button.new(), "x", "Take this switch out of the game", remove_switch.bind(s["id"])))
		_rows.add_child(row)
	_show_piece()


func add_switch() -> void:
	if GameSwitches.add(_definition) != "":
		switches_changed.emit()


func remove_switch(id: String) -> void:
	GameSwitches.remove(_definition, id)
	switches_changed.emit()


# --- The selected piece ---------------------------------------------------------------

## Shows what a placed NPC, item or story text depends on, or nothing ({}).
func show_piece(piece: Dictionary) -> void:
	_piece = piece
	_show_piece()


func add_condition() -> void:
	var list := GameSwitches.of(_definition)
	var id: String = GameSwitches.add(_definition) if list.is_empty() else list[0]["id"]
	_set_when(_piece.get("when", []) + [{"switch": id, "on": true}])
	switches_changed.emit()


func move_on() -> void:
	var id := GameSwitches.move_on(_definition, _piece)
	if id != "":
		switches_changed.emit()
		rule_added.emit("\"%s\" turns on when the player has met them and leaves this level. Place the NPC in another level and let it depend on that." % GameSwitches.names(_definition)[id])


## Lets the selected NPC say another text in this place than elsewhere.
func say(story: String) -> void:
	if story == USUAL:
		_piece.erase("talk")
	elif story == NEW_TEXT:
		var id := GameStory.add(_definition)
		if id != "":
			var npc: Dictionary = GameNpcs.catalog(_definition)[_piece["npc"]]
			var text := GameStory.find(_definition, id)
			text["name"] = "%s %s" % [npc["name"], GameLevels.number(_definition, GameLevels.index_of(_definition, GameLevels.open_id(_definition)))]
			text["lines"][0].merge({"who": npc["id"], "name": npc["name"]}, true)
			_piece["talk"] = id
			texts_changed.emit()
			edit_requested.emit(id)
	else:
		_piece["talk"] = story
	_show_piece()
	changed.emit()


func _set_when(when: Array) -> void:
	GameSwitches.set_when(_piece, when)
	_show_piece()
	changed.emit()


func _name_of_piece() -> String:
	for kind in [["npc", GameNpcs.names(_definition)], ["item", GameItems.names(_definition)], ["story", GameStory.names(_definition)]]:
		if _piece.has(kind[0]):
			return kind[1].get(_piece[kind[0]], "?")
	return "?"


func _show_piece() -> void:
	_piece_box.visible = not _piece.is_empty()
	for c in _when.get_children():
		_when.remove_child(c)
		c.queue_free()
	if _piece.is_empty():
		return
	var when: Array = _piece.get("when", [])
	_piece_title.text = "%s: %s" % [_name_of_piece(), "always here" if when.is_empty() else "only here when"]
	var names := GameSwitches.names(_definition)
	var ids := names.keys()
	for i in when.size():
		var row := HBoxContainer.new()
		var pick := OptionButton.new()
		for id in ids:
			pick.add_item(names[id])
		pick.add_item("+ New switch")
		pick.select(ids.find(when[i]["switch"]))
		pick.item_selected.connect(func(k):
			var id: String = ids[k] if k < ids.size() else GameSwitches.add(_definition)
			if id != "":
				when[i]["switch"] = id
			switches_changed.emit())
		var state := OptionButton.new()
		for text in ["on", "off"]:
			state.add_item(text)
		state.select(0 if when[i]["on"] else 1)
		state.item_selected.connect(func(k):
			when[i]["on"] = k == 0
			_show_piece.call_deferred()
			changed.emit())
		for p: OptionButton in [pick, state]:
			p.focus_mode = Control.FOCUS_NONE
			p.fit_to_longest_item = false
			p.clip_text = true
			row.add_child(p)
		pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pick.tooltip_text = names.get(when[i]["switch"], "")
		state.custom_minimum_size.x = 62
		row.add_child(_button(Button.new(), "x", "Take this condition away", func(): _set_when.call_deferred(when.filter(func(w): return not is_same(w, when[i])))))
		_when.add_child(row)
	_more.text = "+ Only here when..." if when.is_empty() else "+ And when..."
	_more.disabled = when.size() >= GameSwitches.MAX_WHEN
	_talk_row.visible = _piece.has("npc")
	var texts := GameStory.names(_definition)
	_talk.clear()
	for text in ["The usual"] + texts.values() + ["+ New text"]:
		_talk.add_item(text)
	_talk.select(texts.keys().find(_piece.get("talk", "")) + 1)
	_edit.disabled = not _piece.has("talk")
	_moves_on.visible = _piece.has("npc") and GameLevels.has_levels(_definition) and not GameSwitches.moves_on(_piece)
