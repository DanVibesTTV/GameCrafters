class_name BlockTiles
extends RefCounted
## Pixel art for the terrain blocks, baked into one small texture per block
## state. A game can use its own sprites instead (see GameArt).

const SIZE := ShooterBlocks.BLOCK_SIZE
## Main colour of each block, for the minimap and debris.
const COLORS := {"steel": Color("8d99ae"), "brick": Color("c8553d"), "spikes": Color("ef476f")}

static var _cache := {}


## Texture of a block. [param hits] is how many hits a brick has taken.
static func texture(type: String, hits: int = 0) -> ImageTexture:
	var key := "%s%d" % [type, hits]
	if not _cache.has(key):
		_cache[key] = ImageTexture.create_from_image(image(type, hits))
	return _cache[key]


static func image(type: String, hits: int = 0) -> Image:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	match type:
		"steel": _draw_steel(img)
		"brick": _draw_brick(img, hits)
		"spikes": _draw_spikes(img)
	return img


## A bevelled steel plate with a screw hole in each corner.
static func _draw_steel(img: Image) -> void:
	img.fill(Color("8d99ae"))
	img.fill_rect(Rect2i(0, 0, SIZE, 1), Color("cdd5e0"))
	img.fill_rect(Rect2i(0, 0, 1, SIZE), Color("cdd5e0"))
	img.fill_rect(Rect2i(0, SIZE - 1, SIZE, 1), Color("4a5468"))
	img.fill_rect(Rect2i(SIZE - 1, 0, 1, SIZE), Color("4a5468"))
	for y in [2, SIZE - 4]:
		for x in [2, SIZE - 4]:
			img.fill_rect(Rect2i(x, y, 2, 2), Color("2b3142"))
			img.set_pixel(x + 1, y + 1, Color("5c667a"))
	for i in 5:  # a brushed highlight
		img.set_pixel(5 + i, 9 - i, Color("a9b4c6"))
		img.set_pixel(6 + i, 10 - i, Color("a9b4c6"))


## Four rows of small bricks; every hit adds a crack.
static func _draw_brick(img: Image, hits: int) -> void:
	img.fill(Color("5a2a22"))
	for row in 4:
		var start := 0 if row % 2 == 0 else -4
		for i in 3:
			var x := start + i * 8
			var from := maxi(x, 0)
			var to := mini(x + 7, SIZE)
			if to <= from:
				continue
			var shade := Color("c8553d") if (row + i) % 3 else Color("b34a35")
			img.fill_rect(Rect2i(from, row * 4, to - from, 3), shade)
			img.fill_rect(Rect2i(from, row * 4, to - from, 1), Color("e07a5f"))
	draw_cracks(img, hits)


## Cracks from hits. Only drawn where the block has pixels.
static func draw_cracks(img: Image, hits: int) -> void:
	var cracks := [
		[Vector2i(4, 0), Vector2i(5, 1), Vector2i(5, 2), Vector2i(6, 3), Vector2i(7, 4), Vector2i(7, 5), Vector2i(8, 6), Vector2i(7, 7), Vector2i(6, 8)],
		[Vector2i(15, 6), Vector2i(14, 7), Vector2i(13, 7), Vector2i(12, 8), Vector2i(11, 9), Vector2i(11, 10), Vector2i(10, 11), Vector2i(9, 12),
			Vector2i(9, 13), Vector2i(8, 14), Vector2i(8, 15), Vector2i(10, 9), Vector2i(9, 8), Vector2i(2, 11), Vector2i(3, 12), Vector2i(4, 12)],
	]
	for n in mini(hits, cracks.size()):
		for p in cracks[n]:
			if img.get_pixelv(p).a > 0.0:
				img.set_pixelv(p, Color("1d0d0a"))


## A dark core with two pointed spikes on every side.
static func _draw_spikes(img: Image) -> void:
	img.fill_rect(Rect2i(3, 3, 10, 10), Color("8a2846"))
	img.fill_rect(Rect2i(4, 4, 8, 8), Color("4a1528"))
	img.fill_rect(Rect2i(6, 6, 4, 4), Color("ef476f"))
	for tip in [5, 10]:
		for depth in 3:
			for across in range(-depth, depth + 1):
				var c := Color("ffffff") if across < 0 else (Color("cdd5e0") if across == 0 else Color("8d99ae"))
				img.set_pixel(tip + across, depth, c)
				img.set_pixel(tip + across, SIZE - 1 - depth, c)
				img.set_pixel(depth, tip + across, c)
				img.set_pixel(SIZE - 1 - depth, tip + across, c)
