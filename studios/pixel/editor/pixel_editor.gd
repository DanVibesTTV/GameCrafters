class_name PixelEditor
extends Control
## GameCrafters: PixelStudio. A pixel-art editor for sprites that every studio
## can use.
##
## Draw pixel by pixel with any color from the wheel, or keep to one of the
## 16-color palettes. Up to four frames make a small animation. Saved sprites
## show up in the Arcade editor's "My sprites", where each gets its role: an
## enemy, a block type or the player's ship.
##
## A sprite can also have states, shown as "frame types": extra frames for moving
## and turning, or for the moves of a fighter. They are optional, and what is not
## drawn shows the idle frames.
##
## A stage is a big picture for the background of a beat 'em up. Its frame types
## are layers, which are shown together.
##
## A reference image (see [ReferenceImage]) can be laid under or over the drawing.
## It stays when the frame, the layer or the sprite changes, until it is closed.

const STUDIO_NAME := "PixelStudio"
const MAX_UNDO := 100
const TOOLS := [
	["pencil", "Pencil (B)", "Draw pixels. Right click erases."],
	["eraser", "Eraser (E)", "Make pixels see-through"],
	["box", "Box (R)", "Drag a filled rectangle. Right button erases one."],
	["fill", "Fill (G)", "Fill an area of one color. Right click clears it."],
	["pick", "Color picker (I)", "Take a color from the drawing or the reference image"],
]
const TOOL_KEYS := {KEY_B: "pencil", KEY_E: "eraser", KEY_R: "box", KEY_G: "fill", KEY_I: "pick"}
const STATE_TIPS := {
	"idle": "What the sprite shows when it stands still, and whenever another type is missing",
	"forward": "Optional: moving forward. Ships fly up, or to the right in a side-scroller. Enemies there come towards the ship.",
	"back": "Optional: moving backward",
	"left": "Optional: moving to its left side. In a side-scroller this is up.",
	"right": "Optional: moving to its right side. In a side-scroller this is down.",
	"turn": "Optional: turning on the spot, in Wave Survival",
	"walk": "Walking. 2 to 4 steps that repeat. The fighter turns around by itself.",
	"jump": "In the air. With several frames, the first goes up and the last comes down.",
	"punch": "Jab, hook, uppercut and pipe, and the normal attack of enemies. Frame 1 winds up, frame 2 is the hit, the rest pulls back.",
	"kick": "Kick, knee, leg sweep and spin kick. Frame 1 winds up, frame 2 is the hit, the rest pulls back. If missing: Punch.",
	"jump_kick": "Hitting in the air. If missing: Kick, then Jump.",
	"special": "The special attack, and the ground slam of a brute or boss. Frame 1 winds up, frame 2 is the hit. If missing: Kick or Punch.",
	"hold": "Holding an enemy after a grab",
	"throw": "Throwing an enemy, or a bottle. Frame 1 lifts, frame 2 lets go. If missing: Punch.",
	"hurt": "Taking a hit, and being held by the player",
	"fall": "Knocked down. The last frame lies on the floor, those before it fly through the air.",
	"rise": "Getting back up",
	"win": "The player's pose after winning the game",
}
const STAGE_TIPS := {
	"sky": "Far away: the sky, and a skyline or the sea. It passes slowly. Optional.",
	"wall": "The houses or walls right behind the fighters. Leave gaps where the background should show. Optional.",
	"idle": "The floor everyone walks on, below the upper line. Fighters stay between the lines. Every stage has it.",
	"front": "In front of the fighters: lamps, railings, plants. It fades where someone is behind it. Optional.",
}
const BRUSHES := [1, 2, 4, 8, 16]
const FIGHTER_IDLE_TIP := "Standing still. The game shows this for every frame type you leave out, and leans it into the moves."
const SIZES := [8, 16, 24, 32, 48, 64]
const MAX_SWATCHES := 32

## The sprite's details. The pictures are in [member states] until it is saved.
var sprite: Dictionary
## State -> its frames. Always has SpriteFormat.IDLE.
var states := {}
## The state that is being drawn.
var state := SpriteFormat.IDLE
## The frames of [member state].
var frames: Array[Image]:
	get: return states[state]
var frame := 0
var dirty := false

var _canvas: PixelCanvas
var document_bar := StudioBar.new()
var _title_label: Label
var _status: Label
var _title_edit: LineEdit
var _tags_edit: LineEdit
var _tool_buttons := {}
var _wheel: ColorPicker
var _palette_pick: OptionButton
var _swatches: GridContainer
var _swatch_label: Label
var _fit_button: Button
var _width_pick: OptionButton
var _height_pick: OptionButton
var _frames_box: HBoxContainer
var _add_frame_button: Button
var _states_box: HFlowContainer
var _states_label: Label
var _state_tip: Label
var _use_pick: OptionButton
var _new_menu: PopupMenu
var _remove_state_button: Button
var _delete_frame_button: Button
var _onion: CheckBox
var _fps: SpinBox
var _preview: TextureRect
var _preview_small: TextureRect
var _native_label: Label
var _preview_textures: Array[ImageTexture] = []
var _preview_time := 0.0
var _problems: Label
var _open_dialog: AcceptDialog
var _open_list: ItemList
var _help: PixelHelp
var _confirm: ConfirmationDialog
var _file_dialog: FileDialog
var _reference_dialog: FileDialog
## The settings of the reference image, shown while there is one.
var _reference_bar: Control
var _reference_mode := {}
var _reference_opacity: HSlider
var _reference_shape: CheckBox
var _reference_front: CheckBox
var _zoom_label: Label
## Shown for animated sprites only, and for stages only.
var _sprite_only: Array[Control] = []
var _stage_only: Array[Control] = []
var _other_layers: CheckBox
var _repeats: CheckBox
## The last picture data of each frame, so undo steps share what did not change.
var _last_data := {}
## Pictures already turned into text: [state, frame] -> [data, text].
var _texts := {}
var _undo: Array = []
var _redo: Array = []
var _before_stroke: Dictionary
var _js_import_callback  # JavaScriptObject, kept alive while the browser file picker is open


func _ready() -> void:
	_build_ui()
	_open_sprite(StarterSprite.build(), "This slime is a starter. Change it and press Save, or press New.")


# --- Sprite ------------------------------------------------------------------------

func _new_sprite() -> void:
	_open_sprite(SpriteFormat.new_sprite(), "New sprite.")


func _show_new_menu() -> void:
	var button: Control = document_bar.actions.get_node("New")
	_new_menu.position = Vector2i(button.get_screen_position() + Vector2(0, button.size.y))
	_new_menu.popup()


