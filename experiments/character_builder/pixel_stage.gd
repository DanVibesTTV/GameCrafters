class_name CharacterPixelStage
extends Control
## Plays a few frames, enlarged by whole pixels, on a plain ground.

const MARGIN := 6
var frames: Array[Texture2D] = []
var fps := 8.0
var ground := Color("2b3350")
var caption := ""
var _time := 0.0


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), ground)
	if not frames.is_empty():
		var t := frames[int(_time * fps) % frames.size()]
		var zoom := maxf(1.0, floorf(minf(size.x / t.get_width(), size.y / t.get_height())))
		var wide := t.get_size() * zoom
		draw_texture_rect(t, Rect2(((size - wide) / 2.0).floor(), wide), false)
	draw_string(get_theme_default_font(), Vector2(MARGIN, 18), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("dfe7fa"))
