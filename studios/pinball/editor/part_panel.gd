class_name PartPanel
extends VBoxContainer
## Settings of the selected parts: name, look, group and whatever its kind has.
## The controls are built from the specs in [PinballParts], so a new setting
## shows up here by itself. With several parts selected it shows what they share.

## A setting changed. [param reshape]: names or groups changed, so lists that
## show them (the rules) need a refresh.
signal changed(reshape: bool)

var document: Dictionary

## Values a text can show: "{score}" and so on.
var values: Array = []

var _parts: Array = []
## Sprites that can be picked: saved ones, and those that came with this game.
var _sprites: Array = []


func show_parts(doc: Dictionary, parts: Array) -> void:
	document = doc
	_parts = parts
	for c in get_children():
		remove_child(c)
		c.queue_free()
	if parts.is_empty():
		_note("Click a part on the table to change it. Shift+click or drag a box to pick several.")
		return
	var types := {}
	for p in parts:
		types[p["type"]] = true
	if parts.size() == 1:
		_name_row()
	else:
		_note("%d parts selected. Changes here go to all of them." % parts.size())
	if types.size() == 1:
		var specs := PinballParts.settings(types.keys()[0])
		for s in specs:
			if PinballParts.matters(_parts[0], specs[s]):
				_setting_row(s, specs[s])
		_note(PinballParts.TYPES[types.keys()[0]]["tip"])
	if types.keys().all(PinballParts.has_lamp):
		_group_row()
	if types.keys().all(func(t): return t in PinballParts.WITH_SPRITE):
		_sprite_row()


func _set_all(key: String, value) -> void:
	for p in _parts:
		p[key] = value


func _name_row() -> void:
	var edit := LineEdit.new()
	edit.text = _parts[0]["name"]
	edit.max_length = PinballFormat.MAX_NAME
	edit.tooltip_text = "Rules use this name"
	var part: Dictionary = _parts[0]
	edit.text_changed.connect(func(t):
		var name: String = t if t.strip_edges() != "" else PinballParts.TYPES[part["type"]]["label"]
		# Rules tell parts apart by name, so a name that is taken has to wait for another letter.
		if document["definition"]["parts"].any(func(p): return p["name"] == name and not is_same(p, part)):
			return
		_rename_variables(part, name)
		part["name"] = name
		changed.emit(true))
	edit.focus_exited.connect(func(): edit.text = part["name"])
	add_child(edit)
	var names := PinballParts.variables(part).keys()
	if not names.is_empty():
		_note("Rules can change it as a variable: %s" % ", ".join(names))


## Rules that change "kick.<old name>" follow the part to its new name.
func _rename_variables(part: Dictionary, name: String) -> void:
	var renamed := part.duplicate()
	renamed["name"] = name
	var from := PinballParts.variables(part).keys()
	var to := PinballParts.variables(renamed).keys()
	for block in PinballFormat.rule_blocks(document["definition"]["rules"]):
		var i := from.find(block.get("params", {}).get("var", ""))
		if i >= 0:
			block["params"]["var"] = to[i]
	for block in PinballFormat.rule_blocks(document["definition"]["rules"]) + document["definition"]["parts"]:
		var holder: Dictionary = block if block.has("type") else block.get("params", {})
		if typeof(holder.get("text")) == TYPE_STRING:
			for i in from.size():
				holder["text"] = holder["text"].replace("{%s}" % from[i], "{%s}" % to[i])


