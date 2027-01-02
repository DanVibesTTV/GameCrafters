class_name CutsceneStudio
extends VBoxContainer
## CutSceneStudio: makes one of a beat 'em up's cutscenes (see [GameCutscenes]). It
## has the cast on the left, the stage in the middle, the opened keyframe on the
## right and the timeline below. It takes the place of the Arcade editor's map
## while it is open, and plays the scene as players see it.

## A value changed.
signal changed
## A name, the cast or the stage changed, so lists, sprites and rules follow.
signal parts_changed
signal close_requested
signal status(text: String)

## Set by the editor. Sprites from PixelStudio: () -> [SpriteFormat documents].
var sprites_provider := func(): return []
var stages_provider := func(): return []
## Copies a sprite into the game: (sprite).
var store_sprite := func(_sprite): pass
## Story switches that are on in the preview: () -> {id: true}.
var switches_provider := func(): return {}
## Lets a rule play the cutscene when the open level begins: (id).
var play_at_start := func(_id): pass

## What was copied out of a keyframe. It can go into another cutscene.
var copied := {}

var _document: Dictionary
var _scene: Dictionary = {}
var _art: GameArt
## The opened keyframe, or -1 when the time is between two.
var _key := 0
var _actor := ""
var _tick := 0.0
var _sounds: SoundPlayer
## Where the preview started.
var _from := 0.0

var _name := LineEdit.new()
var _stage_pick := OptionButton.new()
var _stage_choices: Array = []
var _once := CheckBox.new()
var _starts := Button.new()
var _play: Button
var _cast_box := VBoxContainer.new()
var _add_actor := MenuButton.new()
var _to_add: Array = []
var _stage := CutsceneStage.new()
var _timeline := CutsceneTimeline.new()
var _time := Label.new()
## The parts of the scene, one after the other.
var _parts := HBoxContainer.new()
var _key_buttons := {}
var _inspector := VBoxContainer.new()
var _scroll := ScrollContainer.new()
var _problems := Label.new()


func _init() -> void:
	add_theme_constant_override("separation", 4)
	add_child(_margin(_build_top()))
	var middle := HBoxContainer.new()
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(middle)
	var left_scroll := ScrollContainer.new()
	left_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 210
	left.add_child(_heading("Cast"))
	left.add_child(_cast_box)
	_add_actor.text = "+ Add someone"
	_add_actor.flat = false
	_add_actor.tooltip_text = "The player, enemies, NPCs, items and sprites from PixelStudio"
	_add_actor.get_popup().max_size.y = 420
	_add_actor.get_popup().index_pressed.connect(func(i): add_actor(_to_add[i]))
	left.add_child(_add_actor)
	left_scroll.add_child(_margin(left))
	middle.add_child(left_scroll)
	_stage.picked.connect(pick_actor)
	_stage.moved.connect(_on_moved)
	middle.add_child(_stage)
	var right := VBoxContainer.new()
	right.custom_minimum_size.x = 380
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_inspector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_inspector)
	right.add_child(_scroll)
	_problems.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_problems.add_theme_color_override("font_color", Color("ff7b7b"))
	right.add_child(_problems)
	middle.add_child(_margin(right))
	add_child(_margin(_build_timeline()))
	visibility_changed.connect(func():
		if not is_visible_in_tree():
			stop())


