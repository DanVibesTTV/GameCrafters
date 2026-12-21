class_name PixelCanvas
extends Control
## The drawing area of PixelStudio: one frame, enlarged, with a pixel grid.
## Draws straight into [member image]; the editor keeps the undo history.

## The first pixel of a stroke is about to change.
signal stroke_started
## The mouse was released. [param changed] is false if no pixel changed.
signal stroke_finished(changed: bool)
signal color_picked(color: Color)

const CLEAR := Color(0, 0, 0, 0)
const MARGIN := 12.0

## "pencil", "eraser", "fill" or "pick".
var tool := "pencil"
var color := Color.WHITE
## The frame being drawn on. Set through show_frame().
var image: Image
## The frame before it, shown faintly (null = none).
var ghost: Image
## Draw on both halves at once.
var mirror := false
var show_grid := true

var _texture: ImageTexture
var _ghost_texture: ImageTexture
var _drawing := false
var _erasing := false
var _stroke_changed := false
var _last := Vector2i.ZERO
var _hover := Vector2i(-1, -1)


func _ready() -> void:
	clip_contents = true
	focus_mode = Control.FOCUS_CLICK
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_exited.connect(func():
		_hover = Vector2i(-1, -1)
		queue_redraw())
	resized.connect(queue_redraw)


func show_frame(p_image: Image, p_ghost: Image = null) -> void:
	image = p_image
	ghost = p_ghost
	_texture = ImageTexture.create_from_image(image)
	_ghost_texture = ImageTexture.create_from_image(ghost) if ghost else null
	queue_redraw()


## Screen pixels per sprite pixel.
func zoom() -> int:
	var room := size - Vector2(MARGIN, MARGIN) * 2.0
	return maxi(1, int(minf(room.x / image.get_width(), room.y / image.get_height())))


func origin() -> Vector2:
	return ((size - Vector2(image.get_size() * zoom())) / 2.0).floor()


func pixel_at(p: Vector2) -> Vector2i:
	return Vector2i(((p - origin()) / zoom()).floor())


func _inside(p: Vector2i) -> bool:
	return Rect2i(Vector2i.ZERO, image.get_size()).has_point(p)


func _gui_input(event: InputEvent) -> void:
	if image == null:
		return
	if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		if event.pressed and not _drawing:
			_press(pixel_at(event.position), event.button_index == MOUSE_BUTTON_RIGHT)
		elif not event.pressed and _drawing:
			_drawing = false
			stroke_finished.emit(_stroke_changed)
		accept_event()
	elif event is InputEventMouseMotion:
		var p := pixel_at(event.position)
		if p != _hover:
			_hover = p
			queue_redraw()
		if _drawing and tool != "fill":
			_line(_last, p)
			_last = p
		accept_event()


func _press(p: Vector2i, right: bool) -> void:
	if tool == "pick" and not right:
		if _inside(p) and image.get_pixelv(p).a > 0.0:
			color_picked.emit(image.get_pixelv(p))
		return
	_drawing = true
	_erasing = right or tool == "eraser"
	_stroke_changed = false
	_last = p
	stroke_started.emit()
	if tool == "fill":
		_fill(p)
		if mirror:
			_fill(_mirrored(p))
	else:
		_line(p, p)


## Draws every pixel from [param from] to [param to], so a fast stroke has no holes.
func _line(from: Vector2i, to: Vector2i) -> void:
	var steps := maxi(1, maxi(absi(to.x - from.x), absi(to.y - from.y)))
	for i in steps + 1:
		var p := Vector2i((Vector2(from).lerp(Vector2(to), float(i) / steps)).round())
		_plot(p)
		if mirror:
			_plot(_mirrored(p))
	_refresh()


func _mirrored(p: Vector2i) -> Vector2i:
	return Vector2i(image.get_width() - 1 - p.x, p.y)


func _plot(p: Vector2i) -> void:
	var c := CLEAR if _erasing else color
	if _inside(p) and image.get_pixelv(p).to_rgba32() != c.to_rgba32():
		image.set_pixelv(p, c)
		_stroke_changed = true


## Fills the connected area of one color.
func _fill(start: Vector2i) -> void:
	if not _inside(start):
		return
	var target := image.get_pixelv(start).to_rgba32()
	if target == (CLEAR if _erasing else color).to_rgba32():
		return
	var stack: Array[Vector2i] = [start]
	while not stack.is_empty():
		var p: Vector2i = stack.pop_back()
		if not _inside(p) or image.get_pixelv(p).to_rgba32() != target:
			continue
		_plot(p)
		for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			stack.append(p + d)
	_refresh()


func _refresh() -> void:
	_texture.update(image)
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("15172b"))
	if image == null:
		return
	var z := zoom()
	var o := origin()
	var dims := image.get_size()
	var area := Rect2(o, dims * z)
	# A checkerboard shows where the sprite is see-through.
	draw_rect(area, Color("23263f"))
	for y in dims.y:
		for x in range(y % 2, dims.x, 2):
			draw_rect(Rect2(o + Vector2(x, y) * z, Vector2(z, z)), Color("2b2f4d"))
	if _ghost_texture:
		draw_texture_rect(_ghost_texture, area, false, Color(1, 1, 1, 0.25))
	draw_texture_rect(_texture, area, false)
	if show_grid and z >= 6:
		for x in range(1, dims.x):
			draw_line(o + Vector2(x * z, 0), o + Vector2(x * z, area.size.y), Color(1, 1, 1, 0.18 if x % 8 == 0 else 0.06))
		for y in range(1, dims.y):
			draw_line(o + Vector2(0, y * z), o + Vector2(area.size.x, y * z), Color(1, 1, 1, 0.18 if y % 8 == 0 else 0.06))
	if mirror:
		draw_line(o + Vector2(area.size.x / 2, 0), o + Vector2(area.size.x / 2, area.size.y), Color("ffd166", 0.8), 1.0)
	draw_rect(area, Color(1, 1, 1, 0.35), false, 1.0)
	if _inside(_hover):
		draw_rect(Rect2(o + Vector2(_hover * z), Vector2(z, z)), Color.WHITE, false, 1.0)
