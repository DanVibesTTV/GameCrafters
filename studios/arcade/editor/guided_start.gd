class_name GuidedStart
extends PanelContainer
## A short hands-on guide: a band with one instruction at a time. A step ends
## by itself when the player has done it, and the control it is about gets a
## pulsing outline ([member marker], which the editor adds on top of its UI).
##
## A step is a Dictionary:
##   "text"   what to do
##   "done"   Callable -> bool, checked every frame
##   "target" Callable -> Control to outline, or null (optional)
##   "enter"  Callable run when the step begins (optional)

signal finished

const COLOR := Color("ffd166")

var marker := Control.new()
var step := -1

var _steps: Array = []
var _count: Label
var _text: Label
var _skip: Button


func _init() -> void:
	visible = false
	var style := StyleBoxFlat.new()
	style.bg_color = Color("2a2450")
	style.border_color = COLOR
	style.border_width_left = 4
	style.set_content_margin_all(10)
	add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	add_child(row)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(words)
	_count = Label.new()
	_count.add_theme_font_size_override("font_size", 12)
	_count.add_theme_color_override("font_color", COLOR)
	words.add_child(_count)
	_text = Label.new()
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Room for two lines, so the map below keeps its size from step to step.
	_text.custom_minimum_size.y = 48
	words.add_child(_text)
	_skip = _button("Skip step", next)
	row.add_child(_skip)
	row.add_child(_button("Close guide", stop))
	marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	marker.set_anchors_preset(Control.PRESET_FULL_RECT)
	marker.draw.connect(_draw_marker)


func start(steps: Array) -> void:
	_steps = steps
	visible = true
	step = -1
	next()


func stop() -> void:
	visible = false
	step = -1
	_steps = []
	marker.queue_redraw()


func is_running() -> bool:
	return step >= 0


func next() -> void:
	step += 1
	if step >= _steps.size():
		stop()
		finished.emit()
		return
	_count.text = "STEP %d OF %d" % [step + 1, _steps.size()]
	_text.text = _steps[step]["text"]
	if _steps[step].has("enter"):
		_steps[step]["enter"].call()


func _process(_delta: float) -> void:
	if not is_running():
		return
	marker.queue_redraw()
	if _steps[step]["done"].call():
		next()


func _draw_marker() -> void:
	if not is_running() or not _steps[step].has("target"):
		return
	var target: Control = _steps[step]["target"].call()
	if target == null or not target.is_visible_in_tree():
		return
	var r := marker.get_global_transform().affine_inverse() * target.get_global_rect()
	r = r.grow(3).intersection(Rect2(Vector2.ZERO, marker.size).grow(-2))
	var pulse := 0.65 + 0.35 * sin(Time.get_ticks_msec() / 180.0)
	marker.draw_rect(r, Color(COLOR, pulse), false, 3.0)


func _button(text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(on_press)
	return b
