class_name NpcPanel
extends VBoxContainer
## The game's NPCs: a list to pick one for placing on the map, and the settings of
## the picked one: how it moves, what it says, what it wants and gives, and whether
## it can be hurt. Edits the definition in place. See [GameNpcs].

## A value changed.
signal changed
## There are other NPCs than before, or one has a new name or look.
signal npcs_changed
## There is a new story text, or one has another speaker.
signal texts_changed
## The game has a new rule.
signal rule_added
## The player picked an NPC to place on the map.
signal picked(id: String)
## An NPC is gone. The map must not go on placing it.
signal removed(id: String)
## The player wants to write this story text.
signal edit_requested(story: String)

## What the pickers for a text offer besides the texts of the game.
const NEW_TEXT := "+"

## Shared with the tools, so one is active at a time.
var tool_group: ButtonGroup
## Returns the sprites an NPC can look like (SpriteFormat documents).
var sprites_provider := func(): return []
## Copies a sprite into the game.
var store_sprite := func(_sprite): pass

var _definition: Dictionary = {}
var _art: GameArt
var _hint := Label.new()
var _rows := VBoxContainer.new()
var _add := Button.new()
var _settings := VBoxContainer.new()
var _name := LineEdit.new()
var _look := OptionButton.new()
var _move := OptionButton.new()
var _talk := OptionButton.new()
var _wants := OptionButton.new()
var _count := SpinBox.new()
var _thanks := OptionButton.new()
var _reward := OptionButton.new()
var _health := SpinBox.new()
var _hunted := CheckBox.new()
var _add_rule := Button.new()
var _health_hint := Label.new()
## The buttons that open the text said, by the key of the setting.
var _edits := {}
## The lines of settings that only show with a wish: controls.
var _wish_rows: Array[Control] = []
## What the pickers offer, by the key of the setting.
var _offers := {}
var _selected := ""
var _buttons := {}


func _init() -> void:
	var title := Label.new()
	title.text = "NPCs"
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", StudioTheme.CYAN)
	add_child(title)
	for l: Label in [_hint, _health_hint]:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD
		l.add_theme_color_override("font_color", StudioTheme.MUTED)
		l.add_theme_font_size_override("font_size", 12)
	add_child(_hint)
	add_child(_rows)
	_add.text = "+ Add NPC"
	_add.tooltip_text = "Someone who gives a clue, asks for something, or needs protection"
	_add.focus_mode = Control.FOCUS_NONE
	_add.pressed.connect(add_npc)
	add_child(_add)
	add_child(_settings)
	_name.max_length = GameNpcs.MAX_NAME
	_name.tooltip_text = "Rules call the NPC by this name"
	_name.text_changed.connect(_rename)
	_settings.add_child(_name)
	_row("Looks like", _look, "A built-in picture, or a sprite you saved in PixelStudio")
	_look.add_theme_constant_override("icon_max_width", 20)
	_look.item_selected.connect(_pick_look)
	_row("Moves", _move, "\"Follows\" begins when they meet the player, and goes on in the next level")
	for id in GameNpcs.MOVES:
		_move.add_item(GameNpcs.MOVES[id])
	_move.item_selected.connect(func(i):
		_npc()["move"] = GameNpcs.MOVES.keys()[i]
		changed.emit())
	_text_row("Says", _talk, "talk", "The story text that shows when the player meets them: a clue, or what they want")
	_row("Wants", _wants, "One of the game's items. The player brings it here, and it is taken from them.")
	_pick_row(_wants, "wants")
	_count.min_value = 1
	_count.max_value = GameItems.MAX_COUNT
	_wish_rows.append(_row("How many", _count, "How many of it they want"))
	_count.value_changed.connect(func(v):
		_npc()["count"] = int(v)
		changed.emit())
	_wish_rows.append(_text_row("Thanks", _thanks, "thanks", "The story text that shows when they get it"))
	_row("Gives", _reward, "What the player gets for it, or at the first meeting if they want nothing. The rule event \"NPC gets what it wants\" can do more, such as open an exit.")
	_pick_row(_reward, "reward")
	_health.max_value = GameNpcs.MAX_HEALTH
	_row("Health", _health, "0: nothing can hurt them")
	_health.value_changed.connect(func(v):
		_npc()["health"] = int(v)
		if v == 0:
			_npc()["hunted"] = false
		_show_settings()
		changed.emit())
	_settings.add_child(_health_hint)
	_hunted.text = "Enemies go after them"
	_hunted.tooltip_text = "About half of the enemies attack this NPC instead of the player"
	_hunted.focus_mode = Control.FOCUS_NONE
	_hunted.toggled.connect(func(on):
		_npc()["hunted"] = on
		changed.emit())
	_settings.add_child(_hunted)
	_add_rule.text = "+ Rule: lost without them"
	_add_rule.tooltip_text = "Adds the rule \"NPC is lost: Lose the game\" for this NPC"
	_add_rule.focus_mode = Control.FOCUS_NONE
	_add_rule.pressed.connect(func():
		_definition["rules"].append(GameNpcs.loss_rule(_selected))
		_show_settings()
		rule_added.emit())
	_settings.add_child(_add_rule)