func _setting_row(key: String, spec: Dictionary) -> void:
	var value = _parts[0].get(key, spec["default"])
	match spec["type"]:
		"bool":
			var check := CheckBox.new()
			check.text = spec["label"]
			check.button_pressed = value
			check.focus_mode = Control.FOCUS_NONE
			check.toggled.connect(func(on):
				_set_all(key, on)
				changed.emit(false))
			add_child(check)
		"enum":
			var labels: Array = spec.get("labels", spec["values"].map(func(v): return String(v).capitalize()))
			_pick_row(spec["label"], labels, spec["values"].find(value), func(i):
				_set_all(key, spec["values"][i])
				# Other settings may matter now.
				show_parts.call_deferred(document, _parts)
				changed.emit(false))
		"hole":
			var others: Array = document["definition"]["parts"].filter(func(p): return p["type"] == "hole" and not _parts.any(func(q): return is_same(p, q)))
			var ids: Array = [PinballParts.NO_EXIT] + others.map(func(p): return p["id"])
			# A deleted hole shows as no choice; the problems panel says why.
			var pick := _pick_row(spec["label"], ["This hole"] + others.map(func(p): return p["name"]), ids.find(value), func(i):
				_set_all(key, ids[i])
				changed.emit(false))
			pick.tooltip_text = "Pick another hole to teleport the ball there. The other hole's direction and kick throw it out."
		"string":
			var edit := LineEdit.new()
			edit.text = value
			edit.max_length = spec.get("max_length", PinballFormat.MAX_NAME)
			edit.custom_minimum_size.x = 120
			edit.tooltip_text = "Names in braces show a value." if spec.has("values_in_braces") else "Rules change it with \"Set variable\" and \"Add to variable\". It starts at 0."
			edit.text_changed.connect(func(t):
				if t.strip_edges() != "":
					_set_all(key, t)
					changed.emit(false))
			if not spec.has("values_in_braces"):
				_row(spec["label"], edit)
				return
			var both := HBoxContainer.new()
			both.add_child(edit)
			both.add_child(RuleRow.name_menu(values, edit, spec["default"]))
			_row(spec["label"], both)
		_:
			var spin := SpinBox.new()
			spin.min_value = spec["min"]
			spin.max_value = spec["max"]
			spin.step = 0.1 if spec["type"] == "float" else 1.0
			spin.custom_arrow_step = spec.get("step", 1.0)
			spin.value = value
			spin.custom_minimum_size.x = 90
			spin.value_changed.connect(func(v):
				_set_all(key, int(v) if spec["type"] == "int" else v)
				changed.emit(false))
			_row(spec["label"], spin)


func _group_row() -> void:
	var groups: Array = document["definition"]["groups"]
	var current: String = _parts[0].get("group", "")
	var pick := _pick_row("Group", ["None"] + groups.map(func(g): return g["name"]) + ["+ New group"],
		groups.find_custom(func(g): return g["id"] == current) + 1, func(i):
			if i == 0:
				for p in _parts:
					p.erase("group")
			elif i <= groups.size():
				_set_all("group", groups[i - 1]["id"])
			else:
				_new_group()
			show_parts.call_deferred(document, _parts)
			changed.emit(true))
	pick.tooltip_text = "When everything in a group is lit, the rule event \"All of a group is lit\" runs."
	pick.set_item_disabled(groups.size() + 1, groups.size() >= PinballFormat.MAX_GROUPS)
	if current == "":
		return
	if _parts.size() == 1:
		_order_row(current)
	var group: Dictionary = groups[groups.find_custom(func(g): return g["id"] == current)]
	var row := HBoxContainer.new()
	var edit := LineEdit.new()
	edit.text = group["name"]
	edit.max_length = PinballFormat.MAX_NAME
	edit.tooltip_text = "Name of the group"
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit.text_changed.connect(func(t):
		group["name"] = t if t.strip_edges() != "" else "Group"
		changed.emit(true))
	row.add_child(edit)
	var remove := Button.new()
	remove.text = "x"
	remove.tooltip_text = "Delete this group (its parts stay)"
	remove.focus_mode = Control.FOCUS_NONE
	remove.pressed.connect(func():
		groups.erase(group)
		for p in document["definition"]["parts"]:
			if p.get("group", "") == group["id"]:
				p.erase("group")
		show_parts.call_deferred(document, _parts)
		changed.emit(true))
	row.add_child(remove)
	add_child(row)


## The part's place in its group, which "Light the next" and "Cycle lights" go by.
func _order_row(group: String) -> void:
	var parts: Array = document["definition"]["parts"]
	var part: Dictionary = _parts[0]
	var members := parts.filter(func(p): return p.get("group", "") == group)
	if members.size() < 2:
		return
	var spin := SpinBox.new()
	spin.min_value = 1
	spin.max_value = members.size()
	spin.value = members.find(part) + 1
	spin.custom_minimum_size.x = 90
	spin.tooltip_text = "Rules that light the next one or cycle the lights go in this order. The table shows the numbers."
	spin.value_changed.connect(func(v):
		# The group's members swap around in the places they have in the list of parts.
		var places := members.map(func(p): return parts.find_custom(func(q): return is_same(p, q)))
		members.remove_at(members.find_custom(func(p): return is_same(p, part)))
		members.insert(int(v) - 1, part)
		for i in members.size():
			parts[places[i]] = members[i]
		changed.emit(false))
	_row("Place in group", spin)


func _new_group() -> void:
	var groups: Array = document["definition"]["groups"]
	var id := TableCanvas.free_id("group", groups)
	groups.append({"id": id, "name": "Group %s" % id.trim_prefix("group-")})
	_set_all("group", id)


