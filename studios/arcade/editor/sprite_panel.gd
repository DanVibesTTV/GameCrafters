class_name SpritePanel
extends VBoxContainer
## The Arcade editor's "My sprites": gives sprites saved in PixelStudio a role
## in this game, as an enemy, a block type, the player's ship, a background
## tile or, in beat 'em ups, a decoration for the stage.
##
## An enemy or block made from a sprite behaves like a built-in type and has its
## own name, so rules can use it ("Enemy is Slime"). Adding a sprite copies it
## into the design's assets, so the exported .gwgame looks the same anywhere.

## The game's own types or the ship's look changed.
signal changed
## The player picked an own type to place on the level map.
signal tool_picked(id: String)
## An own type was taken out. Its id is no longer a tool.
signal tool_removed(id: String)

const ROLES := ["enemy", "block", "player", "background", "decor"]
const ROLE_LABELS := {"enemy": "Enemy", "block": "Block type", "player": "Player ship", "background": "Background tile", "decor": "Decoration"}

var document: Dictionary
## Shared with the built-in tools, so one tool is active at a time.
var tool_group: ButtonGroup

var _rows: VBoxContainer
var _sprite_pick: OptionButton
var _role_pick: OptionButton
var _base_label: Label
var _base_pick: OptionButton
var _add_button: Button
var _info: Label
var _active_tool := ""
## Sprites in _sprite_pick order.
var _saved: Array = []
## Saved stages. They are picked as the look of a segment, not here.
var _saved_stages: Array = []


func _ready() -> void:
	var title := Label.new()
	title.text = "My sprites"
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color("5fd3f3"))
	add_child(title)
	_rows = VBoxContainer.new()
	add_child(_rows)
	var grid := GridContainer.new()
	grid.columns = 2
	add_child(grid)
	_sprite_pick = _picker(grid, "Sprite", "Sprites you saved in PixelStudio")
	_sprite_pick.add_theme_constant_override("icon_max_width", 24)
	_role_pick = _picker(grid, "Use as", "What the sprite is in this game")
	for r in ROLES:
		_role_pick.add_item(ROLE_LABELS[r])
	_role_pick.item_selected.connect(func(_i): _fill_bases())
	_base_pick = _picker(grid, "Acts like", "It moves, shoots and breaks like this built-in type")
	_base_label = grid.get_child(grid.get_child_count() - 2)
	_add_button = Button.new()
	_add_button.text = "Add to game"
	_add_button.focus_mode = Control.FOCUS_NONE
	_add_button.pressed.connect(func(): add_role(_saved[_sprite_pick.selected], ROLES[_role_pick.selected], _bases().keys()[maxi(0, _base_pick.selected)] if not _bases().is_empty() else ""))
	add_child(_add_button)
	_info = Label.new()
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD
	_info.add_theme_color_override("font_color", StudioTheme.MUTED)
	_info.add_theme_font_size_override("font_size", 12)
	add_child(_info)
	_fill_bases()


func set_document(doc: Dictionary) -> void:
	document = doc
	_active_tool = ""
	refresh()


