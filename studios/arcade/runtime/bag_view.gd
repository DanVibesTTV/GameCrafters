class_name BagView
extends Node2D
## The inventory: what the player carries, one item in each box. The game stands
## still behind it. The arrows choose an item, the fire button uses it, and the
## inventory button closes the bag.

const COLUMNS := 5
const BOX := 30.0
const CYAN := Color("5fd3f3")
const YELLOW := Color("ffd166")

## The bag can be closed. [member used] is the item to use, or "".
var done := false
var used := ""

var _definition: Dictionary
var _art: GameArt
var _screen: Vector2
## Ids of the carried items, and how many there are.
var _ids: Array = []
var _counts: Dictionary
var _at := 0
var _tick := 0
var _font: Font = ThemeDB.fallback_font
## The controls of the tick before. Only new presses count.
var _was := {"x": 0, "y": 0, "fire": true, "bag": true}


func setup(definition: Dictionary, art: GameArt, screen: Vector2, counts: Dictionary, selected := "") -> void:
	_definition = definition
	_art = art
	_screen = screen
	_counts = counts
	for item in GameItems.of(definition):
		if counts.get(item["id"], 0) > 0:
			_ids.append(item["id"])
	_at = maxi(0, _ids.find(selected))


## The item the frame is on, or "".
func selected() -> String:
	return _ids[_at] if not _ids.is_empty() else ""


func step(controls: Dictionary) -> void:
	_tick += 1
	var now := {"x": roundi(float(controls.get("x", 0.0))), "y": roundi(float(controls.get("y", 0.0))),
		"fire": controls.get("fire", false), "bag": controls.get("bag", false)}
	if now["bag"] and not _was["bag"]:
		done = true
	elif not _ids.is_empty():
		if now["x"] != 0 and now["x"] != _was["x"]:
			_at = posmod(_at + now["x"], _ids.size())
		if now["y"] != 0 and now["y"] != _was["y"] and _at + now["y"] * COLUMNS >= 0 and _at + now["y"] * COLUMNS < _ids.size():
			_at += now["y"] * COLUMNS
		if now["fire"] and not _was["fire"] and _item()["use"] != "":
			used = selected()
			done = true
	_was = now
	queue_redraw()


func _item() -> Dictionary:
	return GameItems.catalog(_definition)[selected()]


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, _screen), Color(0, 0, 0, 0.6))
	var rows := ceili(maxi(1, _ids.size()) / float(COLUMNS))
	var panel := Rect2(Vector2.ZERO, Vector2(COLUMNS * BOX + 20, rows * BOX + 74))
	panel.position = ((_screen - panel.size) / 2.0).floor()
	draw_rect(panel, Color("10142b"))
	draw_rect(panel.grow(-0.5), CYAN, false, 1.0)
	_text(panel, 17, "INVENTORY", Color.WHITE, 16)
	if _ids.is_empty():
		_text(panel, 48, "NOTHING YET", Color("6d7899"))
	for i in _ids.size():
		var box := Rect2(panel.position + Vector2(10 + i % COLUMNS * BOX, 26 + i / COLUMNS * BOX), Vector2(BOX - 3, BOX - 3))
		draw_rect(box, Color("1d2347"))
		draw_rect(box.grow(-0.5), (YELLOW if (_tick / 12) % 3 < 2 else Color.WHITE) if i == _at else Color("3a4270"), false, 1.0)
		_art.draw_item(self, _ids[i], box.get_center(), 1.0, 20.0)
		if _counts[_ids[i]] > 1:
			var count := str(int(_counts[_ids[i]]))
			draw_string_outline(_font, box.end - Vector2(18, 2), count, HORIZONTAL_ALIGNMENT_RIGHT, 16, 8, 3, Color.BLACK)
			draw_string(_font, box.end - Vector2(18, 2), count, HORIZONTAL_ALIGNMENT_RIGHT, 16, 8, Color.WHITE)
	var below := panel.size.y - 34
	if not _ids.is_empty():
		_text(panel, below, String(_item()["name"]).to_upper(), YELLOW)
		if _item()["use"] != "":
			_text(panel, below + 12, "PRESS %s TO USE IT" % ("HIT" if _art.walks else "FIRE"), Color.WHITE)
	_text(panel, below + 26, "I: CLOSE", Color("8a94b8"))


func _text(panel: Rect2, y: float, text: String, color: Color, size := 8) -> void:
	draw_string(_font, panel.position + Vector2(0, y), text, HORIZONTAL_ALIGNMENT_CENTER, panel.size.x, size, color)