func _build_top() -> Control:
	var row := HBoxContainer.new()
	row.add_child(_button("Back to level", func(): close_requested.emit(), "Everything here is already part of your game"))
	row.add_child(_heading("CutSceneStudio"))
	_name.max_length = GameCutscenes.MAX_NAME
	_name.custom_minimum_size.x = 170
	_name.tooltip_text = "Only you see this name, here and in rules"
	_name.text_changed.connect(func(t):
		_scene["name"] = t if t.strip_edges() != "" else "Cutscene"
		_show_parts()
		parts_changed.emit())
	row.add_child(_name)
	var label := Label.new()
	label.text = "Stage"
	row.add_child(label)
	_stage_pick.focus_mode = Control.FOCUS_NONE
	_stage_pick.tooltip_text = "Where the scene is. For a look of your own, draw a stage in PixelStudio."
	_stage_pick.item_selected.connect(func(i): pick_stage(_stage_choices[i]))
	row.add_child(_stage_pick)
	_once.text = "Only once in a game"
	_once.tooltip_text = "On: when the player comes back to this point, the scene does not show again"
	_once.focus_mode = Control.FOCUS_NONE
	_once.toggled.connect(func(on):
		_scene["once"] = on
		changed.emit())
	row.add_child(_once)
	_starts.text = "Play when this level begins"
	_starts.tooltip_text = "Nothing plays this cutscene yet. This adds the rule \"Level begins: Play cutscene\".\nIn Rules, any other event can play it, too."
	_starts.focus_mode = Control.FOCUS_NONE
	_starts.add_theme_color_override("font_color", StudioTheme.GOLD)
	_starts.pressed.connect(func():
		play_at_start.call(_scene["id"])
		_show_top())
	row.add_child(_starts)
	var space := Control.new()
	space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(space)
	_play = _button("Play", toggle, "Play the scene from here. Click on the stage to go on with the text.")
	_play.theme_type_variation = "StudioPlay"
	_play.custom_minimum_size.x = 110
	row.add_child(_play)
	return row


func _build_timeline() -> Control:
	var box := VBoxContainer.new()
	var parts_scroll := ScrollContainer.new()
	parts_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parts_scroll.add_child(_parts)
	box.add_child(parts_scroll)
	var row := HBoxContainer.new()
	box.add_child(row)
	row.add_child(_heading("Timeline"))
	_time.custom_minimum_size.x = 120
	row.add_child(_time)
	for b in [["add", "+ Keyframe", func(): add_key(_tick), "Add a keyframe at the red line. A double click on the timeline does the same."],
			["copy", "Copy", copy_key, "Copy where everyone is and what happens in this keyframe"],
			["paste", "Paste", paste_key, "Replace what is in this keyframe with the copy"],
			["remove", "Delete", remove_key, "Delete this keyframe"]]:
		_key_buttons[b[0]] = _button(b[1], b[2], b[3])
		row.add_child(_key_buttons[b[0]])
	var hint := Label.new()
	hint.text = "Drag keyframes to move them. In between, everyone walks from one place to the next."
	hint.add_theme_color_override("font_color", StudioTheme.MUTED)
	hint.add_theme_font_size_override("font_size", 12)
	hint.clip_text = true
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(hint)
	_timeline.key_picked.connect(open_key)
	_timeline.time_picked.connect(show_time)
	_timeline.add_requested.connect(add_key)
	_timeline.key_moved.connect(_on_key_moved)
	box.add_child(_timeline)
	return box


# --- What is open ---------------------------------------------------------------------

func open(document: Dictionary, id: String) -> void:
	_document = document
	_scene = GameCutscenes.find(document["definition"], id)
	_key = 0
	_tick = 0.0
	_actor = _scene["cast"][0]["id"] if not _scene["cast"].is_empty() else ""
	refresh()


## The id of the open cutscene, or "".
func open_id() -> String:
	return _scene.get("id", "")


func close() -> void:
	stop()
	_stage.clear()
	_scene = {}


## Shows everything anew, for example after a sprite changed.
func refresh() -> void:
	stop()
	_art = GameArt.new(_document["definition"], _document.get("assets", {}))
	_stage.show_scene(_scene, _art, _tick, _document["definition"])
	_timeline.scene = _scene
	_show_parts()
	_show_top()
	_show_cast()
	_show_time()
	_show_inspector()


## [param errors]: what keeps the game from starting.
func show_problems(errors: PackedStringArray) -> void:
	_problems.text = "\n".join(errors)
	_problems.visible = not errors.is_empty()