## Rebuilds the lists (call when a sprite may have been saved in PixelStudio).
func refresh() -> void:
	if document.is_empty() or _rows == null:
		return
	var picked: String = _saved[_sprite_pick.selected]["sprite_id"] if _sprite_pick.selected >= 0 and not _saved.is_empty() else ""
	var all := SpriteLibrary.list_saved()
	var pickable := SpriteLibrary.list_all()
	_saved = pickable.map(func(e): return e["sprite"])
	_saved_stages = all.filter(SpriteFormat.is_stage)
	_sprite_pick.clear()
	for i in _saved.size():
		_sprite_pick.add_icon_item(SpriteSet.icon(SpriteFormat.images(_saved[i])[0]), _saved[i]["title"] + (" (pre-made)" if pickable[i]["builtin"] else ""))
		if _saved[i]["sprite_id"] == picked:
			_sprite_pick.select(i)
	_sprite_pick.disabled = _saved.is_empty()
	_add_button.disabled = _saved.is_empty()
	if pickable.all(func(e): return e["builtin"]):
		_info.text = "%sDraw one in PixelStudio under Shared Tools and press Save there." % ("No saved sprites yet. " if _saved.is_empty() else "Pick a pre-made sprite, or make your own: ")
	else:
		_info.text = "Blocks are 16 x 16 pixels; other sizes are scaled. The ship keeps its small hit area."
		if ScrollFrame.is_walking(document["definition"]):
			_info.text = "In PixelStudio, press New and pick a fighter: it has frame types for walking, hits, throws and more. Draw it facing right, about 24 x 44 pixels. It turns around by itself. Signs, doors and other things for the stage are used as a Decoration."
		elif ScrollFrame.is_sideways(document["definition"]):
			_info.text += " Sprites show as drawn: in a side-scroller, draw the ship facing right and enemies facing left."
		elif ScrollFrame.is_still(document["definition"]):
			_info.text += " Sprites show as drawn. With \"Turns\" they face where they aim or go: draw those facing up."
	# Only the arcade's flying games have blocks and a background tile.
	var walks := ScrollFrame.is_walking(document["definition"])
	for i in ROLES.size():
		_role_pick.set_item_disabled(i, ROLES[i] in ["block", "background"] if walks else ROLES[i] == "decor")
	_role_pick.set_item_text(ROLES.find("player"), "Player" if walks else ROLE_LABELS["player"])
	if _role_pick.is_item_disabled(maxi(0, _role_pick.selected)):
		_role_pick.select(0)
	_fill_bases()
	_rebuild_rows()


# --- Roles -------------------------------------------------------------------------

## Gives [param sprite] a role in the game. Returns the new type's id ("" for the ship).
func add_role(sprite: Dictionary, role: String, base: String) -> String:
	var def: Dictionary = document["definition"]
	var id := ""
	if role == "player":
		def["player"]["sprite"] = sprite["sprite_id"]
	elif role == "background":
		def.get_or_add("background", GameBackground.default_settings())["sprite"] = sprite["sprite_id"]
	elif role == "decor":
		var kinds: Array = def.get_or_add("decor_sprites", [])
		if not sprite["sprite_id"] in kinds:
			if kinds.size() >= BrawlerFormat.MAX_DECOR_SPRITES:
				_info.text = "A game can have up to %d decorations to place." % BrawlerFormat.MAX_DECOR_SPRITES
				return ""
			kinds.append(sprite["sprite_id"])
		id = StageCanvas.DECOR + sprite["sprite_id"]
	else:
		var types: Array = def["enemy_types" if role == "enemy" else "block_types"]
		if types.size() >= ArcadeFormat.MAX_OWN_TYPES:
			_info.text = "A game can have up to %d own %s types." % [ArcadeFormat.MAX_OWN_TYPES, role]
			return ""
		id = _free("my-%s-%%d" % role, types, "id", 1)
		var type := {"id": id, "name": _free_name(sprite["title"], types), "sprite": sprite["sprite_id"], "base": base}
		if role == "enemy":
			type.merge(body_of(sprite, ScrollFrame.is_walking(def)))
			# Like the built-in enemies, it scores right away. The rule can be changed.
			def["rules"].append(ArcadeFormat.points_rule(id, ShooterBlocks.default_points(def)[base]))
		types.append(type)
	_store(sprite)
	_prune()
	changed.emit()
	if id != "":
		_pick_tool(id)
	_rebuild_rows()
	return id


## The stages a segment can show: those saved in PixelStudio, and those that
## came with the game.
func stages() -> Array:
	var out := _saved_stages.duplicate()
	var own: Dictionary = document.get("assets", {}).get("sprites", {})
	for id in own:
		if SpriteFormat.is_stage(own[id]) and not out.any(func(s): return s["sprite_id"] == id):
			out.append(own[id])
	return out


## The sprites an own item can look like: those saved in PixelStudio, those that
## came with the game, and the pre-made ones.
func small_sprites() -> Array:
	var out := _saved.duplicate()
	var own: Dictionary = document.get("assets", {}).get("sprites", {})
	for id in own:
		if not SpriteFormat.is_stage(own[id]) and not out.any(func(s): return s["sprite_id"] == id):
			out.append(own[id])
	return out


## Copies a sprite into the game, for something that uses it now.
func store(sprite: Dictionary) -> void:
	_store(sprite)
	_prune()


