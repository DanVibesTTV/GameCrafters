class_name ItemPanel
extends VBoxContainer
## The game's own items: a list to pick one for placing on the map, the settings
## of the picked one, and the switch for the inventory. Edits the definition in
## place. See [GameItems].

## A value changed.
signal changed
## There are other items than before, or one has a new name or look.
signal items_changed
## The player picked an item to place on the map.
signal picked(id: String)
## An item is gone. The map must not go on placing it.
signal removed(id: String)

## Shared with the tools, so one is active at a time.
var tool_group: ButtonGroup
## Returns the sprites an item can look like (SpriteFormat documents).
var sprites_provider := func(): return []
## Copies a sprite into the game.
var store_sprite := func(_sprite): pass

var _definition: Dictionary = {}
var _art: GameArt
var _hint := Label.new()
var _rows := VBoxContainer.new()
var _add := Button.new()
var _settings := VBoxContainer.new()
var _inventory := CheckBox.new()
var _name := LineEdit.new()
var _look := OptionButton.new()
var _use := OptionButton.new()
var _use_hint := Label.new()
var _max := SpinBox.new()
var _start := SpinBox.new()
## What the pickers offer: looks (ids, or sprites) and uses.
var _looks: Array = []
var _uses: Array = []
var _selected := ""
var _buttons := {}


func _init() -> void:
	var title := Label.new()
	title.text = "Items"
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", StudioTheme.CYAN)
	add_child(title)
	for l: Label in [_hint, _use_hint]:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD
		l.add_theme_color_override("font_color", StudioTheme.MUTED)
		l.add_theme_font_size_override("font_size", 12)
	add_child(_hint)
	add_child(_rows)
	_add.text = "+ Add item"
	_add.tooltip_text = "Keys for exits, things to collect, potions to use"
	_add.focus_mode = Control.FOCUS_NONE
	_add.pressed.connect(add_item)
	add_child(_add)
	add_child(_settings)
	_name.max_length = GameItems.MAX_NAME
	_name.tooltip_text = "Players and rules see this name"
	_name.text_changed.connect(func(t):
		_item()["name"] = t if not t.strip_edges().is_empty() else "Item"
		_buttons[_selected].text = _item()["name"]
		items_changed.emit())
	_settings.add_child(_name)
	_row("Looks like", _look, "A built-in picture, or a sprite you saved in PixelStudio")
	_look.add_theme_constant_override("icon_max_width", 20)
	_look.item_selected.connect(_pick_look)
	_row("Use", _use, "What happens when the player uses it")
	_use.item_selected.connect(func(i):
		_item()["use"] = _uses[i]
		_show_settings()
		changed.emit())
	_settings.add_child(_use_hint)
	for one in [["Carry at most", _max, "max", 1], ["Has at the start", _start, "start", 0]]:
		one[1].min_value = one[3]
		one[1].max_value = GameItems.MAX_COUNT
		_row(one[0], one[1], "How many of it a new game begins with. Also handy to test an exit." if one[2] == "start" else "Players leave the item where it is when they have this many")
		one[1].value_changed.connect(func(v):
			_item()[one[2]] = int(v)
			changed.emit())
	_inventory.text = "Inventory"
	_inventory.tooltip_text = "Players keep items with a use and open a bag with I to use them. Off: such an item works as soon as it is picked up."
	_inventory.focus_mode = Control.FOCUS_NONE
	_inventory.toggled.connect(func(on):
		_definition["inventory"] = on
		_show_settings()
		changed.emit())
	add_child(_inventory)


func _row(text: String, control: Control, tip: String) -> void:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	control.tooltip_text = tip
	if control is OptionButton:
		control.focus_mode = Control.FOCUS_NONE
		control.fit_to_longest_item = false
		control.clip_text = true
		control.custom_minimum_size.x = 120
	row.add_child(control)
	_settings.add_child(row)


func _item() -> Dictionary:
	return GameItems.catalog(_definition)[_selected]


