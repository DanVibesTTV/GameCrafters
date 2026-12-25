class_name PixelButton
extends Button
## A small button with a picture of 8 by 8 pixels, beside a game or over it.


func _init() -> void:
	toggle_mode = true
	# Or Space would press it in the middle of a game.
	focus_mode = Control.FOCUS_NONE
	flat = true
	action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS


## Eight rows of eight, "#" for a pixel.
func _picture() -> Array:
	return []


## Whole pixels, with room around the picture so it is easy to hit.
func _pixel() -> float:
	return maxf(1.0, floorf(size.x / 14.0))


func _corner() -> Vector2:
	return ((size - Vector2.ONE * 8.0 * _pixel()) / 2.0).floor()


func _color() -> Color:
	return Color(1, 1, 1, 1.0 if is_hovered() else 0.75)


func _draw() -> void:
	var pixel := _pixel()
	var picture := _picture()
	for y in 8:
		for x in 8:
			if picture[y][x] == "#":
				draw_rect(Rect2(_corner() + Vector2(x, y) * pixel, Vector2.ONE * pixel), _color())