func _show_top() -> void:
	if _name.text != _scene["name"]:
		_name.text = _scene["name"]
	_once.set_pressed_no_signal(_scene["once"])
	var def: Dictionary = _document["definition"]
	# Rules play the first part, and the others follow.
	var is_first := GameCutscenes.before(def, _scene["id"]).is_empty()
	_once.visible = is_first
	_starts.visible = is_first and not GameLevels.all(def).any(func(level):
		return level["rules"].any(func(r): return r.get("actions", []).any(func(a): return a.get("block", "") == "play_cutscene" and a["params"]["cutscene"] == _scene["id"])))
	_stage_choices = BrawlerBlocks.LOOKS.keys().map(func(id): return {"look": id, "label": BrawlerBlocks.LOOKS[id]})
	for s in stages_provider.call():
		_stage_choices.append({"picture": s["sprite_id"], "label": s["title"], "sprite": s})
	_stage_pick.clear()
	for c in _stage_choices:
		_stage_pick.add_item(c["label"])
	_stage_pick.select(_stage_choices.find_custom(func(c):
		return c.get("picture", "") == _scene["picture"] and (_scene["picture"] != "" or c["look"] == _scene["look"])))


# --- Parts ----------------------------------------------------------------------------

func _show_parts() -> void:
	for c in _parts.get_children():
		_parts.remove_child(c)
		c.queue_free()
	var def: Dictionary = _document["definition"]
	_parts.add_child(_heading("Parts"))
	var all := GameCutscenes.parts(def, _scene["id"])
	for i in all.size():
		var part: Dictionary = all[i]
		if i > 0:
			_parts.add_child(_link_pick(all[i - 1]))
		var b := _button("%d. %s" % [i + 1, part["name"]], open_part.bind(part["id"]), "Open this part")
		b.toggle_mode = true
		b.set_pressed_no_signal(is_same(part, _scene))
		_parts.add_child(b)
	var add := MenuButton.new()
	add.text = "+ Next part"
	add.flat = false
	add.tooltip_text = "What comes after this, for example on another stage. Together they play as one scene."
	var popup := add.get_popup()
	popup.add_item("New part")
	popup.set_item_disabled(0, GameCutscenes.of(def).size() >= GameCutscenes.MAX_SCENES)
	var others := GameCutscenes.can_follow(def, _scene["id"])
	for s in others:
		popup.add_item("Cutscene: " + s["name"])
	popup.index_pressed.connect(func(i):
		if i == 0:
			add_part()
		else:
			append_scene(others[i - 1]["id"]))
	_parts.add_child(add)


## How one part goes over into the next, or that it does not any more.
func _link_pick(part: Dictionary) -> OptionButton:
	var pick := OptionButton.new()
	for how in GameCutscenes.LINKS:
		pick.add_item(GameCutscenes.LINKS[how])
	pick.add_item("Take apart")
	pick.select(GameCutscenes.LINKS.keys().find(part["next"]["how"]))
	pick.focus_mode = Control.FOCUS_NONE
	pick.tooltip_text = "How the scene goes on. \"Take apart\" makes two cutscenes of it."
	pick.item_selected.connect(func(i): _set_link(part, GameCutscenes.LINKS.keys()[i] if i < GameCutscenes.LINKS.size() else ""))
	return pick


func _set_link(part: Dictionary, how: String) -> void:
	if how == "":
		part.erase("next")
		status.emit("These are two cutscenes now. Nothing plays the second one until a rule does.")
	else:
		part["next"]["how"] = how
	refresh.call_deferred()
	parts_changed.emit()


func open_part(id: String) -> void:
	if id == _scene["id"]:
		_show_parts.call_deferred()
		return
	open.call_deferred(_document, id)


## Adds a new part at the end and opens it. Its stage can be changed at the top.
func add_part() -> void:
	stop()
	var id := GameCutscenes.add_part(_document["definition"], _scene["id"])
	if id == "":
		return
	open(_document, id)
	parts_changed.emit()
	status.emit("This part follows the one before. Pick its stage at the top.")


## Lets another cutscene, with everything that follows it, come after this scene.
func append_scene(id: String) -> void:
	stop()
	GameCutscenes.parts(_document["definition"], _scene["id"])[-1]["next"] = {"scene": id, "how": "fade"}
	refresh.call_deferred()
	parts_changed.emit()


func pick_stage(choice: Dictionary) -> void:
	_scene["picture"] = choice.get("picture", "")
	_scene["look"] = choice.get("look", _scene["look"])
	if choice.has("sprite"):
		store_sprite.call(choice["sprite"])
	refresh()
	parts_changed.emit()


# --- Cast -----------------------------------------------------------------------------

