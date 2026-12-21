class_name StarterSprite
extends RefCounted
## The small animated slime PixelStudio opens with, so there is something to
## change right away.

const COLORS := {"d": "14532d", "g": "2fa866", "l": "7ae582", "h": "b8f2c9", "w": "ffffff", "k": "0b0d1f"}
const FRAMES := [
	[
		"................",
		"................",
		"................",
		".....dddddd.....",
		"...ddllllllgd...",
		"..dlhhllllllgd..",
		"..dlhlllllllgd..",
		".dllllllllllggd.",
		".dllwwllllwwlgd.",
		".dllwkllllwklgd.",
		".dllwkllllwklgd.",
		".dlllllkklllggd.",
		".dgllllllllgggd.",
		".dggggggggggggd.",
		"..dddddddddddd..",
		"................",
	],
	[
		"................",
		"................",
		"................",
		"................",
		"................",
		"....dddddddd....",
		"..ddllllllllgd..",
		".dlhhlllllllggd.",
		".dlhllllllllggd.",
		"dlllwwllllwwllgd",
		"dlllwkllllwkllgd",
		"dllllllkkllllggd",
		"dgllllllllllgggd",
		"dggggggggggggggd",
		".dddddddddddddd.",
		"................",
	],
]


static func build() -> Dictionary:
	var sprite := SpriteFormat.new_sprite("Slime")
	sprite["palette"] = "arcade16"
	sprite["fps"] = 3
	sprite["tags"] = ["enemy"]
	SpriteFormat.set_images(sprite, FRAMES.map(_image))
	return sprite


static func _image(rows: Array) -> Image:
	var img := SpriteFormat.new_image(rows[0].length(), rows.size())
	for y in rows.size():
		for x in rows[y].length():
			if COLORS.has(rows[y][x]):
				img.set_pixel(x, y, Color(COLORS[rows[y][x]]))
	return img
