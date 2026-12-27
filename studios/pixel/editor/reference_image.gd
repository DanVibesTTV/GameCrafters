class_name ReferenceImage
extends RefCounted
## A picture to draw from in PixelStudio: a photo or sketch laid under or over
## the canvas. It is never part of the sprite, so nothing of it is saved.
##
## It starts in [member adjusting]: on top of the drawing, to be moved and scaled
## with the mouse. After that it stays where it is while the player draws.

## Bigger pictures are made smaller, which nobody sees behind a sprite.
const MAX_SIDE := 2048
const MAX_BYTES := 40 * 1024 * 1024
## The smallest it can be scaled to, in sprite pixels.
const MIN_SIDE := 2.0
const MOVE := Vector2i.ZERO
## Corners and edges to scale it by: which way each one lies from the middle.
const HANDLES: Array[Vector2i] = [
	Vector2i(-1, -1), Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1),
	Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0),
]

var image: Image
## Where it lies on the canvas, in sprite pixels.
var rect := Rect2()
var opacity := 0.5
var adjusting := true
## Scaling keeps the proportions.
var keep_shape := true
## Stays in front of the drawing even while drawing.
var in_front := false

var _texture := CanvasTexture.new()


func _init(p_image: Image) -> void:
	image = p_image
	image.convert(Image.FORMAT_RGBA8)
	var longest := maxi(image.get_width(), image.get_height())
	if longest > MAX_SIDE:
		var small := Vector2i((Vector2(image.get_size()) * MAX_SIDE / longest).round()).max(Vector2i.ONE)
		image.resize(small.x, small.y, Image.INTERPOLATE_TRILINEAR)
	image.generate_mipmaps()
	_texture.diffuse_texture = ImageTexture.create_from_image(image)


## Reads a PNG or JPEG file. Returns null and says why in [param errors] if it can't.
static func from_file(bytes: PackedByteArray, errors: PackedStringArray) -> ReferenceImage:
	if bytes.size() > MAX_BYTES:
		errors.append("The file is bigger than %d MB." % (MAX_BYTES / 1024 / 1024))
		return null
	var img := Image.new()
	var err := ERR_FILE_UNRECOGNIZED
	# What is in the file counts, not its name: many a .png is a JPEG.
	if bytes.slice(0, 4) == PackedByteArray([0x89, 0x50, 0x4E, 0x47]):
		err = img.load_png_from_buffer(bytes)
	elif bytes.slice(0, 3) == PackedByteArray([0xFF, 0xD8, 0xFF]):
		err = img.load_jpg_from_buffer(bytes)
		if err == OK:
			_turn_upright(img, _jpeg_orientation(bytes))
	else:
		errors.append("Only PNG and JPEG pictures work here.")
		return null
	if err != OK or img.is_empty():
		errors.append("The picture is damaged or of an unusual kind.")
		return null
	return ReferenceImage.new(img)


## Phones save photos lying on their side, with a note on how to turn them.
## Returns that note: 1 (upright) to 8.
static func _jpeg_orientation(bytes: PackedByteArray) -> int:
	var at := 2
	while at + 4 <= bytes.size() and bytes[at] == 0xFF and bytes[at + 1] != 0xDA:
		var length := bytes[at + 2] << 8 | bytes[at + 3]
		if bytes[at + 1] == 0xE1 and bytes.slice(at + 4, at + 10) == PackedByteArray([0x45, 0x78, 0x69, 0x66, 0, 0]):
			return _exif_orientation(bytes.slice(at + 10, at + 2 + length))
		at += 2 + length
	return 1


static func _exif_orientation(tiff: PackedByteArray) -> int:
	if tiff.size() < 10:
		return 1
	var data := StreamPeerBuffer.new()
	data.data_array = tiff
	data.big_endian = tiff[0] == 0x4D
	data.seek(4)
	var list := data.get_u32()
	if list + 2 > tiff.size():
		return 1
	data.seek(list)
	for i in data.get_u16():
		var entry := list + 2 + i * 12
		if entry + 12 > tiff.size():
			break
		data.seek(entry)
		if data.get_u16() == 0x0112:
			data.seek(entry + 8)
			return data.get_u16()
	return 1


static func _turn_upright(img: Image, orientation: int) -> void:
	match orientation:
		3: img.rotate_180()
		5, 6: img.rotate_90(CLOCKWISE)
		7, 8: img.rotate_90(COUNTERCLOCKWISE)
		4: img.flip_y()
	if orientation in [2, 5, 7]:
		img.flip_x()


## Lays the whole picture into the middle of a canvas, as big as it fits.
func fit(canvas: Vector2) -> void:
	var dims := Vector2(image.get_size())
	dims *= minf(canvas.x / dims.x, canvas.y / dims.y)
	rect = Rect2((canvas - dims) / 2.0, dims)


## Where [param start] ends up when [param handle] is dragged by [param by].
## The side or corner across from the handle stays where it is.
static func dragged(start: Rect2, handle: Vector2i, by: Vector2, keep: bool) -> Rect2:
	if handle == MOVE:
		return Rect2(start.position + by, start.size)
	var dims := start.size + by * Vector2(handle)
	if keep:
		var grown := dims / start.size
		var factor := grown.x if handle.y == 0 else grown.y if handle.x == 0 else maxf(grown.x, grown.y)
		dims = start.size * maxf(factor, minf(1.0, MIN_SIDE / minf(start.size.x, start.size.y)))
	else:
		dims = dims.max(start.size.min(Vector2.ONE * MIN_SIDE))
	var fixed := (Vector2.ONE - Vector2(handle)) / 2.0
	return Rect2(start.position + (start.size - dims) * fixed, dims)


## The average color of an area of the canvas, see-through where there is no picture.
func color_at(area: Rect2) -> Color:
	var dims := image.get_size()
	var scaling := Vector2(dims) / rect.size
	var from := Vector2i(((area.position - rect.position) * scaling).floor())
	var to := Vector2i(((area.end - rect.position) * scaling).ceil()).max(from + Vector2i.ONE)
	var part := Rect2i(from, to - from).intersection(Rect2i(Vector2i.ZERO, dims))
	var sum := Vector3.ZERO
	var weight := 0.0
	for y in range(part.position.y, part.end.y):
		for x in range(part.position.x, part.end.x):
			var c := image.get_pixel(x, y)
			sum += Vector3(c.r, c.g, c.b) * c.a
			weight += c.a
	if weight == 0.0:
		return Color(0, 0, 0, 0)
	sum /= weight
	return Color(sum.x, sum.y, sum.z)


## Draws it on the canvas, whose first pixel is at [param origin]. With
## [param clip], only what lies within that area (in sprite pixels) shows.
func draw(on: CanvasItem, origin: Vector2, zoom: float, clip := Rect2()) -> void:
	var part := rect.intersection(clip) if clip.has_area() else rect
	if not part.has_area():
		return
	var scaling := Vector2(image.get_size()) / rect.size
	# A photo gets smooth, enlarged pixel art stays sharp.
	_texture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if zoom >= maxf(scaling.x, scaling.y) else CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	on.draw_texture_rect_region(_texture, Rect2(origin + part.position * zoom, part.size * zoom),
		Rect2((part.position - rect.position) * scaling, part.size * scaling), Color(1, 1, 1, opacity))
