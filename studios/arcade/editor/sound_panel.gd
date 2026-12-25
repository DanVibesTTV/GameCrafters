class_name SoundPanel
extends VBoxContainer
## The Arcade editor's sound effects: a sound for each moment of the game, and
## optional loops for the background, the moving ship and enemy types.
##
## Sounds come from the pre-made ones and from TrackerStudio's Sounds page. Any
## moment not listed here can have one with the "Play sound" rule block. The
## design's assets always hold exactly the sounds it uses (see [method sync_assets]).

signal changed

const NO_SOUND := "No sound"

var document: Dictionary
## The game's enemy types (ShooterBlocks.enemy_catalog), for their movement sounds.
var enemy_types: Dictionary = ShooterBlocks.ENEMY_TYPES
## The studio's moments (id -> label) and their usual sounds. Set before the
## first document; the arcade's by default.
var moments: Dictionary = ShooterBlocks.SOUND_MOMENTS
var starter_set: Dictionary = ShooterBlocks.DEFAULT_SOUNDS

var _moments_button: Button
var _moments_box: VBoxContainer
var _loops_button: Button
var _loops_box: VBoxContainer
var _preview: SoundPreview


func _ready() -> void:
	var title := Label.new()
	title.text = "Sounds"
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color("5fd3f3"))
	add_child(title)
	var fold := func(text: String, tip: String) -> Array:
		var button := Button.new()
		button.text = text
		button.toggle_mode = true
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.tooltip_text = tip
		button.focus_mode = Control.FOCUS_NONE
		add_child(button)
		var box := VBoxContainer.new()
		box.visible = false
		add_child(box)
		button.toggled.connect(func(on):
			box.visible = on
			refresh())
		return [button, box]
	var made: Array = fold.call("", "Shots, hits, explosions and other moments")
	_moments_button = made[0]
	_moments_box = made[1]
	made = fold.call("", "Looping sounds for the background, the ship and enemies. All of them are optional.")
	_loops_button = made[0]
	_loops_box = made[1]
	_preview = SoundPreview.new()
	add_child(_preview)


## Gives a new design the starter set of sound effects. Loops stay off.
static func apply_default(doc: Dictionary) -> void:
	doc["definition"]["sounds"]["moments"] = ShooterBlocks.default_sounds(doc["definition"]).duplicate()
	sync_assets(doc)


## Copies every sound the design uses into its assets and drops the others, so
## packages carry just what they play. [param uses]: the format's sound_uses.
static func sync_assets(doc: Dictionary, uses: Array = ArcadeFormat.sound_uses(doc["definition"])) -> void:
	var have: Dictionary = doc.get("assets", {}).get("sounds", {})
	var used := {}
	for use in uses:
		var id: String = use["sound"]
		if used.has(id):
			continue
		var sound: Dictionary = have[id] if have.has(id) else SoundLibrary.find(id)
		if not sound.is_empty():
			used[id] = sound
	if used.is_empty():
		doc.get("assets", {}).erase("sounds")
	else:
		doc.get_or_add("assets", {})["sounds"] = used


## Sounds to pick from: pre-made, saved, and those that came with this game.
static func choices(doc: Dictionary) -> Array:
	var out := SoundLibrary.list_all().map(func(entry): return entry["sound"])
	var known := {}
	for s in out:
		known[s["sound_id"]] = true
	var own: Dictionary = doc.get("assets", {}).get("sounds", {})
	for id in own:
		if not known.has(id) and SoundFormat.validate(own[id]).is_empty():
			out.append(own[id])
	return out


func set_document(doc: Dictionary) -> void:
	document = doc
	stop_preview()
	refresh()


## Brings sounds that were saved again in TrackerStudio up to date in this
## game. Returns their names.
func update_from_library() -> PackedStringArray:
	var updated := PackedStringArray()
	var own: Dictionary = document.get("assets", {}).get("sounds", {})
	for id in own:
		var saved := SoundLibrary.find_saved(id)
		if not saved.is_empty() and saved != own[id]:
			own[id] = saved
			updated.append(saved["title"])
	if not updated.is_empty():
		changed.emit()
	return updated


func stop_preview() -> void:
	if _preview:
		_preview.stop_sound()


