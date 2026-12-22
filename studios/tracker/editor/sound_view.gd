class_name SoundView
extends Control
## Draws a sound's waveform on the Sounds page, with its length.

const WAVE_COLOR := Color("5fd3f3")

var _samples := PackedFloat32Array()


func _init() -> void:
	custom_minimum_size = Vector2(300, 120)
	resized.connect(queue_redraw)


func show_samples(samples: PackedFloat32Array) -> void:
	_samples = samples
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("0a0b18"))
	var middle := size.y / 2.0
	draw_line(Vector2(0, middle), Vector2(size.x, middle), Color(1, 1, 1, 0.15))
	if _samples.is_empty():
		return
	var columns := int(size.x)
	var lines := PackedVector2Array()
	for x in columns:
		var from := x * _samples.size() / columns
		var to := maxi(from + 1, (x + 1) * _samples.size() / columns)
		# A few dozen samples per column show the shape; a long loop has thousands.
		var step := maxi(1, (to - from) / 48)
		var low := 0.0
		var high := 0.0
		for i in range(from, to, step):
			low = minf(low, _samples[i])
			high = maxf(high, _samples[i])
		lines.append(Vector2(x + 0.5, middle - high * middle * 0.95 - 0.5))
		lines.append(Vector2(x + 0.5, middle - low * middle * 0.95 + 0.5))
	draw_multiline(lines, WAVE_COLOR)
	draw_string(ThemeDB.fallback_font, Vector2(8, size.y - 8), "%.2f s" % (_samples.size() / float(SoundRenderer.SAMPLE_HZ)),
		HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1, 0.6))
