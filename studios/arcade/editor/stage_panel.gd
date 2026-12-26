class_name StagePanel
extends ArenaWavesPanel
## The stage of a beat 'em up as a list: its segments with look and length,
## and in each the waves to beat there. Waves that only rules send are at the end.
## Also shows what the selected crate or barrel holds.

## The player wants to see this segment on the map.
signal segment_opened(index: int)
## Segments were added, removed or moved.
signal segments_changed
## The selected decoration changed its place in the list.
signal decor_moved(index: int)
## A segment gets a stage from PixelStudio as its look, or with {} a built-in one.
signal stage_picked(segment: Dictionary, stage: Dictionary)

const ON_CUE := "Only with \"Send wave\""

## Stages from PixelStudio that a segment can show.
var stages: Array = []
## Draws the game's own items.
var art := GameArt.new()

## Ids of the segments that are unfolded.
var _open_segments := {}
var _prop := -1
var _prop_box := HBoxContainer.new()
var _decor := -1
var _decor_box := VBoxContainer.new()


func _init() -> void:
	super._init()
	_label_of = BrawlerBlocks.value_label
	_add.text = "+ Add segment"
	_add.tooltip_text = "Add a segment at the end of the stage"
	add_child(_prop_box)
	move_child(_prop_box, 0)
	add_child(_decor_box)
	move_child(_decor_box, 1)


func show_waves(definition: Dictionary, types: Dictionary) -> void:
	if _editing:
		return
	_definition = definition
	_waves = definition["waves"]
	_types = types
	_add.disabled = definition["segments"].size() >= BrawlerFormat.MAX_SEGMENTS
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	for i in definition["segments"].size():
		_rows.add_child(_segment_row(i))
		var segment: Dictionary = definition["segments"][i]
		if _open_segments.has(segment["id"]):
			_rows.add_child(_segment_box(i))
	if _waves.any(func(w): return w["on_cue"]):
		var l := Label.new()
		l.text = "Sent by rules"
		l.add_theme_color_override("font_color", StudioTheme.MUTED)
		_rows.add_child(l)
		_add_wave_rows(_rows, "")
	show_prop(_prop)
	show_decor(_decor)


## Unfolds one segment, for example the one clicked on the map.
func open_segment(index: int) -> void:
	_open_segments = {_definition["segments"][index]["id"]: true}
	_reshaped_view()


## [param index] of the selected crate or barrel, or -1.
func show_prop(index: int) -> void:
	_prop = index if index < _definition.get("props", []).size() else -1
	for c in _prop_box.get_children():
		_prop_box.remove_child(c)
		c.queue_free()
	if _prop < 0:
		var l := Label.new()
		l.text = "Click a crate or barrel to put an item in it."
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.add_theme_color_override("font_color", StudioTheme.MUTED)
		l.add_theme_font_size_override("font_size", 12)
		_prop_box.add_child(l)
		return
	var prop: Dictionary = _definition["props"][_prop]
	_label(_prop_box, "%s holds" % BrawlerBlocks.PROPS[prop["type"]]["label"])
	var pick := OptionButton.new()
	pick.focus_mode = Control.FOCUS_NONE
	pick.fit_to_longest_item = false
	pick.clip_text = true
	pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pick.add_item("Nothing")
	for item in BrawlerBlocks.ITEMS:
		pick.add_icon_item(ItemArt.texture(item), BrawlerBlocks.value_label(item))
	var ids: Array = [""] + BrawlerBlocks.ITEMS
	for item in GameItems.of(_definition):
		ids.append(item["id"])
		pick.add_icon_item(art.item_icon(item["id"]) if art.item_types.has(item["id"]) else null, item["name"])
	pick.select(ids.find(prop["holds"]))
	pick.item_selected.connect(func(i):
		prop["holds"] = ids[i]
		_edited())
	_prop_box.add_child(pick)