## Shows [param stage] in a segment of the game, or with {} its built-in look.
func use_stage(segment: Dictionary, stage: Dictionary) -> void:
	if stage.is_empty():
		segment.erase("picture")
	else:
		segment["picture"] = stage["sprite_id"]
		_store(stage)
	_prune()
	changed.emit()


## Drops sprites that nothing uses any more, for example after a segment is gone.
func drop_unused() -> void:
	_prune()


## Takes the ship's sprite off, so it looks like the built-in ship again.
func clear_player() -> void:
	document["definition"]["player"]["sprite"] = ""
	_prune()
	changed.emit()
	_rebuild_rows()


## Takes the background tile away, so the built-in background shows again.
func clear_background() -> void:
	if GameBackground.settings_of(document["definition"])["sprite"] == "":
		return
	document["definition"]["background"]["sprite"] = ""
	_prune()
	changed.emit()
	_rebuild_rows()


## Takes a decoration out of the game, with every one that was placed.
func remove_decor(sprite: String) -> void:
	var def: Dictionary = document["definition"]
	def["decor_sprites"].erase(sprite)
	for part in GameLevels.parts(def):
		var pieces: Array = part.get("decor", [])
		pieces.assign(pieces.filter(func(d): return d["sprite"] != sprite))
	_prune()
	var tool := StageCanvas.DECOR + sprite
	if _active_tool == tool:
		_active_tool = ""
	tool_removed.emit(tool)
	changed.emit()
	_rebuild_rows()


## Takes an own type out of the game. What was placed turns into the built-in
## type it behaved like. Rules that only watched for this enemy go with it.
func remove_type(kind: String, id: String) -> void:
	var def: Dictionary = document["definition"]
	var types: Array = def[kind]
	var i := types.find_custom(func(t): return t["id"] == id)
	var base: String = types[i]["base"]
	types.remove_at(i)
	for part in GameLevels.parts(def):
		for placed in part["enemies" if kind == "enemy_types" else "blocks"]:
			if placed["type"] == id:
				placed["type"] = base
		if kind == "block_types":
			continue
		for w in part["waves"]:
			for g in w.get("groups", []):
				if g["type"] == id:
					g["type"] = base
		part["rules"].assign(part["rules"].filter(func(r):
			var c = r.get("condition")
			return not (c is Dictionary and c.get("block", "") == "enemy_type_is" and c.get("params", {}).get("type", "") == id)))
	if kind == "enemy_types":
		for scene in GameCutscenes.of(def):
			for actor in scene["cast"]:
				if actor["who"] == id:
					actor["who"] = base
		def["enemy_hp"].erase(id)
		def["sounds"]["enemies"].erase(id)
	_prune()
	if _active_tool == id:
		_active_tool = ""
	tool_removed.emit(id)
	changed.emit()
	_rebuild_rows()


## Brings sprites that were saved again in PixelStudio up to date in this game.
## Returns the names of the updated sprites.
func update_from_library() -> PackedStringArray:
	var updated := PackedStringArray()
	var sprites: Dictionary = document.get("assets", {}).get("sprites", {})
	for id in sprites.keys():
		var old: Dictionary = sprites[id]
		var latest := SpriteLibrary.find(id) if SpriteFormat.is_valid_id(id) else {}
		if latest.is_empty() or not SpriteFormat.prepare(old).ok() or int(latest["version"]) <= int(old["version"]):
			continue
		var def: Dictionary = document["definition"]
		var walks := ScrollFrame.is_walking(def)
		var old_body := body_of(old, walks)
		for types: Array in [def["enemy_types"], def["block_types"]]:
			for t in types:
				if t["sprite"] != id:
					continue
				if t["name"] == old["title"] and latest["title"] != old["title"]:
					t["name"] = _free_name(latest["title"], types)
				if t.has("radius"):
					var body := body_of(latest, walks)
					if int(t["radius"]) != old_body["radius"]:
						body["radius"] = t["radius"]  # set by hand: keep it
					t.merge(body, true)
		for n in GameNpcs.of(def):
			if n["sprite"] == id:
				n["radius"] = body_of(latest, walks)["radius"]
		sprites[id] = latest
		updated.append(latest["title"])
	if not updated.is_empty():
		changed.emit()
		_rebuild_rows()
	return updated