## An empty canvas for a fighter, with the frame types of one.
func _new_fighter() -> void:
	var s := SpriteFormat.new_sprite("Untitled fighter", 48, 48)
	s["use"] = SpriteFormat.FIGHTER
	_open_sprite(s, "New fighter. Draw it facing right, standing at the bottom.")


func _new_from_template() -> void:
	_open_sprite(FighterTemplate.build(), "The built-in fighter, with every frame type. Repaint it, or remove what you don't need.")


func _new_stage() -> void:
	_open_sprite(StageTemplate.empty(), "New stage. Draw the street first, then add the other layers.")


func _new_stage_from(look: String) -> void:
	_open_sprite(StageTemplate.build(look), "The built-in look \"%s\" in layers. Repaint what you like." % BrawlerBlocks.LOOKS[look])


func is_stage() -> bool:
	return sprite["use"] == SpriteFormat.STAGE


func _open_sprite(p_sprite: Dictionary, status: String) -> void:
	sprite = p_sprite.duplicate(true)
	states = {SpriteFormat.IDLE: SpriteFormat.images(sprite)}
	for s in sprite["states"]:
		states[s] = SpriteFormat.images(sprite, s)
	sprite.erase("frames")
	sprite.erase("states")
	state = SpriteFormat.IDLE
	frame = 0
	_undo.clear()
	_redo.clear()
	_last_data.clear()
	_texts.clear()
	_canvas.fit()
	_title_edit.text = sprite["title"]
	_tags_edit.text = ", ".join(PackedStringArray(sprite.get("tags", [])))
	_load_into_ui()
	_set_color(_canvas.color)
	_validate()
	dirty = false
	_refresh_title()
	_set_status(status)


## The whole sprite as it is saved.
func to_document() -> Dictionary:
	var doc := sprite.duplicate(true)
	doc["frames"] = _to_text(doc, SpriteFormat.IDLE)
	doc["states"] = {}
	for s: String in SpriteFormat.STATES:
		if states.has(s):
			doc["states"][s] = _to_text(doc, s)
	return doc


## The frames of a state as they are saved. Only what changed is packed again:
## this runs after every stroke, and a stage has big pictures.
func _to_text(doc: Dictionary, of: String) -> Array:
	var out := []
	for i in states[of].size():
		var data: PackedByteArray = states[of][i].get_data()
		var known: Array = _texts.get([of, i], [])
		if known.is_empty() or known[0] != data:
			known = [data, SpriteFormat.frame_text(doc, states[of][i])]
			_texts[[of, i]] = known
		out.append(known[1])
	return out


func _load_into_ui() -> void:
	_fps.set_value_no_signal(int(sprite["fps"]))
	_palette_pick.select(maxi(0, _palette_pick.get_item_index(SpritePalettes.PALETTES.keys().find(sprite["palette"]) + 1)))
	_select_size(_width_pick, int(sprite["width"]))
	_select_size(_height_pick, int(sprite["height"]))
	_height_pick.disabled = is_stage()
	_use_pick.select(SpriteFormat.USES.keys().find(sprite["use"]))
	# A stage is much bigger than the others, so neither turns into the other.
	_use_pick.disabled = is_stage()
	_use_pick.set_item_disabled(SpriteFormat.USES.keys().find(SpriteFormat.STAGE), not is_stage())
	for c in _sprite_only:
		c.visible = not is_stage()
	for c in _stage_only:
		c.visible = is_stage()
	_canvas.repeats = is_stage() and _repeats.button_pressed
	_canvas.guides = {StageArt.WALL: "Wall meets street", BrawlerFormat.FLOOR_BOTTOM: "Fighters stay above"} if is_stage() else {}
	_refresh_frames()


## Offers the frame types of another use. What is drawn stays.
func _on_use_selected(use: String) -> void:
	if use == sprite["use"]:
		return
	_snapshot()
	sprite["use"] = use
	_refresh_states()
	_changed()


func _changed() -> void:
	dirty = true
	_refresh_title()
	_validate()


func _validate() -> PackedStringArray:
	var errors := SpriteFormat.validate(to_document())
	_problems.text = "\n".join(errors) if not errors.is_empty() \
		else "No problems. Save it, then pick it as the look of a segment in a Beat 'em up." if is_stage() \
		else "No problems. Save it, then pick it as the look of a part or picture on your table." if Edition.pinball \
		else "No problems. Saved sprites can be used in the Arcade editor under My sprites."
	_problems.add_theme_color_override("font_color", Color("7ae582") if errors.is_empty() else Color("ff7b7b"))
	return errors


func _refresh_title() -> void:
	_title_label.text = "%s  ·  %s%s" % [STUDIO_NAME, "* " if dirty else "", sprite["title"]]


func has_unsaved() -> bool:
	return dirty


func _set_status(text: String) -> void:
	_status.text = text


# --- Undo --------------------------------------------------------------------------

func _state() -> Dictionary:
	return {"use": sprite["use"], "width": sprite["width"], "height": sprite["height"], "fps": sprite["fps"], "palette": sprite["palette"],
		"frame": frame, "state": state, "states": _shared_data()}


## The pixels of all frames. Those that are as before share their memory.
func _shared_data() -> Dictionary:
	var out := {}
	for s in states:
		out[s] = []
		for i in states[s].size():
			var data: PackedByteArray = states[s][i].get_data()
			if _last_data.get([s, i]) == data:
				data = _last_data[[s, i]]
			_last_data[[s, i]] = data
			out[s].append(data)
	return out


## The frames of all states.
func _all_frames() -> Array[Image]:
	var out: Array[Image] = []
	for s in states:
		out.append_array(states[s])
	return out


func _snapshot(before: Dictionary = _state()) -> void:
	_undo.append(before)
	if _undo.size() > MAX_UNDO:
		_undo.pop_front()
	_redo.clear()


func _undo_step(from: Array, to: Array, what: String) -> void:
	if from.is_empty():
		_set_status("Nothing to %s." % what)
		return
	to.append(_state())
	var back: Dictionary = from.pop_back()
	var size_before := _canvas_size()
	for key in ["use", "width", "height", "fps", "palette"]:
		sprite[key] = back[key]
	_move_reference_along(size_before)
	states.clear()
	for s in back["states"]:
		var images: Array[Image] = []
		for data in back["states"][s]:
			images.append(Image.create_from_data(int(back["width"]), int(back["height"]), false, Image.FORMAT_RGBA8, data))
		states[s] = images
	state = back["state"]
	frame = back["frame"]
	_load_into_ui()
	_changed()
	_set_status("%s." % what.capitalize())


