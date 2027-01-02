class_name RuleRow
extends PanelContainer
## One rule in the editor: "When <event> [if <conditions>] do <actions>".
## Edits the rule's block graph in place. Conditions can be combined with
## and, or and not (the groups "all", "any" and "not", nested), a rule can have several actions, and
## the variable blocks are offered too. Only a rule naming a block this studio
## does not know is shown read-only, so nothing in it is lost.

signal changed
signal remove_requested
## The rule should be the whole game's, or only its level's.
signal level_only_toggled(on: bool)
## An arrow was pressed: -1 moves the rule up the list, 1 down.
signal move_requested(by: int)

const GROUPS := ["all", "any", "not"]
## The words between the conditions of a group.
const JOINTS := {"all": "and", "any": "or"}
const INDENT := 18
const BACKGROUND := Color("1a233c")
const MOVED_BACKGROUND := Color("4a4f8f")

var rule: Dictionary
var library: BlockLibrary
var index := 0
## The game's waves, for blocks with a "wave" setting.
var waves: Array = []
## The game's sections of terrain blocks. Set before setup().
var block_sections: Array = []
## Section names of the game's song, for music blocks. Set before setup().
var music_sections: Array = []
## Sounds the sound blocks can pick (SoundPanel.choices). Set before setup().
var sounds: Array = []
## The game's enemy types (ShooterBlocks.enemy_catalog). Set before setup().
var enemy_types: Dictionary = ShooterBlocks.ENEMY_TYPES
## True in a side-scroller, where directions have other names. Set before setup().
var sideways := false
## What a studio's own parameter types can name: type -> [{"id", "label"}], for
## example the parts of a pinball table. Set before setup().
var choices := {}
## Names offered beside a text setting: its name or its type -> [text]. See name_menu().
var suggestions := {}
## Turns an enum value into its label. The arcade's labels by default.
var value_label := Callable()
## What the title calls it. Set before setup().
var word := "Rule"

static var _arrow_icons := {}

## True if the rule names a part of its level, see [method show_level].
var level_fixed := false

var _style: StyleBoxFlat
var _flash_tween: Tween
var _title: Label
var _up: Button
var _down: Button
var _body: VBoxContainer
var _content: VBoxContainer
var _event_ids: Array = []


func setup(p_rule: Dictionary, p_library: BlockLibrary, p_index: int, p_waves: Array = []) -> void:
	waves = p_waves
	rule = p_rule
	library = p_library
	index = p_index
	_build()


## Tells the row where its rule is in the list, and shows the arrows. A row
## shown on its own (the rule showcase) has none. [param end] is the place after
## the last one it can move to, [param first] the first one.
func set_place(p_index: int, end: int, first := 0) -> void:
	index = p_index
	_title.text = "%s %d" % [word, index + 1]
	_up.visible = true
	_up.disabled = index == first
	_down.visible = true
	_down.disabled = index == end - 1


## In a game with several levels: shows whether the rule is only for this level,
## and lets the player change it. [param fixed]: it names a part of the level.
func show_level(level: String, only_here: bool, fixed: bool) -> void:
	level_fixed = fixed
	var check := CheckBox.new()
	check.text = "Only in level %s" % level
	check.focus_mode = Control.FOCUS_NONE
	check.button_pressed = only_here
	check.disabled = fixed
	check.tooltip_text = "This rule names a wave, section or segment of this level, so it can only run here." if fixed \
		else "On: the rule belongs to this level.\nOff: it runs in every level, before the rules of the level."
	check.toggled.connect(func(on): level_only_toggled.emit(on))
	_body.add_child(check)
	_body.move_child(check, 1)
	if only_here:
		_style.border_color = Color("a8843f")


## Lights the row up for a moment, so the eye can follow a rule that moved.
func flash() -> void:
	if _flash_tween:
		_flash_tween.kill()
	_style.bg_color = MOVED_BACKGROUND
	_flash_tween = create_tween()
	_flash_tween.tween_property(_style, "bg_color", BACKGROUND, 0.6)