func _sprite_row() -> void:
	_sprites = SpriteLibrary.list_saved().filter(func(s): return not SpriteFormat.is_stage(s))
	var own: Dictionary = document.get("assets", {}).get("sprites", {})
	for id in own:
		if not _sprites.any(func(s): return s["sprite_id"] == id) and SpriteFormat.prepare(own[id]).ok():
			_sprites.append(own[id])
	var lamps := _parts.all(func(p): return PinballParts.has_lamp(p["type"]))
	var worn := _parts.all(func(p): return p.get("sprite", "") != "")
	_sprite_pick("sprite", "Image, off" if lamps and worn else "Look", "Built-in", "Draw your own in PixelStudio under Shared Tools. The size the ball hits stays the part's own.")
	if worn and lamps:
		_sprite_pick("sprite_lit", "Image, lit", "Brighter", "What the light looks like while it is lit.")
		_sprite_pick("sprite_blinking", "Image, blinking", "Off, lit, off", "What the light looks like while it blinks. An image with several frames plays them, a still one takes turns with the image for off.")
	if worn and _parts.all(func(p): return p["type"] != "picture"):
		_setting_row("sprite_angle", {"type": "int", "min": 0, "max": 359, "step": 5, "default": 0, "label": "Image turned (°)"})
	if _sprites.is_empty():
		_note("Draw your own look in PixelStudio under Shared Tools and save it there.")


func _sprite_pick(key: String, label: String, none: String, tip: String) -> void:
	var current: String = _parts[0].get(key, "")
	var at := _sprites.find_custom(func(s): return s["sprite_id"] == current)
	var pick := _pick_row(label, [none] + _sprites.map(func(s): return s["title"]), 0 if current == "" else (at + 1 if at >= 0 else -1), func(i):
		use_sprite({} if i == 0 else _sprites[i - 1], key)
		show_parts.call_deferred(document, _parts))
	pick.tooltip_text = tip
	for i in _sprites.size():
		pick.set_item_icon(i + 1, SpriteSet.icon(SpriteFormat.images(_sprites[i])[0]))


## Gives the selected parts a sprite ({} = the built-in look) and keeps the
## design's assets to the sprites it uses. [param key]: one of PinballParts.SPRITE_KEYS.
func use_sprite(sprite: Dictionary, key: String = "sprite") -> void:
	for p in _parts:
		if not sprite.is_empty():
			p[key] = sprite["sprite_id"]
			continue
		# The other images go with the first one.
		for k in PinballParts.SPRITE_KEYS + ["sprite_angle"] if key == "sprite" else [key]:
			p.erase(k)
	var assets: Dictionary = document.get_or_add("assets", {})
	var have: Dictionary = assets.get_or_add("sprites", {})
	if not sprite.is_empty():
		have[sprite["sprite_id"]] = sprite.duplicate(true)
	prune_sprites(document)
	changed.emit(false)


static func prune_sprites(doc: Dictionary) -> void:
	var have: Dictionary = doc.get("assets", {}).get("sprites", {})
	var used := PinballFormat.sprite_uses(doc["definition"]).map(func(u): return u["sprite"])
	for id in have.keys():
		if not id in used:
			have.erase(id)
	if have.is_empty():
		doc.get("assets", {}).erase("sprites")


## Brings sprites saved again in PixelStudio up to date. Returns their names.
static func update_sprites(doc: Dictionary) -> PackedStringArray:
	var updated := PackedStringArray()
	var have: Dictionary = doc.get("assets", {}).get("sprites", {})
	for id in have.keys():
		var latest := SpriteLibrary.find(id) if SpriteFormat.is_valid_id(id) else {}
		if not latest.is_empty() and SpriteFormat.prepare(have[id]).ok() and int(latest["version"]) > int(have[id]["version"]):
			have[id] = latest
			updated.append(latest["title"])
	return updated


func _pick_row(label: String, items: Array, selected: int, apply: Callable) -> OptionButton:
	var pick := OptionButton.new()
	pick.focus_mode = Control.FOCUS_NONE
	pick.fit_to_longest_item = false
	pick.clip_text = true
	pick.custom_minimum_size.x = 132
	pick.add_theme_constant_override("icon_max_width", 24)
	for i in items:
		pick.add_item(i)
	pick.select(selected)
	pick.item_selected.connect(apply)
	_row(label, pick)
	return pick


func _row(text: String, control: Control) -> void:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	row.add_child(control)
	add_child(row)


func _note(text: String) -> void:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", Color(1, 1, 1, 0.5))
	label.add_theme_font_size_override("font_size", 12)
	add_child(label)