func _row(text: String, control: Control, tip: String) -> HBoxContainer:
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
	return row


## A picker for a setting that names something of the game, see [member _offers].
func _pick_row(pick: OptionButton, key: String) -> void:
	pick.item_selected.connect(func(i):
		_npc()[key] = _offers[key][i]
		_show_settings()
		changed.emit())


## A picker for a story text, with a button to write it.
func _text_row(text: String, pick: OptionButton, key: String, tip: String) -> HBoxContainer:
	var row := _row(text, pick, tip)
	pick.custom_minimum_size.x = 84
	pick.item_selected.connect(func(i): say(key, _offers[key][i]))
	var edit := Button.new()
	edit.text = "Edit"
	edit.tooltip_text = "Write this text"
	edit.focus_mode = Control.FOCUS_NONE
	edit.pressed.connect(func(): edit_requested.emit(_npc()[key]))
	row.add_child(edit)
	_edits[key] = edit
	return row


func _npc() -> Dictionary:
	return GameNpcs.catalog(_definition)[_selected]


## Shows the NPCs of the open game. [param art] draws their pictures.
func show_npcs(definition: Dictionary, art: GameArt) -> void:
	_definition = definition
	_art = art
	var npcs := GameNpcs.of(definition)
	if not GameNpcs.names(definition).has(_selected):
		_selected = ""
	_hint.text = "None yet. Add someone with a clue, a quest, or in need of help." if npcs.is_empty() else "Pick one, then click on the map to place them."
	_add.disabled = npcs.size() >= GameNpcs.MAX_NPCS
	var active: String = tool_group.get_pressed_button().get_meta("npc", "") if tool_group and tool_group.get_pressed_button() else ""
	_buttons.clear()
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	for npc in npcs:
		var id: String = npc["id"]
		var row := HBoxContainer.new()
		var pick := Button.new()
		pick.text = npc["name"]
		pick.icon = art.npc_icon(id)
		pick.alignment = HORIZONTAL_ALIGNMENT_LEFT
		pick.clip_text = true
		pick.toggle_mode = true
		pick.button_group = tool_group
		pick.focus_mode = Control.FOCUS_NONE
		pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pick.tooltip_text = "Place this NPC on the map, and show its settings"
		pick.set_meta("npc", id)
		pick.set_pressed_no_signal(id == active)
		pick.pressed.connect(select.bind(id))
		row.add_child(pick)
		var gone := Button.new()
		gone.text = "x"
		gone.tooltip_text = "Take this NPC out of the game"
		gone.focus_mode = Control.FOCUS_NONE
		gone.pressed.connect(remove_npc.bind(id))
		row.add_child(gone)
		_rows.add_child(row)
		_buttons[id] = pick
	_show_settings()


func select(id: String) -> void:
	_selected = id
	_buttons[id].button_pressed = true
	_show_settings()
	picked.emit(id)


func add_npc() -> void:
	var id := GameNpcs.add(_definition)
	if id != "":
		npcs_changed.emit()
		select(id)


func remove_npc(id: String) -> void:
	GameNpcs.remove(_definition, id)
	removed.emit(id)
	npcs_changed.emit()


