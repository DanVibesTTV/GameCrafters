class_name StageArt
extends RefCounted
## The built-in looks of a beat 'em up's stage segments (BrawlerBlocks.LOOKS):
## a wall and floor that move with the stage, and a view far behind that moves
## slower. Every picture is drawn once, pixel by pixel, and kept.
## A segment can show a stage from PixelStudio instead ([StagePicture]).

const WIDTH := 320
const HEIGHT := 240
## Where the wall meets the floor. Fighters stand a little in front of it.
const WALL := 138
const FAR := 0.3

## How fast an own foreground passes. It is closer than the fighters.
const NEAR := 1.25
## Width of the strips in which a foreground fades, and how much stays of it.
const STRIP := 4
const FADED := 0.3
## Parts of [method draw].
enum {ALL, SKY, STREET}

static var _made := {}


## Draws the stage as it shows in [param area] of the canvas, from stage
## distance [param camera] on. [param art] has the game's own stages.
## [param part]: only what is behind the walls (SKY), or only the rest (STREET), so
## something can fly in between.
static func draw(canvas: CanvasItem, segments: Array, camera: float, area: Rect2, scale := 1.0, art: GameArt = null, part := ALL) -> void:
	for p in _parts(segments, camera, area, scale):
		var s: Dictionary = p["segment"]
		var own := art.stage(s) if art else null
		if own == null:
			if part != STREET:
				_tile(canvas, _picture(s["look"], "far", 0), null, p["area"], camera * FAR + (p["left"] - camera), scale)
			if part != SKY:
				_tile(canvas, _picture(s["look"], "near", 0), _picture(s["look"], "near", 1), p["area"], p["left"] - p["began"], scale)
			continue
		if part != STREET:
			canvas.draw_rect(p["area"], GameBackground.BASE)
		for layer in own.layers:
			if layer != "front" and (part == ALL or (part == SKY) == (layer == "sky")):
				_tile(canvas, own.layers[layer], null, p["area"], _offset(p, camera, FAR if layer == "sky" else 1.0), scale)


## Draws what own stages have in front of everyone. It fades around
## [param behind] (areas in stage pixels next to the camera), so nobody
## disappears behind it.
static func draw_front(canvas: CanvasItem, segments: Array, camera: float, area: Rect2, scale: float, art: GameArt, behind: Array[Rect2]) -> void:
	for p in _parts(segments, camera, area, scale):
		var own := art.stage(p["segment"])
		if own == null or not own.layers.has("front"):
			continue
		var picture: Texture2D = own.layers["front"]
		var offset := floorf(_offset(p, camera, NEAR))
		var at: Rect2 = p["area"]
		var total := at.size.x / scale
		var from: float = p["left"] - camera
		# Strips that are as strong as the one before are drawn in one go.
		var start := 0.0
		var strength := -1.0
		var x := 0.0
		while x < total:
			var into := fposmod(offset + x, picture.get_width())
			var wide := minf(STRIP - fposmod(into, STRIP), total - x)
			var now := own.strength(int(into) / STRIP, from + x + wide / 2.0, behind)
			if x > 0.0 and (now != strength or into == 0.0):
				_front_strip(canvas, picture, at, offset, start, x, scale, strength)
				start = x
			strength = now
			x += wide
		_front_strip(canvas, picture, at, offset, start, total, scale, strength)


static func _front_strip(canvas: CanvasItem, picture: Texture2D, area: Rect2, offset: float, from: float, to: float, scale: float, strength: float) -> void:
	canvas.draw_texture_rect_region(picture, Rect2(area.position + Vector2(from * scale, 0), Vector2(to - from, picture.get_height()) * scale),
		Rect2(fposmod(offset + from, picture.get_width()), 0, to - from, picture.get_height()), Color(1, 1, 1, strength))


## How far into its picture a layer is where a part begins. When the screen
## stands at the start of a look, every layer begins at the left edge.
static func _offset(part: Dictionary, camera: float, speed: float) -> float:
	return (camera - part["began"]) * speed + (part["left"] - camera)