## Everyone who can be in a cutscene: [{"who", "label", "sprite" (or missing)}].
func _people() -> Array:
	var def: Dictionary = _document["definition"]
	var out := [{"who": "player", "label": "Player"}]
	for id in _art.enemy_types:
		out.append({"who": id, "label": _art.enemy_types[id]["label"]})
	for list in [GameNpcs.of(def), GameItems.of(def)]:
		for one in list:
			out.append({"who": one["id"], "label": one["name"]})
	for s in sprites_provider.call():
		out.append({"who": s["sprite_id"], "label": s["title"], "sprite": s})
	return out


## What the editor calls someone in the cast.
func label_of(actor: Dictionary) -> String:
	if actor["name"] != "":
		return actor["name"]
	var people := _people()
	var at := people.find_custom(func(p): return p["who"] == actor["who"])
	# A sprite can be in the game without being in this PixelStudio.
	var label: String = people[at]["label"] if at >= 0 else _document.get("assets", {}).get("sprites", {}).get(actor["who"], {}).get("title", "?")
	var same: Array = _scene["cast"].filter(func(a): return a["who"] == actor["who"] and a["name"] == "")
	return label if same.size() < 2 else "%s %d" % [label, same.find_custom(func(a): return a["id"] == actor["id"]) + 1]


func _show_cast() -> void:
	for c in _cast_box.get_children():
		_cast_box.remove_child(c)
		c.queue_free()
	for a in _scene["cast"]:
		var row := HBoxContainer.new()
		var b := _button(label_of(a), pick_actor.bind(a["id"]), "Select")
		b.icon = _art.actor_icon(a["who"])
		b.expand_icon = true
		b.custom_minimum_size.y = 36
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.toggle_mode = true
		b.set_pressed_no_signal(a["id"] == _actor)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
		row.add_child(_button("x", remove_actor.bind(a["id"]), "Take them out of this cutscene"))
		_cast_box.add_child(row)
		if a["id"] == _actor:
			var name := LineEdit.new()
			name.text = a["name"]
			name.max_length = GameCutscenes.MAX_NAME
			name.placeholder_text = "Name in speech bubbles"
			name.text_changed.connect(func(t):
				a["name"] = t.strip_edges()
				b.text = label_of(a)
				changed.emit())
			# The boxes list the cast by name.
			name.focus_exited.connect(func(): _show_inspector.call_deferred())
			_cast_box.add_child(name)
	_add_actor.disabled = _scene["cast"].size() >= GameCutscenes.MAX_CAST
	_to_add = _people()
	var popup := _add_actor.get_popup()
	popup.clear()
	for p in _to_add:
		if p.has("sprite"):
			popup.add_item(p["label"] + " (sprite)")
		else:
			popup.add_item(p["label"])


func add_actor(person: Dictionary) -> void:
	# Items and pictures have no legs.
	var goes := "slide" if person.has("sprite") or _art.item_types.has(person["who"]) else "walk"
	if person.has("sprite") and person["sprite"].get("use", "") == "fighter":
		goes = "walk"
	var id := GameCutscenes.add_actor(_scene, person["who"], "", goes)
	if id == "":
		return
	if person.has("sprite"):
		store_sprite.call(person["sprite"])
	_actor = id
	refresh()
	parts_changed.emit()


func remove_actor(id: String) -> void:
	GameCutscenes.remove_actor(_scene, id)
	if _actor == id:
		_actor = _scene["cast"][0]["id"] if not _scene["cast"].is_empty() else ""
	refresh()
	parts_changed.emit()


func pick_actor(id: String) -> void:
	if id == _actor:
		_show_cast()
		return
	_actor = id
	_show_cast()
	_show_time()
	_show_inspector()


# --- Time and keyframes ---------------------------------------------------------------

func _show_time() -> void:
	_stage.actor = _actor
	_stage.key = _key
	_timeline.key = _key
	_timeline.tick = _tick
	if _stage.view:
		_stage.view.tick = _tick
	_time.text = "%.1f of %.1f s" % [_tick / 60.0, GameCutscenes.length(_scene) / 60.0]
	_timeline.refresh()
	_stage.redraw()
	_key_buttons["add"].disabled = _scene["keys"].size() >= GameCutscenes.MAX_KEYS
	_key_buttons["copy"].disabled = _key < 0
	_key_buttons["paste"].disabled = _key < 0 or copied.is_empty()
	_key_buttons["remove"].disabled = _key < 0 or _scene["keys"].size() < 2


