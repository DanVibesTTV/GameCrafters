class_name StoryDialog
extends AcceptDialog
## Writes one story text (see [GameStory]): how it shows, and its lines with who
## speaks. Beside it is the text as players see it.

signal changed
## The text has another name, or a speaker with another sprite.
signal parts_changed

const PREVIEW_SCALE := 1.25

## Returns the sprites that can speak (SpriteFormat documents).
var sprites_provider := func(): return []
## Copies a sprite into the game.
var store_sprite := func(_sprite): pass

var _document: Dictionary
var _story: Dictionary = {}
var _name := LineEdit.new()
var _show_pick := OptionButton.new()
var _speed_box := HBoxContainer.new()
var _speed_pick := OptionButton.new()
var _hint := Label.new()
var _scroll := ScrollContainer.new()
var _rows := VBoxContainer.new()
var _add := Button.new()
var _viewport := SubViewport.new()
var _preview := TextureRect.new()
var _scene: Scene
var _view: Node2D
## The line the preview starts with.
var _shown := 0
var _press := false
## Speakers in the pickers: {who, label, sprite (or missing)}
var _speakers: Array = []


## The preview's stage: an empty screen with the speaker on it.
class Scene extends Node2D:
	var art: GameArt
	var frame: ScrollFrame
	var who := ""

	func place() -> Rect2:
		var size := frame.screen_size()
		var at := Vector2(size.x * 0.35, size.y * 0.72)
		return Rect2(at - Vector2(16, 40), Vector2(32, 48)) if frame.walking else Rect2(at, Vector2.ZERO).grow(14)

	func _draw() -> void:
		var size := frame.screen_size()
		draw_rect(Rect2(Vector2.ZERO, size), Color("232a4d"))
		if frame.walking:
			draw_rect(Rect2(0, BrawlerFormat.FLOOR_TOP, size.x, size.y), Color("3a4066"))
		if who == "player":
			art.draw_player(self, place().get_center())
		elif art.enemy_types.has(who):
			art.draw_enemy(self, who, place().get_center())
		elif art.npc_types.has(who):
			art.draw_npc(self, who, place().get_center())
		elif who != "":
			art.draw_portrait(self, who, place())


func _init() -> void:
	title = "Story text"
	ok_button_text = "Close"
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 16)
	add_child(columns)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 520
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(left)
	var top := HBoxContainer.new()
	_name.max_length = GameStory.MAX_NAME
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name.tooltip_text = "Only you see this name, here and in rules"
	_name.text_changed.connect(func(t):
		_story["name"] = t if t.strip_edges() != "" else "Text"
		parts_changed.emit())
	top.add_child(_name)
	for id in GameStory.SHOWS:
		_show_pick.add_item(GameStory.SHOWS[id])
	_show_pick.focus_mode = Control.FOCUS_NONE
	_show_pick.item_selected.connect(func(i):
		_story["show"] = GameStory.SHOWS.keys()[i]
		_refresh()
		parts_changed.emit())
	top.add_child(_show_pick)
	var speed := Label.new()
	speed.text = "Speed"
	_speed_box.add_child(speed)
	for id in GameStory.SPEEDS:
		_speed_pick.add_item(id.capitalize())
	_speed_pick.focus_mode = Control.FOCUS_NONE
	_speed_pick.item_selected.connect(func(i):
		_story["speed"] = GameStory.SPEEDS.keys()[i]
		_edited())
	_speed_box.add_child(_speed_pick)
	top.add_child(_speed_box)
	left.add_child(top)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.custom_minimum_size.x = 520
	_hint.add_theme_color_override("font_color", StudioTheme.MUTED)
	left.add_child(_hint)
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_rows)
	left.add_child(_scroll)
	_add.text = "+ Add line"
	_add.focus_mode = Control.FOCUS_NONE
	_add.pressed.connect(add_line)
	left.add_child(_add)
	_viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport)
	_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_preview.tooltip_text = "The text as players see it. Click to go on."
	_preview.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			_press = e.pressed)
	columns.add_child(_preview)
	visibility_changed.connect(func():
		_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if visible else SubViewport.UPDATE_DISABLED
		if not visible:
			_drop_view())


func open(document: Dictionary, id: String) -> void:
	_document = document
	_story = GameStory.find(document["definition"], id)
	_shown = 0
	_name.text = _story["name"]
	_refresh()
	popup_centered(Vector2i(960, 500))


func add_line() -> void:
	var lines: Array = _story["lines"]
	var line := GameStory.new_line()
	# In a conversation, the one who spoke before the last line answers.
	if lines.size() > 1:
		line["who"] = lines[-2]["who"]
		line["name"] = lines[-2]["name"]
	line["text"] = ""
	lines.append(line)
	_shown = lines.size() - 1
	_refresh()
	_rows.get_child(-1).find_children("*", "TextEdit", true, false)[0].grab_focus()
	await get_tree().process_frame
	_scroll.ensure_control_visible(_rows.get_child(-1))
	changed.emit()


func _edited() -> void:
	_show_preview()
	changed.emit()


