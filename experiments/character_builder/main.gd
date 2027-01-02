extends Control
## The slider test: change a character and see it as a fighter, as a portrait,
## in the café from above and up close. Not part of any release.

const MOVES := {"Stand": "idle", "Walk": "walk", "Punch": "punch", "Kick": "kick", "Jump kick": "jump_kick", "Special": "special", "Throw": "throw", "Hurt": "hurt", "Down": "fall", "Win": "win"}

var _c := CharacterTest.new_character(CharacterTest.PRESETS["Hero"])
var _maker := SpriteMakerTest.new()
var _move := "walk"
var _drawn_face := true
var _walk_frames := 8
## Goes up with every change, so that older pictures stop being made.
var _change := 0
var _working := false
var _old := CharacterPixelStage.new()
var _new := CharacterPixelStage.new()
var _face := CharacterPixelStage.new()
var _close := CharacterPixelStage.new()
var _room := CharacterCafeRoom.new()
var _sliders := {}
var _picks := {}
var _colors := {}
var _try := Button.new()
var _game: Control
## Walks for the level, and the picture of it that already has them.
var _walks := {}
## Frames of the built-in fighter, by move. They never change.
var _built_in := {}
var _dressed: ShooterView
var _page: Control


func _ready() -> void:
	theme = StudioTheme.new()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(_maker)
	_build()
	_refresh()
	_add_guests()


func _build() -> void:
	var back := PanelContainer.new()
	add_child(back)
	back.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_page = back
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	back.add_child(margin)
	margin.add_child(row)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.x = 330
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	row.add_child(scroll)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(left)
	_build_settings(left)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	row.add_child(right)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	right.add_child(top)
	for s in [[_new, "Your character"], [_old, "Built-in fighter"], [_face, "Portrait for story texts"]]:
		s[0].caption = s[1]
		s[0].custom_minimum_size = Vector2(296, 320)
		s[0].size_flags_horizontal = SIZE_EXPAND_FILL
		top.add_child(s[0])
	var moves := HFlowContainer.new()
	right.add_child(moves)
	var group := ButtonGroup.new()
	for label in MOVES:
		var b := Button.new()
		b.text = label
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = MOVES[label] == _move
		b.pressed.connect(func():
			_move = MOVES[label]
			_refresh())
		moves.add_child(b)
	var plain := Button.new()
	plain.toggle_mode = true
	plain.text = "Plain 3D face"
	plain.tooltip_text = "Eyes, brows and mouth as 3D shapes instead of drawn pixels"
	plain.toggled.connect(func(on):
		_drawn_face = not on
		_refresh())
	moves.add_child(plain)
	var steps := OptionButton.new()
	for n in CharacterTest.WALKS:
		steps.add_item("Walk with %d frames" % n, n)
	steps.select(steps.get_item_index(_walk_frames))
	steps.item_selected.connect(func(i):
		_walk_frames = steps.get_item_id(i)
		_refresh())
	moves.add_child(steps)
	_try.text = "Play a level with this character"
	_try.theme_type_variation = "StudioPlay"
	_try.pressed.connect(_play)
	moves.add_child(_try)
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 8)
	right.add_child(bottom)
	_room.clip_contents = true
	_room.custom_minimum_size = Vector2(640, 256)
	bottom.add_child(_room)
	_close.caption = "Up close, as a café guest"
	_close.ground = Color("6b4a3a")
	_close.custom_minimum_size = Vector2(240, 256)
	_close.size_flags_horizontal = SIZE_EXPAND_FILL
	bottom.add_child(_close)


