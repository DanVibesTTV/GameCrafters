class_name SpriteSet
extends RefCounted
## A game's sprites, ready to draw. Built once from the package's assets
## ("assets": {"sprites": {id: sprite}}); broken sprites are left out, and the
## caller falls back to its built-in art.

## sprite id -> {images, fps, art: Rect2 around everything drawn when idle, color,
## states: {state: {textures, art}}}
var _sprites := {}
## Turned pictures made so far: [id, state, frame, eighth] -> texture.
var _turned := {}


func _init(assets: Dictionary = {}) -> void:
	var sprites = assets.get("sprites", {})
	if typeof(sprites) != TYPE_DICTIONARY:
		return
	for id in sprites:
		if typeof(sprites[id]) != TYPE_DICTIONARY or SpriteFormat.is_stage(sprites[id]):  # stages are drawn as a whole
			continue
		var result := SpriteFormat.prepare(sprites[id])
		if not result.ok():
			continue
		var images := SpriteFormat.images(result.document)
		_sprites[id] = {
			"images": images,
			"fps": int(result.document["fps"]),
			"art": Rect2(SpriteFormat.art_rect(images)),
			"color": _main_color(images[0]),
			"states": {SpriteFormat.IDLE: _look(images)},
		}
		for state in result.document["states"]:
			_sprites[id]["states"][state] = _look(SpriteFormat.images(result.document, state))


static func _look(images: Array[Image]) -> Dictionary:
	return {"images": images, "textures": images.map(func(img): return ImageTexture.create_from_image(img)), "art": Rect2(SpriteFormat.art_rect(images))}


func has(id: String) -> bool:
	return _sprites.has(id)


func frame_count(id: String) -> int:
	return _sprites[id]["images"].size()


## How many frames one of its states has.
func state_frames(id: String, state: String) -> int:
	return _sprites[id]["states"][state]["images"].size()


## The optional states this sprite has.
func states(id: String) -> Array:
	return _sprites[id]["states"].keys().slice(1)


## Which frame shows at [param tick] (60 per second).
func frame_at(id: String, tick: int, state: String = SpriteFormat.IDLE) -> int:
	var s: Dictionary = _sprites[id]
	return tick * int(s["fps"]) / 60 % s["states"][state]["images"].size()


func image(id: String, frame: int = 0) -> Image:
	return _sprites[id]["images"][frame]


## Size of what is drawn on the idle picture, without the empty space around it.
func art_size(id: String) -> Vector2:
	return _sprites[id]["art"].size


## Average color, for minimaps.
func color(id: String) -> Color:
	return _sprites[id]["color"]


## The frame at [param tick] for drawing in 3D: [texture, Rect2 of the idle art on it].
func picture(id: String, tick: int) -> Array:
	return [_sprites[id]["states"][SpriteFormat.IDLE]["textures"][frame_at(id, tick)], _sprites[id]["art"]]


## Draws the sprite with the middle of its art on [param center], so where it
## sits on its canvas does not matter. Other states keep their place on the canvas
## next to the idle art, so a sprite does not jump when its state changes.
## [param eighth]: turned clockwise by this many eighths of a full turn.
## [param at_frame]: this frame instead of the one for [param tick].
func draw(canvas: CanvasItem, id: String, center: Vector2, scale: float = 1.0, tint: Color = Color.WHITE, tick: int = 0, state: String = SpriteFormat.IDLE, eighth: int = 0, at_frame: int = -1) -> void:
	var s: Dictionary = _sprites[id]
	if not s["states"].has(state):
		state = SpriteFormat.IDLE
	var frame := at_frame if at_frame >= 0 else frame_at(id, tick, state)
	if eighth != 0:
		var turned := _turned_texture(id, state, frame, eighth)
		var size := turned.get_size() * scale
		canvas.draw_texture_rect(turned, Rect2((center - size / 2.0).floor(), size), false, tint)
		return
	var idle: Rect2 = s["art"]
	var art: Rect2 = s["states"][state]["art"]
	var at := (center - idle.size * scale / 2.0).floor() + (art.position - idle.position) * scale
	canvas.draw_texture_rect_region(s["states"][state]["textures"][frame], Rect2(at, art.size * scale), art, tint)


## The frame turned around the middle of the idle art, on a canvas that fits it
## in every direction. Pixels stay whole pixels.
func _turned_texture(id: String, state: String, frame: int, eighth: int) -> Texture2D:
	var key := [id, state, frame, eighth]
	if not _turned.has(key):
		var middle: Vector2 = _sprites[id]["art"].get_center()
		var look: Dictionary = _sprites[id]["states"][state]
		var from: Image = look["images"][frame]
		var reach := 0.0
		for corner in [Vector2.ZERO, Vector2(1, 0), Vector2(0, 1), Vector2.ONE]:
			reach = maxf(reach, middle.distance_to(look["art"].position + look["art"].size * corner))
		var side := ceili(reach) * 2
		var out := SpriteFormat.new_image(side, side)
		var turn := Transform2D(-eighth * TAU / 8.0, Vector2.ZERO)
		for y in side:
			for x in side:
				# The tiny shift settles which pixel is meant on the line between two.
				var at := Vector2i((middle + turn * Vector2(x + 0.5 - side / 2.0, y + 0.5 - side / 2.0) + Vector2(0.01, 0.01)).floor())
				if at.x >= 0 and at.y >= 0 and at.x < from.get_width() and at.y < from.get_height():
					out.set_pixel(x, y, from.get_pixelv(at))
		_turned[key] = ImageTexture.create_from_image(out)
	return _turned[key]


## A square picture of the sprite for buttons and lists.
static func icon(img: Image, size: int = 24) -> ImageTexture:
	var side := maxi(img.get_width(), img.get_height())
	var out := SpriteFormat.new_image(side, side)
	out.blit_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), (Vector2i(side, side) - img.get_size()) / 2)
	out.resize(size, size, Image.INTERPOLATE_NEAREST)
	return ImageTexture.create_from_image(out)


static func _main_color(img: Image) -> Color:
	var sum := Vector3.ZERO
	var count := 0
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a > 0.5:
				sum += Vector3(c.r, c.g, c.b)
				count += 1
	return Color(sum.x / count, sum.y / count, sum.z / count) if count > 0 else Color.WHITE