## Called when a built-in tool is picked instead.
func clear_tool() -> void:
	_active_tool = ""


## Hit size and height of an enemy, taken from what is drawn. A fighter that
## [param stands] is as wide as its body, however tall it is.
static func body_of(sprite: Dictionary, stands := false) -> Dictionary:
	var art := SpriteFormat.art_rect(SpriteFormat.images(sprite)).size
	return {"radius": clampi(roundi(art.x / 3.0 if stands else (art.x + art.y) / 4.0), 3, ArcadeFormat.MAX_HIT_RADIUS), "width": art.x, "height": art.y}


func _store(sprite: Dictionary) -> void:
	if not document.has("assets"):
		document["assets"] = {}
	document["assets"].get_or_add("sprites", {})[sprite["sprite_id"]] = sprite.duplicate(true)


## Drops sprites the game no longer uses, so packages stay small.
func _prune() -> void:
	var sprites: Dictionary = document.get("assets", {}).get("sprites", {})
	var used := ArcadeFormat.sprite_uses(document["definition"]).map(func(u): return u["sprite"])
	for id in sprites.keys():
		if not id in used:
			sprites.erase(id)


static func _free(pattern: String, types: Array, key: String, from: int) -> String:
	var n := from
	while types.any(func(t): return t[key] == pattern % n):
		n += 1
	return pattern % n


static func _free_name(title: String, types: Array) -> String:
	if not types.any(func(t): return t["name"] == title):
		return title
	return _free(title.replace("%", "%%") + " %d", types, "name", 2)


# --- Rows --------------------------------------------------------------------------

func _rebuild_rows() -> void:
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	var def: Dictionary = document["definition"]
	var art := GameArt.new(def, document.get("assets", {}))
	var ship: String = def["player"].get("sprite", "")
	if ship != "":
		_rows.add_child(_single_row("Player" if ScrollFrame.is_walking(def) else "Player ship", ship, art, clear_player, "Use the built-in picture again"))
		if ScrollFrame.is_still(def):
			_rows.add_child(_turns_check(def["player"], "Turns to where it aims"))
	var tile: String = GameBackground.settings_of(def)["sprite"]
	if tile != "":
		_rows.add_child(_single_row("Background", tile, art, clear_background, "Use the built-in background again"))
		var depth := OptionButton.new()
		depth.tooltip_text = "On the ground: it moves with the map.\nFar away: it moves slower, so the game seems to fly high above it."
		depth.focus_mode = Control.FOCUS_NONE
		for d in GameBackground.DEPTHS:
			depth.add_item(GameBackground.DEPTHS[d])
		depth.select(GameBackground.DEPTHS.keys().find(GameBackground.settings_of(def)["depth"]))
		depth.item_selected.connect(func(i):
			def["background"]["depth"] = GameBackground.DEPTHS.keys()[i]
			changed.emit())
		_rows.add_child(depth)
	for kind in ["enemy_types", "block_types"]:
		for t in def[kind]:
			_rows.add_child(_type_row(kind, t, art))
	for id: String in def.get("decor_sprites", []):
		_rows.add_child(_decor_row(id, art))


func _turns_check(settings: Dictionary, text: String) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.tooltip_text = "The sprite turns in eight directions. Draw it facing up."
	c.focus_mode = Control.FOCUS_NONE
	c.button_pressed = settings.get("turns", false)
	c.toggled.connect(func(on):
		settings["turns"] = on
		changed.emit())
	return c


## A role that only one sprite can have.
func _single_row(text: String, sprite: String, art: GameArt, on_remove: Callable, tip: String) -> Control:
	var row := HBoxContainer.new()
	var label := Button.new()
	label.text = text
	label.icon = SpriteSet.icon(art.sprites.image(sprite)) if art.sprites.has(sprite) else null
	label.disabled = true
	label.alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	row.add_child(_x_button(on_remove, tip))
	return row