## Lets the selected NPC say a text of the game, nothing (""), or a new one
## (NEW_TEXT) that opens for writing. [param key]: "talk" or "thanks".
func say(key: String, story: String) -> void:
	var npc := _npc()
	if story == NEW_TEXT:
		story = GameStory.add(_definition)
		if story == "":
			_show_settings()
			return
		var text := GameStory.find(_definition, story)
		text["name"] = ("%s: thanks" if key == "thanks" else "%s") % npc["name"]
		text["lines"][0].merge({"who": npc["id"], "name": npc["name"], "text": "Thank you!" if key == "thanks" else "Hello!"}, true)
		npc[key] = story
		texts_changed.emit()
		edit_requested.emit(story)
		return
	npc[key] = story
	_show_settings()
	changed.emit()


## The name players see over what the NPC says goes along, if nobody changed it.
func _rename(text: String) -> void:
	var npc := _npc()
	var name := text if not text.strip_edges().is_empty() else "NPC"
	for story in GameStory.of(_definition):
		for line in story["lines"]:
			if line["who"] == npc["id"] and line["name"] == npc["name"]:
				line["name"] = name
	npc["name"] = name
	_buttons[_selected].text = name
	npcs_changed.emit()


func _pick_look(i: int) -> void:
	var npc := _npc()
	var look = _offers["look"][i]
	var labels := GameNpcs.looks(_definition)
	if look is String:
		var was: String = labels[npc["look"]]
		npc["look"] = look
		npc["sprite"] = ""
		npc["radius"] = GameNpcs.RADIUS.get(look, 7)
		# A name nobody changed goes with the look.
		if npc["name"] == was:
			_name.text = labels[look]
			_rename(labels[look])
			return
	else:
		npc["sprite"] = look["sprite_id"]
		npc["radius"] = SpritePanel.body_of(look, ScrollFrame.is_walking(_definition))["radius"]
		store_sprite.call(look)
	npcs_changed.emit()


func _show_settings() -> void:
	_settings.visible = _selected != ""
	if _selected == "":
		return
	var npc := _npc()
	if not _name.has_focus():
		_name.text = npc["name"]
	var labels := GameNpcs.looks(_definition)
	_offers["look"] = labels.keys() + sprites_provider.call()
	_look.clear()
	for look in _offers["look"]:
		if look is String:
			_look.add_icon_item(_art.npc_look_icon(look), labels[look])
		else:
			_look.add_icon_item(SpriteSet.icon(SpriteFormat.images(look)[0]), look["title"])
	_look.select(_offers["look"].find_custom(func(l): return l == npc["look"] if npc["sprite"] == "" and l is String else l is Dictionary and l["sprite_id"] == npc["sprite"]))
	_move.select(GameNpcs.MOVES.keys().find(npc["move"]))
	var texts := {"": "Nothing"}.merged(GameStory.names(_definition)).merged({NEW_TEXT: "+ New text"})
	_offer("talk", _talk, texts)
	_offer("thanks", _thanks, texts)
	for key in _edits:
		_edits[key].disabled = npc[key] == ""
	var items := {"": "Nothing"}.merged(GameItems.names(_definition))
	_offer("wants", _wants, items)
	var gifts := items.duplicate()
	for effect in GameItems.effects(_definition):
		gifts[effect] = GameItems.use_label(_definition, effect)
	_offer("reward", _reward, gifts)
	for row in _wish_rows:
		row.visible = npc["wants"] != ""
	_count.set_value_no_signal(npc["count"])
	_health.set_value_no_signal(npc["health"])
	_hunted.visible = npc["health"] > 0
	_hunted.set_pressed_no_signal(npc["hunted"])
	_add_rule.visible = npc["health"] > 0 and not GameNpcs.has_loss_rule(_definition, npc["id"])
	if npc["health"] == 0:
		_health_hint.text = "Nothing can hurt them. Give them health if players have to protect them."
	elif ScrollFrame.is_walking(_definition):
		_health_hint.text = "The player's health works the same way (%d)." % int(_definition["player"]["health"])
	else:
		_health_hint.text = "They can take %d %s." % [npc["health"], "hit" if npc["health"] == 1 else "hits"]


## Fills a picker with id -> label. Something that is gone shows as no choice.
func _offer(key: String, pick: OptionButton, choices: Dictionary) -> void:
	_offers[key] = choices.keys()
	pick.clear()
	for id in choices:
		pick.add_item(choices[id])
	pick.select(_offers[key].find(_npc()[key]))