func _on_stroke_finished(changed: bool) -> void:
	if not changed:
		return
	_snapshot(_before_stroke)
	_refresh_frames()
	_changed()


# --- Tools and colors ----------------------------------------------------------------

func _set_tool(tool: String) -> void:
	_canvas.tool = tool
	_tool_buttons[tool].button_pressed = true
	_set_adjusting(false)


## Uses [param color] for drawing. With a palette on, its closest color is used.
func _set_color(color: Color) -> void:
	color.a = 1.0
	_canvas.color = SpritePalettes.nearest(sprite["palette"], color)
	_wheel.color = _canvas.color
	_refresh_swatches()


func _on_wheel_color(color: Color) -> void:
	# The wheel keeps its own position while dragging; only the drawing color snaps.
	_canvas.color = SpritePalettes.nearest(sprite["palette"], Color(color, 1.0))
	if _canvas.tool in ["eraser", "pick"]:
		_set_tool("pencil")
	_refresh_swatches()


func _on_color_picked(color: Color) -> void:
	_set_color(color)
	_set_tool("pencil")


func _on_palette_selected(i: int) -> void:
	_snapshot()
	sprite["palette"] = "" if i == 0 else SpritePalettes.PALETTES.keys()[i - 1]
	_set_color(_canvas.color)
	_changed()


## Colors in the drawing, in the order they appear.
func _used_colors() -> Array[Color]:
	var seen := {}
	# Of a stage, the colors of the layer come first: there are only so many swatches.
	for img in frames + _all_frames() if is_stage() else _all_frames():
		var last := 0
		for v in img.get_data().to_int32_array():
			if v != last:
				seen[v] = true
				last = v
	var out: Array[Color] = []
	for v: int in seen:
		if (v >> 24) & 255 > 0:
			out.append(Color8(v & 255, (v >> 8) & 255, (v >> 16) & 255, (v >> 24) & 255))
	return out


## The palette's colors, or without a palette the colors already in the drawing.
func _refresh_swatches() -> void:
	for c in _swatches.get_children():
		_swatches.remove_child(c)
		c.queue_free()
	var palette := SpritePalettes.colors(sprite["palette"])
	var used := _used_colors()
	var limited := not palette.is_empty()
	_swatch_label.text = "Colors in this drawing"
	_swatch_label.visible = not limited
	var allowed := palette.map(func(c): return c.to_rgba32())
	_fit_button.visible = limited and used.any(func(c): return not c.to_rgba32() in allowed)
	for c: Color in (palette if limited else used.slice(0, MAX_SWATCHES)):
		var b := Button.new()
		b.custom_minimum_size = Vector2(28, 24)
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = "#" + c.to_html(false)
		var style := StyleBoxFlat.new()
		style.bg_color = c
		if c.to_rgba32() == _canvas.color.to_rgba32():
			style.set_border_width_all(3)
			style.border_color = Color.WHITE if c.get_luminance() < 0.6 else Color("ef476f")
		for look in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(look, style)
		b.pressed.connect(func():
			_set_color(c)
			if _canvas.tool in ["eraser", "pick"]:
				_set_tool("pencil"))
		_swatches.add_child(b)


## Repaints the drawing with the closest colors of the palette.
func _fit_to_palette() -> void:
	_snapshot()
	var nearest := {}
	for img in _all_frames():
		for y in img.get_height():
			for x in img.get_width():
				var c := img.get_pixel(x, y)
				if c.a > 0.0:
					var key := c.to_rgba32()
					if not nearest.has(key):
						nearest[key] = SpritePalettes.nearest(sprite["palette"], c)
					img.set_pixel(x, y, nearest[key])
	_refresh_frames()
	_changed()
	_set_status("The drawing now uses only palette colors. Undo with Ctrl+Z.")


# --- Size and frames -------------------------------------------------------------------

func _select_size(pick: OptionButton, value: int) -> void:
	pick.clear()
	for s in SpriteFormat.STAGE_WIDTHS if is_stage() else SIZES:
		pick.add_item(str(s), s)
	# A sprite from elsewhere can have a size that is not in the list.
	if pick.get_item_index(value) < 0:
		pick.add_item(str(value), value)
	pick.select(pick.get_item_index(value))


func _on_size_selected() -> void:
	resize_canvas(_width_pick.get_selected_id(), _height_pick.get_selected_id())


## Changes the canvas size and keeps the drawing in the middle.
func resize_canvas(width: int, height: int) -> void:
	if width == int(sprite["width"]) and height == int(sprite["height"]):
		return
	var art := SpriteFormat.art_rect(_all_frames())
	_snapshot()
	for s in states:
		for i in states[s].size():
			var old: Image = states[s][i]
			var img := SpriteFormat.new_image(width, height)
			if is_stage():  # it repeats, so a wider one goes on with the same picture
				for x in range(0, width, old.get_width()):
					img.blit_rect(old, Rect2i(Vector2i.ZERO, old.get_size()), Vector2i(x, 0))
			else:
				img.blit_rect(old, Rect2i(Vector2i.ZERO, old.get_size()), (Vector2i(width, height) - old.get_size()) / 2)
			states[s][i] = img
	var size_before := _canvas_size()
	sprite["width"] = width
	sprite["height"] = height
	_move_reference_along(size_before)
	_canvas.fit()
	_load_into_ui()
	_changed()
	var cut := art.has_area() and (SpriteFormat.art_rect(_all_frames()).size.x < art.size.x or SpriteFormat.art_rect(_all_frames()).size.y < art.size.y)
	_set_status("Canvas is now %d x %d.%s" % [width, height, " Part of the drawing was cut off; Ctrl+Z brings it back." if cut else ""])


func _canvas_size() -> Vector2i:
	return Vector2i(int(sprite["width"]), int(sprite["height"]))


## Keeps the reference image at the same place of the drawing, which stays in the
## middle when the canvas changes its size. A stage stays at the left.
func _move_reference_along(size_before: Vector2i) -> void:
	if _canvas.reference and not is_stage():
		_canvas.reference.rect.position += Vector2((_canvas_size() - size_before) / 2)


func _show_frame(i: int) -> void:
	frame = i
	_refresh_frames()


## Adds a copy of the current frame after it, ready to be changed.
func _add_frame() -> void:
	if frames.size() >= SpriteFormat.MAX_FRAMES:
		return
	_snapshot()
	frames.insert(frame + 1, frames[frame].duplicate())
	frame += 1
	_refresh_frames()
	_changed()


