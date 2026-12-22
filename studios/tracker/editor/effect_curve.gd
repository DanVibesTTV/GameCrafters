class_name EffectCurve
extends Control
## Draws the pitch or volume of a short example, tick by tick, with its pattern
## rows underneath. Part of [EffectDemo].

const FONT_SIZE := 12
const LEFT := 44.0
const BOTTOM := 22.0
const LINE := Color("5fd3f3")

var _values := PackedFloat64Array()
var _ticks_per_row := 6
var _labels := []
var _is_volume := false
var _font: Font


func _init() -> void:
	custom_minimum_size.y = 170
	mouse_filter = Control.MOUSE_FILTER_PASS
	_font = ThemeDB.fallback_font


func show_values(values: PackedFloat64Array, ticks_per_row: int, labels: Array, is_volume: bool) -> void:
	_values = values
	_ticks_per_row = ticks_per_row
	_labels = labels
	_is_volume = is_volume
	queue_redraw()


func _draw() -> void:
	if _values.is_empty():
		return
	var plot := Rect2(LEFT, 0, size.x - LEFT, size.y - BOTTOM)
	var tick_w := plot.size.x / _values.size()
	for row in _labels.size():
		var x := plot.position.x + row * _ticks_per_row * tick_w
		var w := _ticks_per_row * tick_w
		draw_rect(Rect2(x, 0, w, plot.size.y), PatternGrid.C_BAR if row % 2 == 0 else PatternGrid.C_BEAT)
		draw_string(_font, Vector2(x, size.y - 6), _labels[row], HORIZONTAL_ALIGNMENT_CENTER, w, FONT_SIZE,
			Color(1, 1, 1, 0.45) if String(_labels[row]).ends_with("···") else PatternGrid.C_FX)
	var low := 0.0
	var high := 1.0
	var step := 0.5
	if not _is_volume:
		low = _values[0]
		high = low
		for v in _values:
			low = minf(low, v)
			high = maxf(high, v)
		low = floorf(low - 1.0)
		high = ceilf(high + 1.0)
		step = 1.0 if high - low <= 10 else (3.0 if high - low <= 24 else 12.0)
	var pad := 10.0
	var to_y := func(v: float) -> float: return plot.size.y - pad - (v - low) / (high - low) * (plot.size.y - 2 * pad)
	var first := low if _is_volume else EffectDemo.NOTE - floorf((EffectDemo.NOTE - low) / step) * step
	var at := first
	while at <= high + 0.001:
		var y: float = to_y.call(at)
		draw_line(Vector2(LEFT, y), Vector2(size.x, y), Color(1, 1, 1, 0.25 if not _is_volume and at == EffectDemo.NOTE else 0.1))
		draw_string(_font, Vector2(0, y + 4), "%d%%" % roundi(at * 100) if _is_volume else SongFormat.note_name(int(at)),
			HORIZONTAL_ALIGNMENT_RIGHT, LEFT - 8, FONT_SIZE, Color(1, 1, 1, 0.5))
		at += step
	var line := PackedVector2Array()
	for i in _values.size():
		var y: float = to_y.call(_values[i])
		line.append(Vector2(LEFT + i * tick_w, y))
		line.append(Vector2(LEFT + (i + 1) * tick_w, y))
	draw_polyline(line, LINE, 2.0)
