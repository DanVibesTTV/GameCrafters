class_name StoryView
extends Node2D
## A conversation in speech bubbles. The game stands still behind it. The fire
## button or a click shows the rest of a line, and then the next one. A bubble
## points at whoever speaks. Without the speaker on the screen it is a box at the
## bottom with the speaker's picture.

const FONT := preload("res://app/intro/VT323-Regular.ttf")
const SIZE := 16
const LINE := 13.0
const MARGIN := 8.0
const PICTURE := 32.0
const INK := Color("15172b")
const PAPER := Color("f7f3e3")
## After waiting this long, it says how to go on.
const HELP_TICKS := 180

## The last line was clicked away.
var done := false

var _art: GameArt
var _screen: Vector2
var _lines: Array
var _at := 0
## Where a speaker is on the screen: who -> Rect2, without an area if it is not there.
var _find: Callable
var _tick := 0
## The line, broken to fit the bubble.
var _rows := PackedStringArray()
var _letters := 0
var _box: Rect2
var _speaker := Rect2()
## The button may still be held from the game.
var _was := true


func setup(story: Dictionary, art: GameArt, screen: Vector2, find: Callable) -> void:
	_art = art
	_screen = screen
	_find = find
	_lines = story["lines"].filter(func(l): return l["text"].strip_edges() != "")
	if _lines.is_empty():
		done = true
		return
	_open_line()


func step(controls: Dictionary) -> void:
	_tick += 1
	var now: bool = controls.get("fire", false) or controls.get("click", false)
	if now and not _was and not done:
		if _tick < _letters:
			_tick = _letters
		elif _at + 1 < _lines.size():
			_at += 1
			_open_line()
		else:
			done = true
	_was = now
	queue_redraw()


## The line that shows.
func line() -> Dictionary:
	return _lines[_at]


func _has_picture() -> bool:
	return not _speaker.has_area() and line()["who"] != ""


func _open_line() -> void:
	_tick = 0
	_speaker = _find.call(line()["who"]) if line()["who"] != "" else Rect2()
	var beside := PICTURE + 6 if _has_picture() else 0.0
	_rows = break_text(line()["text"], _screen.x - MARGIN * 4 - beside)
	_letters = 0
	var wide := _wide(line()["name"])
	for row in _rows:
		_letters += row.length()
		wide = maxf(wide, _wide(row))
	var size := Vector2(wide + MARGIN * 2 + beside, _rows.size() * LINE + (LINE if line()["name"] != "" else 0.0) + 10)
	if beside > 0:
		size.y = maxf(size.y, PICTURE + 8)
	size.x = maxf(size.x, 40)
	if _speaker.has_area():
		var y := _speaker.position.y - size.y - 10
		if y < 2:
			y = minf(_speaker.end.y + 10, _screen.y - size.y - 2)
		_box = Rect2(clampf(_speaker.get_center().x - size.x / 2, 4, _screen.x - size.x - 4), y, size.x, size.y)
	else:
		_box = Rect2((_screen.x - size.x) / 2, _screen.y - size.y - 14, size.x, size.y)
	_box = Rect2(_box.position.floor(), _box.size.ceil())
	queue_redraw()


static func _wide(text: String) -> float:
	return FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE).x


## Breaks a text into rows that fit into [param width]. Words longer than a row are cut.
static func break_text(text: String, width: float) -> PackedStringArray:
	var out := PackedStringArray()
	for part in text.strip_edges().split("\n"):
		var row := ""
		for word in part.split(" ", false):
			while _wide(word) > width:
				if row != "":
					out.append(row)
					row = ""
				var fits := 1
				while fits < word.length() and _wide(word.left(fits + 1)) <= width:
					fits += 1
				out.append(word.left(fits))
				word = word.substr(fits)
			if row != "" and _wide(row + " " + word) > width:
				out.append(row)
				row = word
			else:
				row = word if row == "" else row + " " + word
		out.append(row)
	return out


func _draw() -> void:
	if _lines.is_empty():
		return
	var speech: bool = line()["who"] != ""
	var paper := PAPER if speech else INK
	var ink := INK if speech else PAPER
	_draw_paper(_box.grow(1), INK if speech else Color("5fd3f3"))
	if _speaker.has_area():
		_draw_tail(paper)
	_draw_paper(_box, paper)
	var at := _box.position + Vector2(MARGIN, 14)
	if _has_picture():
		var frame := Rect2(_box.position + Vector2(5, 4), Vector2(PICTURE, PICTURE))
		draw_rect(frame, Color("2a2f55"))
		_art.draw_portrait(self, line()["who"], frame)
		at.x += PICTURE + 6
	if line()["name"] != "":
		draw_string(FONT, at, line()["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, Color("b0306a") if speech else Color("ffd166"))
		at.y += LINE
	var left := _tick
	for row in _rows:
		draw_string(FONT, at, row.left(maxi(0, left)), HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, ink)
		left -= row.length()
		at.y += LINE
	if _tick >= _letters:
		var tip := _box.end - Vector2(7, 3 + (_tick / 20) % 2)
		draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-4, -5), tip + Vector2(4, -5)]), Color("b0306a") if speech else Color("ffd166"))
	if _tick >= _letters + HELP_TICKS:
		var y := _box.end.y + 11 if _box.end.y + 13 < _screen.y else _box.position.y - 4
		draw_string_outline(FONT, Vector2(0, y), "SPACE OR CLICK TO GO ON", HORIZONTAL_ALIGNMENT_CENTER, _screen.x, SIZE, 4, INK)
		draw_string(FONT, Vector2(0, y), "SPACE OR CLICK TO GO ON", HORIZONTAL_ALIGNMENT_CENTER, _screen.x, SIZE, Color.WHITE)


## A box with its corners taken off.
func _draw_paper(r: Rect2, color: Color) -> void:
	draw_rect(Rect2(r.position + Vector2(2, 0), r.size - Vector2(4, 0)), color)
	draw_rect(Rect2(r.position + Vector2(0, 2), r.size - Vector2(0, 4)), color)
	draw_rect(r.grow(-1), color)


func _draw_tail(color: Color) -> void:
	var x := clampf(_speaker.get_center().x, _box.position.x + 9, _box.end.x - 9)
	var above := _box.get_center().y < _speaker.get_center().y
	var from := _box.end.y if above else _box.position.y
	for grown in [1, 0]:
		for i in 7 + grown:
			var half: int = maxi(0, 5 - i) + grown
			draw_rect(Rect2(floorf(x) - half, from + i if above else from - i - 1, half * 2 + 1, 1), INK if grown == 1 else color)