func _delete_frame() -> void:
	if frames.size() <= 1:
		return
	_snapshot()
	frames.remove_at(frame)
	frame = mini(frame, frames.size() - 1)
	_refresh_frames()
	_changed()


func _move_frame(by: int) -> void:
	var to := frame + by
	if to < 0 or to >= frames.size():
		return
	_snapshot()
	var img: Image = frames.pop_at(frame)
	frames.insert(to, img)
	frame = to
	_refresh_frames()
	_changed()


func _clear_frame() -> void:
	_snapshot()
	frames[frame].fill(PixelCanvas.CLEAR)
	_refresh_frames()
	_changed()


## Mirrors every frame of the state, for example to make "Right" from "Left".
func _flip_frames() -> void:
	_snapshot()
	for img in frames:
		img.flip_x()
	_refresh_frames()
	_changed()


## Goes to a state. One the sprite does not have yet starts as a copy of what is
## shown now, ready to be changed.
func _show_state(id: String) -> void:
	if not states.has(id):
		_snapshot()
		var copy: Array[Image] = []
		for img in frames:
			copy.append(SpriteFormat.new_image(img.get_width(), img.get_height()) if is_stage() else img.duplicate())
		states[id] = copy
		_changed()
		_set_status("A new layer: %s. Draw something on it, or remove it again." % SpriteFormat.STATES[id] if is_stage() else "\"%s\" starts as a copy. Change it. Games show it by themselves when the %s." % [SpriteFormat.STATES[id],
			"fighter does that" if sprite["use"] == SpriteFormat.FIGHTER else "sprite moves that way"])
	state = id
	frame = 0
	_refresh_frames()


func _remove_state() -> void:
	if state == SpriteFormat.IDLE:
		return
	_snapshot()
	states.erase(state)
	state = SpriteFormat.IDLE
	frame = 0
	_refresh_frames()
	_changed()


func _refresh_states() -> void:
	for c in _states_box.get_children():
		_states_box.remove_child(c)
		c.queue_free()
	var offered: Array = SpriteFormat.STATES_OF[sprite["use"]]
	# Frames drawn for another use stay in reach.
	for id: String in SpriteFormat.STAGE_LAYERS if is_stage() else [SpriteFormat.IDLE] + offered + SpriteFormat.STATES.keys().filter(func(s): return states.has(s) and not s in offered):
		var label := _name_of(id)
		var b := _button(label if states.has(id) else "+ " + label, func(): _show_state.call_deferred(id), _tip_of(id))
		b.toggle_mode = true
		b.button_pressed = id == state
		if not states.has(id):
			b.add_theme_color_override("font_color", StudioTheme.MUTED)
		_states_box.add_child(b)
	_remove_state_button.disabled = state == SpriteFormat.IDLE
	_state_tip.text = "%s: %s" % [_name_of(state), _tip_of(state)]
	_states_label.text = "Layers" if is_stage() else "Frame types"


func _name_of(id: String) -> String:
	return SpriteFormat.STATES.get(id, "Street" if is_stage() else "Idle")


func _tip_of(id: String) -> String:
	if is_stage():
		return STAGE_TIPS[id]
	return FIGHTER_IDLE_TIP if id == SpriteFormat.IDLE and sprite["use"] == SpriteFormat.FIGHTER else STATE_TIPS[id]


## Rebuilds everything that shows the pictures: canvas, strips, preview, swatches.
func _refresh_frames() -> void:
	_canvas.layers = _layers_around()
	_canvas.show_frame(frames[frame], frames[frame - 1] if _onion.button_pressed and frames.size() > 1 else null)
	_refresh_states()
	_preview_textures.clear()
	for img in [_whole_stage()] if is_stage() else frames:
		_preview_textures.append(ImageTexture.create_from_image(img))
	for c in _frames_box.get_children():
		_frames_box.remove_child(c)
		c.queue_free()
	var group := ButtonGroup.new()
	for i in 0 if is_stage() else frames.size():
		var b := Button.new()
		# Smaller with four frames, or the panel on the right leaves the screen.
		b.icon = SpriteSet.icon(frames[i], 64 if frames.size() < SpriteFormat.MAX_FRAMES else 48)
		b.text = str(i + 1)
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = i == frame
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = "Frame %d" % (i + 1)
		b.pressed.connect(func(): _show_frame.call_deferred(i))
		_frames_box.add_child(b)
	_add_frame_button.disabled = frames.size() >= SpriteFormat.MAX_FRAMES
	_delete_frame_button.disabled = frames.size() <= 1
	_preview_small.custom_minimum_size = Vector2.ZERO if is_stage() else Vector2(frames[0].get_size())
	_native_label.text = "1×  %d × %d" % [frames[0].get_width(), frames[0].get_height()]
	_refresh_swatches()
	_update_preview()


## The other layers of a stage, for the canvas. Those in front are faint, so
## they do not hide what is being drawn.
func _layers_around() -> Array:
	var out := []
	if is_stage() and _other_layers.button_pressed:
		var here := SpriteFormat.STAGE_LAYERS.find(state)
		for i in SpriteFormat.STAGE_LAYERS.size():
			var s: String = SpriteFormat.STAGE_LAYERS[i]
			if i != here and states.has(s):
				out.append([states[s][0], 0.3 if i > here else 0.6, i > here])
	return out


func _whole_stage() -> Image:
	var layers := {}
	for s in states:
		layers[s] = states[s][0]
	return SpriteFormat.stack(layers)


func _process(delta: float) -> void:
	_preview_time += delta
	_update_preview()


func _update_preview() -> void:
	var i := int(_preview_time * int(sprite["fps"])) % _preview_textures.size()
	if _preview.texture != _preview_textures[i]:
		_preview.texture = _preview_textures[i]
		_preview_small.texture = _preview_textures[i]


# --- Save, open, export, import ------------------------------------------------------

func _save() -> void:
	var errors := _validate()
	if not errors.is_empty():
		_set_status("Not saved: %s" % errors[0])
		return
	var doc := to_document()
	doc["version"] = int(doc["version"]) + 1
	var err := SpriteLibrary.save(doc)
	if err != OK:
		_set_status("Could not save (error %d)." % err)
		return
	sprite["version"] = doc["version"]
	dirty = false
	_refresh_title()
	_set_status("Saved \"%s\". %s" % [sprite["title"], "In Arcade, pick it as the look of a segment in a Beat 'em up." if is_stage() \
		else "In Pinball, select a part or a picture and pick it under Look." if Edition.pinball else "Use it in Arcade under My sprites."])