## True when every block in the rule is one this editor can show.
static func can_show(r: Dictionary, lib: BlockLibrary) -> bool:
	if not lib.events.has(r.get("event", "")):
		return false
	var actions = r.get("actions", [])
	if typeof(actions) != TYPE_ARRAY or actions.is_empty():
		return false
	for a in actions:
		if typeof(a) != TYPE_DICTIONARY or not lib.actions.has(a.get("block", "")):
			return false
	var cond = r.get("condition", null)
	return cond == null or _condition_known(cond, lib, 0)


static func _condition_known(node, lib: BlockLibrary, depth: int) -> bool:
	if typeof(node) != TYPE_DICTIONARY or depth > BlockCompiler.MAX_DEPTH or not lib.conditions.has(node.get("block", "")):
		return false
	if node["block"] in GROUPS:
		var children = node.get("children", [])
		if typeof(children) != TYPE_ARRAY:
			return false
		for c in children:
			if not _condition_known(c, lib, depth + 1):
				return false
	return true


func _build() -> void:
	_style = StyleBoxFlat.new()
	_style.bg_color = BACKGROUND
	_style.set_corner_radius_all(6)
	_style.set_border_width_all(1)
	_style.border_color = Color("30405e")
	_style.set_content_margin_all(6)
	add_theme_stylebox_override("panel", _style)
	_body = VBoxContainer.new()
	add_child(_body)
	var header := HBoxContainer.new()
	_body.add_child(header)
	_title = Label.new()
	_title.text = "%s %d" % [word, index + 1]
	_title.add_theme_color_override("font_color", Color("b9c9eb"))
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title)
	_up = _arrow_button(-1, "Move this %s up" % word.to_lower())
	header.add_child(_up)
	_down = _arrow_button(1, "Move this %s down" % word.to_lower())
	header.add_child(_down)
	var remove := Button.new()
	remove.text = "Remove"
	remove.flat = true
	remove.tooltip_text = "Delete this %s" % word.to_lower()
	remove.pressed.connect(func(): remove_requested.emit())
	header.add_child(remove)
	if not can_show(rule, library):
		var note := Label.new()
		note.text = "This rule uses blocks this editor doesn't know (kept as is)."
		note.autowrap_mode = TextServer.AUTOWRAP_WORD
		_body.add_child(note)
		return
	_content = VBoxContainer.new()
	_body.add_child(_content)
	_event_ids = library.events.keys()
	_rebuild()


## Rebuilds the rule's controls after a change to its shape (a block added,
## removed or swapped). Value edits change the rule in place without this.
func _rebuild() -> void:
	for c in _content.get_children():
		_content.remove_child(c)
		c.queue_free()
	# With a single event, like in a cutscene's keyframes, there is nothing to pick.
	if _event_ids.size() > 1:
		var event_line := _line(_content, "When", 0)
		var event_pick := _pick(event_line)
		for id in _event_ids:
			event_pick.add_item(library.events[id]["label"])
		event_pick.select(maxi(0, _event_ids.find(rule.get("event", ""))))
		event_pick.item_selected.connect(_on_event_selected)
	_condition_ui(_content, rule.get("condition", null),
		func(n):
			if n == null:
				rule.erase("condition")
			else:
				rule["condition"] = n,
		0, null)
	var actions: Array = rule["actions"]
	for i in actions.size():
		_action_ui(actions, i)
	var add := _small_button("+ Action", "Add another action to this %s" % word.to_lower())
	add.pressed.connect(func():
		var id: String = _action_ids()[0]
		actions.append(_new_block(id, library.actions[id]))
		_changed_shape())
	_indented(_content, 1).add_child(add)


func _changed_shape() -> void:
	_rebuild.call_deferred()
	changed.emit()


# --- Conditions --------------------------------------------------------------------

