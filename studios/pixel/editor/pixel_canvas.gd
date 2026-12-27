class_name PixelCanvas
extends Control
## The drawing area of PixelStudio: one frame, enlarged, with a pixel grid.
## Draws straight into [member image]; the editor keeps the undo history.
##
## The wheel zooms at the mouse, and the middle button (or Space and the left
## one) moves the picture around. Until then the whole frame fits.
##
## A [member reference] picture can lie under or over the frame. While it is being
## adjusted, the mouse moves and scales it instead of drawing.

## The first pixel of a stroke is about to change.
signal stroke_started
## The mouse was released. [param changed] is false if no pixel changed.
signal stroke_finished(changed: bool)
signal color_picked(color: Color)
## The picture is shown bigger, smaller or somewhere else.
signal view_changed

const CLEAR := Color(0, 0, 0, 0)
const MARGIN := 12.0
const ZOOMS := [1, 2, 3, 4, 6, 8, 12, 16, 24, 32]
## At least this much of the picture stays in view.
const KEEP := 40.0
## How close to a handle of the reference picture a click has to be.
const GRAB := 9.0
const NUDGES := {KEY_LEFT: Vector2.LEFT, KEY_RIGHT: Vector2.RIGHT, KEY_UP: Vector2.UP, KEY_DOWN: Vector2.DOWN}
const HANDLE_COLOR := Color("5fd3f3")

## "pencil", "eraser", "box", "fill" or "pick".
var tool := "pencil"
var color := Color.WHITE
## The frame being drawn on. Set through show_frame().
var image: Image
## The frame before it, shown faintly (null = none).
var ghost: Image
## Draw on both halves at once.
var mirror := false
var show_grid := true
## Width of the pencil and the eraser in pixels.
var brush := 1
## The picture goes on at its left and right, as games repeat it. Lines that
## leave it on one side come in on the other.
var repeats := false
## Other layers of the picture: [Image, strength, whether it is in front].
var layers: Array = []
## Lines to go by: {y: text}.
var guides := {}
## A picture to draw from, or null.
var reference: ReferenceImage:
	set(value):
		reference = value
		_moving = false
		mouse_default_cursor_shape = CURSOR_ARROW
		queue_redraw()

var _texture: ImageTexture
var _ghost_texture: ImageTexture
var _drawing := false
var _erasing := false
var _stroke_changed := false
var _last := Vector2i.ZERO
var _hover := Vector2i(-1, -1)
## Screen pixels per sprite pixel, or 0 to fit the whole frame.
var _zoom := 0
var _pan := Vector2.ZERO
var _panning := false
## Where a box was begun.
var _corner := Vector2i.ZERO
var _layer_textures: Array[ImageTexture] = []
var _checker: ImageTexture
## The reference picture is being dragged: by what, from where, and how it lay.
var _moving := false
var _handle := ReferenceImage.MOVE
var _grabbed_at := Vector2.ZERO
var _rect_before := Rect2()


func _ready() -> void:
	clip_contents = true
	focus_mode = Control.FOCUS_CLICK
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_exited.connect(func():
		_hover = Vector2i(-1, -1)
		queue_redraw())
	resized.connect(queue_redraw)
	var squares := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	squares.fill(Color("23263f"))
	squares.set_pixel(0, 0, Color("2b2f4d"))
	squares.set_pixel(1, 1, Color("2b2f4d"))
	_checker = ImageTexture.create_from_image(squares)


func show_frame(p_image: Image, p_ghost: Image = null) -> void:
	image = p_image
	ghost = p_ghost
	_texture = ImageTexture.create_from_image(image)
	_ghost_texture = ImageTexture.create_from_image(ghost) if ghost else null
	_layer_textures.assign(layers.map(func(l): return ImageTexture.create_from_image(l[0])))
	queue_redraw()


## Shows the whole frame.
func fit() -> void:
	_zoom = 0
	_pan = Vector2.ZERO
	view_changed.emit()
	queue_redraw()


## The next zoom step up (1) or down (-1). The pixel at [param at] stays there.
func zoom_by(step: int, at := size / 2.0) -> void:
	if image == null:
		return
	var before := zoom()
	var bigger := ZOOMS.filter(func(z): return z > before)
	var smaller := ZOOMS.filter(func(z): return z < before)
	var next: int = before
	if step > 0 and not bigger.is_empty():
		next = bigger[0]
	elif step < 0 and not smaller.is_empty():
		next = smaller.back()
	if next == before:
		return
	var place := (at - origin()) / before
	_zoom = next
	_pan = at - place * next - (size - Vector2(image.get_size() * next)) / 2.0
	_keep_in_view()