func open_key(index: int) -> void:
	stop()
	_key = index
	_tick = _scene["keys"][index]["at"]
	_show_time()
	_show_inspector()


## Shows a moment. Exactly on a keyframe, it opens that one.
func show_time(at: float) -> void:
	stop()
	var before := _key
	_tick = roundf(at)
	_key = _scene["keys"].find_custom(func(k): return k["at"] == _tick)
	_show_time()
	if _key != before:
		_show_inspector()


func add_key(at: float) -> void:
	stop()
	var index := GameCutscenes.add_key(_scene, at)
	if index >= 0:
		open_key(index)
		changed.emit()


func remove_key() -> void:
	if _key < 0:
		return
	GameCutscenes.remove_key(_scene, _key)
	open_key(clampi(_key - 1, 0, _scene["keys"].size() - 1))
	changed.emit()


func copy_key() -> void:
	if _key < 0:
		return
	copied = GameCutscenes.copy_key(_scene, _key)
	_show_time()
	status.emit("Copied keyframe %d. Open another one and press Paste, also in another cutscene." % (_key + 1))


func paste_key() -> void:
	if _key < 0 or copied.is_empty():
		return
	GameCutscenes.paste_key(_scene, _key, copied)
	_show_time()
	_show_inspector()
	changed.emit()


func _on_key_moved(index: int, at: float, done: bool) -> void:
	_key = GameCutscenes.move_key(_scene, index, at)
	_tick = _scene["keys"][_key]["at"]
	_show_time()
	if done:
		_show_inspector()
		changed.emit()
		if index == 0:
			status.emit("The first keyframe is always the start of the scene.")


func _on_moved(actor: String, x: int, y: int, done: bool) -> void:
	# Between two keyframes, the new place needs one of its own.
	if _key < 0:
		var index := GameCutscenes.add_key(_scene, _tick)
		if index < 0:
			return
		open_key(index)
		status.emit("Added keyframe %d for the new place." % (index + 1))
	GameCutscenes.set_place(_scene, _key, actor, {"x": x, "y": y})
	_show_time()
	if done:
		changed.emit()


# --- The opened keyframe --------------------------------------------------------------

func _show_inspector() -> void:
	for c in _inspector.get_children():
		_inspector.remove_child(c)
		c.queue_free()
	if _scene.is_empty():
		return
	if _key < 0:
		_inspector.add_child(_heading("Between two keyframes"))
		_inspector.add_child(_note("Drag someone on the stage to make a keyframe here, or click a diamond on the timeline."))
		return
	_inspector.add_child(_heading("Keyframe %d" % (_key + 1)))
	var at: int = _scene["cast"].find_custom(func(a): return a["id"] == _actor)
	if at >= 0:
		_show_place(_scene["cast"][at])
	else:
		_inspector.add_child(_note("Click someone on the stage or in the cast."))
	_inspector.add_child(HSeparator.new())
	_show_fight()
	_inspector.add_child(_heading("What happens here"))
	_inspector.add_child(_note("From top to bottom. Time stands still until the last text is clicked away."))
	var boxes: Array = _scene["keys"][_key]["boxes"]
	for i in boxes.size():
		_inspector.add_child(_box_row(boxes, i))
	var add := _button("+ Add box", add_box, "Let someone speak, play a sound, turn a story switch on and more")
	add.add_theme_color_override("font_color", StudioTheme.CYAN)
	add.disabled = boxes.size() >= GameCutscenes.MAX_BOXES
	_inspector.add_child(add)