## The segments that show: {segment, area (on the canvas), left (stage distance), began}
static func _parts(segments: Array, camera: float, area: Rect2, scale: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var from := 0.0
	var shown := area.size.x / scale
	# Where the look of this segment began. The wall runs on through segments that join.
	var began := 0.0
	for i in segments.size():
		var length := float(segments[i]["length"])
		var left := maxf(from, camera)
		var right := minf(from + length, camera + shown)
		if right > left:
			out.append({"segment": segments[i], "left": left, "began": began,
				"area": Rect2(area.position.x + (left - camera) * scale, area.position.y, (right - left) * scale, HEIGHT * scale)})
		from += length
		if not BrawlerFormat.joins_next(segments, i):
			began = from
	return out


## Repeats a picture (or two in turn) to the right, beginning [param offset] pixels into it.
static func _tile(canvas: CanvasItem, one: Texture2D, other: Texture2D, area: Rect2, offset: float, scale: float) -> void:
	offset = floorf(offset)
	var width := one.get_width()
	var x := 0.0
	var total := area.size.x / scale
	while x < total:
		var place := offset + x
		var into := fposmod(place, width)
		var wide := minf(width - into, total - x)
		var picture := one if other == null or posmod(floori(place / width), 2) == 0 else other
		canvas.draw_texture_rect_region(picture, Rect2(area.position + Vector2(x * scale, 0), Vector2(wide, picture.get_height()) * scale), Rect2(into, 0, wide, picture.get_height()))
		x += wide


static func _picture(look: String, layer: String, variant: int) -> Texture2D:
	var key := "%s/%s/%d" % [look, layer, variant]
	if not _made.has(key):
		_made[key] = ImageTexture.create_from_image(make_image(look, layer, variant))
	return _made[key]


## [param layer]: "far" or "near". [param variant]: 0 or 1, so walls differ.
static func make_image(look: String, layer: String, variant: int) -> Image:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s%d" % [look, variant])
	var img := SpriteFormat.new_image(WIDTH, WALL if layer == "far" else HEIGHT)
	if layer == "far":
		match look:
			"street": _city(img, rng, Color("151233"), Color("3a1f55"), Color("231c47"), 92)
			"alley": _city(img, rng, Color("0f1026"), Color("1f1a3d"), Color("191736"), 100)
			"rooftop": _city(img, rng, Color("1b1440"), Color("b0506a"), Color("2c1f52"), 78)
			"harbor": _sea(img, rng)
			_: img.fill(Color("141024"))
		return img
	match look:
		"street": _street(img, rng, variant)
		"alley": _alley(img, rng, variant)
		"harbor": _harbor(img, rng, variant)
		"rooftop": _rooftop(img, rng, variant)
		"arcade": _arcade(img, rng, variant)
	# The wall's shadow on the floor.
	for y in 5:
		for x in WIDTH:
			var c := img.get_pixel(x, WALL + y)
			img.set_pixel(x, WALL + y, c.darkened(0.4 - y * 0.08))
	return img


# --- Views far behind ------------------------------------------------------------------

static func _sky(img: Image, high: Color, low: Color) -> void:
	const BANDS := 12
	for y in img.get_height():
		var band := float(y) / img.get_height() * BANDS
		for x in WIDTH:
			# Bands with a dithered edge, as old games did it.
			var step := floorf(band) + (1.0 if fposmod(band, 1.0) > (0.75 if (x + y) % 2 == 0 else 0.95) else 0.0)
			img.set_pixel(x, y, high.lerp(low, clampf(step / (BANDS - 1), 0.0, 1.0)))


static func _city(img: Image, rng: RandomNumberGenerator, high: Color, low: Color, wall: Color, top: int) -> void:
	_sky(img, high, low)
	for i in 40:
		img.set_pixel(rng.randi() % WIDTH, rng.randi() % 50, Color(1, 1, 1, 1).darkened(rng.randf() * 0.5))
	for row in 2:
		var color := wall.lightened(0.09) if row == 0 else wall
		var x := 0
		while x < WIDTH:
			var w := mini(rng.randi_range(18, 42), WIDTH - x)
			var y := WALL - rng.randi_range(top - 40, top) + row * 26
			_box(img, x, y, w, WALL - y, color)
			_box(img, x, y, 1, WALL - y, color.lightened(0.08))
			if rng.randf() < 0.4:
				_box(img, x + w / 2, y - 9, 1, 9, color)
			for wy in range(y + 4, WALL - 4, 6):
				for wx in range(x + 3, x + w - 3, 5):
					if rng.randf() < 0.3:
						_box(img, wx, wy, 2, 3, [Color("e8b85a"), Color("8f7a5a"), Color("5f86a8")][rng.randi() % 3].darkened(0.35 if row == 0 else 0.15))
			x += w


static func _sea(img: Image, rng: RandomNumberGenerator) -> void:
	_sky(img, Color("0d1a38"), Color("2f4f78"))
	for i in 34:
		img.set_pixel(rng.randi() % WIDTH, rng.randi() % 60, Color("a9bcd8"))
	for y in range(-13, 14):
		for x in range(-13, 14):
			if x * x + y * y < 150:
				img.set_pixel(236 + x, 30 + y, Color("f3e9c6") if x * x + y * y < 120 or (x + y) % 2 == 0 else Color("b9b9b0"))
	_box(img, 0, 96, WIDTH, WALL - 96, Color("16304f"))
	for i in 130:
		var y := rng.randi_range(97, WALL - 1)
		var near_moon := rng.randf() < 0.5
		var x := 236 + rng.randi_range(-20, 20) if near_moon else rng.randi() % WIDTH
		_box(img, x, y, rng.randi_range(2, 7), 1, Color("c8c39a") if near_moon else Color("22466e"))
	for at in [40, 130]:  # cranes across the water
		var c := Color("0c1a30")
		_box(img, at, 52, 3, 46, c)
		_box(img, at + 14, 52, 3, 46, c)
		_box(img, at - 14, 50, 58, 3, c)
		_box(img, at + 6, 40, 2, 10, c)
		_box(img, at + 38, 53, 1, 16, c)
		_box(img, at - 14, 49, 1, 1, Color("ff5a5a"))


# --- Walls and floors ----------------------------------------------------------------------

static func _street(img: Image, rng: RandomNumberGenerator, variant: int) -> void:
	var x := 0
	var shops := [[Color("5a3350"), Color("ff5fa2"), "bar"], [Color("2f4a5e"), Color("5fd3f3"), "shop"], [Color("5c4632"), Color("ffd166"), "diner"], [Color("384a3a"), Color("7ae582"), "shop"]]
	if variant == 1:
		shops.reverse()
	for i in 3:
		var w: int = [104, 112, 104][i]
		var shop: Array = shops[i]
		var wall: Color = shop[0]
		var neon: Color = shop[1]
		var top := 18 + rng.randi_range(0, 14)
		_bricks(img, x, top, w, WALL - top, wall, 8, 4)
		_box(img, x, top, w, 3, wall.lightened(0.25))
		_box(img, x + w - 1, top, 1, WALL - top, wall.darkened(0.5))
		for wx in range(x + 10, x + w - 20, 26):  # windows upstairs
			var lit := rng.randf() < 0.45
			_box(img, wx - 1, top + 9, 16, 20, wall.darkened(0.45))
			_box(img, wx, top + 10, 14, 18, Color("f0c566") if lit else Color("1d2238"))
			_box(img, wx + 6, top + 10, 1, 18, wall.darkened(0.45))
			_box(img, wx, top + 18, 14, 1, wall.darkened(0.45))
			_box(img, wx - 2, top + 29, 18, 2, wall.lightened(0.18))
		# The shop: awning, window with light, door.
		_box(img, x + 6, 84, w - 12, WALL - 84, Color("161427"))
		_box(img, x + 9, 87, w - 40, 38, neon.darkened(0.55))
		_box(img, x + 9, 87, w - 40, 12, neon.darkened(0.4))
		for k in 5:
			_box(img, x + 14 + k * 12, 108 + (k * 5) % 7, 7, 17 - (k * 5) % 7, neon.darkened(0.75))
		_box(img, x + w - 27, 90, 17, WALL - 90, wall.darkened(0.25))
		_box(img, x + w - 24, 94, 11, 20, neon.darkened(0.3))
		_box(img, x + w - 13, 116, 2, 2, Color("ffd166"))
		for k in w - 8:
			var stripe := Color("efe6e0") if (k / 7) % 2 == 0 else neon.darkened(0.15)
			_box(img, x + 4 + k, 74, 1, 9 + (1 if (k / 7) % 2 == 0 else 0), stripe.darkened(0.12))
			_box(img, x + 4 + k, 74, 1, 2, stripe)
		_neon(img, x + 22, 62, w - 48, neon, rng)
		x += w
	# Pavement, kerb and road.
	_box(img, 0, WALL, WIDTH, 40, Color("4d4a63"))
	for y in [WALL + 12, WALL + 25]:
		_box(img, 0, y, WIDTH, 1, Color("3e3b52"))
	for k in 13:
		for y in range(WALL, WALL + 38):
			_dot(img, k * 26 - (y - WALL) / 2, y, Color("3e3b52"))
	_box(img, 0, WALL + 38, WIDTH, 3, Color("7b7894"))
	_box(img, 0, WALL + 41, WIDTH, 3, Color("2b293b"))
	_box(img, 0, WALL + 44, WIDTH, HEIGHT - WALL - 44, Color("2f2d3f"))
	_specks(img, rng, WALL + 44, HEIGHT, 420, [Color("353347"), Color("292738")])
	for k in 4:
		for y in 5:
			_box(img, k * 80 + 12 - y, 214 + y, 42, 1, Color("b5a468").darkened(0.15))
	_box(img, 250, WALL + 48, 26, 7, Color("23212f"))  # drain
	for k in 6:
		_box(img, 252 + k * 4, WALL + 49, 2, 5, Color("3d3b50"))


static func _alley(img: Image, rng: RandomNumberGenerator, variant: int) -> void:
	_bricks(img, 0, 0, WIDTH, WALL, Color("4a2f3a"), 10, 5)
	for i in 9:  # patches of old plaster
		var at := Vector2i(rng.randi() % WIDTH, rng.randi_range(8, 110))
		for y in rng.randi_range(6, 14):
			_box(img, at.x + rng.randi_range(-3, 2), at.y + y, rng.randi_range(12, 26), 1, Color("5c4550"))
	for x in [58, 214]:  # pipes
		_box(img, x, 0, 5, WALL, Color("3f4a5a"))
		_box(img, x + 1, 0, 1, WALL, Color("6d7d92"))
		for y in range(14, WALL, 32):
			_box(img, x - 1, y, 7, 3, Color("2c3442"))
	# Fire escape
	var fx := 96 if variant == 0 else 236
	for y in [28, 66]:
		_box(img, fx, y, 66, 3, Color("232838"))
		for k in 12:
			_box(img, fx + k * 6, y - 13, 1, 13, Color("2d3448"))
		_box(img, fx, y - 14, 66, 1, Color("3a4460"))
	for k in 36:
		_box(img, fx + 8 + k, 30 + k, 4, 2, Color("2d3448"))
	# Door with a lamp
	var dx := 20 if variant == 0 else 130
	_box(img, dx - 2, 84, 28, WALL - 84, Color("241823"))
	_box(img, dx, 86, 24, WALL - 86, Color("4c6470"))
	_box(img, dx + 3, 90, 18, 14, Color("3c505b"))
	_box(img, dx + 19, 112, 2, 4, Color("d0c090"))
	_box(img, dx + 8, 74, 8, 5, Color("2a2a35"))
	for y in 26:
		for x in range(-6 - y / 2, 7 + y / 2):
			var px := dx + 12 + x
			if (x + y) % 2 == 0 and px >= 0 and px < WIDTH:
				img.set_pixel(px, 80 + y, img.get_pixel(px, 80 + y).lerp(Color("ffdf8a"), 0.35 - y * 0.012))
	_box(img, dx + 9, 78, 6, 2, Color("fff0b8"))
	# Posters
	for k in 3:
		var px := 172 + k * 15 if variant == 0 else 30 + k * 15
		var ink: Color = [Color("ff5fa2"), Color("5fd3f3"), Color("ffd166")][k]
		_box(img, px, 92 + k % 2 * 3, 13, 18, Color("d8cdb8"))
		_box(img, px + 2, 95 + k % 2 * 3, 9, 7, ink.darkened(0.2))
		_box(img, px + 2, 104 + k % 2 * 3, 9, 1, Color("6b6258"))
		_box(img, px + 2, 106 + k % 2 * 3, 6, 1, Color("6b6258"))
	# Dumpster and bags
	var bx := 250 if variant == 0 else 176
	_box(img, bx, 108, 50, 28, Color("2f6b52"))
	_box(img, bx, 108, 50, 2, Color("4e9474"))
	for k in 4:
		_box(img, bx + 6 + k * 12, 112, 2, 22, Color("265642"))
	_box(img, bx - 2, 103, 54, 5, Color("25523f"))
	_box(img, bx + 4, 135, 5, 4, Color("16141f"))
	_box(img, bx + 41, 135, 5, 4, Color("16141f"))
	for k in 3:
		_blob(img, bx - 8 - k * 9, 133 - (k % 2) * 4, 7, Color("20202e"))
		_blob(img, bx - 10 - k * 9, 130 - (k % 2) * 4, 2, Color("3a3a50"))
	_box(img, 0, WALL, WIDTH, HEIGHT - WALL, Color("35313f"))
	_specks(img, rng, WALL, HEIGHT, 700, [Color("3b3746"), Color("2f2b38"), Color("403c4c")])
	for i in 3:  # puddles
		var c := Vector2i(rng.randi_range(30, 290), rng.randi_range(168, 226))
		for y in range(-5, 6):
			var half := int(26.0 * sqrt(1.0 - y * y / 30.0))
			_box(img, c.x - half, c.y + y, half * 2, 1, Color("2a3350") if y > -3 else Color("46557a"))


static func _harbor(img: Image, rng: RandomNumberGenerator, variant: int) -> void:
	# A gap in the containers shows the sea.
	var colors := [Color("a8433a"), Color("2f6f8f"), Color("b9893a"), Color("3f7a55"), Color("6a5a9a")]
	var columns := [[0, 3], [86, 2], [234, 3]] if variant == 0 else [[0, 1], [148, 3], [234, 2]]
	for column in columns:
		for level in column[1]:
			var c: Color = colors[rng.randi() % colors.size()]
			var y: int = WALL - (level + 1) * 40
			_box(img, column[0], y, 86, 40, c.darkened(0.15))
			for x in range(3, 83, 4):
				_box(img, column[0] + x, y + 4, 2, 32, c.darkened(0.32))
				_box(img, column[0] + x + 2, y + 4, 1, 32, c.lightened(0.05))
			_box(img, column[0], y, 86, 2, c.lightened(0.22))
			_box(img, column[0], y + 38, 86, 2, c.darkened(0.5))
			_box(img, column[0], y, 2, 40, c.darkened(0.4))
			_box(img, column[0] + 84, y, 2, 40, c.darkened(0.4))
			_box(img, column[0] + 24, y + 12, 36, 12, c.darkened(0.05))
			for k in 5:
				_box(img, column[0] + 28 + k * 6, y + 15, 4, 6, Color("e9e2d0").darkened(0.12))
	for x in range(0, WIDTH, 26):  # railing
		if img.get_pixel(clampi(x, 0, WIDTH - 1), WALL - 6).a < 0.5:
			_box(img, x, WALL - 20, 2, 20, Color("c7a23a"))
	for x in WIDTH:
		for y in [WALL - 20, WALL - 11]:
			if img.get_pixel(x, y).a < 0.5:
				_box(img, x, y, 1, 2, Color("d9b548"))
	_box(img, 0, WALL, WIDTH, HEIGHT - WALL, Color("54586a"))
	for x in range(0, WIDTH, 64):
		for y in range(WALL, HEIGHT):
			_dot(img, x + 40 - (y - WALL) / 2, y, Color("464a5a"))
	for y in [WALL + 22, WALL + 54]:
		_box(img, 0, y, WIDTH, 1, Color("464a5a"))
	_specks(img, rng, WALL, HEIGHT, 520, [Color("5b5f72"), Color("4d5162")])
	for k in 32:  # warning stripes at the front
		for y in 5:
			_box(img, k * 10 - y, HEIGHT - 9 + y, 5, 1, Color("c9a53c"))
	for x in [60, 208]:  # bollards by the water
		if img.get_pixel(x, WALL - 30).a < 0.5:
			_box(img, x, WALL - 8, 9, 10, Color("23242f"))
			_box(img, x - 1, WALL - 10, 11, 3, Color("3b3d4d"))


static func _rooftop(img: Image, rng: RandomNumberGenerator, variant: int) -> void:
	_bricks(img, 0, WALL - 26, WIDTH, 26, Color("574058"), 10, 5)
	_box(img, 0, WALL - 30, WIDTH, 5, Color("8a6f86"))
	_box(img, 0, WALL - 26, WIDTH, 1, Color("3a2a3e"))
	if variant == 0:  # water tower
		for x in [44, 82]:
			_box(img, x, 76, 3, WALL - 76, Color("2a2036"))
		for k in 38:
			_dot(img, 45 + k, 78 + k, Color("2a2036"))
			_dot(img, 83 - k, 78 + k, Color("2a2036"))
		_box(img, 38, 34, 54, 44, Color("6e4a46"))
		for x in range(38, 92, 6):
			_box(img, x, 34, 1, 44, Color("573936"))
		for y in [42, 58, 72]:
			_box(img, 37, y, 56, 2, Color("3b2a34"))
		for y in 12:
			_box(img, 65 - y * 2 - 4, 22 + y, y * 4 + 8, 1, Color("4a3540"))
	else:  # billboard
		for x in [40, 118]:
			_box(img, x, 80, 4, WALL - 80, Color("2a2036"))
		_box(img, 22, 30, 118, 52, Color("1d1730"))
		_box(img, 25, 33, 112, 46, Color("243a6b"))
		for k in 7:
			_box(img, 30 + k * 15, 62 - (k * 11) % 17, 10, 14 + (k * 11) % 17, [Color("ff5fa2"), Color("5fd3f3"), Color("ffd166")][k % 3])
		_neon(img, 40, 40, 80, Color("ffd166"), rng)
	for at in [[196, 40, 30], [252, 30, 22]]:  # vents
		_box(img, at[0], WALL - at[2], at[1], at[2], Color("7c8296"))
		_box(img, at[0], WALL - at[2], at[1], 2, Color("a8aec2"))
		for y in range(6, at[2] - 3, 4):
			_box(img, at[0] + 4, WALL - at[2] + y, at[1] - 8, 2, Color("4a4f62"))
	_box(img, 300, 60, 2, WALL - 60, Color("2a2036"))
	for k in 4:
		_box(img, 294 - k, 66 + k * 9, 14 + k * 2, 1, Color("2a2036"))
	_box(img, 300, 58, 2, 2, Color("ff5a5a"))
	_box(img, 0, WALL, WIDTH, HEIGHT - WALL, Color("4a4458"))
	for y in range(WALL, HEIGHT, 17):
		_box(img, 0, y, WIDTH, 1, Color("3c374a"))
		for x in range((y / 17 % 2) * 26, WIDTH, 52):
			_box(img, x, y, 1, 17, Color("3c374a"))
	_specks(img, rng, WALL, HEIGHT, 700, [Color("504a60"), Color("433e50"), Color("57516a")])


static func _arcade(img: Image, rng: RandomNumberGenerator, variant: int) -> void:
	_box(img, 0, 0, WIDTH, WALL, Color("251a42"))
	for y in range(0, WALL, 2):
		for x in range(0, WIDTH, 32):
			_dot(img, x + (y / 2) % 32, y, Color("2d2050"))
	for stripe in [[18, Color("ff5fa2")], [24, Color("5fd3f3")]]:
		_box(img, 0, stripe[0] - 1, WIDTH, 4, stripe[1].darkened(0.6))
		_box(img, 0, stripe[0], WIDTH, 2, stripe[1])
	_neon(img, 98, 38, 124, Color("ffd166") if variant == 0 else Color("7ae582"), rng)
	var sides := [Color("c8453f"), Color("3a74c8"), Color("4c9a5a"), Color("b3569f"), Color("c98a35"), Color("4b4f8f"), Color("3a9a9a")]
	for i in 7:  # a row of cabinets
		var x := 6 + i * 45
		var c: Color = sides[(i + variant * 3) % sides.size()]
		var glow: Color = [Color("7fe0ff"), Color("ffb0d8"), Color("b8ff9a"), Color("ffe08a")][(i * 3 + variant) % 4]
		_box(img, x, 56, 34, WALL - 56, c.darkened(0.25))
		_box(img, x, 56, 3, WALL - 56, c.lightened(0.12))
		_box(img, x + 31, 56, 3, WALL - 56, c.darkened(0.5))
		_box(img, x + 3, 58, 28, 9, glow.darkened(0.1))
		for k in 4:
			_box(img, x + 6 + k * 6, 60, 4, 5, c.darkened(0.3))
		_box(img, x + 4, 70, 26, 23, Color("0c0a18"))
		_box(img, x + 6, 72, 22, 19, glow.darkened(0.72))
		for k in 9:
			_box(img, x + 7 + rng.randi_range(0, 18), 73 + rng.randi_range(0, 15), rng.randi_range(1, 3), 2, [glow, Color.WHITE, c.lightened(0.4)][k % 3])
		_box(img, x + 1, 95, 32, 7, c.darkened(0.45))
		_box(img, x + 8, 93, 2, 5, Color("ddd6e8"))
		_blob(img, x + 9, 92, 1, Color("ff5a5a"))
		for k in 3:
			_box(img, x + 17 + k * 5, 97, 3, 2, [Color("ffd166"), Color("7ae582"), Color("5fd3f3")][k])
		_box(img, x + 12, 110, 10, 12, c.darkened(0.6))
		_box(img, x + 14, 113, 2, 4, Color("ffb84d"))
		_box(img, x + 18, 113, 2, 4, Color("ffb84d"))
		for y in 10:  # the screen shines on the floor
			for k in 30:
				if (k + y) % 2 == 0:
					_dot(img, x + 2 + k, WALL - 1 - y, glow.darkened(0.55 + y * 0.03)) if y < 1 else null
	_box(img, 0, WALL, WIDTH, HEIGHT - WALL, Color("2a1f4d"))
	for i in 90:  # the carpet every arcade had
		var at := Vector2i(rng.randi() % WIDTH, rng.randi_range(WALL + 6, HEIGHT - 5))
		var c: Color = [Color("6a3fa0"), Color("2f7fa8"), Color("a8447f"), Color("a88a3a")][i % 4]
		match i % 3:
			0:
				for k in 7:
					_dot(img, at.x + k, at.y + absi(k % 4 - 2), c)
			1:
				_box(img, at.x, at.y, 3, 2, c)
			2:
				for k in 4:
					_box(img, at.x - k, at.y + k, k * 2 + 1, 1, c) if k < 3 else null
	_box(img, 0, WALL, WIDTH, 2, Color("120c24"))


# --- Drawing helpers ----------------------------------------------------------------------

static func _dot(img: Image, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
		img.set_pixel(x, y, c)


static func _box(img: Image, x: int, y: int, w: int, h: int, c: Color) -> void:
	img.fill_rect(Rect2i(x, y, w, h).intersection(Rect2i(Vector2i.ZERO, img.get_size())), c)


static func _blob(img: Image, cx: int, cy: int, r: int, c: Color) -> void:
	for y in range(-r, r + 1):
		for x in range(-r, r + 1):
			if x * x + y * y <= r * r + 1:
				_dot(img, cx + x, cy + y, c)


static func _bricks(img: Image, x: int, y: int, w: int, h: int, c: Color, bw: int, bh: int) -> void:
	_box(img, x, y, w, h, c)
	for row in ceili(float(h) / bh):
		_box(img, x, y + row * bh, w, 1, c.darkened(0.22))
		for col in range((row % 2) * bw / 2, w, bw):
			_box(img, x + col, y + row * bh, 1, mini(bh, h - row * bh), c.darkened(0.22))
			if (row * 7 + col * 3) % 11 == 0:
				_box(img, x + col + 1, y + row * bh + 1, mini(bw - 1, w - col - 1), mini(bh - 1, h - row * bh - 1), c.lightened(0.06))


static func _specks(img: Image, rng: RandomNumberGenerator, top: int, bottom: int, count: int, colors: Array) -> void:
	for i in count:
		_dot(img, rng.randi() % WIDTH, rng.randi_range(top, bottom - 1), colors[rng.randi() % colors.size()])


## A glowing sign of made-up letters.
static func _neon(img: Image, x: int, y: int, w: int, c: Color, rng: RandomNumberGenerator) -> void:
	_box(img, x - 3, y - 3, w + 6, 13, Color("141021"))
	_box(img, x - 3, y - 3, w + 6, 1, c.darkened(0.45))
	_box(img, x - 3, y + 9, w + 6, 1, c.darkened(0.45))
	var at := x
	while at + 5 <= x + w:
		var bits := rng.randi_range(1, 31) | 9
		if bits & 1: _box(img, at, y, 1, 7, c)
		if bits & 2: _box(img, at, y, 5, 1, c)
		if bits & 4: _box(img, at, y + 3, 4, 1, c)
		if bits & 8: _box(img, at, y + 6, 5, 1, c)
		if bits & 16: _box(img, at + 4, y, 1, 7, c)
		at += 8
