class_name ArenaWavesPanel
extends VBoxContainer
## The waves of a Wave Survival game: a list in the order they come, each with
## its enemies ("6 x Grunt") and settings for where they appear, how they move
## and when the wave begins. Edits the definition's waves in place.

## A value changed.
signal changed
## Waves were added, removed or moved, so rules that name them follow.
signal waves_changed
## A wave has a new name (already reported as a change).
signal wave_renamed

var _definition: Dictionary = {}
var _waves: Array = []
var _types: Dictionary = {}
var _rows := VBoxContainer.new()
var _add := Button.new()
## Ids of the waves that are unfolded.
var _open := {}
## The open controls hold the newest values, so there is nothing to rebuild.
var _editing := false
## Turns a setting's value into its name.
var _label_of: Callable = ShooterBlocks.value_label


func _init() -> void:
	add_child(_rows)
	_add.text = "+ Add wave"
	_add.tooltip_text = "Add a wave at the end"
	_add.focus_mode = Control.FOCUS_NONE
	_add.pressed.connect(add_wave)
	add_child(_add)


static func count_enemies(waves: Array) -> int:
	var total := 0
	for w in waves:
		for g in w["groups"]:
			total += int(g["count"])
	return total


## False if a file's waves are too broken for this panel to show.
static func can_show(definition: Dictionary) -> bool:
	return typeof(definition.get("arena")) == TYPE_DICTIONARY \
		and typeof(definition["arena"].get("endless")) == TYPE_BOOL and _is_number(definition["arena"].get("growth")) \
		and typeof(definition.get("player")) == TYPE_DICTIONARY and definition["player"].get("aim") in ShooterBlocks.AIM_MODES \
		and typeof(definition.get("waves")) == TYPE_ARRAY and definition["waves"].all(func(w):
			return typeof(w) == TYPE_DICTIONARY and typeof(w.get("id")) == TYPE_STRING and typeof(w.get("name")) == TYPE_STRING \
				and typeof(w.get("groups")) == TYPE_ARRAY and w["groups"].all(func(g):
					return typeof(g) == TYPE_DICTIONARY and typeof(g.get("type")) == TYPE_STRING and _is_number(g.get("count"))))


static func _is_number(value) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT]


## [param types]: the game's enemy types (ShooterBlocks.enemy_catalog).
func show_waves(definition: Dictionary, types: Dictionary) -> void:
	if _editing:
		return
	_definition = definition
	_waves = definition["waves"]
	_types = types
	_add.disabled = _waves.size() >= ArcadeFormat.MAX_WAVES
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	for i in _waves.size():
		_rows.add_child(_wave_row(i))
		if _open.has(_waves[i]["id"]):
			_rows.add_child(_wave_settings(_waves[i]))


func add_wave() -> void:
	var n := _free_number(_waves, "wave-%d")
	_append(ShooterBlocks.default_arena_wave("wave-%d" % n, "Wave %d" % n))


static func _free_number(items: Array, pattern: String) -> int:
	var n := items.size() + 1
	while items.any(func(item): return item["id"] == pattern % n):
		n += 1
	return n


func _append(wave: Dictionary) -> void:
	_waves.append(wave)
	_open = {wave["id"]: true}
	waves_changed.emit()


func remove_wave(index: int) -> void:
	_waves.remove_at(index)
	waves_changed.emit()


## Moves a wave [param by] places up (-1) or down (1).
func move_wave(index: int, by: int) -> void:
	var wave: Dictionary = _waves.pop_at(index)
	_waves.insert(index + by, wave)
	waves_changed.emit()


func _edited() -> void:
	_editing = true
	changed.emit()
	_editing = false


## After a change to the shape of the list. Deferred, because the control that
## was pressed goes away with it.
func _reshaped() -> void:
	(func(): changed.emit()).call_deferred()


func _wave_row(index: int) -> Control:
	var wave: Dictionary = _waves[index]
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	var swatch := ColorRect.new()
	swatch.color = LevelCanvas.WAVE_COLORS[index % LevelCanvas.WAVE_COLORS.size()]
	swatch.custom_minimum_size = Vector2(6, 0)
	row.add_child(swatch)
	var name_edit := LineEdit.new()
	name_edit.text = wave["name"]
	name_edit.max_length = 24
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.tooltip_text = "%d. %s: %d enemies" % [index + 1, wave["name"], count_enemies([wave])]
	name_edit.text_changed.connect(func(t):
		wave["name"] = t if not t.strip_edges().is_empty() else "Wave"
		_edited())
	name_edit.focus_exited.connect(wave_renamed.emit)
	row.add_child(name_edit)
	var is_open: bool = _open.has(wave["id"])
	row.add_child(_button("-" if is_open else "...", "Show or hide this wave's enemies and settings", func():
		if is_open:
			_open.erase(wave["id"])
		else:
			_open[wave["id"]] = true
		_reshaped_view.call_deferred()))
	var up := _button("^", "Earlier", func(): move_wave.call_deferred(index, -1))
	up.disabled = not _can_move(index, -1)
	row.add_child(up)
	var down := _button("v", "Later", func(): move_wave.call_deferred(index, 1))
	down.disabled = not _can_move(index, 1)
	row.add_child(down)
	row.add_child(_button("x", "Delete this wave", func(): remove_wave.call_deferred(index)))
	return row