func _show_place(actor: Dictionary) -> void:
	var place: Dictionary = _scene["keys"][_key]["places"][actor["id"]]
	var title := Label.new()
	title.text = label_of(actor)
	title.clip_text = true
	title.add_theme_color_override("font_color", StudioTheme.GOLD)
	_inspector.add_child(title)
	var grid := GridContainer.new()
	grid.columns = 4
	_inspector.add_child(grid)
	_pick(grid, "Is", GameCutscenes.LAYERS, GameCutscenes.layer_of(actor), "In the whole cutscene. Behind the walls, you see it only where the stage shows the sky, like a plane or birds behind the houses.", func(id):
		GameCutscenes.set_layer(_scene, actor["id"], id)
		_show_inspector.call_deferred())
	_place_pick(grid, "Looks", GameCutscenes.FACES, place, "face", "Whoever walks looks where they go")
	if not _art.item_types.has(actor["who"]):
		_place_pick(grid, "Pose", GameCutscenes.POSES, place, "pose", "From this keyframe on, while they stand still")
	if _key > 0:
		_place_pick(grid, "Gets here", GameCutscenes.GOES, place, "go", "How they come here from the keyframe before")
	var row := HBoxContainer.new()
	for side in [["Off to the left", GameCutscenes.OFF_LEFT], ["Off to the right", GameCutscenes.OFF_RIGHT]]:
		var b := _button(side[0], func():
			GameCutscenes.set_place(_scene, _key, actor["id"], {"x": side[1]})
			_show_time()
			changed.emit(), "Puts them beside the screen, where nobody sees them. To let them leave, use it in a later keyframe. To let them come in, use it in an earlier one.")
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
	_inspector.add_child(row)


func _place_pick(grid: GridContainer, text: String, options: Dictionary, place: Dictionary, part: String, tip: String) -> void:
	_pick(grid, text, options, place[part], tip, func(id): GameCutscenes.set_place(_scene, _key, _actor, {part: id}))


## A label and a list to pick from. [param set_to] gets the picked id.
func _pick(grid: GridContainer, text: String, options: Dictionary, now: String, tip: String, set_to: Callable) -> void:
	var label := Label.new()
	label.text = text
	if grid.columns == 2:  # names can be long
		label.clip_text = true
		label.custom_minimum_size.x = 130
	grid.add_child(label)
	var pick := OptionButton.new()
	for id in options:
		pick.add_item(options[id])
	pick.select(options.keys().find(now))
	pick.fit_to_longest_item = false
	pick.clip_text = true
	pick.tooltip_text = tip
	pick.focus_mode = Control.FOCUS_NONE
	pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pick.item_selected.connect(func(i):
		set_to.call(options.keys()[i])
		_show_time()
		changed.emit())
	grid.add_child(pick)


# --- Fights ---------------------------------------------------------------------------

## Who can fight: everyone on the street but items.
func _fighters() -> Array:
	return _scene["cast"].filter(func(a): return GameCutscenes.layer_of(a) == "street" and not _art.item_types.has(a["who"]))


func _show_fight() -> void:
	var key: Dictionary = _scene["keys"][_key]
	var people := _fighters()
	if not key.has("fight"):
		var start := _button("+ Fight", add_fight, "Two teams fight from this keyframe to the next, and you decide how it ends" if people.size() > 1 else "A fight needs two people on the street")
		start.disabled = people.size() < 2
		_inspector.add_child(start)
		_inspector.add_child(HSeparator.new())
		return
	var fight: Dictionary = key["fight"]
	var head := HBoxContainer.new()
	var title := _heading("Fight")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	head.add_child(_button("Remove", func(): _set_fight({}), "No fight here"))
	_inspector.add_child(head)
	if _key + 1 >= _scene["keys"].size():
		_inspector.add_child(_note("It needs a keyframe after this one, where it ends."))
	else:
		var long: int = _scene["keys"][_key + 1]["at"] - key["at"]
		var text := "%.1f s, until keyframe %d. " % [long / 60.0, _key + 2]
		text += "That is short for so many. Drag keyframe %d to the right." % (_key + 2) if long < CutsceneFight.time_for(fight) else "There you can also move whoever lost."
		_inspector.add_child(_note(text))
	var grid := GridContainer.new()
	grid.columns = 2
	_inspector.add_child(grid)
	for a in people:
		var id: String = a["id"]
		_pick(grid, label_of(a), {"0": "Team 1", "1": "Team 2", "": "Not in the fight"}, str(fight["teams"].find_custom(func(t): return id in t)).replace("-1", ""), "Whose side they are on", func(team): _set_team(id, team))
	_pick(grid, "Outcome", CutsceneFight.WINNERS, fight["winner"], "With \"Nobody wins yet\" it can go on after the next keyframe, for example after a few words", func(id): _change_fight({"winner": id}))
	if fight["winner"] != "none":
		_pick(grid, "The losers", CutsceneFight.LOSERS, fight["losers"], "What becomes of them", func(id): _change_fight({"losers": id}))
	_inspector.add_child(HSeparator.new())