## Goes on with a copy, so the saved sprite stays as it is.
func _make_copy() -> void:
	sprite["sprite_id"] = SpriteFormat.new_id()
	sprite["version"] = 0
	sprite["title"] = ("%s copy" % sprite["title"]).left(SpriteFormat.MAX_TITLE)
	_title_edit.text = sprite["title"]
	_changed()
	_set_status("This is a copy now. Save to keep it next to the first one.")


func _show_open_dialog() -> void:
	_open_list.clear()
	for s in SpriteLibrary.list_saved():
		_open_list.add_item("%s   (%d x %d)" % [s["title"], s["width"], s["height"]], SpriteSet.icon(SpriteFormat.cover(s), 32))
		_open_list.set_item_metadata(_open_list.item_count - 1, s)
	for s in BuiltinSprites.all():
		_open_list.add_item("%s   (pre-made, opens a copy)" % s["title"], SpriteSet.icon(SpriteFormat.cover(s), 32))
		s["sprite_id"] = SpriteFormat.new_id()
		s["version"] = 0
		_open_list.set_item_metadata(_open_list.item_count - 1, s)
	if _open_list.item_count == 0:
		_open_list.add_item("No saved sprites yet.")
		_open_list.set_item_disabled(0, true)
	_open_dialog.popup_centered(Vector2i(520, 360))


func _open_selected() -> void:
	var sel := _open_list.get_selected_items()
	if sel.is_empty() or _open_list.get_item_metadata(sel[0]) == null:
		return
	var s: Dictionary = _open_list.get_item_metadata(sel[0])
	_open_dialog.hide()
	_ask_discard(func(): _open_sprite(s, "Opened \"%s\"." % s["title"]))


func _export() -> void:
	var errors := _validate()
	if not errors.is_empty():
		_set_status("Not exported: %s" % errors[0])
		return
	var bytes := SpriteLibrary.to_text(to_document()).to_utf8_buffer()
	var file_name := "%s.%s" % [_safe_name(sprite["title"]), SpriteFormat.EXTENSION]
	if OS.has_feature("web"):
		JavaScriptBridge.download_buffer(bytes, file_name, "application/json")
		_set_status("Exported %s to your downloads." % file_name)
		return
	_file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_file_dialog.current_file = file_name
	_file_dialog.set_meta("bytes", bytes)
	_file_dialog.popup_centered_ratio(0.6)


func _import() -> void:
	if OS.has_feature("web"):
		_web_pick_file(".gwsprite,.json", func(bytes: PackedByteArray, name: String):
			_ask_discard(func(): _import_text(bytes.get_string_from_utf8(), name)))
		return
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_file_dialog.popup_centered_ratio(0.6)


func _on_file_dialog_file(path: String) -> void:
	if _file_dialog.file_mode == FileDialog.FILE_MODE_SAVE_FILE:
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f == null:
			_set_status("Could not write %s." % path)
			return
		f.store_buffer(_file_dialog.get_meta("bytes"))
		f.close()
		_set_status("Exported to %s." % path)
	else:
		_ask_discard(func(): _import_text(FileAccess.get_file_as_string(path), path.get_file()))


func _import_text(text: String, name: String) -> void:
	var errors := PackedStringArray()
	var s := SpriteLibrary.from_text(text, errors)
	if not errors.is_empty():
		_set_status("Could not open %s: %s" % [name, " ".join(errors)])
		return
	_open_sprite(s, "Imported \"%s\". Save to keep it." % s["title"])
	dirty = true
	_refresh_title()


## Browser file picker (itch.io cannot store player files, so sprites travel as files).
## Calls [param done] with the file's bytes and name.
func _web_pick_file(accept: String, done: Callable) -> void:
	_js_import_callback = JavaScriptBridge.create_callback(func(args: Array):
		done.call(JavaScriptBridge.js_buffer_to_packed_byte_array(args[0]), String(args[1])))
	JavaScriptBridge.get_interface("window").gcSpriteImportCallback = _js_import_callback
	JavaScriptBridge.eval("""
		(function () {
			var input = document.createElement('input');
			input.type = 'file';
			input.accept = %s;
			input.onchange = function () {
				var file = input.files[0];
				if (!file) { return; }
				var reader = new FileReader();
				reader.onload = function () { window.gcSpriteImportCallback(reader.result, file.name); };
				reader.readAsArrayBuffer(file);
			};
			input.click();
		})();
	""" % JSON.stringify(accept), true)


# --- Reference image -------------------------------------------------------------------

func _pick_reference() -> void:
	if OS.has_feature("web"):
		_web_pick_file(".png,.jpg,.jpeg,image/png,image/jpeg", _load_reference)
		return
	_reference_dialog.popup_centered_ratio(0.6)


## Lays a PNG or JPEG over the drawing, ready to be moved. It takes the place of
## the one before.
func _load_reference(bytes: PackedByteArray, name: String) -> void:
	var errors := PackedStringArray()
	var reference := ReferenceImage.from_file(bytes, errors)
	if reference == null:
		_set_status("Could not load %s: %s" % [name, " ".join(errors)])
		return
	reference.fit(_canvas_size())
	reference.opacity = _reference_opacity.value / 100.0
	reference.keep_shape = _reference_shape.button_pressed
	reference.in_front = _reference_front.button_pressed
	_canvas.reference = reference
	_reference_bar.show()
	_reference_mode[true].button_pressed = true
	_set_status("Drag the image to move it, and its corners or edges to scale it. Then press Draw.")


## Adjusting has the image on top and lets the mouse move it. Otherwise it is
## locked, and the mouse draws.
func _set_adjusting(on: bool) -> void:
	if _canvas.reference == null or _canvas.reference.adjusting == on:
		return
	_canvas.reference.adjusting = on
	_canvas.reference = _canvas.reference  # lets go of the mouse
	_reference_mode[on].button_pressed = true
	_set_status("Drag the image to move it, and its corners or edges to scale it. Then press Draw." if on \
		else "The reference image is locked. It is only for you and never part of the sprite.")


func _fit_reference() -> void:
	_canvas.reference.fit(_canvas_size())
	_canvas.queue_redraw()


func _close_reference() -> void:
	_canvas.reference = null
	_reference_bar.hide()
	_set_status("Reference image closed. Your drawing stays as it is.")


func _ask_discard(then: Callable) -> void:
	if not dirty:
		then.call()
		return
	for c in _confirm.confirmed.get_connections():
		_confirm.confirmed.disconnect(c["callable"])
	_confirm.confirmed.connect(then, CONNECT_ONE_SHOT)
	_confirm.popup_centered()


