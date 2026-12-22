class_name SpriteSet
extends RefCounted
## A game's sprites, ready to draw. Built once from the package's assets
## ("assets": {"sprites": {id: sprite}}); broken sprites are left out, and the
## caller falls back to its built-in art.

## sprite id -> {images, textures, fps, art: Rect2 around everything drawn, color}
var _sprites := {}


func _init(assets: Dictionary = {}) -> void:
	var sprites = assets.get("sprites", {})
	if typeof(sprites) != TYPE_DICTIONARY:
		return
	for id in sprites:
		if typeof(sprites[id]) != TYPE_DICTIONARY:
			continue
		var result := SpriteFormat.prepare(sprites[id])
		if not result.ok():
			continue
		var images := SpriteFormat.images(result.document)
		_sprites[id] = {
			"images": images,
			"textures": images.map(func(img): return ImageTexture.create_from_image(img)),
			"fps": int(result.document["fps"]),
			"art": Rect2(SpriteFormat.art_rect(images)),
			"color": _main_color(images[0]),
		}


func has(id: String) -> bool:
	return _sprites.has(id)


func frame_count(id: String) -> int:
	return _sprites[id]["images"].size()


## Which frame shows at [param tick] (60 per second).
func frame_at(id: String, tick: int) -> int:
	var s: Dictionary = _sprites[id]
	return tick * int(s["fps"]) / 60 % s["images"].size()


func image(id: String, frame: int = 0) -> Image:
	return _sprites[id]["images"][frame]


## Average color, for minimaps.
func color(id: String) -> Color:
	return _sprites[id]["color"]


## Draws the sprite with the middle of its art on [param center], so where it
## sits on its canvas does not matter.
func draw(canvas: CanvasItem, id: String, center: Vector2, scale: float = 1.0, tint: Color = Color.WHITE, tick: int = 0) -> void:
	var s: Dictionary = _sprites[id]
	var art: Rect2 = s["art"]
	var at := (center - art.size * scale / 2.0).floor()
	canvas.draw_texture_rect_region(s["textures"][frame_at(id, tick)], Rect2(at, art.size * scale), art, tint)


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