## Condition ids offered under this rule's event. Groups come last.
func _condition_ids(depth: int) -> Array:
	var ids := []
	for id in library.conditions:
		if library.is_builtin_condition(id) or not library.condition_fits(id, rule["event"]):
			continue
		ids.append(id)
	ids.append("var_compare")
	if depth < BlockCompiler.MAX_DEPTH:
		ids.append_array(GROUPS)
	return ids


## One condition line, and the lines of the conditions inside it.
## [param set_node] stores a new node (null removes it); [param on_remove] is
## null for the top condition, which becomes "Always" instead.
## [param joint]: the word that joins it to the condition before it.
func _condition_ui(box: VBoxContainer, node, set_node: Callable, depth: int, on_remove, joint: String = "") -> void:
	var line := _line(box, "If" if depth == 0 else joint, depth)
	var ids := _condition_ids(depth)
	var labels := []
	if depth == 0:
		ids.push_front("")
	var current: String = node.get("block", "") if node is Dictionary else ""
	if not current in ids:
		ids.append(current)  # kept, so a condition that doesn't fit the event still shows
	for id in ids:
		labels.append("Always" if id == "" else library.conditions[id]["label"] + (" ..." if id in GROUPS else ""))
	var pick := _pick(line)
	for l in labels:
		pick.add_item(l)
	pick.select(ids.find(current))
	pick.item_selected.connect(func(i):
		set_node.call(_changed_condition(node, ids[i], depth))
		_changed_shape())
	# The remove button sits right after the block, so it stays on the first
	# line when the settings wrap.
	if on_remove != null:
		var x := _small_button("x", "Remove this condition")
		x.pressed.connect(func():
			on_remove.call()
			_changed_shape())
		line.add_child(x)
	if node is Dictionary and not current in GROUPS:
		_build_params(line, library.conditions[current], node)
	if not (node is Dictionary and current in GROUPS):
		if depth == 0 and node is Dictionary:
			_join_buttons(box, node, set_node, ["all", "any"])
		return
	var children: Array = node["children"]
	for i in children.size():
		var child_remove = null
		if current != "not":
			child_remove = func(): children.remove_at(i)
		_condition_ui(box, children[i], func(n): children[i] = n, depth + 1, child_remove, "" if i == 0 else JOINTS[current])
	if current != "not":
		var add := _small_button("+ " + JOINTS[current].capitalize(), "Add a condition inside \"%s\"" % library.conditions[current]["label"])
		add.pressed.connect(func():
			children.append(_new_condition(_condition_ids(depth + 1)[0], depth + 1))
			_changed_shape())
		_indented(box, depth + 1).add_child(add)
	if depth == 0:
		_join_buttons(box, node, set_node, ["all", "any"].filter(func(id): return id != current))


## Buttons that join the whole condition so far to a new one.
func _join_buttons(box: VBoxContainer, node: Dictionary, set_node: Callable, kinds: Array) -> void:
	if _depth_of(node) >= BlockCompiler.MAX_DEPTH:
		return
	var row := HBoxContainer.new()
	for id in kinds:
		var add := _small_button("+ " + JOINTS[id].capitalize(), "Both this and another condition must be true" if id == "all" else "This or another condition must be true")
		add.pressed.connect(func():
			set_node.call({"block": id, "children": [node, _new_condition(_condition_ids(1)[0], 1)]})
			_changed_shape())
		row.add_child(add)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 48)
	margin.add_child(row)
	box.add_child(margin)


static func _depth_of(node: Dictionary) -> int:
	var deepest := 0
	for c in node.get("children", []):
		deepest = maxi(deepest, 1 + _depth_of(c))
	return deepest