## Starts a fight of the player and NPCs against the enemies.
func add_fight() -> void:
	var places: Dictionary = _scene["keys"][_key]["places"]
	var here := _fighters().filter(func(a): return places[a["id"]]["x"] >= 0 and places[a["id"]]["x"] <= BrawlerFormat.SCREEN.x)
	if here.size() < 2:
		here = _fighters()
	var teams := [[], []]
	for a in here:
		teams[0 if a["who"] == "player" or _art.npc_types.has(a["who"]) else 1].append(a["id"])
	for i in 2:
		if teams[i].is_empty():
			teams[i].append(teams[1 - i].pop_back())
	var fight := {"teams": teams, "winner": "first", "losers": "lie"}
	if _key + 1 >= _scene["keys"].size() and GameCutscenes.add_key(_scene, _scene["keys"][_key]["at"] + CutsceneFight.time_for(fight) + 60) < 0:
		status.emit("There is no room for a keyframe after this one, where the fight would end.")
		return
	_set_fight(fight)


func _set_fight(fight: Dictionary) -> void:
	GameCutscenes.set_fight(_scene, _key, fight)
	_show_time()
	_show_inspector.call_deferred()
	changed.emit()


func _change_fight(change: Dictionary) -> void:
	var fight: Dictionary = _scene["keys"][_key]["fight"].duplicate(true)
	fight.merge(change, true)
	_set_fight(fight)


func _set_team(id: String, team: String) -> void:
	var fight: Dictionary = _scene["keys"][_key]["fight"].duplicate(true)
	for t in fight["teams"]:
		t.erase(id)
	if team != "":
		fight["teams"][int(team)].append(id)
	if fight["teams"].any(func(t): return t.is_empty()):
		status.emit("Each team needs someone. Put somebody else into the other team first.")
		_show_inspector.call_deferred()
		return
	_set_fight(fight)


func _box_row(boxes: Array, i: int) -> RuleRow:
	var def: Dictionary = _document["definition"]
	var row := RuleRow.new()
	row.word = "Box"
	row.sounds = SoundPanel.choices(_document)
	row.music_sections = MusicPanel.section_names(_document)
	row.enemy_types = _art.enemy_types
	row.value_label = BrawlerBlocks.value_label
	row.choices["actor"] = _scene["cast"].map(func(a): return {"id": a["id"], "label": label_of(a)})
	row.choices["actor"].append({"id": GameCutscenes.NARRATOR, "label": "Narrator"})
	var named := {"item": GameItems.of(def), "npc": GameNpcs.of(def), "switch": GameSwitches.of(def)}
	for kind in named:
		row.choices[kind] = named[kind].map(func(s): return {"id": s["id"], "label": s["name"]})
	row.setup(boxes[i], GameCutscenes.library(), i)
	row.set_place(i, boxes.size())
	row.changed.connect(func():
		_show_time()
		changed.emit())
	row.move_requested.connect(func(by):
		var box = boxes.pop_at(i)
		boxes.insert(i + by, box)
		_show_inspector.call_deferred()
		changed.emit())
	row.remove_requested.connect(func():
		boxes.remove_at(i)
		_show_inspector.call_deferred()
		_show_time()
		changed.emit())
	return row


## Adds a box in which whoever is selected says something.
func add_box() -> void:
	var boxes: Array = _scene["keys"][_key]["boxes"]
	boxes.append({"event": GameCutscenes.EVENT, "actions": [{"block": "say", "params": {"who": _actor if _actor != "" else GameCutscenes.NARRATOR, "text": "Hello!"}}]})
	_show_time()
	_show_inspector()
	changed.emit()
	await get_tree().process_frame
	_scroll.scroll_vertical = int(_scroll.get_v_scroll_bar().max_value)