static func _safe_name(title: String) -> String:
	var out := ""
	for ch in title.to_lower():
		out += ch if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") else "-"
	out = out.trim_prefix("-").trim_suffix("-")
	return out if not out.is_empty() else "sprite"


# --- UI construction -------------------------------------------------------------------

func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color("101225")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 0)
	add_child(root)
	root.add_child(_build_top_bar())
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)
	_canvas = PixelCanvas.new()
	_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas.stroke_started.connect(func(): _before_stroke = _state())
	_canvas.stroke_finished.connect(_on_stroke_finished)
	_canvas.color_picked.connect(_on_color_picked)
	body.add_child(_scrolled(_build_left_panel()))
	var middle := VBoxContainer.new()
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_reference_bar = _build_reference_bar()
	middle.add_child(_reference_bar)
	middle.add_child(_canvas)
	_canvas.add_child(_build_zoom_buttons())
	var state_strip := _build_state_strip()
	state_strip.visible = not Edition.pinball  # tables show the idle frames only
	middle.add_child(state_strip)
	middle.add_child(_build_frame_strip())
	body.add_child(middle)
	body.add_child(_scrolled(_build_right_panel()))
	var status_bar := PanelContainer.new()
	_status = Label.new()
	status_bar.add_child(_margin(_status, 4))
	root.add_child(status_bar)
	_build_dialogs()


func _build_top_bar() -> Control:
	var row := document_bar.actions
	_title_label = document_bar.title
	row.add_child(_button("Undo", func(): _undo_step(_undo, _redo, "undo"), "Undo (Ctrl+Z)"))
	row.add_child(_button("Redo", func(): _undo_step(_redo, _undo, "redo"), "Redo (Ctrl+Y)"))
	row.add_child(VSeparator.new())
	_new_menu = PopupMenu.new()
	# Tables have no fighters or stages, so there is nothing to choose.
	var new_button := _button("New", func(): _ask_discard(_new_sprite), "Start a new sprite") if Edition.pinball \
		else _button("New", _show_new_menu, "Start a new sprite, fighter or stage")
	new_button.name = "New"
	row.add_child(new_button)
	_new_menu.add_item("Empty sprite: ship, enemy or block")
	_new_menu.add_item("Empty fighter for a Beat 'em up")
	_new_menu.add_item("Fighter with every frame type drawn")
	_new_menu.add_separator("Stage for a Beat 'em up")
	_new_menu.add_item("Empty stage")
	for look in BrawlerBlocks.LOOKS:
		_new_menu.add_item("From \"%s\"" % BrawlerBlocks.LOOKS[look])
	_new_menu.index_pressed.connect(func(i):
		var starts: Array[Callable] = [_new_sprite, _new_fighter, _new_from_template, Callable(), _new_stage]
		_ask_discard(starts[i] if i < starts.size() else _new_stage_from.bind(BrawlerBlocks.LOOKS.keys()[i - starts.size()])))
	add_child(_new_menu)
	row.add_child(_button("Open…", _show_open_dialog, "Open a saved sprite"))
	row.add_child(_button("Copy", _make_copy, "Turn this into a copy with its own name, for a variation"))
	row.add_child(_button("Save", _save, "Save this sprite (Ctrl+S). Saved sprites can be used in games."))
	row.add_child(VSeparator.new())
	row.add_child(_button("Export file", _export, "Download this sprite as a .gwsprite file to share"))
	row.add_child(_button("Import file", _import, "Open a .gwsprite file someone shared"))
	row.add_child(_button(" ? ", func(): _help.open(), "Help: which way to draw, sizes, states and keys"))
	return document_bar.finish()


func _build_left_panel() -> Control:
	var panel := VBoxContainer.new()
	panel.custom_minimum_size.x = 240
	panel.add_child(_heading("Tools"))
	var grid := GridContainer.new()
	grid.columns = 2
	panel.add_child(grid)
	var group := ButtonGroup.new()
	for t in TOOLS:
		var b := _button(t[1], func(): _set_tool(t[0]), t[2])
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = t[0] == "pencil"
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(b)
		_tool_buttons[t[0]] = b
	var brush_row := HBoxContainer.new()
	panel.add_child(brush_row)
	var brush_label := _dim_label("Brush")
	brush_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	brush_row.add_child(brush_label)
	var brush_pick := OptionButton.new()
	brush_pick.focus_mode = Control.FOCUS_NONE
	brush_pick.tooltip_text = "Size of the pencil and the eraser"
	for b in BRUSHES:
		brush_pick.add_item("%d px" % b)
	brush_pick.item_selected.connect(func(i): _canvas.brush = BRUSHES[i])
	brush_row.add_child(brush_pick)
	panel.add_child(_button("Reference image…", _pick_reference, "Lay a PNG or JPEG from your computer under your drawing, to trace it. It is never part of the sprite."))
	panel.add_child(_heading("Color"))
	_wheel = ColorPicker.new()
	_wheel.picker_shape = ColorPicker.SHAPE_HSV_WHEEL
	_wheel.edit_alpha = false
	_wheel.can_add_swatches = false
	_wheel.presets_visible = false
	_wheel.color_modes_visible = false
	_wheel.sliders_visible = false
	_wheel.sampler_visible = false
	_wheel.add_theme_constant_override("sv_width", 200)
	_wheel.add_theme_constant_override("sv_height", 200)
	_wheel.color_changed.connect(_on_wheel_color)
	panel.add_child(_wheel)
	_palette_pick = OptionButton.new()
	_palette_pick.focus_mode = Control.FOCUS_NONE
	_palette_pick.tooltip_text = "Keep to 16 colors, so all sprites of a game match. The wheel then picks the closest palette color."
	_palette_pick.add_item("Any color", 0)
	for id in SpritePalettes.PALETTES:
		_palette_pick.add_item("Palette: %s" % SpritePalettes.PALETTES[id]["label"])
	_palette_pick.item_selected.connect(_on_palette_selected)
	panel.add_child(_palette_pick)
	_swatch_label = _dim_label("")
	panel.add_child(_swatch_label)
	_swatches = GridContainer.new()
	_swatches.columns = 8
	_swatches.add_theme_constant_override("h_separation", 2)
	_swatches.add_theme_constant_override("v_separation", 2)
	panel.add_child(_swatches)
	_fit_button = _button("Fit drawing to palette", _fit_to_palette, "This drawing has colors outside the palette. Repaint them with the closest palette colors.")
	panel.add_child(_fit_button)
	return panel