## What a condition becomes when another block is picked for it. Groups keep
## what is there: picking "Not" for a condition puts it inside the "Not".
func _changed_condition(node, id: String, depth: int):
	if not node is Dictionary or not id in GROUPS or depth + 1 + _depth_of(node) > BlockCompiler.MAX_DEPTH:
		return _new_condition(id, depth)
	var children: Array = node.get("children", [])
	if node["block"] == id:
		return node
	if node["block"] in GROUPS and (id != "not" or children.size() == 1):
		return {"block": id, "children": children}
	return {"block": id, "children": [node]}


## A new condition block with default settings. Groups start with one
## condition inside, so they compile at once.
func _new_condition(id: String, depth: int):
	if id == "":
		return null
	if id in GROUPS:
		return {"block": id, "children": [_new_condition(_condition_ids(depth + 1)[0], depth + 1)]}
	return _new_block(id, library.conditions[id])


## Drops conditions that need a value the event doesn't give, after the event
## changes. Returns the node to keep, or null.
func _prune(node):
	if not node is Dictionary:
		return null
	var id: String = node.get("block", "")
	if id in GROUPS:
		var kept := []
		for c in node.get("children", []):
			var k = _prune(c)
			if k != null:
				kept.append(k)
		node["children"] = kept
		return null if id == "not" and kept.size() != 1 else node
	return node if library.condition_fits(id, rule["event"]) else null


func _on_event_selected(i: int) -> void:
	rule["event"] = _event_ids[i]
	var kept = _prune(rule.get("condition", null))
	if kept == null:
		rule.erase("condition")
	else:
		rule["condition"] = kept
	_changed_shape()


# --- Actions -----------------------------------------------------------------------

func _action_ids() -> Array:
	var ids := []
	for id in library.actions:
		if not library.is_builtin_action(id):
			ids.append(id)
	for id in library.actions:
		if library.is_builtin_action(id):
			ids.append(id)
	return ids


func _action_ui(actions: Array, i: int) -> void:
	var line := _line(_content, "Do" if i == 0 else "and", 0)
	var ids := _action_ids()
	var pick := _pick(line)
	for id in ids:
		pick.add_item(library.actions[id]["label"])
	var action: Dictionary = actions[i]
	pick.select(maxi(0, ids.find(action.get("block", ""))))
	pick.item_selected.connect(func(k):
		actions[i] = _new_block(ids[k], library.actions[ids[k]])
		_changed_shape())
	if actions.size() > 1:
		var x := _small_button("x", "Remove this action")
		x.pressed.connect(func():
			actions.remove_at(i)
			_changed_shape())
		line.add_child(x)
	_build_params(line, library.actions[action["block"]], action)


func _new_block(id: String, spec: Dictionary) -> Dictionary:
	var block := {"block": id}
	if not spec.get("params", {}).is_empty():
		block["params"] = _new_params(spec)
	return block


func _new_params(spec: Dictionary) -> Dictionary:
	var out := _defaults(spec, waves, block_sections)
	for name in out:
		var type = spec["params"][name].get("type")
		if choices.has(type):
			out[name] = choices[type][0]["id"] if not choices[type].is_empty() else ""
	return out


func _label_of(value) -> String:
	return value_label.call(value) if value_label.is_valid() else ShooterBlocks.value_label(value, sideways)


# --- Layout helpers ----------------------------------------------------------------

## A line of controls, indented by [param depth], with a label in front.
## Returns the part after the label, which wraps under the block's picker.
func _line(box: VBoxContainer, label_text: String, depth: int) -> HFlowContainer:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = label_text
	var colors := {"When": StudioTheme.CYAN, "If": StudioTheme.LILAC, "Do": StudioTheme.GOLD}
	if colors.has(label_text):
		label.add_theme_color_override("font_color", colors[label_text])
	label.custom_minimum_size.x = 44 if depth == 0 else 28
	label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(label)
	var line := HFlowContainer.new()
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(line)
	_indented(box, depth).add_child(row)
	return line


func _indented(box: VBoxContainer, depth: int) -> MarginContainer:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 32 + depth * INDENT if depth > 0 else 0)
	box.add_child(m)
	return m


