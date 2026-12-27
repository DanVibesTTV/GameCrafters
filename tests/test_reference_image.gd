extends RefCounted
## Reference images in PixelStudio: reading files, moving and scaling, drawing over
## them and picking their colors. run_tests.gd runs every test_* method here with
## its own check() and the scene tree root.

var check: Callable
var root: Node


func run(p_check: Callable, p_root: Node, set_current: Callable) -> void:
	check = p_check
	root = p_root
	for m in get_method_list():
		var name: String = m["name"]
		if name.begins_with("test_"):
			set_current.call(name)
			await call(name)


## Red on the left half, blue on the right half.
func _picture(width := 40, height := 20) -> Image:
	var img := Image.create(width, height, false, Image.FORMAT_RGB8)
	img.fill(Color.RED)
	img.fill_rect(Rect2i(width / 2, 0, width / 2, height), Color.BLUE)
	return img


## A JPEG with the note phones add about how to turn the picture.
func _turned_jpeg(orientation: int, big_endian: bool) -> PackedByteArray:
	var tiff := StreamPeerBuffer.new()
	tiff.big_endian = big_endian
	tiff.put_data(("MM" if big_endian else "II").to_ascii_buffer())
	tiff.put_u16(42)
	tiff.put_u32(8)
	tiff.put_u16(1)
	tiff.put_u16(0x0112)
	tiff.put_u16(3)
	tiff.put_u32(1)
	tiff.put_u16(orientation)
	tiff.put_u16(0)
	tiff.put_u32(0)
	var note := PackedByteArray([0x45, 0x78, 0x69, 0x66, 0, 0]) + tiff.data_array
	var jpeg := _picture().save_jpg_to_buffer(0.95)
	return jpeg.slice(0, 2) + PackedByteArray([0xFF, 0xE1, 0, note.size() + 2]) + note + jpeg.slice(2)


func _editor() -> PixelEditor:
	var e := PixelEditor.new()
	root.add_child(e)
	e.size = Vector2(1280, 720)
	await root.get_tree().process_frame
	e._new_sprite()
	e._canvas.size = Vector2(600, 500)
	return e


## Drags with the mouse between two places given in sprite pixels.
func _drag(e: PixelEditor, from: Vector2, to: Vector2) -> void:
	var c := e._canvas
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = c.origin() + from * c.zoom()
	c._gui_input(press)
	var move := InputEventMouseMotion.new()
	move.position = c.origin() + to * c.zoom()
	c._gui_input(move)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.position = move.position
	c._gui_input(release)


func test_files_are_read() -> void:
	var errors := PackedStringArray()
	for bytes in [_picture().save_png_to_buffer(), _picture().save_jpg_to_buffer(0.95)]:
		var r := ReferenceImage.from_file(bytes, errors)
		check.call(r != null and r.image.get_size() == Vector2i(40, 20) and r.image.get_pixel(5, 10).r > 0.9, "PNG and JPEG are read: %s" % ", ".join(errors))
	check.call(ReferenceImage.from_file("GIF89a".to_ascii_buffer(), errors) == null and errors[-1].contains("Only PNG and JPEG"), "other files are refused")
	check.call(ReferenceImage.from_file(PackedByteArray(), errors) == null, "an empty file is refused")
	var big := ReferenceImage.from_file(_picture(4000, 1000).save_png_to_buffer(), errors)
	check.call(big.image.get_size() == Vector2i(2048, 512), "a big photo is made smaller")


func test_photos_stand_upright() -> void:
	# Where the red half has to be for each note, on a picture turned that way.
	var red := {1: Vector2(0.2, 0.5), 2: Vector2(0.8, 0.5), 3: Vector2(0.8, 0.5), 4: Vector2(0.2, 0.5),
		5: Vector2(0.5, 0.2), 6: Vector2(0.5, 0.2), 7: Vector2(0.5, 0.8), 8: Vector2(0.5, 0.8)}
	for orientation in red:
		var r := ReferenceImage.from_file(_turned_jpeg(orientation, orientation % 2 == 0), PackedStringArray())
		var dims := Vector2(r.image.get_size())
		check.call(dims == (Vector2(20, 40) if orientation >= 5 else Vector2(40, 20)), "orientation %d has the right shape" % orientation)
		check.call(r.image.get_pixelv(Vector2i(dims * red[orientation])).r > 0.8, "orientation %d is turned the right way" % orientation)
	var whole := _turned_jpeg(6, true)
	for size in range(2, 60):
		ReferenceImage._jpeg_orientation(whole.slice(0, size))  # must not run past the end


func test_scaling() -> void:
	var start := Rect2(10, 10, 40, 20)
	check.call(ReferenceImage.dragged(start, Vector2i.ZERO, Vector2(3, -2), true) == Rect2(13, 8, 40, 20), "it moves")
	check.call(ReferenceImage.dragged(start, Vector2i(1, 1), Vector2(40, 0), true) == Rect2(10, 10, 80, 40), "a corner keeps the proportions")
	check.call(ReferenceImage.dragged(start, Vector2i(1, 1), Vector2(40, 5), false) == Rect2(10, 10, 80, 25), "or not")
	check.call(ReferenceImage.dragged(start, Vector2i(-1, -1), Vector2(-40, 0), true) == Rect2(-30, -10, 80, 40), "the corner across stays")
	check.call(ReferenceImage.dragged(start, Vector2i(1, 0), Vector2(40, 9), true) == Rect2(10, 0, 80, 40), "an edge with proportions grows from its middle")
	check.call(ReferenceImage.dragged(start, Vector2i(0, -1), Vector2(9, -5), false) == Rect2(10, 5, 40, 25), "an edge without them stretches")
	for keep in [true, false]:
		var tiny := ReferenceImage.dragged(start, Vector2i(1, 1), Vector2(-500, -500), keep)
		check.call(tiny.position == Vector2(10, 10) and tiny.size.x >= 2.0 and tiny.size.y >= 2.0, "it never gets lost or turns inside out")