## Rebuilds the lists (call when a sound may have been saved in TrackerStudio,
## or the game's enemy types changed).
func refresh() -> void:
	if document.is_empty() or _moments_box == null:
		return
	var sounds: Dictionary = document["definition"]["sounds"]
	_moments_button.text = "%s Game moments (%d)" % ["-" if _moments_box.visible else "+", sounds["moments"].size()]
	# Only the arcade has loops for the ship and enemies.
	var moving := sounds.has("ship")
	var loops: int = sounds.get("enemies", {}).size() + int(sounds["background"] != "") + int(sounds.get("ship", "") != "")
	_loops_button.text = "%s %s (%s)" % ["-" if _loops_box.visible else "+", "Background, movement" if moving else "Background", str(loops) if loops > 0 else "off"]
	for box in [_moments_box, _loops_box]:
		for c in box.get_children():
			box.remove_child(c)
			c.queue_free()
	var all := choices(document) if _moments_box.visible or _loops_box.visible else []
	if _moments_box.visible:
		var once := all.filter(func(s): return not s["loop"])
		for moment in moments:
			_row(_moments_box, moments[moment], once, sounds["moments"].get(moment, ""), _set_in.bind(sounds["moments"], moment))
		var row := HBoxContainer.new()
		row.add_child(_small_button("Starter set", use_starter_set, "Give every moment its usual sound"))
		row.add_child(_small_button("All off", clear_moments, "Take the sound off every moment"))
		_moments_box.add_child(row)
	if _loops_box.visible:
		var looped := all.filter(func(s): return s["loop"])
		_row(_loops_box, "Background", looped, sounds["background"], func(id): sounds["background"] = id)
		if moving:
			_row(_loops_box, "Player walks" if ScrollFrame.is_walking(document["definition"]) else "Ship moves", looped, sounds["ship"], func(id): sounds["ship"] = id)
		for type in enemy_types if moving else {}:
			_row(_loops_box, "%s on screen" % enemy_types[type]["label"], looped, sounds["enemies"].get(type, ""), _set_in.bind(sounds["enemies"], type))
	var hint := Label.new()
	hint.text = "Make your own in TrackerStudio, under Sounds. Rules can use \"Play sound\" for anything else."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD
	hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.5))
	hint.add_theme_font_size_override("font_size", 12)
	(_loops_box if _loops_box.visible else _moments_box).add_child(hint)


func use_starter_set() -> void:
	document["definition"]["sounds"]["moments"] = starter_set.duplicate()
	_after_change()


func clear_moments() -> void:
	document["definition"]["sounds"]["moments"].clear()
	_after_change()


func _set_in(id: String, target: Dictionary, key: String) -> void:
	if id == "":
		target.erase(key)
	else:
		target[key] = id


func _after_change() -> void:
	changed.emit()
	refresh.call_deferred()


func _row(box: VBoxContainer, label: String, sounds: Array, current: String, apply: Callable) -> void:
	var l := Label.new()
	l.text = label
	l.add_theme_font_size_override("font_size", 13)
	box.add_child(l)
	var row := HBoxContainer.new()
	box.add_child(row)
	var pick := OptionButton.new()
	pick.fit_to_longest_item = false
	pick.clip_text = true
	pick.focus_mode = Control.FOCUS_NONE
	pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pick.add_item(NO_SOUND)
	for s in sounds:
		pick.add_item(s["title"])
	var at := sounds.find_custom(func(s): return s["sound_id"] == current)
	# A missing sound shows as no choice; the problems panel says why.
	pick.select(0 if current == "" else (at + 1 if at >= 0 else -1))
	row.add_child(pick)
	var listen := _small_button("Play", func(): _preview.toggle(sounds[pick.selected - 1]), "Listen (again to stop a loop)")
	listen.disabled = pick.selected <= 0
	row.add_child(listen)
	pick.item_selected.connect(func(i):
		apply.call(sounds[i - 1]["sound_id"] if i > 0 else "")
		stop_preview()
		if i > 0:
			_preview.play_sound(sounds[i - 1])
		_after_change())


func _small_button(text: String, on_press: Callable, tip: String) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_press)
	return b