## Above the canvas, while there is a reference image.
func _build_reference_bar() -> Control:
	var row := HFlowContainer.new()
	var group := ButtonGroup.new()
	for mode in [[true, "Adjust", "Image on top: drag it to move it, drag its corners or edges to scale it. Arrow keys move it by one pixel."],
			[false, "Draw", "Image locked behind your pixels, so you can draw on it"]]:
		var b := _button(mode[1], func(): _set_adjusting(mode[0]), mode[2])
		b.toggle_mode = true
		b.button_group = group
		row.add_child(b)
		_reference_mode[mode[0]] = b
	var label := Label.new()
	label.text = "Opacity"
	row.add_child(label)
	_reference_opacity = HSlider.new()
	_reference_opacity.min_value = 5
	_reference_opacity.value = 50
	_reference_opacity.custom_minimum_size.x = 100
	_reference_opacity.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_reference_opacity.focus_mode = Control.FOCUS_NONE
	_reference_opacity.tooltip_text = "How strongly the reference image shows"
	_reference_opacity.value_changed.connect(func(v):
		_canvas.reference.opacity = v / 100.0
		_canvas.queue_redraw())
	row.add_child(_reference_opacity)
	_reference_shape = _check(row, "Keep proportions", true, "Scaling keeps the image's shape. Without it, you can stretch the image.", func(on):
		_canvas.reference.keep_shape = on)
	_reference_front = _check(row, "Stay in front", false, "Keeps the image over your pixels while you draw, for tracing over what is already there", func(on):
		_canvas.reference.in_front = on
		_canvas.queue_redraw())
	row.add_child(_button("Fit image", _fit_reference, "Put the whole image back into the canvas, with its own proportions"))
	row.add_child(_button("Close", _close_reference, "Take the reference image away. Your drawing stays."))
	var bar := _margin(row, 4)
	bar.hide()
	return bar


## Over the corner of the canvas: smaller, the zoom, bigger, and fit.
func _build_zoom_buttons() -> Control:
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 6)
	row.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	row.add_child(_button("-", func(): _canvas.zoom_by(-1), "Smaller (mouse wheel, or the - key)"))
	_zoom_label = Label.new()
	_zoom_label.custom_minimum_size.x = 34
	_zoom_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(_zoom_label)
	row.add_child(_button("+", func(): _canvas.zoom_by(1), "Bigger (mouse wheel, or the + key)"))
	row.add_child(_button("Fit", func(): _canvas.fit(), "Show the whole picture (0 key). Drag with the middle mouse button, or hold Space and drag, to move around."))
	_canvas.draw.connect(func(): _zoom_label.text = "%dx" % _canvas.zoom() if _canvas.image else "")
	return row


func _build_state_strip() -> Control:
	var row := HBoxContainer.new()
	_states_label = Label.new()
	_states_label.tooltip_text = "Optional pictures for moving, or for the moves of a fighter. A stage has layers instead."
	_states_label.mouse_filter = Control.MOUSE_FILTER_STOP
	row.add_child(_states_label)
	_states_box = HFlowContainer.new()
	_states_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_states_box)
	_remove_state_button = _button("Remove", _remove_state, "Remove this frame type. The game then shows another one that fits, or Idle.")
	_remove_state_button.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(_remove_state_button)
	return _margin(row, 4)


func _build_frame_strip() -> Control:
	var bar := PanelContainer.new()
	var row := HBoxContainer.new()
	bar.add_child(_margin(row, 6))
	_frames_box = HBoxContainer.new()
	_frames_box.custom_minimum_size.y = 72
	row.add_child(_frames_box)
	var box := VBoxContainer.new()
	row.add_child(box)
	var buttons := HBoxContainer.new()
	box.add_child(buttons)
	_add_frame_button = _button("+ Frame", _add_frame, "Add a copy of this frame, up to %d frames" % SpriteFormat.MAX_FRAMES)
	buttons.add_child(_add_frame_button)
	var earlier := _button("<", _move_frame.bind(-1), "Move this frame earlier")
	buttons.add_child(earlier)
	var later := _button(">", _move_frame.bind(1), "Move this frame later")
	buttons.add_child(later)
	buttons.add_child(_button("Flip", _flip_frames, "Mirror all frames of this type, for example to make \"Right\" from \"Left\""))
	buttons.add_child(_button("Clear", _clear_frame, "Empty this frame"))
	_delete_frame_button = _button("Delete", _delete_frame, "Delete this frame")
	buttons.add_child(_delete_frame_button)
	var options := HBoxContainer.new()
	box.add_child(options)
	var l := Label.new()
	l.text = "Frames per second"
	options.add_child(l)
	_fps = SpinBox.new()
	_fps.min_value = SpriteFormat.MIN_FPS
	_fps.max_value = SpriteFormat.MAX_FPS
	_fps.value_changed.connect(func(v):
		_snapshot()
		sprite["fps"] = int(v)
		_changed())
	options.add_child(_fps)
	_other_layers = _check(buttons, "Show other layers", true, "Shows the layers behind this one, and faintly those in front of it", func(_on): _refresh_frames())
	_repeats = _check(buttons, "Repeat sideways", true, "Shows how the stage goes on at its left and right, as the game repeats it. You can draw across the edges.", func(on):
		_canvas.repeats = on and is_stage()
		_canvas.queue_redraw())
	_stage_only = [_other_layers, _repeats]
	_sprite_only = [_frames_box, _add_frame_button, earlier, later, _delete_frame_button, options]
	_onion = _check(options, "Show previous frame", false, "Shows the frame before this one faintly behind it", func(_on): _refresh_frames())
	return bar