# --- Preview --------------------------------------------------------------------------

func is_playing() -> bool:
	return _stage.view != null and _stage.view.playing


func toggle() -> void:
	if is_playing():
		stop()
	else:
		play()


## Plays from the moment that shows, or from the start when that is the end.
func play() -> void:
	stop()
	_from = _tick if _tick < GameCutscenes.length(_scene) else 0.0
	var ids := []
	for b in GameCutscenes.boxes({"cutscenes": GameCutscenes.parts(_document["definition"], _scene["id"])}):
		for a in b["box"]["actions"]:
			if a["block"] == "play_sound" and a["params"]["sound"] != "" and not a["params"]["sound"] in ids:
				ids.append(a["params"]["sound"])
	var moments: Dictionary = _document["definition"]["sounds"]["moments"]
	for id in ["hit", "heavy_hit", "enemy_down"]:
		if moments.has(id) and not moments[id] in ids:
			ids.append(moments[id])
	_sounds = SoundPlayer.new()
	add_child(_sounds)
	_sounds.load_sounds(_document.get("assets", {}).get("sounds", {}), ids)
	_sounds.start()
	_stage.view.moment.connect(func(id):
		if moments.has(id):
			_sounds.play(moments[id]))
	# A small game of its own, so conditions follow what the boxes do.
	var switches: Dictionary = switches_provider.call().duplicate()
	var items := {}
	for item in GameItems.of(_document["definition"]):
		items[item["id"]] = item["start"]
	_stage.view.play(_from, {
		"switch_is": func(p, _ctx): return switches.has(p["switch"]) == (p["state"] == "on"),
		"has_own_item": func(p, _ctx): return items.get(p["item"], 0) >= int(p["count"]),
		"npc_was_helped": func(_p, _ctx): return false,
		"level_was_beaten": func(_p, _ctx): return false,
	}, {
		"play_sound": func(p, _ctx): _sounds.play(p["sound"]),
		"set_switch": func(p, _ctx):
			switches.erase(p["switch"])
			if p["to"] == "on":
				switches[p["switch"]] = true,
		"give_own_item": func(p, _ctx): items[p["item"]] = items.get(p["item"], 0) + int(p["count"]),
		"take_own_item": func(p, _ctx): items[p["item"]] = maxi(0, items.get(p["item"], 0) - int(p["count"])),
	}, {})
	_play.text = "Stop"
	_play.theme_type_variation = "StudioStop"
	get_viewport().gui_release_focus()
	status.emit("Playing. Click on the stage to go on with the text. Music plays only in the playtest.")


## Back to the moment where the preview started.
func stop() -> void:
	if not is_playing():
		return
	_sounds.queue_free()
	_sounds = null
	_play.text = "Play"
	_play.theme_type_variation = "StudioPlay"
	_stage.show_scene(_scene, _art, _from, _document["definition"])
	_timeline.scene = _scene
	_tick = _from
	_show_time()


func _physics_process(_delta: float) -> void:
	if not is_playing():
		return
	_stage.view.step({"click": _stage.pressed})
	_sounds.advance()
	_stage.queue_redraw()
	# The next part has a timeline of its own.
	var shown := _stage.view.scene()
	if not is_same(_timeline.scene, shown):
		_timeline.scene = shown
		_timeline.refresh()
		status.emit("Playing \"%s\"." % shown["name"])
	_timeline.tick = _stage.view.tick
	_timeline.key = -1
	_timeline.queue_redraw()
	_time.text = "%.1f of %.1f s" % [_stage.view.tick / 60.0, GameCutscenes.length(shown) / 60.0]
	if _stage.view.done:
		stop()


# --- Small helpers --------------------------------------------------------------------

func _button(text: String, on_press: Callable, tip: String) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_press)
	return b


func _heading(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 15)
	l.add_theme_color_override("font_color", StudioTheme.CYAN)
	return l


func _note(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_color", StudioTheme.MUTED)
	return l


func _margin(child: Control) -> MarginContainer:
	var c := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		c.add_theme_constant_override("margin_" + side, 6)
	c.add_child(child)
	return c
