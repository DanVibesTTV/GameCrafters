class_name ItemArt
extends RefCounted
## Built-in pictures of what lies and stands around in a beat 'em up: items
## (BrawlerBlocks.ITEMS), the looks of own ones (GameItems.LOOKS), crates and barrels (BrawlerBlocks.PROPS) and bottles.
## All stand on the middle of their lower edge.

const PALETTE := {
	"k": Color("1a1426"), "w": Color("ffffff"), "r": Color("ef476f"), "R": Color("a32a4e"), "p": Color("ff9fb5"),
	"b": Color("e0a45c"), "B": Color("a86a34"), "d": Color("6e4326"), "g": Color("7ae582"), "G": Color("3a9a55"),
	"y": Color("ffd166"), "Y": Color("d9952f"), "m": Color("b4bccd"), "M": Color("6f7890"), "D": Color("474e63"),
	"c": Color("f7ecd0"), "o": Color("ff8c42"),
	"u": Color("5fa8f3"), "U": Color("2f62b0"),
}
const PICTURES := {
	"snack": [
		"...kkkkkk...",
		"..kbbbcbbk..",
		".kbbcbbbbbk.",
		"kbbbbbcbbbBk",
		"kggGggGggGgk",
		"kddddddddddk",
		"kyyddyyddyyk",
		"kBbbbbbbbBBk",
		".kkkkkkkkkk.",
	],
	"meal": [
		".....kkkkk......",
		"...kkbbbbbkk....",
		"..kbbcbbbbBBk...",
		".kbbcbbbbbbBBkk.",
		".kbbbbbbbBBBkcck",
		".kbbbbbbBBBBkkck",
		"kwkBBBBBBBBkwwk.",
		"kwwkkkkkkkkwwwk.",
		".kwwwwwwwwwwwk..",
		"..kkkkkkkkkkk...",
	],
	"life": [
		".kkk.kkk.",
		"krrrkrrrk",
		"krwprrrRk",
		"krprrrrRk",
		"krrrrrRRk",
		".krrrRRk.",
		"..krRRk..",
		"...kRk...",
		"....k....",
	],
	"power": [
		"......kkk..",
		".....kyyk..",
		"....kyyk...",
		"...kywk....",
		"..kywykkkk.",
		".kyyyyyyyk.",
		".kkkkyyYk..",
		"...kyyYk...",
		"..kyyYk....",
		"..kyYk.....",
		"..kkk......",
	],
	"pipe": [
		"................kkk.",
		".kkkkkkkkkkkkkkkmmDk",
		"kmmwmmmmmmwmmmmmmMDk",
		"kMMMMMMMMMMMMMMMMMDk",
		".kkkkkkkkkkkkkkkMDDk",
		"................kkk.",
	],
	"key": [
		".kkkk........",
		"kyyyyk.......",
		"kywkyykkkkkkk",
		"kykkyyyyyyyyk",
		"kyykyYYkYkYYk",
		"kYYYYkkkYkYkk",
		".kkkk...k.k..",
	],
	"red_key": [
		".kkkk........",
		"krrrrk.......",
		"krwkrrkkkkkkk",
		"krkkrrrrrrrrk",
		"krrkrRRkRkRRk",
		"kRRRRkkkRkRkk",
		".kkkk...k.k..",
	],
	"blue_key": [
		".kkkk........",
		"kuuuuk.......",
		"kuwkuukkkkkkk",
		"kukkuuuuuuuuk",
		"kuukuUUkUkUUk",
		"kUUUUkkkUkUkk",
		".kkkk...k.k..",
	],
	"card": [
		"kkkkkkkkkkkkk",
		"kuuuuuuuuuuuk",
		"kwwwwwwwwwwwk",
		"kuuuuuuuuuuuk",
		"kuyyyuuuwwwuk",
		"kuyYyuuuuuuuk",
		"kUyyyUUUwwUUk",
		"kUUUUUUUUUUUk",
		"kkkkkkkkkkkkk",
	],
	"gem": [
		"..kkkkkkk..",
		".kgwggggGk.",
		"kgwggggGgGk",
		"kkkkkkkkkkk",
		"kggwgggGGGk",
		".kggwgGGGk.",
		"..kggwGGk..",
		"...kgGGk...",
		"....kGk....",
		".....k.....",
	],
	"coin": [
		"...kkkkk...",
		"..kyyyyyk..",
		".kywwyyyYk.",
		"kywyYYYyyYk",
		"kywyYyyyyYk",
		"kyyyYyyyyYk",
		"kyyyYYYyYYk",
		".kyyyyyYYk.",
		"..kYYYYYk..",
		"...kkkkk...",
	],
	"potion": [
		"...kkkk...",
		"...kddk...",
		"...kkkk...",
		"...kcck...",
		"..kccccBk.",
		".kcccccck.",
		"krrwrrrrRk",
		"krwrrrrrRk",
		"krrrrrrRRk",
		"krrrrrRRRk",
		".kRRRRRRk.",
		"..kkkkkk..",
	],
	"star": [
		"......k......",
		".....kyk.....",
		".....kyk.....",
		"....kywyk....",
		"kkkkkywyykkkk",
		"kyywwwyyyyyYk",
		".kyyyyyyyyYk.",
		"..kyyyyyyYk..",
		"..kyyyyyyYk..",
		".kyyyYkYyyYk.",
		".kyYkk.kkYYk.",
		".kkk.....kkk.",
	],
	"scroll": [
		".kkkkkkkkkk.",
		"kccccccccBBk",
		"kkkccccccckk",
		"..kcddddck..",
		"..kcccccck..",
		"..kcdddcck..",
		"..kcccccck..",
		"..kcddddck..",
		"kkkccccccckk",
		"kccccccccBBk",
		".kkkkkkkkkk.",
	],
	"battery": [
		"...kkkk...",
		"..kmmmmk..",
		"kkkkkkkkkk",
		"kgggwgggGk",
		"kgggyygGGk",
		"kggyygggGk",
		"kgyyyyggGk",
		"kggyyggGGk",
		"kggyggGGGk",
		"kDDDDDDDDk",
		"kDDDDDDDDk",
		"kkkkkkkkkk",
	],
	"bottle": [
		".kk.",
		"kGGk",
		".kk.",
		"kgGk",
		"kgGk",
		"kGGk",
		".kk.",
	],
}