## [param index] of the selected decoration, or -1.
func show_decor(index: int) -> void:
	var pieces: Array = _definition.get("decor", [])
	_decor = index if index < pieces.size() else -1
	for c in _decor_box.get_children():
		_decor_box.remove_child(c)
		c.queue_free()
	_prop_box.visible = _decor < 0
	if _decor < 0:
		return
	var piece: Dictionary = pieces[_decor]
	_label(_decor_box, "This decoration is")
	var pick := OptionButton.new()
	pick.focus_mode = Control.FOCUS_NONE
	pick.fit_to_longest_item = false
	pick.clip_text = true
	pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pick.tooltip_text = "Behind: on the wall or the floor, everyone passes in front of it.\nOn the street: fighters pass behind and in front of it, by where they stand. They do not bump into it.\nIn front: it covers the fighters, and fades where someone is behind it."
	for place in BrawlerFormat.DECOR_PLACES:
		pick.add_item(BrawlerFormat.DECOR_PLACES[place])
	pick.select(BrawlerFormat.DECOR_PLACES.keys().find(piece["place"]))
	pick.item_selected.connect(func(i):
		piece["place"] = BrawlerFormat.DECOR_PLACES.keys()[i]
		if piece["place"] == "between":  # it stands on the floor
			piece["y"] = maxi(piece["y"], BrawlerFormat.FLOOR_TOP)
		_edited())
	_decor_box.add_child(pick)
	var more := HBoxContainer.new()
	_decor_box.add_child(more)
	var flip := CheckBox.new()
	flip.text = "Mirrored"
	flip.focus_mode = Control.FOCUS_NONE
	flip.button_pressed = piece["flip"]
	flip.toggled.connect(func(on):
		piece["flip"] = on
		_edited())
	more.add_child(flip)
	more.add_child(_button("To the top", "Draw it over the other decorations", func():
		pieces.erase(piece)
		pieces.append(piece)
		decor_moved.emit.call_deferred(pieces.size() - 1)
		_edited()))


# --- Segments --------------------------------------------------------------------

## The button of the list adds a segment here; each segment has one for waves.
func add_wave() -> void:
	var segments: Array = _definition["segments"]
	var n := _free_number(segments, "segment-%d")
	var looks := BrawlerBlocks.LOOKS.keys()
	var look: String = looks[(looks.find(segments.back()["look"]) + 1) % looks.size()]
	segments.append(BrawlerBlocks.default_segment("segment-%d" % n, "Segment %d" % n, look))
	_open_segments = {"segment-%d" % n: true}
	add_wave_to("segment-%d" % n)
	segments_changed.emit()
	segment_opened.emit(segments.size() - 1)


func add_wave_to(segment_id: String) -> void:
	var n := _free_number(_waves, "wave-%d")
	_append(BrawlerBlocks.default_wave("wave-%d" % n, "Wave %d" % n, segment_id))


func remove_segment(index: int) -> void:
	BrawlerFormat.remove_segment(_definition, index)
	segments_changed.emit()


func move_segment(index: int, by: int) -> void:
	BrawlerFormat.swap_segments(_definition, mini(index, index + by))
	segments_changed.emit()


func _segment_row(index: int) -> Control:
	var segments: Array = _definition["segments"]
	var segment: Dictionary = segments[index]
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	var swatch := ColorRect.new()
	swatch.color = StageCanvas.segment_color(index)
	swatch.custom_minimum_size = Vector2(6, 0)
	row.add_child(swatch)
	var name_edit := LineEdit.new()
	name_edit.text = segment["name"]
	name_edit.max_length = 24
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.tooltip_text = "%d. %s" % [index + 1, segment["name"]]
	name_edit.text_changed.connect(func(t):
		segment["name"] = t if not t.strip_edges().is_empty() else "Segment"
		_edited())
	name_edit.focus_exited.connect(wave_renamed.emit)
	row.add_child(name_edit)
	var is_open: bool = _open_segments.has(segment["id"])
	row.add_child(_button("-" if is_open else "...", "Show or hide this segment's look, length and waves", func():
		if is_open:
			_open_segments.erase(segment["id"])
		else:
			_open_segments[segment["id"]] = true
			segment_opened.emit(index)
		_reshaped_view.call_deferred()))
	var up := _button("^", "Earlier", func(): move_segment.call_deferred(index, -1))
	up.disabled = index == 0
	row.add_child(up)
	var down := _button("v", "Later", func(): move_segment.call_deferred(index, 1))
	down.disabled = index == segments.size() - 1
	row.add_child(down)
	var gone := _button("x", "Delete this segment with its waves, crates and barrels", func(): remove_segment.call_deferred(index))
	gone.disabled = segments.size() == 1
	row.add_child(gone)
	return row


