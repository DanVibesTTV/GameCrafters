class_name TickerView
extends Node2D
## A text that scrolls across the screen from right to left while the game goes on.

const HEIGHT := 15.0

## The end of the text has left the screen.
var done := false

var _screen: Vector2
var _y := 0.0
## {text, name, x}
var _parts: Array[Dictionary] = []
var _length := 0.0
var _speed := 1.0
var _moved := 0.0


## [param y]: the upper edge of its band.
func setup(story: Dictionary, screen: Vector2, y: float) -> void:
	_screen = screen
	_y = y
	_speed = GameStory.SPEEDS[story["speed"]]
	for line in story["lines"]:
		var text: String = line["text"].strip_edges().replace("\n", " ")
		if text == "":
			continue
		if line["name"] != "":
			_add(line["name"] + ": ", true)
		_add(text, false)
		_length += 28
	queue_redraw()


func _add(text: String, is_name: bool) -> void:
	_parts.append({"text": text, "name": is_name, "x": _length})
	_length += StoryView._wide(text)


func step() -> void:
	_moved += _speed
	done = _moved >= _screen.x + _length
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(0, _y, _screen.x, HEIGHT), Color(0.05, 0.06, 0.13, 0.92))
	for edge in [_y, _y + HEIGHT - 1]:
		draw_rect(Rect2(0, edge, _screen.x, 1), Color("5fd3f3", 0.6))
	for part in _parts:
		draw_string(StoryView.FONT, Vector2(floorf(_screen.x - _moved + part["x"]), _y + 12), part["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, StoryView.SIZE,
			Color("ffd166") if part["name"] else Color.WHITE)