func pan_by(by: Vector2) -> void:
	_zoom = zoom()
	_pan += by
	_keep_in_view()


func _keep_in_view() -> void:
	var room := ((size + Vector2(image.get_size() * zoom())) / 2.0 - Vector2(KEEP, KEEP)).max(Vector2.ZERO)
	_pan = _pan.clamp(-room, room)
	view_changed.emit()
	queue_redraw()


## Screen pixels per sprite pixel.
func zoom() -> int:
	if _zoom > 0:
		return _zoom
	var room := size - Vector2(MARGIN, MARGIN) * 2.0
	return maxi(1, int(minf(room.x / image.get_width(), room.y / image.get_height())))


func origin() -> Vector2:
	return ((size - Vector2(image.get_size() * zoom())) / 2.0 + _pan).floor()


func pixel_at(p: Vector2) -> Vector2i:
	return Vector2i(((p - origin()) / zoom()).floor())


func _inside(p: Vector2i) -> bool:
	return Rect2i(Vector2i.ZERO, image.get_size()).has_point(p)


## The pixel of the picture at a place that may be on one of its repeats.
func _wrapped(p: Vector2i) -> Vector2i:
	return Vector2i(posmod(p.x, image.get_width()), p.y) if repeats else p


func _gui_input(event: InputEvent) -> void:
	if image == null:
		return
	if event is InputEventKey and event.pressed and adjusting() and NUDGES.has(event.keycode):
		reference.rect.position += NUDGES[event.keycode]
		queue_redraw()
		accept_event()
	elif event is InputEventMouseButton:
		_on_button(event)
	elif event is InputEventMouseMotion:
		if _panning:
			pan_by(event.relative)
			accept_event()
			return
		if adjusting():
			_adjust(event.position)
			accept_event()
			return
		var p := pixel_at(event.position)
		if p != _hover:
			_hover = p
			queue_redraw()
		if _drawing and not tool in ["fill", "box"]:
			_line(_last, p)
			_last = p
		accept_event()


func _on_button(event: InputEventMouseButton) -> void:
	var paints := event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]
	if event.button_index == MOUSE_BUTTON_MIDDLE or (event.button_index == MOUSE_BUTTON_LEFT and not _drawing and (_panning or Input.is_key_pressed(KEY_SPACE))):
		_panning = event.pressed
	elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
		zoom_by(1, event.position)
	elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		zoom_by(-1, event.position)
	elif adjusting() and event.button_index == MOUSE_BUTTON_LEFT:
		var grabbed = _handle_at(event.position)
		_moving = event.pressed and grabbed != null
		if _moving:
			_handle = grabbed
			_grabbed_at = event.position
			_rect_before = reference.rect
	elif adjusting():
		return
	elif paints and event.pressed and not _drawing and tool == "pick" and event.button_index == MOUSE_BUTTON_LEFT:
		_pick(event.position)
	elif paints and event.pressed and not _drawing:
		_press(pixel_at(event.position), event.button_index == MOUSE_BUTTON_RIGHT)
	elif paints and not event.pressed and _drawing:
		_drawing = false
		if tool == "box":
			_box(_corner, pixel_at(event.position))
		stroke_finished.emit(_stroke_changed)
	else:
		return
	accept_event()


## Takes the color of whatever is on top there: the drawing or the reference picture.
func _pick(at: Vector2) -> void:
	var p := _wrapped(pixel_at(at))
	var drawn := image.get_pixelv(p) if _inside(p) else CLEAR
	var seen := CLEAR
	if reference and _inside(pixel_at(at)):
		seen = reference.color_at(Rect2((at - origin()) / zoom(), Vector2.ONE / zoom()))
	var both := [seen, drawn] if reference and reference.in_front else [drawn, seen]
	for c: Color in both:
		if c.a > 0.0:
			color_picked.emit(c)
			return


## The reference picture is being moved and scaled, so nothing is drawn.
func adjusting() -> bool:
	return reference != null and reference.adjusting


func _adjust(at: Vector2) -> void:
	if _moving:
		reference.rect = ReferenceImage.dragged(_rect_before, _handle, (at - _grabbed_at) / zoom(), reference.keep_shape)
		queue_redraw()
	var over = _handle if _moving else _handle_at(at)
	mouse_default_cursor_shape = CURSOR_ARROW if over == null \
		else CURSOR_MOVE if over == ReferenceImage.MOVE \
		else CURSOR_HSIZE if over.y == 0 \
		else CURSOR_VSIZE if over.x == 0 \
		else CURSOR_FDIAGSIZE if over.x == over.y else CURSOR_BDIAGSIZE


func _reference_on_screen() -> Rect2:
	return Rect2(origin() + reference.rect.position * zoom(), reference.rect.size * zoom())


