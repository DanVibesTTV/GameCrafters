class_name SoundView
extends Control
## Draws a sound's waveform on the Sounds page, with its length. A recording is
## shown whole, with two handles for the part that plays.

## A handle was moved: the part that plays now, in seconds.
signal trimmed(start: float, end: float)
signal trim_started
signal trim_ended

const WAVE_COLOR := Color("5fd3f3")
const HANDLE_COLOR := Color("ffd166")
## How close to a handle the mouse has to be, in pixels.
const GRAB := 12.0

## Lowest and highest sample of every column, from -1 to 1.
var _columns := PackedVector2Array()
var _source  # PackedFloat32Array (made) or PackedByteArray of 16-bit samples (recorded)
var _count := 0
var _rate := 0
var _trims := false
var _start := 0.0
var _end := 0.0
var _speed := 1.0
var _held := ""


func _init() -> void:
	custom_minimum_size = Vector2(300, 120)
	resized.connect(func():
		_columns.clear()
		queue_redraw())


func show_samples(samples: PackedFloat32Array) -> void:
	_show(samples, samples.size(), SoundRenderer.SAMPLE_HZ, false)


## [param samples]: 16-bit samples of a whole recording. [param speed]: how much
## faster than recorded it plays.
func show_recording(samples: PackedByteArray, start: float, end: float, speed: float) -> void:
	_start = start
	_end = end
	_speed = speed
	_show(samples, samples.size() / 2, SoundClip.SAMPLE_HZ, true)


func _show(source, count: int, rate: int, trims: bool) -> void:
	if typeof(source) != typeof(_source) or source != _source:
		_source = source
		_columns.clear()
	_count = count
	_rate = rate
	_trims = trims
	mouse_default_cursor_shape = Control.CURSOR_ARROW
	tooltip_text = "Drag the yellow handles to choose the part that plays" if trims else ""
	queue_redraw()


func _length() -> float:
	return _count / float(_rate)


func _x(seconds: float) -> float:
	return seconds / _length() * size.x


func _measure() -> void:
	var recorded := _source is PackedByteArray
	for x in int(size.x):
		var from := x * _count / int(size.x)
		var to := maxi(from + 1, (x + 1) * _count / int(size.x))
		# A few dozen samples per column show the shape; a long sound has thousands.
		var step := maxi(1, (to - from) / 48)
		var low := 0.0
		var high := 0.0
		for i in range(from, to, step):
			var sample: float = _source.decode_s16(i * 2) / 32768.0 if recorded else _source[i]
			low = minf(low, sample)
			high = maxf(high, sample)
		_columns.append(Vector2(low, high))


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("0a0b18"))
	var middle := size.y / 2.0
	draw_line(Vector2(0, middle), Vector2(size.x, middle), Color(1, 1, 1, 0.15))
	if _count == 0:
		return
	if _columns.is_empty():
		_measure()
	var lines := PackedVector2Array()
	for x in _columns.size():
		lines.append(Vector2(x + 0.5, middle - _columns[x].y * middle * 0.95 - 0.5))
		lines.append(Vector2(x + 0.5, middle - _columns[x].x * middle * 0.95 + 0.5))
	draw_multiline(lines, WAVE_COLOR)
	var text := "%.2f s" % _length()
	if _trims:
		text = "%.2f s   (from %.2f to %.2f of %.2f s)" % [(_end - _start) / _speed, _start, _end, _length()]
		var left := _x(_start)
		var right := _x(_end)
		draw_rect(Rect2(0, 0, left, size.y), Color(0.04, 0.043, 0.094, 0.75))
		draw_rect(Rect2(right, 0, size.x - right, size.y), Color(0.04, 0.043, 0.094, 0.75))
		_draw_handle(clampf(left, 1.0, size.x - 1.0), 1.0)
		_draw_handle(clampf(right, 1.0, size.x - 1.0), -1.0)
	var at := Vector2(18 if _trims else 8, size.y - 8)
	var text_size := ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
	draw_rect(Rect2(at + Vector2(-4, -text_size.y + 3), text_size + Vector2(8, 2)), Color(0.04, 0.043, 0.094, 0.8))
	draw_string(ThemeDB.fallback_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1, 0.75))


## A line with a flag at the top that points into the part that plays.
func _draw_handle(x: float, inward: float) -> void:
	draw_line(Vector2(x, 0), Vector2(x, size.y), HANDLE_COLOR, 2.0)
	draw_colored_polygon([Vector2(x, 0), Vector2(x + 12 * inward, 0), Vector2(x + 12 * inward, 10), Vector2(x, 18)], HANDLE_COLOR)


func _gui_input(event: InputEvent) -> void:
	if not _trims:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_held = _handle_at(event.position.x)
			if _held != "":
				trim_started.emit()
				accept_event()
		elif _held != "":
			_held = ""
			trim_ended.emit()
			accept_event()
	elif event is InputEventMouseMotion:
		if _held != "":
			_move_handle(event.position.x)
			accept_event()
		else:
			mouse_default_cursor_shape = Control.CURSOR_HSIZE if _handle_at(event.position.x) != "" else Control.CURSOR_ARROW


## The handle near [param x], or "". Where both are close, the side decides.
func _handle_at(x: float) -> String:
	var to_start := absf(x - _x(_start))
	var to_end := absf(x - _x(_end))
	if minf(to_start, to_end) > GRAB:
		return ""
	if is_equal_approx(to_start, to_end):
		return "start" if x < _x(_start) else "end"
	return "start" if to_start < to_end else "end"


## Moves the held handle. The other one follows when the part would get longer
## than a sound can be.
func _move_handle(x: float) -> void:
	var at := snappedf(clampf(x / size.x, 0.0, 1.0) * _length(), 0.001)
	var start := _start
	var end := _end
	if _held == "start":
		start = clampf(at, 0.0, end - SoundClip.MIN_SECONDS)
		end = minf(end, start + SoundClip.MAX_SECONDS)
	else:
		end = clampf(at, start + SoundClip.MIN_SECONDS, _length())
		start = maxf(start, end - SoundClip.MAX_SECONDS)
	trimmed.emit(start, end)
