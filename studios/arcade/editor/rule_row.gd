class_name RuleRow
extends PanelContainer
## One rule in the editor: "When <event> [if <condition>] do <action>".
## Edits the rule's block graph in place. Rules with a shape this simple
## editor cannot show (nested conditions, several actions) stay intact and are
## shown read-only.

signal changed
signal remove_requested

var rule: Dictionary
var library: BlockLibrary
var index := 0
## The game's waves, for blocks with a "wave" setting.
var waves: Array = []
## Section names of the game's song, for music blocks. Set before setup().
var music_sections: Array = []

var _body: VBoxContainer
var _event_pick: OptionButton
var _cond_pick: OptionButton
var _cond_params: HBoxContainer
var _action_pick: OptionButton
var _action_params: HBoxContainer
var _event_ids: Array = []
var _cond_ids: Array = []
var _action_ids: Array = []


func setup(p_rule: Dictionary, p_library: BlockLibrary, p_index: int, p_waves: Array = []) -> void:
	waves = p_waves
	rule = p_rule
	library = p_library
	index = p_index
	_build()


static func is_simple(r: Dictionary, lib: BlockLibrary) -> bool:
	var actions = r.get("actions", [])
	if typeof(actions) != TYPE_ARRAY or actions.size() != 1:
		return false
	var cond = r.get("condition", null)
	if cond == null:
		return true
	return typeof(cond) == TYPE_DICTIONARY and lib.conditions.has(cond.get("block", "")) \
		and not lib.is_builtin_condition(cond.get("block", ""))


func _build() -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("1f2240")
	style.set_corner_radius_all(4)
	style.set_content_margin_all(6)
	add_theme_stylebox_override("panel", style)
	_body = VBoxContainer.new()
	add_child(_body)
	var header := HBoxContainer.new()
	_body.add_child(header)
	var title := Label.new()
	title.text = "Rule %d" % (index + 1)
	title.add_theme_color_override("font_color", Color(1, 1, 1, 0.5))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var remove := Button.new()
	remove.text = "Remove"
	remove.flat = true
	remove.tooltip_text = "Delete this rule"
	remove.pressed.connect(func(): remove_requested.emit())
	header.add_child(remove)
	if not is_simple(rule, library):
		var note := Label.new()
		note.text = "Advanced rule (kept as is; this editor can't show it yet)."
		note.autowrap_mode = TextServer.AUTOWRAP_WORD
		_body.add_child(note)
		return
	_event_pick = _option_row("When", library.events, func(id): return library.events[id]["label"])
	_event_ids = library.events.keys()
	_event_pick.select(maxi(0, _event_ids.find(rule.get("event", ""))))
	_event_pick.item_selected.connect(_on_event_selected)
	var cond_row := _row("If")
	_cond_pick = OptionButton.new()
	_cond_pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cond_row.add_child(_cond_pick)
	_cond_params = HBoxContainer.new()
	cond_row.add_child(_cond_params)
	_cond_pick.item_selected.connect(_on_condition_selected)
	var action_row := _row("Do")
	_action_pick = OptionButton.new()
	_action_pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_action_ids = []
	for id in library.actions:
		if library.is_builtin_action(id):
			continue
		_action_ids.append(id)
		_action_pick.add_item(library.actions[id]["label"])
	action_row.add_child(_action_pick)
	_action_params = HBoxContainer.new()
	_body.add_child(_action_params)
	var action: Dictionary = rule["actions"][0]
	_action_pick.select(maxi(0, _action_ids.find(action.get("block", ""))))
	_action_pick.item_selected.connect(_on_action_selected)
	_fill_conditions()
	_build_params(_action_params, library.actions[_action_ids[_action_pick.selected]], action)


