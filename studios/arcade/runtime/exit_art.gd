class_name ExitArt
extends RefCounted
## Built-in pictures of the exits of a level (LevelExits looks), drawn pixel by
## pixel from rectangles. Those of a street stand on the edge of its floor, where
## [param at] is; the others have their middle there.

const DARK := Color("0b0916")
const LINE := Color("1a1426")
const LIGHT := Color("ffd166")
const METAL := Color("6f7890")


## [param usable] shows an arrow at the exits of a street.
static func draw(canvas: CanvasItem, look: String, at: Vector2, scale: float, open: bool, tick := 0, usable := false) -> void:
	canvas.draw_set_transform(at, 0.0, Vector2(scale, scale))
	match look:
		"door": _door(canvas, open)
		"alley": _alley(canvas, open)
		"stairs": _stairs(canvas, open)
		"hatch": _hatch(canvas, open)
		"stairs_down": _stairs_down(canvas, open)
		"gate": _gate(canvas, open, tick)
		"wormhole": _wormhole(canvas, open, tick)
	if usable and (tick / 20) % 2 == 0:
		var top: bool = LevelExits.STREET_LOOKS[look]["top"]
		_arrow(canvas, Vector2(0, -74) if top else Vector2(0, -30), -1.0 if top else 1.0)
	canvas.draw_set_transform(Vector2.ZERO)


## An open door, for the Exit tool.
static func icon() -> Texture2D:
	var image := Image.create(24, 24, false, Image.FORMAT_RGBA8)
	image.fill_rect(Rect2i(3, 0, 18, 24), LINE)
	image.fill_rect(Rect2i(4, 1, 16, 23), Color("8b5a3c"))
	image.fill_rect(Rect2i(6, 3, 12, 21), Color("4a3b20"))
	image.fill_rect(Rect2i(9, 7, 9, 17), Color("a5823f"))
	image.fill_rect(Rect2i(4, 3, 4, 21), Color("4b3f66"))
	image.fill_rect(Rect2i(6, 13, 1, 2), LIGHT)
	return ImageTexture.create_from_image(image)


static func _box(canvas: CanvasItem, x: float, y: float, w: float, h: float, color: Color) -> void:
	canvas.draw_rect(Rect2(x, y, w, h), color)


static func _arrow(canvas: CanvasItem, tip: Vector2, way: float) -> void:
	for grow in [1, 0]:
		var color: Color = LINE if grow == 1 else LIGHT
		for i in 6:
			_box(canvas, tip.x - i - 1 - grow, tip.y - way * i - grow, i * 2 + 2 + grow * 2, 1 + grow * 2, color)
		_box(canvas, tip.x - 2 - grow, tip.y - way * 9 - 3 - grow, 4 + grow * 2, 6 + grow * 2, color)


## The wall meets the floor a little above the line fighters can walk to.
static func _door(canvas: CanvasItem, open: bool) -> void:
	_box(canvas, -19, -66, 38, 60, LINE)
	_box(canvas, -17, -64, 34, 58, Color("8b5a3c"))
	_box(canvas, -17, -64, 34, 2, Color("b97b50"))
	_box(canvas, -13, -60, 26, 54, DARK)
	if open:
		for i in 5:  # light from inside
			_box(canvas, -13 + i, -60 + i * 3, 26 - i * 2, 54 - i * 3, Color(LIGHT, 0.09))
		_box(canvas, -18, -58, 6, 52, Color("4b3f66"))  # the door stands open
		_box(canvas, -14, -34, 2, 3, LIGHT)
	else:
		_box(canvas, -12, -59, 24, 53, Color("4b3f66"))
		for y in [-55, -30]:
			_box(canvas, -8, y, 16, 19, Color("3a3052"))
			_box(canvas, -8, y, 16, 1, Color("6a5a8c"))
		_lock(canvas, Vector2(8, -31))
	_box(canvas, -21, -6, 42, 3, Color("a4a9bd"))
	_box(canvas, -21, -3, 42, 2, Color("5b6078"))


static func _lock(canvas: CanvasItem, at: Vector2) -> void:
	_box(canvas, at.x - 3, at.y - 4, 6, 5, LINE)
	_box(canvas, at.x - 2, at.y - 3, 4, 4, METAL)
	_box(canvas, at.x - 1, at.y - 2, 2, 3, LINE)
	_box(canvas, at.x - 4, at.y, 8, 7, LINE)
	_box(canvas, at.x - 3, at.y + 1, 6, 5, LIGHT)


static func _alley(canvas: CanvasItem, open: bool) -> void:
	_box(canvas, -24, -104, 48, 100, LINE)
	_box(canvas, -21, -104, 42, 100, DARK)
	# The end of it, far away.
	_box(canvas, -9, -78, 18, 60, Color("232045"))
	_box(canvas, -5, -52, 10, 34, Color("3b3a73"))
	_box(canvas, -3, -42, 6, 24, Color("ffd166", 0.35))
	for i in 7:  # the ground runs to the back
		_box(canvas, -9 - i * 2, -18 + i * 2, 18 + i * 4, 2, Color("2e2c4a").lightened(i * 0.03))
	for y in range(-100, -8, 9):
		_box(canvas, -24, y, 3, 1, METAL.darkened(0.4))
		_box(canvas, 21, y, 3, 1, METAL.darkened(0.4))
	if open:
		return
	_box(canvas, -21, -48, 42, 2, METAL)
	for i in range(-20, 21, 5):
		_box(canvas, i, -48, 1, 44, METAL)
	for y in range(-42, -4, 6):
		_box(canvas, -21, y, 42, 1, Color(METAL, 0.7))
	_lock(canvas, Vector2(0, -28))