func _build_right_panel() -> Control:
	var panel := VBoxContainer.new()
	panel.custom_minimum_size.x = 230
	panel.add_child(_heading("Sprite"))
	_title_edit = LineEdit.new()
	_title_edit.placeholder_text = "Name"
	_title_edit.max_length = SpriteFormat.MAX_TITLE
	_title_edit.text_changed.connect(func(t):
		sprite["title"] = t.strip_edges() if not t.strip_edges().is_empty() else "Untitled sprite"
		_changed())
	panel.add_child(_title_edit)
	_tags_edit = LineEdit.new()
	_tags_edit.placeholder_text = "Tags, separated by commas"
	_tags_edit.text_changed.connect(func(t):
		sprite["tags"] = Array(t.split(",", false)).map(func(s): return s.strip_edges()).filter(func(s): return s != "")
		_changed())
	panel.add_child(_tags_edit)
	var use_label := _dim_label("Frame types for")
	panel.add_child(use_label)
	_use_pick = OptionButton.new()
	_use_pick.focus_mode = Control.FOCUS_NONE
	_use_pick.tooltip_text = "What this sprite is drawn for. It decides which frame types are offered below the drawing."
	for use in SpriteFormat.USES:
		_use_pick.add_item(SpriteFormat.USES[use])
	_use_pick.item_selected.connect(func(i): _on_use_selected(SpriteFormat.USES.keys()[i]))
	panel.add_child(_use_pick)
	# What the chosen frame type is for. Always as high, so nothing below jumps.
	_state_tip = _dim_label("")
	_state_tip.custom_minimum_size.y = 84
	_state_tip.add_theme_color_override("font_color", Color.WHITE)
	panel.add_child(_state_tip)
	for control: Control in [use_label, _use_pick, _state_tip]:
		control.visible = not Edition.pinball
	panel.add_child(_heading("Canvas"))
	var row := HBoxContainer.new()
	panel.add_child(row)
	var sizes := "Blocks are 16 x 16. Enemies and ships look good at 16 to 32, bosses at 48 to 64.\nFighters are about 24 x 44, on a canvas of 48 or 64."
	if Edition.pinball:
		sizes = "Bumpers are about 32 wide, lights 14, targets 6 x 22.\nA picture on the table can be up to 64 x 64."
	_width_pick = _size_pick(row, "Width in pixels.\n" + sizes)
	var by := Label.new()
	by.text = "x"
	row.add_child(by)
	_height_pick = _size_pick(row, "Height in pixels.\n" + sizes)
	_check(panel, "Mirror left and right", false, "Everything you draw also appears on the other half", func(on):
		_canvas.mirror = on
		_canvas.queue_redraw())
	_check(panel, "Show grid", true, "Lines between the pixels", func(on):
		_canvas.show_grid = on
		_canvas.queue_redraw())
	panel.add_child(_heading("Preview"))
	var previews := HBoxContainer.new()
	previews.add_theme_constant_override("separation", 16)
	panel.add_child(previews)
	_preview = _preview_rect(Vector2(128, 128))
	previews.add_child(_preview)
	_preview_small = _preview_rect(Vector2(16, 16))
	_preview_small.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_preview_small.tooltip_text = "Actual size"
	var native := VBoxContainer.new()
	native.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	previews.add_child(native)
	_preview_small.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	native.add_child(_preview_small)
	_native_label = Label.new()
	_native_label.add_theme_font_size_override("font_size", 12)
	_native_label.add_theme_color_override("font_color", StudioTheme.MUTED)
	native.add_child(_native_label)
	panel.add_child(HSeparator.new())
	panel.add_child(_heading("Problems"))
	_problems = Label.new()
	_problems.autowrap_mode = TextServer.AUTOWRAP_WORD
	panel.add_child(_problems)
	panel.add_child(_dim_label("Left click: draw\nRight click: erase\nWheel: zoom, middle button: move\nB, E, R, G, I: tools\nCtrl+Z, Ctrl+Y: undo, redo\nCtrl+S: save"))
	return panel


func _size_pick(row: Control, tip: String) -> OptionButton:
	var pick := OptionButton.new()
	pick.tooltip_text = tip
	pick.focus_mode = Control.FOCUS_NONE
	pick.item_selected.connect(func(_i): _on_size_selected())
	row.add_child(pick)
	return pick


func _preview_rect(min_size: Vector2) -> TextureRect:
	var r := TextureRect.new()
	r.custom_minimum_size = min_size
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return r


func _build_dialogs() -> void:
	_open_dialog = AcceptDialog.new()
	_open_dialog.title = "Open sprite"
	_open_dialog.ok_button_text = "Open"
	_open_list = ItemList.new()
	_open_list.item_activated.connect(func(_i): _open_selected())
	_open_dialog.add_child(_open_list)
	_open_dialog.confirmed.connect(_open_selected)
	add_child(_open_dialog)
	_help = PixelHelp.new()
	add_child(_help)
	_confirm = ConfirmationDialog.new()
	_confirm.title = "Unsaved changes"
	_confirm.dialog_text = "This sprite has unsaved changes. Discard them?"
	_confirm.ok_button_text = "Discard"
	add_child(_confirm)
	_file_dialog = FileDialog.new()
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.filters = PackedStringArray(["*.gwsprite ; GameCrafters sprite"])
	_file_dialog.file_selected.connect(_on_file_dialog_file)
	add_child(_file_dialog)
	_reference_dialog = FileDialog.new()
	_reference_dialog.title = "Reference image"
	_reference_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_reference_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_reference_dialog.filters = PackedStringArray(["*.png, *.jpg, *.jpeg ; Pictures"])
	_reference_dialog.file_selected.connect(func(path): _load_reference(FileAccess.get_file_as_bytes(path), path.get_file()))
	add_child(_reference_dialog)


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.is_command_or_control_pressed():
		match event.keycode:
			KEY_S: _save()
			KEY_Z: _undo_step(_undo, _redo, "undo")
			KEY_Y: _undo_step(_redo, _undo, "redo")
			_: return
	elif event.unicode == 43 or event.keycode == KEY_KP_ADD:  # +
		_canvas.zoom_by(1)
	elif event.unicode == 45 or event.keycode == KEY_KP_SUBTRACT:  # -
		_canvas.zoom_by(-1)
	elif event.keycode in [KEY_0, KEY_KP_0]:
		_canvas.fit()
	elif TOOL_KEYS.has(event.keycode):
		_set_tool(TOOL_KEYS[event.keycode])
	else:
		return
	get_viewport().set_input_as_handled()


# --- Small helpers -------------------------------------------------------------------

func _button(text: String, on_press: Callable, tip: String = "") -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_press)
	return b


func _check(parent: Control, text: String, on: bool, tip: String, on_toggle: Callable) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.tooltip_text = tip
	c.button_pressed = on
	c.focus_mode = Control.FOCUS_NONE
	c.toggled.connect(on_toggle)
	parent.add_child(c)
	return c


func _heading(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 15)
	l.add_theme_color_override("font_color", Color("5fd3f3"))
	return l


func _dim_label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	l.add_theme_color_override("font_color", StudioTheme.MUTED)
	l.add_theme_font_size_override("font_size", 12)
	return l


func _margin(child: Control, m: int) -> MarginContainer:
	var c := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		c.add_theme_constant_override("margin_" + side, m)
	c.add_child(child)
	return c


func _scrolled(panel: Control) -> ScrollContainer:
	var s := ScrollContainer.new()
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.add_child(_margin(panel, 8))
	return s