func _refresh() -> void:
	_show_pick.select(GameStory.SHOWS.keys().find(_story["show"]))
	_speed_pick.select(GameStory.SPEEDS.keys().find(_story["speed"]))
	_speed_box.visible = GameStory.is_ticker(_story)
	_hint.text = "The lines run across the screen one after the other, and the game goes on." if GameStory.is_ticker(_story) \
		else "The game waits until the player has clicked all lines away. A bubble points at its speaker, or shows a picture if the speaker is not on the screen."
	var def: Dictionary = _document["definition"]
	_speakers = [{"who": "", "label": "Narrator"}, {"who": "player", "label": "Player"}]
	var enemies := ShooterBlocks.enemy_catalog(def)
	for id in enemies:
		_speakers.append({"who": id, "label": enemies[id]["label"]})
	for npc in GameNpcs.of(def):
		_speakers.append({"who": npc["id"], "label": npc["name"]})
	for sprite in sprites_provider.call():
		_speakers.append({"who": sprite["sprite_id"], "label": sprite["title"], "sprite": sprite})
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	for i in _story["lines"].size():
		_rows.add_child(_row(i))
	_add.disabled = _story["lines"].size() >= GameStory.MAX_LINES
	_show_preview()


func _row(i: int) -> Control:
	var lines: Array = _story["lines"]
	var line: Dictionary = lines[i]
	var row := VBoxContainer.new()
	var top := HBoxContainer.new()
	row.add_child(top)
	var who := OptionButton.new()
	for s in _speakers:
		who.add_item(s["label"])
	# A speaker that is gone shows as no choice; the problems panel says why.
	who.select(_speakers.find_custom(func(s): return s["who"] == line["who"]))
	who.focus_mode = Control.FOCUS_NONE
	who.fit_to_longest_item = false
	who.clip_text = true
	who.custom_minimum_size.x = 130
	who.tooltip_text = "Who says this"
	who.item_selected.connect(func(k):
		_shown = i
		set_speaker(i, _speakers[k]))
	top.add_child(who)
	var name := LineEdit.new()
	name.text = line["name"]
	name.placeholder_text = "Name to show (optional)"
	name.max_length = GameStory.MAX_NAME
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name.text_changed.connect(func(t):
		line["name"] = t
		_shown = i
		_edited())
	top.add_child(name)
	for move in [["Up", -1, i == 0], ["Down", 1, i == lines.size() - 1]]:
		var b := _small(move[0], func():
			lines.remove_at(i)
			lines.insert(i + move[1], line)
			_shown = i + move[1]
			_refresh()
			changed.emit())
		b.disabled = move[2]
		top.add_child(b)
	var gone := _small("x", func():
		lines.remove_at(i)
		_shown = maxi(0, i - 1)
		_refresh()
		parts_changed.emit())
	gone.disabled = lines.size() == 1
	top.add_child(gone)
	var text := speech_edit(line["text"], func(t):
		line["text"] = t
		_shown = i
		_edited())
	text.focus_entered.connect(func():
		if _shown != i:
			_shown = i
			_show_preview())
	row.add_child(text)
	return row


## A field for what someone says. [param on_change] gets the new text.
static func speech_edit(start: String, on_change: Callable) -> TextEdit:
	var text := TextEdit.new()
	text.text = start
	text.placeholder_text = "What is said (up to %d letters)" % GameStory.MAX_TEXT
	text.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	text.custom_minimum_size.y = 58
	text.text_changed.connect(func():
		if text.text.length() > GameStory.MAX_TEXT:
			var at := text.get_caret_column()
			var on := text.get_caret_line()
			text.text = text.text.left(GameStory.MAX_TEXT)
			text.set_caret_line(on)
			text.set_caret_column(at)
		on_change.call(text.text))
	return text


func _small(label: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = label
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_press)
	return b


## Lets one of the speakers in the pickers say line [param i]. A name nobody
## changed goes with the speaker.
func set_speaker(i: int, speaker: Dictionary) -> void:
	var line: Dictionary = _story["lines"][i]
	var before := _speakers.find_custom(func(s): return s["who"] == line["who"])
	var had: String = _speakers[before]["label"] if before >= 0 else ""
	if line["name"] in ["", had]:
		line["name"] = speaker["label"] if not speaker["who"] in ["", "player"] else ""
	line["who"] = speaker["who"]
	if speaker.has("sprite"):
		store_sprite.call(speaker["sprite"])
	_refresh()
	parts_changed.emit()


# --- Preview ------------------------------------------------------------------------

func _show_preview() -> void:
	_drop_view()
	var def: Dictionary = _document["definition"]
	var frame := ScrollFrame.new(def)
	var art := GameArt.new(def, _document.get("assets", {}))
	var screen := frame.screen_size()
	_viewport.size = Vector2i(screen)
	_preview.custom_minimum_size = screen * PREVIEW_SCALE
	_preview.texture = _viewport.get_texture()
	_scene = Scene.new()
	_scene.art = art
	_scene.frame = frame
	_viewport.add_child(_scene)
	if GameStory.is_ticker(_story):
		_view = TickerView.new()
		_view.setup(_story, screen, 27.0 if _story["show"] == "top" and frame.walking else (14.0 if _story["show"] == "top" else screen.y - TickerView.HEIGHT))
	else:
		_view = StoryView.new()
		_view.setup({"lines": _story["lines"].slice(_shown)}, art, screen, func(who):
			_scene.who = who
			_scene.queue_redraw()
			return _scene.place())
	_viewport.add_child(_view)


func _drop_view() -> void:
	# At once, or it would draw what is gone.
	if _view:
		_view.free()
		_scene.free()
	_view = null
	_scene = null


func _physics_process(_delta: float) -> void:
	if _view == null or not visible:
		return
	if _view is TickerView:
		_view.step()
	else:
		_view.step({"click": _press})
	if _view.done and not (_view is StoryView and _view._lines.is_empty()):
		if _view is StoryView:
			_shown = 0
		_show_preview()