static func _stairs(canvas: CanvasItem, open: bool) -> void:
	_box(canvas, -23, -70, 46, 66, LINE)
	_box(canvas, -20, -67, 40, 63, DARK)
	for i in 8:
		_box(canvas, -18 + i, -9 - i * 5, 36 - i * 2, 5, Color("7d8299").darkened(i * 0.09))
		_box(canvas, -18 + i, -9 - i * 5, 36 - i * 2, 1, Color("c0c5d8").darkened(i * 0.09))
	_box(canvas, -23, -74, 46, 5, Color("2a7f9e"))
	_box(canvas, -23, -74, 46, 1, Color("5fd3f3"))
	if open:
		return
	for y in range(-68, -6, 5):
		_box(canvas, -20, y, 40, 4, Color("586079"))
		_box(canvas, -20, y, 40, 1, Color("7f89a6"))
	_lock(canvas, Vector2(0, -16))


static func _hatch(canvas: CanvasItem, open: bool) -> void:
	for row in [[-9, 12], [-7, 17], [-5, 20], [-3, 21], [-1, 21], [1, 20], [3, 17], [5, 12]]:
		_box(canvas, -row[1], row[0], row[1] * 2, 2, METAL)
	for row in [[-6, 13], [-4, 17], [-2, 18], [0, 17], [2, 13]]:
		_box(canvas, -row[1], row[0], row[1] * 2, 2, DARK if open else Color("474e63"))
	if open:
		_box(canvas, -7, -6, 2, 9, Color("b4bccd"))  # a ladder
		_box(canvas, 5, -6, 2, 9, Color("b4bccd"))
		_box(canvas, -5, -4, 10, 1, Color("b4bccd"))
		_box(canvas, -5, 0, 10, 1, Color("8a92a8"))
		return
	for x in range(-12, 12, 6):
		_box(canvas, x, -4, 4, 2, Color("6f7890"))
		_box(canvas, x + 1, 0, 4, 2, Color("6f7890"))


static func _stairs_down(canvas: CanvasItem, open: bool) -> void:
	_box(canvas, -24, -12, 48, 22, LINE)
	for i in 5:
		_box(canvas, -21, -9 + i * 4, 42, 4, Color("7d8299").darkened(0.1 + i * 0.17))
		_box(canvas, -21, -9 + i * 4, 42, 1, Color("c0c5d8").darkened(0.1 + i * 0.17))
	for x in [-24, 21]:
		_box(canvas, x, -26, 3, 36, METAL)
		_box(canvas, x, -26, 1, 36, Color("b4bccd"))
	if not open:
		_box(canvas, -21, -20, 42, 3, Color("ef476f"))
		for x in range(-20, 18, 8):
			_box(canvas, x, -20, 4, 3, Color.WHITE)
		_lock(canvas, Vector2(0, -17))


static func _gate(canvas: CanvasItem, open: bool, tick: int) -> void:
	var color := Color("5fd3f3") if open else METAL
	if open:
		canvas.draw_circle(Vector2.ZERO, 11, Color("123a5c"))
		for i in 3:
			var r := fposmod(12.0 - tick * 0.15 - i * 4.0, 12.0)
			canvas.draw_arc(Vector2.ZERO, r, 0, TAU, 20, Color(color, 0.25 + 0.05 * r), 1.0)
	else:
		canvas.draw_circle(Vector2.ZERO, 11, Color(DARK, 0.8))
		for turn in [PI / 4, -PI / 4]:
			canvas.draw_line(Vector2.from_angle(turn) * -11, Vector2.from_angle(turn) * 11, Color("ef476f"), 2.0)
	canvas.draw_arc(Vector2.ZERO, 13, 0, TAU, 24, LINE, 5.0)
	canvas.draw_arc(Vector2.ZERO, 13, 0, TAU, 24, METAL.lightened(0.2), 3.0)
	for i in 4:
		var lamp := Vector2.from_angle(PI / 4 + i * PI / 2) * 13
		canvas.draw_rect(Rect2(lamp - Vector2(3, 3), Vector2(6, 6)), LINE)
		canvas.draw_rect(Rect2(lamp - Vector2(2, 2), Vector2(4, 4)), (color if (tick / 12 + i) % 4 != 0 else Color.WHITE) if open else Color("a32a4e"))


static func _wormhole(canvas: CanvasItem, open: bool, tick: int) -> void:
	if not open:  # only a faint sign of it
		for i in 10:
			var way := Vector2.from_angle(TAU * i / 10.0 + tick * 0.005) * (10 + i % 3)
			canvas.draw_rect(Rect2(way, Vector2.ONE), Color("c77dff", 0.7))
		return
	canvas.draw_circle(Vector2.ZERO, 14, Color("c77dff", 0.12))
	canvas.draw_circle(Vector2.ZERO, 7, Color("05030d"))
	for arm in 3:
		for i in 14:
			var way := Vector2.from_angle(TAU * arm / 3.0 + i * 0.28 - tick * 0.06) * (5.0 + i * 0.75)
			canvas.draw_rect(Rect2(way - Vector2.ONE, Vector2(2, 2)), Color("f15bb5").lerp(Color("5fd3f3"), i / 14.0))