## The handles that have room, and where they are on the screen.
func _handles() -> Dictionary:
	var area := _reference_on_screen()
	var out := {}
	for h in ReferenceImage.HANDLES:
		var room := area.size.x if h.y != 0 else area.size.y
		if (h.x != 0 and h.y != 0) or room >= GRAB * 5.0:
			out[h] = area.get_center() + area.size / 2.0 * Vector2(h)
	return out


## What the mouse would drag at a place: a handle, the picture (MOVE) or null.
func _handle_at(at: Vector2) -> Variant:
	var handles := _handles()
	for h in handles:
		if Rect2(handles[h], Vector2.ZERO).grow(GRAB).has_point(at):
			return h
	return ReferenceImage.MOVE if _reference_on_screen().has_point(at) else null


func _press(p: Vector2i, right: bool) -> void:
	_drawing = true
	_erasing = right or tool == "eraser"
	_stroke_changed = false
	_last = p
	stroke_started.emit()
	if tool == "fill":
		_fill(_wrapped(p))
		if mirror:
			_fill(_wrapped(_mirrored(p)))
	elif tool == "box":
		_corner = p
		_hover = p
		queue_redraw()
	else:
		_line(p, p)


## Draws every pixel from [param from] to [param to], so a fast stroke has no holes.
func _line(from: Vector2i, to: Vector2i) -> void:
	var steps := maxi(1, maxi(absi(to.x - from.x), absi(to.y - from.y)))
	for i in steps + 1:
		var spot := _brush_at(Vector2i((Vector2(from).lerp(Vector2(to), float(i) / steps)).round()))
		_paint(spot)
		if mirror:
			_paint(_mirrored_rect(spot))
	_refresh()


## What the brush covers with the mouse on this pixel.
func _brush_at(p: Vector2i) -> Rect2i:
	return Rect2i(p - Vector2i.ONE * ((brush - 1) / 2), Vector2i(brush, brush))


func _box(from: Vector2i, to: Vector2i) -> void:
	var area := _between(from, to)
	_paint(area)
	if mirror:
		_paint(_mirrored_rect(area))
	_refresh()


static func _between(a: Vector2i, b: Vector2i) -> Rect2i:
	return Rect2i(a.min(b), (a - b).abs() + Vector2i.ONE)


func _mirrored(p: Vector2i) -> Vector2i:
	return Vector2i(image.get_width() - 1 - p.x, p.y)


func _mirrored_rect(r: Rect2i) -> Rect2i:
	return Rect2i(image.get_width() - r.end.x, r.position.y, r.size.x, r.size.y)


## Colors or erases an area, on the other side as well if the picture repeats.
func _paint(area: Rect2i) -> void:
	var c := CLEAR if _erasing else color
	var frame := Rect2i(Vector2i.ZERO, image.get_size())
	var shifts := [0]
	if repeats:
		if area.size.x >= frame.size.x:
			area = Rect2i(0, area.position.y, frame.size.x, area.size.y)
		area.position.x = posmod(area.position.x, frame.size.x)
		shifts = [0, -frame.size.x]
	for shift in shifts:
		var part := Rect2i(area.position + Vector2i(shift, 0), area.size).intersection(frame)
		if not part.has_area():
			continue
		if not _stroke_changed:
			var before := image.get_region(part).get_data()
			image.fill_rect(part, c)
			_stroke_changed = before != image.get_region(part).get_data()
		else:
			image.fill_rect(part, c)