func test_adjust_then_draw() -> void:
	var e := await _editor()
	var c := e._canvas
	var saved_as := JSON.stringify(e.to_document())
	check.call(not e._reference_bar.visible, "no settings without an image")
	e._load_reference(_picture().save_png_to_buffer(), "photo.png")
	check.call(e._reference_bar.visible and c.adjusting() and c.reference.rect == Rect2(0, 4, 16, 8), "it starts on top, fitted into the canvas")
	_drag(e, Vector2(8, 8), Vector2(10, 9))
	check.call(c.reference.rect.is_equal_approx(Rect2(2, 5, 16, 8)), "dragging moves it: %s" % c.reference.rect)
	_drag(e, Vector2(18, 13), Vector2(10, 13))
	check.call(c.reference.rect.size.is_equal_approx(Vector2(16, 8)), "a corner follows the direction that asks for more")
	_drag(e, Vector2(18, 13), Vector2(26, 17))
	check.call(c.reference.rect.is_equal_approx(Rect2(2, 5, 24, 12)), "a corner scales it: %s" % c.reference.rect)
	e._reference_shape.button_pressed = false
	_drag(e, Vector2(26, 17), Vector2(18, 17))
	check.call(c.reference.rect.is_equal_approx(Rect2(2, 5, 16, 12)), "without proportions it is stretched: %s" % c.reference.rect)
	var key := InputEventKey.new()
	key.keycode = KEY_LEFT
	key.pressed = true
	c._gui_input(key)
	check.call(c.reference.rect.position.is_equal_approx(Vector2(1, 5)), "arrow keys move it")
	check.call(not SpriteFormat.art_rect(e.frames).has_area() and e._undo.is_empty() and not e.dirty, "nothing was drawn meanwhile")
	check.call(JSON.stringify(e.to_document()) == saved_as, "and nothing of it is in the sprite")
	var lies := c.reference.rect
	e._tool_buttons["pencil"].pressed.emit()
	check.call(not c.adjusting() and e._reference_mode[false].button_pressed, "picking a tool locks it")
	e._set_color(Color.GREEN)
	_drag(e, Vector2(4.5, 8.5), Vector2(9.5, 8.5))
	check.call(c.reference.rect == lies and e.frames[0].get_pixel(9, 8) == Color.GREEN, "then the mouse draws and it stays")
	e._add_frame()
	e._show_state("left")
	check.call(c.reference.rect == lies, "also on other frames")
	e._set_adjusting(true)
	e._fit_reference()
	check.call(c.reference.rect == Rect2(0, 4, 16, 8), "Fit puts it back")
	e._close_reference()
	_drag(e, Vector2(1.5, 1.5), Vector2(1.5, 1.5))
	check.call(not e._reference_bar.visible and e.frames[0].get_pixel(1, 1).a == 1.0, "after closing it, drawing goes on")
	e._load_reference("no picture".to_ascii_buffer(), "notes.txt")
	check.call(c.reference == null and e._status.text.contains("notes.txt"), "a wrong file is explained: %s" % e._status.text)
	e.free()


func test_colors_come_from_the_image() -> void:
	var e := await _editor()
	var c := e._canvas
	e._load_reference(_picture().save_png_to_buffer(), "photo.png")
	e._set_color(Color.GREEN)
	e._set_tool("pencil")
	_drag(e, Vector2(4.5, 8.5), Vector2(4.5, 8.5))
	for pick in [[Vector2(12.5, 8.5), false, Color.BLUE], [Vector2(4.5, 8.5), false, Color.GREEN], [Vector2(4.5, 8.5), true, Color.RED]]:
		e._reference_front.button_pressed = pick[1]
		e._set_tool("pick")
		_drag(e, pick[0], pick[0])
		check.call(c.color.is_equal_approx(pick[2]) and c.tool == "pencil", "the picker takes what is on top at %s: %s" % [pick[0], c.color])
	e._set_tool("pick")
	_drag(e, Vector2(4.5, 1.5), Vector2(4.5, 1.5))
	check.call(c.tool == "pick", "beside the image there is nothing to pick")
	e.free()


func test_canvas_size_keeps_the_place() -> void:
	var e := await _editor()
	e._load_reference(_picture().save_png_to_buffer(), "photo.png")
	e.resize_canvas(33, 24)
	check.call(e._canvas.reference.rect == Rect2(8, 8, 16, 8), "it moves along with the drawing: %s" % e._canvas.reference.rect)
	e._undo_step(e._undo, e._redo, "undo")
	check.call(e._canvas.reference.rect == Rect2(0, 4, 16, 8), "and back")
	e.free()