func _build_settings(into: VBoxContainer) -> void:
	var presets := HFlowContainer.new()
	into.add_child(presets)
	for name in CharacterTest.PRESETS:
		var b := Button.new()
		b.text = name
		b.pressed.connect(func(): _load_character(CharacterTest.new_character(CharacterTest.PRESETS[name])))
		presets.add_child(b)
	var random := Button.new()
	random.text = "Random"
	random.theme_type_variation = "StudioPlay"
	random.pressed.connect(func(): _load_character(CharacterTest.random_character()))
	presets.add_child(random)
	var all := CharacterLooks.data()
	for section in [
			["Age and clothes", ["age", "top_wear", "bottom_wear"]],
			["Hair and headwear", ["hair_top", "hair_fringe", "hair_back", "headwear", "beard"]],
			["Face", ["expression", "head_shape", "eye_shape", "brow_shape", "nose_shape", "glasses", "lashes", "lips"]]]:
		into.add_child(_heading(section[0]))
		var grid := GridContainer.new()
		grid.columns = 2
		into.add_child(grid)
		for slot in section[1]:
			var label: String = CharacterLooks.SHAPES[slot][0] if CharacterLooks.SHAPES.has(slot) else CharacterLooks.DRAWN.get(slot, CharacterClothes.SLOTS.get(slot, slot.capitalize()))
			var names: Dictionary = CharacterLooks.names(slot) if all.has(slot) else {"age": CharacterTest.AGES, "lashes": CharacterTest.LASHES, "lips": CharacterTest.LIPS}[slot]
			var text := _label(label)
			text.custom_minimum_size.x = 120
			grid.add_child(text)
			var pick := OptionButton.new()
			pick.size_flags_horizontal = SIZE_EXPAND_FILL
			for id in names:
				pick.add_item(names[id])
			pick.item_selected.connect(func(i):
				_c[slot] = names.keys()[i]
				if slot == "age":
					_show_clothes()
				_refresh())
			grid.add_child(pick)
			_picks[slot] = [pick, names.keys()]
	var colors := HFlowContainer.new()
	into.add_child(colors)
	for id in CharacterTest.COLORS:
		var box := VBoxContainer.new()
		var pick := ColorPickerButton.new()
		pick.custom_minimum_size = Vector2(46, 28)
		pick.edit_alpha = false
		pick.color_changed.connect(func(color: Color):
			_c[id] = color.to_html(false)
			_refresh())
		box.add_child(pick)
		var name := _label(CharacterTest.COLORS[id], 12)
		name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(name)
		colors.add_child(box)
		_colors[id] = pick
	var last := ""
	var rows: GridContainer
	for id in CharacterTest.SLIDERS:
		var about: Array = CharacterTest.SLIDERS[id]
		if about[1] != last:
			last = about[1]
			into.add_child(_heading(last))
			rows = GridContainer.new()
			rows.columns = 2
			into.add_child(rows)
		var name := _label(about[0])
		name.custom_minimum_size.x = 150
		rows.add_child(name)
		var slider := HSlider.new()
		slider.min_value = -1.0
		slider.max_value = 1.0
		slider.step = 0.05
		slider.custom_minimum_size = Vector2(150, 20)
		slider.size_flags_horizontal = SIZE_EXPAND_FILL
		slider.value_changed.connect(func(v):
			_c[id] = v
			_refresh())
		rows.add_child(slider)
		_sliders[id] = slider
	_show_values()


func _heading(text: String) -> Label:
	var out := _label(text, 15)
	out.add_theme_color_override("font_color", StudioTheme.CYAN)
	return out


func _label(text: String, font_size := 14) -> Label:
	var out := Label.new()
	out.text = text
	out.add_theme_font_size_override("font_size", font_size)
	return out


func _load_character(c: Dictionary) -> void:
	_c = c
	_show_values()
	_refresh()


## Clothes that a kid does not wear cannot be picked for one.
func _show_clothes() -> void:
	for slot in CharacterClothes.SLOTS:
		_c[slot] = CharacterClothes.worn(_c, slot)
		var pick: OptionButton = _picks[slot][0]
		for i in pick.item_count:
			pick.set_item_disabled(i, not CharacterClothes.fits(slot, _picks[slot][1][i], _c["age"]))
		pick.select(_picks[slot][1].find(_c[slot]))


func _show_values() -> void:
	_show_clothes()
	for id in _sliders:
		_sliders[id].set_value_no_signal(_c[id])
	for id in _picks:
		_picks[id][0].select(_picks[id][1].find(_c[id]))
	for id in _colors:
		_colors[id].color = Color(_c[id])


# --- Pictures ------------------------------------------------------------------------

## Makes everything again that shows the character. While a slider moves, only the
## newest settings are finished; the fighter comes first.
func _refresh() -> void:
	_change += 1
	var hidden := CharacterLooks.hidden(_c)
	for slot in ["hair_top", "hair_fringe", "hair_back", "bottom_wear"]:
		_picks[slot][0].disabled = slot in hidden
	if _working:
		return
	_working = true
	var done := -1
	while done != _change:
		done = _change
		await _draw_fighter()
		if done == _change:
			await _draw_rest()
	_working = false