func _decor_row(sprite: String, art: GameArt) -> Control:
	var row := HBoxContainer.new()
	var pick := Button.new()
	pick.text = String(document.get("assets", {}).get("sprites", {}).get(sprite, {}).get("title", "Decoration"))
	pick.clip_text = true
	pick.icon = SpriteSet.icon(art.sprites.image(sprite)) if art.sprites.has(sprite) else null
	pick.toggle_mode = true
	pick.button_group = tool_group
	pick.button_pressed = _active_tool == StageCanvas.DECOR + sprite
	pick.alignment = HORIZONTAL_ALIGNMENT_LEFT
	pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pick.focus_mode = Control.FOCUS_NONE
	pick.tooltip_text = "Place this decoration on the stage"
	pick.pressed.connect(func(): _pick_tool(StageCanvas.DECOR + sprite))
	row.add_child(pick)
	row.add_child(_x_button(func(): remove_decor(sprite), "Take it out of this game, with every one on the stage"))
	return row


func _type_row(kind: String, type: Dictionary, art: GameArt) -> Control:
	var box := VBoxContainer.new()
	var row := HBoxContainer.new()
	box.add_child(row)
	var pick := Button.new()
	pick.text = type["name"]
	pick.clip_text = true
	pick.icon = SpriteSet.icon(art.sprites.image(type["sprite"])) if art.sprites.has(type["sprite"]) else null
	pick.toggle_mode = true
	pick.button_group = tool_group
	pick.button_pressed = type["id"] == _active_tool
	pick.alignment = HORIZONTAL_ALIGNMENT_LEFT
	pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pick.focus_mode = Control.FOCUS_NONE
	pick.tooltip_text = "Its enemies come in waves" if kind == "enemy_types" and (ScrollFrame.is_still(document["definition"]) or ScrollFrame.is_walking(document["definition"])) \
		else "Place this %s on the level map" % ("enemy" if kind == "enemy_types" else "block. Drag to paint")
	pick.pressed.connect(func(): _pick_tool(type["id"]))
	row.add_child(pick)
	row.add_child(_x_button(func(): remove_type(kind, type["id"]), "Take it out of this game. Placed ones turn into the built-in type."))
	var settings := HBoxContainer.new()
	box.add_child(settings)
	var bases: Dictionary = ShooterBlocks.builtin_enemies(document["definition"]) if kind == "enemy_types" else ShooterBlocks.BLOCK_TYPES
	var base_pick := OptionButton.new()
	base_pick.tooltip_text = "Acts like this built-in type"
	base_pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	base_pick.focus_mode = Control.FOCUS_NONE
	for b in bases:
		base_pick.add_item(bases[b]["label"])
	base_pick.select(bases.keys().find(type["base"]))
	base_pick.item_selected.connect(func(i):
		type["base"] = bases.keys()[i]
		changed.emit())
	settings.add_child(base_pick)
	if type.has("radius"):
		var spin := SpinBox.new()
		spin.min_value = 1
		spin.max_value = ArcadeFormat.MAX_HIT_RADIUS
		spin.value = int(type["radius"])
		spin.prefix = "Hit"
		spin.tooltip_text = "Hit size: the radius of the circle that shots and the ship can hit. The map shows it when the enemy is selected."
		spin.value_changed.connect(func(v):
			type["radius"] = int(v)
			changed.emit())
		settings.add_child(spin)
		if ScrollFrame.is_still(document["definition"]):
			box.add_child(_turns_check(type, "Turns to where it goes"))
	return box


func _pick_tool(id: String) -> void:
	_active_tool = id
	tool_picked.emit(id)


func _x_button(on_press: Callable, tip: String) -> Button:
	var b := Button.new()
	b.text = "x"
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_press)
	return b


## Built-in types the chosen role can behave like (none for the ship).
func _bases() -> Dictionary:
	return {"enemy": ShooterBlocks.builtin_enemies(document.get("definition", {})), "block": ShooterBlocks.BLOCK_TYPES}.get(ROLES[_role_pick.selected], {})


func _fill_bases() -> void:
	_base_pick.clear()
	for b in _bases().values():
		_base_pick.add_item(b["label"])
	_base_pick.visible = not _bases().is_empty()
	_base_label.visible = _base_pick.visible


func _picker(grid: GridContainer, label: String, tip: String) -> OptionButton:
	var l := Label.new()
	l.text = label
	grid.add_child(l)
	var pick := OptionButton.new()
	pick.tooltip_text = tip
	pick.fit_to_longest_item = false
	pick.clip_text = true
	pick.focus_mode = Control.FOCUS_NONE
	pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(pick)
	return pick
