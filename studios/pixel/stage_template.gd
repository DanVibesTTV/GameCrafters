class_name StageTemplate
extends RefCounted
## A stage for beat 'em ups to start from in PixelStudio: one of the built-in
## looks, taken apart into its layers.

## The looks that come with a street lamp as an example of a foreground.
const WITH_LAMP := ["street", "alley", "harbor"]


static func build(look: String) -> Dictionary:
	var label: String = BrawlerBlocks.LOOKS[look]
	var sprite := empty("My %s" % (label.left(1).to_lower() + label.substr(1)))
	var near := StageArt.make_image(look, "near", 0)
	var size := near.get_size()
	var wall := SpriteFormat.new_image(size.x, size.y)
	wall.blit_rect(near, Rect2i(0, 0, size.x, StageArt.WALL), Vector2i.ZERO)
	var street := SpriteFormat.new_image(size.x, size.y)
	street.blit_rect(near, Rect2i(0, StageArt.WALL, size.x, size.y - StageArt.WALL), Vector2i(0, StageArt.WALL))
	var far := StageArt.make_image(look, "far", 0)
	var sky := SpriteFormat.new_image(size.x, size.y)
	sky.blit_rect(far, Rect2i(Vector2i.ZERO, far.get_size()), Vector2i.ZERO)
	SpriteFormat.set_images(sprite, [street])
	SpriteFormat.set_state_images(sprite, "sky", [sky])
	SpriteFormat.set_state_images(sprite, "wall", [wall])
	if look in WITH_LAMP:
		SpriteFormat.set_state_images(sprite, "front", [_lamp(size)])
	return sprite


## A stage on which nothing is drawn yet.
static func empty(title := "Untitled stage") -> Dictionary:
	var sprite := SpriteFormat.new_sprite(title, SpriteFormat.STAGE_WIDTHS.back(), SpriteFormat.STAGE_HEIGHT)
	sprite["use"] = SpriteFormat.STAGE
	sprite["tags"] = ["stage"]
	SpriteFormat.set_images(sprite, [SpriteFormat.new_image(sprite["width"], sprite["height"])])
	return sprite


static func _lamp(size: Vector2i) -> Image:
	var img := SpriteFormat.new_image(size.x, size.y)
	var iron := Color("1c1e2b")
	var edge := Color("3d4258")
	const X := 272
	for part in [[X, 52, 6, 188, iron], [X, 52, 2, 188, edge], [X - 4, 216, 14, 24, iron], [X - 4, 216, 14, 2, edge], [X - 2, 120, 10, 3, edge],
			[X - 26, 46, 34, 5, iron], [X - 26, 46, 34, 1, edge], [X - 30, 50, 18, 7, iron], [X - 28, 57, 14, 3, Color("fff0b8")]]:
		img.fill_rect(Rect2i(part[0], part[1], part[2], part[3]), part[4])
	return img