func _draw_fighter() -> void:
	var c := _c.duplicate()
	if not _built_in.has(_move):
		var built_in: Array[Texture2D] = []
		# The built-in fighter always walks with its six frames.
		for f in FighterTemplate.FRAMES[_move] if _move != "walk" else range(6).map(func(i): return ["walk", i]):
			built_in.append(ImageTexture.create_from_image(FighterArt.make_image("player", f[0], f[1]).get_region(FighterTemplate.CUT)))
		_built_in[_move] = built_in
	var frames: Array[Texture2D] = []
	for f in FighterTemplate.FRAMES[_move] if _move != "walk" else CharacterTest.WALKS[_walk_frames].map(func(at): return ["walk", at]):
		frames.append(ImageTexture.create_from_image(await _maker.make(c, f[0], f[1], _drawn_face)))
	_old.frames = _built_in[_move]
	_new.frames = frames
	for s: CharacterPixelStage in [_old, _new]:
		s.fps = s.frames.size() * 2.0 if _move == "walk" else 3.0  # as fast as in the level
	_face.frames = [ImageTexture.create_from_image(await _maker.portrait(c, _drawn_face))]


func _draw_rest() -> void:
	var at := _change
	var c := _c.duplicate()
	_close.frames = [ImageTexture.create_from_image(await _maker.close_up(c, Vector2i(118, 128), 72.0, 50.0))]
	for way in CharacterCafeRoom.YAWS:
		var frames := []
		for i in CharacterTest.WALKS[_walk_frames]:
			frames.append(ImageTexture.create_from_image(await _from_above(c, "stroll", i, CharacterCafeRoom.YAWS[way])))
			if at != _change:
				return
		_room.frames[way] = frames


func _from_above(c: Dictionary, pose: String, frame: float, yaw: float) -> Image:
	return await _maker.make(c, pose, frame, true, yaw, CharacterCafeRoom.PITCH, 64, Vector2(32, 48))


func _add_guests() -> void:
	var yaws := [20.0, 160.0, 90.0]
	var names := ["Diva", "Kid", "Alien"]
	for i in 3:
		_room.others.append(ImageTexture.create_from_image(await _from_above(CharacterTest.new_character(CharacterTest.PRESETS[names[i]]), "stand", 0, yaws[i])))


# --- A real level ----------------------------------------------------------------------

func _play() -> void:
	_try.disabled = true
	var total := CharacterTryOut.frame_count() * CharacterTryOut.COUNT
	var made := [0]
	var step := func():
		made[0] += 1
		_try.text = "Drawing sprites: %d of %d" % [made[0], total]
	var sprites := []
	var walks := {}
	for i in CharacterTryOut.COUNT:
		var who := _c.duplicate() if i == 0 else CharacterTest.random_character()
		if i == 3:  # the strong one
			who.merge({"height": 0.7, "muscle": 0.9, "weight": 0.5, "build": 0.8}, true)
		sprites.append(await CharacterTryOut.sprite(_maker, who, "You" if i == 0 else "Stranger %d" % i, step))
		walks[sprites[i]["sprite_id"]] = await CharacterTryOut.walk(_maker, who, _walk_frames)
	_game = preload("res://app/teaser/teaser_player.gd").new()
	_game.set("document", CharacterTryOut.level(sprites))
	_game.set("tagline", "Everyone here was made with the sliders")
	_walks = walks
	_dressed = null
	_page.visible = false
	add_child(_game)
	_game.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var back := Button.new()
	back.text = "Back to the sliders"
	back.focus_mode = FOCUS_NONE
	back.position = Vector2(12, size.y - 48)
	back.pressed.connect(func():
		_game.queue_free()
		back.queue_free()
		_page.visible = true)
	add_child(back)
	_try.text = "Play a level with this character"
	_try.disabled = false


## Every start of the level makes a new picture of it.
func _process(_delta: float) -> void:
	if not is_instance_valid(_game) or _game.get("runtime") == null:
		return
	var view: ShooterView = _game.get("runtime").view
	if view and view != _dressed:
		_dressed = view
		CharacterTryOut.add_walks(view, _walks)