func _pick(line: Control) -> OptionButton:
	var pick := OptionButton.new()
	pick.custom_minimum_size.x = 140
	line.add_child(pick)
	return pick


func _small_button(text: String, tip: String) -> Button:
	var b := Button.new()
	b.text = text
	b.flat = true
	if text.begins_with("+"):
		b.add_theme_color_override("font_color", StudioTheme.CYAN)
	b.tooltip_text = tip
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return b


func _arrow_button(by: int, tip: String) -> Button:
	var b := Button.new()
	b.icon = _arrow_icon(by)
	b.flat = true
	b.visible = false
	b.tooltip_text = tip
	b.custom_minimum_size.x = 28
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.pressed.connect(func(): move_requested.emit(by))
	return b


## A small pixel triangle. The font has no arrows, and browsers offer no other font.
static func _arrow_icon(by: int) -> Texture2D:
	if not _arrow_icons.has(by):
		var img := Image.create_empty(11, 6, false, Image.FORMAT_RGBA8)
		for y in 6:
			img.fill_rect(Rect2i(5 - y, y if by < 0 else 5 - y, y * 2 + 1, 1), Color.WHITE)
		_arrow_icons[by] = ImageTexture.create_from_image(img)
	return _arrow_icons[by]


static func _defaults(spec: Dictionary, p_waves: Array = [], p_sections: Array = []) -> Dictionary:
	var out := {}
	var params: Dictionary = spec.get("params", {})
	for name in params:
		var p: Dictionary = params[name]
		match p.get("type"):
			"enum": out[name] = p["values"][0]
			"int": out[name] = int(p.get("default", maxi(int(p.get("min", 0)), mini(100, int(p.get("max", 100))))))
			"float": out[name] = float(p.get("default", clampf(1.0, float(p.get("min", 0)), float(p.get("max", 1)))))
			"bool": out[name] = false
			"wave": out[name] = p_waves[0]["id"] if not p_waves.is_empty() else ""
			"block_section": out[name] = p_sections[0]["id"] if not p_sections.is_empty() else ""
			_: out[name] = p.get("default", "counter" if name == "var" else "Nice!")
	return out


