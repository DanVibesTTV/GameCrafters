class_name FighterPanel
extends VBoxContainer
## How the player of a beat 'em up fights: health, special attack, and the
## combo, a row of moves that follow each other while they hit.

signal changed

var _definition: Dictionary = {}
var _player: Dictionary = {}
var _health := SpinBox.new()
var _special := OptionButton.new()
var _grab := CheckBox.new()
var _moves := VBoxContainer.new()
## The settings for walking back: key of "walk_back" -> its box.
var _back := {}


func _init() -> void:
	_health.min_value = 10
	_health.max_value = 500
	_health.step = 5
	_health.custom_minimum_size.x = 90
	_health.value_changed.connect(func(v):
		_player["health"] = int(v)
		changed.emit())
	_add_row("Health", _health, "How much damage the player takes before losing a life")
	for s in BrawlerBlocks.SPECIALS:
		_special.add_item(BrawlerBlocks.value_label(s))
	_special.focus_mode = Control.FOCUS_NONE
	_special.item_selected.connect(func(i):
		_player["special"] = BrawlerBlocks.SPECIALS[i]
		changed.emit())
	_add_row("Special (C)", _special, "Spin attack: hits everyone around.\nShockwave: runs over the floor and knocks down.\nBoth cost %d health when they hit." % BrawlerBlocks.SPECIAL_COST)
	_grab.text = "Grabs and throws"
	_grab.focus_mode = Control.FOCUS_NONE
	_grab.tooltip_text = "Walk into an enemy to grab it. Then Space is a knee, and Space with left or right throws it.\nBrutes can only be grabbed while they stagger, bosses never."
	_grab.toggled.connect(func(on):
		_player["grab"] = on
		changed.emit())
	add_child(_grab)
	for one in [["start", "Can walk back", "On: players can walk back to the left, through a level and into the one before.\nOff: only once a rule allows it with \"Set walking back\", for example when a world is beaten."],
			["enemies", "Enemies come back, too", "Off: while players can walk back, levels they have beaten are empty, so they can look for things in peace.\nOn: the enemies of a beaten level come again."]]:
		var box := CheckBox.new()
		box.text = one[1]
		box.tooltip_text = one[2]
		box.focus_mode = Control.FOCUS_NONE
		box.toggled.connect(func(on): _set_back(one[0], on))
		add_child(box)
		_back[one[0]] = box
	var title := Label.new()
	title.text = "Combo (Space, again and again)"
	title.tooltip_text = "Each move that hits leads into the next one. After a miss the combo starts again."
	title.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(title)
	add_child(_moves)


func set_definition(definition: Dictionary) -> void:
	_definition = definition
	var player: Dictionary = definition["player"]
	_player = player
	for key in _back:
		_back[key].set_pressed_no_signal(definition.get("walk_back", {}).get(key, false))
	_health.set_value_no_signal(player["health"])
	_special.select(BrawlerBlocks.SPECIALS.find(player["special"]))
	_grab.set_pressed_no_signal(player.get("grab", true))
	_show_moves()


## A game where nobody walks back keeps no settings for it.
func _set_back(key: String, on: bool) -> void:
	var back: Dictionary = {"start": false, "enemies": false}.merged(_definition.get("walk_back", {}), true)
	back[key] = on
	if back["start"] or back["enemies"]:
		_definition["walk_back"] = back
	else:
		_definition.erase("walk_back")
	changed.emit()


func add_move() -> void:
	if _player["combo"].size() < BrawlerBlocks.MAX_COMBO:
		_player["combo"].append("kick")
		_after_change()


func remove_move(index: int) -> void:
	_player["combo"].remove_at(index)
	_after_change()


func _after_change() -> void:
	_show_moves()
	changed.emit()


func _show_moves() -> void:
	for c in _moves.get_children():
		_moves.remove_child(c)
		c.queue_free()
	var combo: Array = _player["combo"]
	var ids := BrawlerBlocks.MOVES.keys()
	for i in combo.size():
		var row := HBoxContainer.new()
		var number := Label.new()
		number.text = "%d." % (i + 1)
		row.add_child(number)
		var pick := OptionButton.new()
		pick.focus_mode = Control.FOCUS_NONE
		pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pick.fit_to_longest_item = false
		for id in ids:
			pick.add_item(BrawlerBlocks.MOVES[id]["label"])
			pick.set_item_tooltip(pick.item_count - 1, about(id))
		pick.select(ids.find(combo[i]))
		pick.tooltip_text = about(combo[i]) if BrawlerBlocks.MOVES.has(combo[i]) else ""
		pick.item_selected.connect(func(k):
			combo[i] = ids[k]
			_after_change.call_deferred())
		row.add_child(pick)
		var gone := _button("x", "Take this move out", func(): remove_move.call_deferred(i))
		gone.disabled = combo.size() == 1
		row.add_child(gone)
		_moves.add_child(row)
	var more := _button("+ Move", "Add a move to the end of the combo", func(): add_move.call_deferred())
	more.disabled = combo.size() >= BrawlerBlocks.MAX_COMBO
	_moves.add_child(more)


## What a move does, in words.
static func about(id: String) -> String:
	var move := BrawlerBlocks.move(id)
	var does: String = {"stagger": "Staggers the enemy", "down": "Knocks the enemy down", "launch": "Sends the enemy flying into others"}[move["effect"]]
	return "%d damage. %s%s." % [move["damage"], does, ", also behind you" if move.get("around", false) else ""]


func _add_row(text: String, control: Control, tip: String) -> void:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = text
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	control.tooltip_text = tip
	row.add_child(control)
	add_child(row)


static func _button(text: String, tip: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_press)
	return b