## Fills the connected area of one color, row by row.
func _fill(start: Vector2i) -> void:
	if not _inside(start):
		return
	var width := image.get_width()
	var height := image.get_height()
	var pixels := image.get_data().to_int32_array()
	var paint := Image.create(1, 1, false, Image.FORMAT_RGBA8)
	paint.set_pixel(0, 0, CLEAR if _erasing else color)
	var to := paint.get_data().to_int32_array()[0]
	var from := pixels[start.y * width + start.x]
	if from == to:
		return
	var stack: Array[Vector2i] = [start]
	while not stack.is_empty():
		var p: Vector2i = stack.pop_back()
		var row := p.y * width
		if pixels[row + p.x] != from:
			continue
		var left := p.x
		while left > 0 and pixels[row + left - 1] == from:
			left -= 1
		var right := p.x
		while right < width - 1 and pixels[row + right + 1] == from:
			right += 1
		for x in range(left, right + 1):
			pixels[row + x] = to
		for y: int in [p.y - 1, p.y + 1]:
			if y < 0 or y >= height:
				continue
			var inside := false
			for x in range(left, right + 1):
				var same := pixels[y * width + x] == from
				if same and not inside:
					stack.append(Vector2i(x, y))
				inside = same
		if repeats:
			if left == 0:
				stack.append(Vector2i(width - 1, p.y))
			if right == width - 1:
				stack.append(Vector2i(0, p.y))
	image.set_data(width, height, false, Image.FORMAT_RGBA8, pixels.to_byte_array())
	_stroke_changed = true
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
	if repeats:
		var wide := area.size.x
		var first := -ceili(o.x / wide)
		for i in range(first, ceili((size.x - o.x) / wide)):
			if i != 0:
				_draw_picture(Rect2(o + Vector2(i * wide, 0), area.size), false)
		draw_rect(Rect2(0, o.y, maxf(0.0, o.x), area.size.y), Color("15172b", 0.45))
		draw_rect(Rect2(area.end.x, o.y, maxf(0.0, size.x - area.end.x), area.size.y), Color("15172b", 0.45))
	_draw_picture(area)
	if adjusting():
		reference.draw(self, o, z)
	elif reference and reference.in_front:
		reference.draw(self, o, z, Rect2(Vector2.ZERO, dims))
	if show_grid and z >= 6:
		# Only what shows: a big picture has many lines.
		var from := Vector2i(((-o) / z).floor()).max(Vector2i.ONE)
		var to := Vector2i(((size - o) / z).ceil()).min(dims)
		for x in range(from.x, to.x):
			draw_line(o + Vector2(x * z, 0), o + Vector2(x * z, area.size.y), Color(1, 1, 1, 0.18 if x % 8 == 0 else 0.06))
		for y in range(from.y, to.y):
			draw_line(o + Vector2(0, y * z), o + Vector2(area.size.x, y * z), Color(1, 1, 1, 0.18 if y % 8 == 0 else 0.06))
	if mirror:
		draw_line(o + Vector2(area.size.x / 2, 0), o + Vector2(area.size.x / 2, area.size.y), Color("ffd166", 0.8), 1.0)
	draw_rect(area, Color(1, 1, 1, 0.35), false, 1.0)
	for y in guides:
		var at := o + Vector2(0, y * z)
		draw_dashed_line(at, at + Vector2(area.size.x, 0), Color("ffd166", 0.7), 1.0, 6.0)
		var font := get_theme_default_font()
		draw_string_outline(font, at + Vector2(4, -3), guides[y], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 4, Color(0, 0, 0, 0.7))
		draw_string(font, at + Vector2(4, -3), guides[y], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("ffd166"))
	if adjusting():
		draw_rect(_reference_on_screen(), HANDLE_COLOR, false, 1.0)
		var handles := _handles()
		for h in handles:
			var box := Rect2(handles[h] - Vector2(4, 4), Vector2(8, 8))
			draw_rect(box, Color("15172b"))
			draw_rect(box, HANDLE_COLOR, false, 2.0)
		return
	if _hover == Vector2i(-1, -1):
		return
	if _drawing and tool == "box":
		var box := _between(_corner, _hover)
		draw_rect(Rect2(o + Vector2(box.position * z), Vector2(box.size * z)), Color(color, 0.0 if _erasing else 0.6))
		draw_rect(Rect2(o + Vector2(box.position * z), Vector2(box.size * z)), Color.WHITE, false, 1.0)
	elif _inside(_wrapped(_hover)):
		var spot := _brush_at(_hover) if tool in ["pencil", "eraser"] else Rect2i(_hover, Vector2i.ONE)
		draw_rect(Rect2(o + Vector2(spot.position * z), Vector2(spot.size * z)), Color.WHITE, false, 1.0)


## The frame with everything behind and in front of it. The reference picture
## belongs to the frame itself, not to its repeats.
func _draw_picture(area: Rect2, with_reference := true) -> void:
	# A checkerboard shows where the sprite is see-through.
	draw_set_transform(area.position, 0.0, Vector2.ONE * zoom())
	draw_texture_rect(_checker, Rect2(Vector2.ZERO, image.get_size()), true)
	draw_set_transform(Vector2.ZERO)
	for i in layers.size():
		if not layers[i][2]:
			draw_texture_rect(_layer_textures[i], area, false, Color(1, 1, 1, layers[i][1]))
	if with_reference and reference and not reference.adjusting and not reference.in_front:
		reference.draw(self, area.position, zoom(), Rect2(Vector2.ZERO, image.get_size()))
	if _ghost_texture:
		draw_texture_rect(_ghost_texture, area, false, Color(1, 1, 1, 0.25))
	draw_texture_rect(_texture, area, false)
	for i in layers.size():
		if layers[i][2]:
			draw_texture_rect(_layer_textures[i], area, false, Color(1, 1, 1, layers[i][1]))