func _segment_box(index: int) -> Control:
	var segment: Dictionary = _definition["segments"][index]
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	var box := VBoxContainer.new()
	margin.add_child(box)
	var grid := GridContainer.new()
	grid.columns = 2
	box.add_child(grid)
	_label(grid, "Look")
	var looks := BrawlerBlocks.LOOKS.keys()
	var pick := OptionButton.new()
	pick.focus_mode = Control.FOCUS_NONE
	pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for look in looks:
		pick.add_item(BrawlerBlocks.LOOKS[look])
	pick.fit_to_longest_item = false
	pick.clip_text = true
	pick.select(looks.find(segment["look"]))
	pick.add_separator("My stages")
	if stages.is_empty():
		pick.add_item("Draw one in PixelStudio")
		pick.set_item_disabled(pick.item_count - 1, true)
	for s in stages:
		pick.add_item(s["title"])
		if s["sprite_id"] == segment.get("picture", ""):
			pick.select(pick.item_count - 1)
	pick.tooltip_text = "Segments with the same look in a row join into one longer street. Into another look, the player walks off the screen and comes in from the left.\nFor a look of your own, draw a stage in PixelStudio."
	pick.item_selected.connect(func(i):
		if i < looks.size():
			segment["look"] = looks[i]
			stage_picked.emit.call_deferred(segment, {})
		else:
			stage_picked.emit.call_deferred(segment, stages[i - looks.size() - 1]))
	grid.add_child(pick)
	_label(grid, "Length")
	grid.add_child(_spin(BrawlerFormat.SCREEN.x, BrawlerFormat.MAX_LENGTH, 20, segment["length"], "In pixels. One screen is 320. You can also drag the yellow line on the map.", func(v):
		BrawlerFormat.set_segment_length(_definition, index, int(v))
		_edited()))
	_add_wave_rows(box, segment["id"])
	box.add_child(_button("+ Add wave", "Add a wave at the end of this segment", func(): add_wave_to.call_deferred(segment["id"])))
	return margin


# --- Waves -------------------------------------------------------------------------

## The waves of a segment in their order, or with "" those that rules send.
func _add_wave_rows(box: Control, segment_id: String) -> void:
	for i in _waves.size():
		if _place_of(_waves[i]) != segment_id:
			continue
		box.add_child(_wave_row(i))
		if _open.has(_waves[i]["id"]):
			box.add_child(_wave_settings(_waves[i]))


## The segment a wave comes in, or "" if a rule sends it.
static func _place_of(wave: Dictionary) -> String:
	return "" if wave["on_cue"] else wave["segment"]


## The next wave in the same place in one direction, or -1.
func _neighbor(index: int, by: int) -> int:
	var i := index + by
	while i >= 0 and i < _waves.size():
		if _place_of(_waves[i]) == _place_of(_waves[index]):
			return i
		i += by
	return -1


func _can_move(index: int, by: int) -> bool:
	return _neighbor(index, by) >= 0


func move_wave(index: int, by: int) -> void:
	var other := _neighbor(index, by)
	if other < 0:
		return
	var wave: Dictionary = _waves[index]
	_waves[index] = _waves[other]
	_waves[other] = wave
	waves_changed.emit()


func _wave_settings(wave: Dictionary) -> Control:
	var box := VBoxContainer.new()
	_group_rows(box, wave)
	var grid := GridContainer.new()
	grid.columns = 2
	box.add_child(grid)
	_label(grid, "Comes in")
	var places := OptionButton.new()
	places.tooltip_text = "The segment whose fight this wave belongs to, or only when a rule uses \"Send wave\" on it"
	places.focus_mode = Control.FOCUS_NONE
	places.fit_to_longest_item = false
	places.clip_text = true
	places.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var ids: Array = _definition["segments"].map(func(s): return s["id"])
	for s in _definition["segments"]:
		places.add_item(s["name"])
	places.add_item(ON_CUE)
	places.select(ids.size() if wave["on_cue"] else ids.find(wave["segment"]))
	places.item_selected.connect(func(i):
		wave["on_cue"] = i == ids.size()
		wave["segment"] = "" if wave["on_cue"] else ids[i]
		if not wave["on_cue"]:
			_open_segments[ids[i]] = true
		_reshaped())
	grid.add_child(places)
	_pick_row(grid, wave, "Walk in", "spawn", BrawlerBlocks.SPAWN_PLACES, "Which side of the screen the enemies come from")
	_pick_row(grid, wave, "Fight", "path", BrawlerBlocks.PATHS, "How this wave's enemies fight")
	_spin_row(grid, wave, "Speed %", "speed", 25, 300, 5, "Walking speed compared with the enemy type's normal speed")
	_spin_row(grid, wave, "Damage %", "strength", 10, 500, 5, "How hard this wave's enemies hit, compared with normal")
	_spin_row(grid, wave, "Gap (s)", "gap", 0, 10, 0.1, "Seconds between enemies walking in (0 = all at once)")
	if not wave["on_cue"]:
		_spin_row(grid, wave, "Break before (s)", "delay", 0, 60, 1, "Seconds before this wave comes")
		_spin_row(grid, wave, "When left", "next_left", 0, 50, 1, "The next wave comes once only this many enemies are left (0 = when all are beaten)")
	return box