func _can_move(index: int, by: int) -> bool:
	return index + by >= 0 and index + by < _waves.size()


## Folding a wave is not an edit, so the design stays unchanged.
func _reshaped_view() -> void:
	show_waves(_definition, _types)


func _wave_settings(wave: Dictionary) -> Control:
	var box := VBoxContainer.new()
	_group_rows(box, wave)
	var grid := GridContainer.new()
	grid.columns = 2
	box.add_child(grid)
	_pick_row(grid, wave, "Appear", "spawn", ShooterBlocks.SPAWN_PLACES, "Where the enemies appear. A closing ring shows each place just before.")
	_pick_row(grid, wave, "Movement", "path", ShooterBlocks.ARENA_PATHS, "How this wave's enemies move")
	_pick_row(grid, wave, "Shots", "fire", ShooterBlocks.ARENA_FIRE_PATTERNS, "How this wave's enemies shoot")
	_pick_row(grid, wave, "Blocks", "terrain", ShooterBlocks.TERRAIN_MODES, "Whether this wave's enemies go around blocks or fly over them. Bosses always fly over.")
	_spin_row(grid, wave, "Speed %", "speed", 25, 300, 5, "Movement speed compared with the enemy type's normal speed")
	_spin_row(grid, wave, "Shot speed %", "shot_speed", 50, 250, 5, "How fast this wave's shots fly, compared with normal")
	_spin_row(grid, wave, "Gap (s)", "gap", 0, 10, 0.1, "Seconds between enemies (0 = all at once)")
	_spin_row(grid, wave, "Break before (s)", "delay", 0, 60, 1, "Seconds between the end of the last wave and this one")
	_spin_row(grid, wave, "Next after (s)", "next_after", 0, 300, 5, "The next wave comes after this many seconds even if enemies are left (0 = only when all are gone)")
	var cue := CheckBox.new()
	cue.text = "Wait for \"Send wave\""
	cue.tooltip_text = "This wave only comes when a rule uses the \"Send wave\" block on it"
	cue.button_pressed = wave.get("on_cue", false)
	cue.toggled.connect(func(on):
		wave["on_cue"] = on
		_edited())
	box.add_child(cue)
	return box


## Which enemies the wave has: "6 x Grunt".
func _group_rows(box: Control, wave: Dictionary) -> void:
	var groups: Array = wave["groups"]
	var ids := _types.keys()
	for i in groups.size():
		var group: Dictionary = groups[i]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 2)
		var count := _spin(1, ArcadeFormat.MAX_GROUP_COUNT, 1, float(group["count"]), "How many", func(v):
			group["count"] = int(v)
			_edited())
		row.add_child(count)
		var pick := OptionButton.new()
		pick.focus_mode = Control.FOCUS_NONE
		pick.fit_to_longest_item = false
		pick.clip_text = true
		pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for id in ids:
			pick.add_item(_types[id]["label"])
		pick.select(ids.find(group["type"]))
		pick.item_selected.connect(func(k):
			group["type"] = ids[k]
			_edited())
		row.add_child(pick)
		var gone := _button("x", "Take these enemies out of the wave" if groups.size() > 1 else "A wave needs enemies. Delete the wave itself with the x next to its name.", func():
			groups.remove_at(i)
			_reshaped())
		gone.disabled = groups.size() == 1
		row.add_child(gone)
		box.add_child(row)
	var more := _button("+ Enemies", "Add another kind of enemy. They come in after the ones above.", func():
		groups.append({"type": ids[mini(groups.size(), ids.size() - 1)], "count": 3})
		_reshaped())
	more.disabled = groups.size() >= ArcadeFormat.MAX_GROUPS
	box.add_child(more)


func _pick_row(grid: Control, wave: Dictionary, label: String, key: String, values: Array, tip: String) -> void:
	_label(grid, label)
	var pick := OptionButton.new()
	pick.tooltip_text = tip
	pick.focus_mode = Control.FOCUS_NONE
	pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for v in values:
		pick.add_item(_label_of.call(v))
	pick.select(maxi(0, values.find(wave.get(key))))
	pick.item_selected.connect(func(i):
		wave[key] = values[i]
		_edited())
	grid.add_child(pick)


func _spin_row(grid: Control, wave: Dictionary, label: String, key: String, lo: float, hi: float, step: float, tip: String) -> void:
	_label(grid, label)
	grid.add_child(_spin(lo, hi, step, float(wave.get(key, lo)), tip, func(v):
		wave[key] = int(v) if step >= 1.0 else v
		_edited()))


func _label(grid: Control, text: String) -> void:
	var l := Label.new()
	l.text = text
	grid.add_child(l)


func _spin(lo: float, hi: float, step: float, value: float, tip: String, apply: Callable) -> SpinBox:
	var spin := SpinBox.new()
	spin.min_value = lo
	spin.max_value = hi
	spin.step = step
	spin.value = value
	spin.tooltip_text = tip
	spin.value_changed.connect(apply)
	return spin


func _button(text: String, tip: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_press)
	return b