## Builds one input per block parameter, from the block's spec.
func _build_params(container: Control, spec: Dictionary, block: Dictionary) -> void:
	var params: Dictionary = spec.get("params", {})
	if params.is_empty():
		block.erase("params")
		return
	if not block.has("params"):
		block["params"] = _new_params(spec)
	var values: Dictionary = block["params"]
	for name in params:
		var p: Dictionary = params[name]
		if params.size() > 1:
			var l := Label.new()
			# "x" runs across the flight path, which is down the screen in a side-scroller.
			l.text = "Y" if name == "x" and sideways else String(name).capitalize()
			container.add_child(l)
		if choices.has(p.get("type")):
			container.add_child(_choice_pick(choices[p["type"]], values, name))
			continue
		match p.get("type"):
			"speech":
				var edit := StoryDialog.speech_edit(values[name], func(t): values[name] = t; changed.emit())
				edit.custom_minimum_size.x = 290
				container.add_child(edit)
			"enum":
				var pick := OptionButton.new()
				for v in p["values"]:
					pick.add_item(_label_of(v))
				pick.select(maxi(0, p["values"].find(values.get(name))))
				pick.item_selected.connect(func(i): values[name] = p["values"][i]; changed.emit())
				container.add_child(pick)
			"enemy_type":
				var pick := OptionButton.new()
				var ids := enemy_types.keys()
				for id in ids:
					pick.add_item(enemy_types[id]["label"])
				# A removed enemy type shows as no choice; the problems panel says why.
				pick.select(ids.find(values.get(name)))
				pick.item_selected.connect(func(i): values[name] = ids[i]; changed.emit())
				container.add_child(pick)
			"wave", "block_section":
				var groups := waves if p["type"] == "wave" else block_sections
				var pick := OptionButton.new()
				var ids := []
				for g in groups:
					ids.append(g["id"])
					pick.add_item(g["name"])
				if ids.is_empty():
					pick.add_item("No waves yet" if p["type"] == "wave" else "No sections yet")
					pick.disabled = true
				else:
					# A deleted wave or section shows as no choice; the problems panel says why.
					pick.select(ids.find(values.get(name)))
				pick.item_selected.connect(func(i): values[name] = ids[i]; changed.emit())
				container.add_child(pick)
			"section":
				var pick := OptionButton.new()
				var names := music_sections.duplicate()
				if not values.get(name, "") in names:
					names.push_front(String(values.get(name, "")))  # kept, so the problems panel can explain it
				for n in names:
					pick.add_item(n if n in music_sections else "%s (not in song)" % n)
				pick.select(names.find(values.get(name, "")))
				pick.item_selected.connect(func(i): values[name] = names[i]; changed.emit())
				container.add_child(pick)
			"sound", "loop_sound":
				var pick := OptionButton.new()
				var fitting := sounds.filter(func(s): return s["loop"] == (p["type"] == "loop_sound"))
				for s in fitting:
					pick.add_item(s["title"])
				# A missing sound shows as no choice; the problems panel says why.
				pick.select(fitting.find_custom(func(s): return s["sound_id"] == values.get(name)))
				pick.item_selected.connect(func(i): values[name] = fitting[i]["sound_id"]; changed.emit())
				container.add_child(pick)
			"int", "float":
				var spin := SpinBox.new()
				spin.min_value = float(p.get("min", -999999))
				spin.max_value = float(p.get("max", 999999))
				spin.step = 1.0 if p["type"] == "int" else 0.01
				spin.custom_arrow_step = 1.0 if p["type"] == "int" else 0.5
				spin.value = float(values.get(name, 0))
				spin.custom_minimum_size.x = 96
				spin.value_changed.connect(func(v): values[name] = int(v) if p["type"] == "int" else v; changed.emit())
				container.add_child(spin)
			_:
				var edit := LineEdit.new()
				edit.text = String(values.get(name, ""))
				edit.custom_minimum_size.x = 140
				edit.max_length = 60 if name == "text" else 40
				edit.text_changed.connect(func(t): values[name] = t; changed.emit())
				container.add_child(edit)
				var names: Array = suggestions.get(name, suggestions.get(p.get("type"), []))
				if not names.is_empty():
					container.add_child(name_menu(names, edit, "Nice!"))


## A button that lists names to put into a text field. Names in braces are
## added to the text, others replace it. So does the first one in a new block or
## part, whose text is still [param start_text].
static func name_menu(names: Array, edit: LineEdit, start_text: String = "") -> MenuButton:
	var menu := MenuButton.new()
	menu.icon = _arrow_icon(1)
	menu.tooltip_text = "Pick a name"
	menu.custom_minimum_size.x = 28
	menu.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for n in names:
		menu.get_popup().add_item(n)
	menu.get_popup().max_size.y = 360
	menu.get_popup().index_pressed.connect(func(i):
		if names[i].begins_with("{") and edit.text != start_text:
			if edit.caret_column == 0:
				edit.caret_column = edit.text.length()
			edit.insert_text_at_caret(names[i])
		else:
			edit.text = names[i]
		edit.text_changed.emit(edit.text))
	return menu


func _choice_pick(list: Array, values: Dictionary, name: String) -> OptionButton:
	var pick := OptionButton.new()
	for c in list:
		pick.add_item(c["label"])
	if list.is_empty():
		pick.add_item("None yet")
		pick.disabled = true
	else:
		# Something deleted shows as no choice; the problems panel says why.
		pick.select(list.find_custom(func(c): return c["id"] == values.get(name)))
	pick.item_selected.connect(func(i): values[name] = list[i]["id"]; changed.emit())
	return pick