static var _made := {}


static func texture(id: String, hits := 0) -> Texture2D:
	var key := "%s%d" % [id, hits]
	if not _made.has(key):
		_made[key] = ImageTexture.create_from_image(make_image(id, hits))
	return _made[key]


static func draw(canvas: CanvasItem, id: String, foot: Vector2, scale := 1.0, tint := Color.WHITE, hits := 0) -> void:
	var picture := texture(id, hits)
	var size := picture.get_size() * scale
	canvas.draw_texture_rect(picture, Rect2((foot - Vector2(size.x / 2.0, size.y)).floor(), size), false, tint)


## [param hits]: how often a crate or barrel has been hit.
static func make_image(id: String, hits := 0) -> Image:
	if id == "crate":
		return _crate(hits)
	if id == "barrel":
		return _barrel(hits)
	var rows: Array = PICTURES[id]
	var img := SpriteFormat.new_image(rows[0].length(), rows.size())
	for y in rows.size():
		for x in rows[y].length():
			if rows[y][x] != ".":
				img.set_pixel(x, y, PALETTE[rows[y][x]])
	return img


static func _crate(hits: int) -> Image:
	var img := SpriteFormat.new_image(24, 26)
	img.fill(PALETTE["k"])
	img.fill_rect(Rect2i(1, 1, 22, 5), Color("d9a566"))  # top
	img.fill_rect(Rect2i(1, 6, 22, 1), Color("8a5a30"))
	img.fill_rect(Rect2i(1, 7, 22, 18), Color("b97f45"))
	for x in [8, 15]:
		img.fill_rect(Rect2i(x, 7, 1, 18), Color("8a5a30"))
		img.fill_rect(Rect2i(x, 1, 1, 5), Color("b5834a"))
	for i in 14:
		img.fill_rect(Rect2i(4 + i, 9 + i, 2, 1), Color("7a4c27"))
		img.fill_rect(Rect2i(4 + i, 8 + i, 2, 1), Color("d9a566"))
	for r in [Rect2i(1, 7, 22, 3), Rect2i(1, 22, 22, 3), Rect2i(1, 7, 3, 18), Rect2i(20, 7, 3, 18)]:
		img.fill_rect(r, Color("cc9455"))
	img.fill_rect(Rect2i(1, 24, 22, 1), Color("8a5a30"))
	for at in [Vector2i(2, 8), Vector2i(21, 8), Vector2i(2, 23), Vector2i(21, 23)]:
		img.set_pixelv(at, PALETTE["d"])
	_crack(img, hits)
	return img


static func _barrel(hits: int) -> Image:
	var img := SpriteFormat.new_image(20, 28)
	for y in 28:
		var bulge := 9.0 + sin(PI * y / 27.0)
		for x in 20:
			var out := absf(x - 9.5)
			if out > bulge or (y in [0, 27] and out > 7) or (y in [1, 26] and out > 8):
				continue
			var c := Color("3d6fb0").lerp(Color("6fa8e8"), clampf(1.0 - absf(x - 6) / 5.0, 0, 1)).lerp(Color("23406e"), clampf((x - 10) / 9.0, 0, 1))
			if y in [9, 18]:
				c = c.lightened(0.25)
			if y in [10, 19]:
				c = c.darkened(0.35)
			if y < 5:
				c = Color("2a4b80") if y in [1, 2, 3] and out < 7 else Color("8dbcf0")
			if out > bulge - 1.0 or y in [0, 27]:
				c = PALETTE["k"]
			img.set_pixel(x, y, c)
	for y in 5:  # a sign
		for x in range(8 - y / 2, 12 + y / 2):
			img.set_pixel(x, 12 + y, PALETTE["y"])
	img.set_pixel(9, 14, PALETTE["k"])
	img.set_pixel(10, 15, PALETTE["k"])
	_crack(img, hits)
	return img


static func _crack(img: Image, hits: int) -> void:
	for h in hits:
		var at := Vector2i(6 + h * 8, 7)
		for i in 14:
			if img.get_pixelv(at).a > 0.0:
				img.set_pixelv(at, PALETTE["k"])
			at += Vector2i([1, -1, 1, 0][(i + h) % 4], 1)