func _row(label_text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = label_text
	label.custom_minimum_size.x = 44
	row.add_child(label)
	_body.add_child(row)
	return row


func _option_row(label_text: String, items: Dictionary, label_of: Callable) -> OptionButton:
	var row := _row(label_text)
	var pick := OptionButton.new()
	pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for id in items:
		pick.add_item(label_of.call(id))
	row.add_child(pick)
	return pick


## Conditions offered depend on the event (only enemy events know the enemy type).
func _fill_conditions() -> void:
	_cond_pick.clear()
	_cond_ids = [""]
	_cond_pick.add_item("Always")
	var provides: Array = library.events[rule["event"]].get("provides", [])
	for id in library.conditions:
		if library.is_builtin_condition(id):
			continue
		if id == "enemy_type_is" and not "enemy_type" in provides:
			continue
		if id == "wave_is" and not "wave" in provides:
			continue
		_cond_ids.append(id)
		_cond_pick.add_item(library.conditions[id]["label"])
	var cond = rule.get("condition", null)
	var current: String = cond.get("block", "") if cond is Dictionary else ""
	if not current in _cond_ids:
		rule.erase("condition")
		current = ""
	_cond_pick.select(_cond_ids.find(current))
	_rebuild_condition_params()


func _rebuild_condition_params() -> void:
	for c in _cond_params.get_children():
		c.queue_free()
	var cond = rule.get("condition", null)
	if cond is Dictionary:
		_build_params(_cond_params, library.conditions[cond["block"]], cond)


func _on_event_selected(i: int) -> void:
	rule["event"] = _event_ids[i]
	_fill_conditions()
	changed.emit()


func _on_condition_selected(i: int) -> void:
	var id: String = _cond_ids[i]
	if id.is_empty():
		rule.erase("condition")
	else:
		rule["condition"] = {"block": id, "params": _defaults(library.conditions[id], waves)}
	_rebuild_condition_params()
	changed.emit()


func _on_action_selected(i: int) -> void:
	var id: String = _action_ids[i]
	var spec: Dictionary = library.actions[id]
	var action := {"block": id}
	if not spec.get("params", {}).is_empty():
		action["params"] = _defaults(spec, waves)
	rule["actions"] = [action]
	for c in _action_params.get_children():
		c.queue_free()
	_build_params(_action_params, spec, action)
	changed.emit()


static func _defaults(spec: Dictionary, p_waves: Array = []) -> Dictionary:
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
			_: out[name] = p.get("default", "Nice!")
	return out


## Builds one input per block parameter, from the block's spec.
func _build_params(container: HBoxContainer, spec: Dictionary, block: Dictionary) -> void:
	var params: Dictionary = spec.get("params", {})
	if params.is_empty():
		block.erase("params")
		return
	if not block.has("params"):
		block["params"] = _defaults(spec, waves)
	var values: Dictionary = block["params"]
	for name in params:
		var p: Dictionary = params[name]
		if params.size() > 1:
			var l := Label.new()
			l.text = String(name).capitalize()
			container.add_child(l)
		match p.get("type"):
			"enum":
				var pick := OptionButton.new()
				for v in p["values"]:
					var label: String = ShooterBlocks.ENEMY_TYPES.get(v, {}).get("label", String(v).capitalize())
					pick.add_item(label)
				pick.select(maxi(0, p["values"].find(values.get(name))))
				pick.item_selected.connect(func(i): values[name] = p["values"][i]; changed.emit())
				container.add_child(pick)
			"wave":
				var pick := OptionButton.new()
				var ids := []
				for w in waves:
					ids.append(w["id"])
					pick.add_item(w["name"])
				if ids.is_empty():
					pick.add_item("No waves yet")
					pick.disabled = true
				else:
					# A deleted wave shows as no choice; the problems panel says why.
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
			"int", "float":
				var spin := SpinBox.new()
				spin.min_value = float(p.get("min", -999999))
				spin.max_value = float(p.get("max", 999999))
				spin.step = 1.0 if p["type"] == "int" else 0.5
				spin.value = float(values.get(name, 0))
				spin.custom_minimum_size.x = 96
				spin.value_changed.connect(func(v): values[name] = int(v) if p["type"] == "int" else v; changed.emit())
				container.add_child(spin)
			_:
				var edit := LineEdit.new()
				edit.text = String(values.get(name, ""))
				edit.custom_minimum_size.x = 140
				edit.max_length = 32
				edit.text_changed.connect(func(t): values[name] = t; changed.emit())
				container.add_child(edit)