## Shows the items of the open game. [param art] draws their pictures.
func show_items(definition: Dictionary, art: GameArt) -> void:
	_definition = definition
	_art = art
	var items := GameItems.of(definition)
	if not GameItems.names(definition).has(_selected):
		_selected = ""
	_hint.text = "None yet. Add keys, treasures or potions." if items.is_empty() else "Pick one, then click on the map to place it."
	_inventory.visible = not items.is_empty()
	_inventory.set_pressed_no_signal(GameItems.has_inventory(definition))
	_add.disabled = items.size() >= GameItems.MAX_ITEMS
	var active: String = tool_group.get_pressed_button().get_meta("item", "") if tool_group and tool_group.get_pressed_button() else ""
	_buttons.clear()
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	for item in items:
		var id: String = item["id"]
		var row := HBoxContainer.new()
		var pick := Button.new()
		pick.text = item["name"]
		pick.icon = art.item_icon(id)
		pick.alignment = HORIZONTAL_ALIGNMENT_LEFT
		pick.clip_text = true
		pick.toggle_mode = true
		pick.button_group = tool_group
		pick.focus_mode = Control.FOCUS_NONE
		pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pick.tooltip_text = "Place this item on the map, and show its settings"
		pick.set_meta("item", id)
		pick.set_pressed_no_signal(id == active)
		pick.pressed.connect(select.bind(id))
		row.add_child(pick)
		var gone := Button.new()
		gone.text = "x"
		gone.tooltip_text = "Take this item out of the game"
		gone.focus_mode = Control.FOCUS_NONE
		gone.pressed.connect(remove_item.bind(id))
		row.add_child(gone)
		_rows.add_child(row)
		_buttons[id] = pick
	_show_settings()


func select(id: String) -> void:
	_selected = id
	_buttons[id].button_pressed = true
	_show_settings()
	picked.emit(id)


func add_item() -> void:
	var id := GameItems.add(_definition)
	if id != "":
		items_changed.emit()
		select(id)


func remove_item(id: String) -> void:
	GameItems.remove(_definition, id)
	removed.emit(id)
	items_changed.emit()


func _pick_look(i: int) -> void:
	var item := _item()
	if _looks[i] is String:
		# A name nobody changed goes with the look.
		if item["name"] == GameItems.LOOKS[item["look"]] and item["sprite"] == "":
			item["name"] = GameItems.LOOKS[_looks[i]]
		item["look"] = _looks[i]
		item["sprite"] = ""
	else:
		item["sprite"] = _looks[i]["sprite_id"]
		store_sprite.call(_looks[i])
	items_changed.emit()


func _show_settings() -> void:
	_settings.visible = _selected != ""
	if _selected == "":
		return
	var item := _item()
	if not _name.has_focus():
		_name.text = item["name"]
	_looks = GameItems.LOOKS.keys() + sprites_provider.call()
	_look.clear()
	for look in _looks:
		if look is String:
			_look.add_icon_item(ItemArt.texture(look), GameItems.LOOKS[look])
		else:
			_look.add_icon_item(SpriteSet.icon(SpriteFormat.images(look)[0]), look["title"])
	_look.select(_looks.find_custom(func(l): return l == item["look"] if item["sprite"] == "" and l is String else l is Dictionary and l["sprite_id"] == item["sprite"]))
	_uses = GameItems.USES + GameItems.effects(_definition)
	_use.clear()
	for use in _uses:
		_use.add_item(GameItems.use_label(_definition, use))
	_use.select(_uses.find(item["use"]))
	_use_hint.text = _explain(item["use"])
	_max.set_value_no_signal(item["max"])
	_start.set_value_no_signal(item["start"])


func _explain(use: String) -> String:
	if use == "":
		return "For exits that need it, and for rules (\"Player has own item\")."
	if use == "rules":
		return "Players use it in the inventory, and \"Own item used\" says what happens." if GameItems.has_inventory(_definition) else "Turn on the inventory, so players can use it."
	return "Players keep it in the inventory and choose when to use it." if GameItems.has_inventory(_definition) else "Works as soon as it is picked up. With the inventory, players choose when."
