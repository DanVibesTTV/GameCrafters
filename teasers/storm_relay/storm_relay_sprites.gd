extends RefCounted
## The pixel art of Storm Relay, painted by code into normal PixelStudio sprites
## (SpriteFormat), so every piece opens in PixelStudio.
##
## The playfield is one painting, cut into tiles that stand on the table as
## pictures. It stays dark, so the ball and the lamps stand out.

const SIZE := Vector2i(320, 560)
const TILE := 64
const PREFIX := "storm-"

const SKY := [Color("0a0d22"), Color("10163a"), Color("1a2050"), Color("2a2a66"), Color("3b3474"), Color("50407c")]
const CLOUDS := [Color("171c44"), Color("232a5c"), Color("333a78"), Color("47509a")]
const RIDGES := [Color("20224f"), Color("151a3e"), Color("0d112b")]
const BOLT := Color("d9f6ff")
const CYAN := Color("4fd8ff")
const AMBER := Color("ffc14d")
const DARK := Color("0a0b18")
const METAL := [Color("2c3357"), Color("56618f"), Color("93a2cf"), Color("dfe8ff")]
## Bayer matrix for steps between two colors.
const DITHER := [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]


## Every sprite but the playfield's tiles: {sprite id: sprite}.
static func build() -> Dictionary:
	var out := {}
	_add(out, "tower", "Relay tower", [_tower(false)])
	_add(out, "tower-lit", "Relay tower, on", [_tower(true)])
	_add(out, "bolt", "Charge lamp", [_bolt_lamp(false)])
	_add(out, "bolt-lit", "Charge lamp, on", [_bolt_lamp(true)])
	_add(out, "core", "Reactor core", range(4).map(_core), 10)
	_add(out, "mark", "Thunderhead", [_thunderhead(Color("ffcc39")), _thunderhead(Color("fff4ac"))], 3)
	_add(out, "coil-cyan", "Coil bumper", [_coil(CYAN)])
	_add(out, "coil-amber", "Coil bumper, amber", [_coil(AMBER)])
	return out


## The playfield as tiles: [{"id", "at": its middle on the table, "sprite"}].
## [param cabinet] says what is inside the shell; the launcher lane stays free.
static func tiles(cabinet: PinballCabinet) -> Array:
	var art := _playfield()
	for y in SIZE.y:
		for x in SIZE.x:
			var at := Vector2(x, y)
			if not cabinet.contains(at) or cabinet.in_lane(at) or x > cabinet.inner_x and y > cabinet.lane_top:
				art.set_pixel(x, y, Color.TRANSPARENT)
	var out := []
	for row in ceili(float(SIZE.y) / TILE):
		for column in SIZE.x / TILE:
			var tile := SpriteFormat.new_image(TILE, TILE)
			var from := Rect2i(column * TILE, row * TILE, TILE, TILE).intersection(Rect2i(Vector2i.ZERO, SIZE))
			tile.blit_rect(art, from, Vector2i.ZERO)
			# A sprite is centred by what is drawn on it, not by its size.
			var used := tile.get_used_rect()
			if not used.has_area():
				continue
			var id := "%sfield-%d-%d" % [PREFIX, row + 1, column + 1]
			out.append({"id": id, "at": Vector2(from.position + used.position) + Vector2(used.size) / 2.0, "sprite": _sprite(id, "Playfield %d-%d" % [row + 1, column + 1], [tile], 1)})
	return out


static func _add(out: Dictionary, name: String, title: String, frames: Array, fps := 8) -> void:
	out[PREFIX + name] = _sprite(PREFIX + name, title, frames, fps)


static func _sprite(id: String, title: String, frames: Array, fps: int) -> Dictionary:
	var sprite := SpriteFormat.new_sprite(title)
	sprite.merge({"sprite_id": id, "author": "GameCrafters", "tags": ["storm relay"], "version": 1, "fps": fps}, true)
	SpriteFormat.set_images(sprite, frames)
	return sprite


# --- The playfield ---------------------------------------------------------------

static func _playfield() -> Image:
	var img := SpriteFormat.new_image(SIZE.x, SIZE.y)
	var noise := FastNoiseLite.new()
	noise.seed = 33
	noise.frequency = 0.011
	noise.fractal_octaves = 4
	# The sky gets lighter toward the horizon, with clouds that thin out.
	for y in SIZE.y:
		for x in SIZE.x:
			var color := _shade(SKY, clampf(y / 330.0, 0.0, 1.0), x, y)
			var cloud := noise.get_noise_2d(x * 0.6, y * 1.5) + 0.34 - y / 520.0
			if cloud > 0.08 and y < 300:
				color = _shade(CLOUDS, clampf((cloud - 0.08) * 2.2, 0.0, 1.0), x, y)
			img.set_pixel(x, y, color)
	for bolt in [[Vector2(52, 92), Vector2(38, 292), 5], [Vector2(238, 96), Vector2(262, 286), 9]]:
		_lightning(img, bolt[0], bolt[1], bolt[2])
	_ridge(img, 300, 26, RIDGES[0], 0.018, 4)
	_ridge(img, 334, 20, RIDGES[1], 0.03, 7)
	for x in [40, 254]:
		_pylon(img, Vector2i(x, 372), 62)
	_wires(img)
	_town(img)
	# Rings of light around the reactor, and the ground plate it stands on.
	for ring in [[78.0, 0.30], [74.0, 0.12], [58.0, 0.22]]:
		_ring(img, Vector2(147, 217), ring[0], Color(CYAN, ring[1]))
	return img


static func _shade(colors: Array, amount: float, x: int, y: int) -> Color:
	var step := amount * (colors.size() - 1)
	var up: bool = step - floorf(step) > (DITHER[(y % 4) * 4 + x % 4] + 0.5) / 16.0
	return colors[mini(int(step) + int(up), colors.size() - 1)]


static func _lightning(img: Image, from: Vector2, to: Vector2, number: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = number
	var at := from
	var steps := 13
	for i in steps:
		var next := from.lerp(to, float(i + 1) / steps) + Vector2(rng.randf_range(-11, 11), 0)
		for wide in [[5, 0.10], [3, 0.16], [1, 0.55]]:
			_line(img, at, next, Color(CYAN if wide[0] > 1 else BOLT, wide[1]), wide[0])
		if i in [4, 8]:
			_line(img, next, next + Vector2(rng.randf_range(14, 24) * (1 if i == 4 else -1), 26), Color(BOLT, 0.35), 1)
		at = next


static func _ridge(img: Image, base: int, height: int, color: Color, frequency: float, number: int) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = number
	noise.frequency = frequency
	for x in SIZE.x:
		var top := base - roundi((noise.get_noise_1d(x) + 0.3) * height * 1.6)
		for y in range(top, SIZE.y):
			img.set_pixel(x, y, color.lightened(0.14) if y == top else color)


static func _pylon(img: Image, foot: Vector2i, height: int) -> void:
	var color := Color("454f86")
	var top := Vector2(foot) - Vector2(0, height)
	for side in [-1, 1]:
		_line(img, Vector2(foot) + Vector2(11 * side, 0), top + Vector2(2 * side, 0), color, 1)
		for arm in [8, 20]:
			_line(img, top + Vector2(0, arm), top + Vector2((20 - arm / 3.0) * side, arm + 3), color, 1)
	for i in 5:
		var y := height * (i + 1) / 6.0
		var half := 2.0 + 9.0 * y / height
		_line(img, top + Vector2(-half, y), top + Vector2(half, y + 9), color, 1)
		_line(img, top + Vector2(half, y), top + Vector2(-half, y + 9), color, 1)


## Power lines sag from both pylons down to the town.
static func _wires(img: Image) -> void:
	for wire in [[Vector2(56, 322), Vector2(238, 322), 34.0], [Vector2(54, 334), Vector2(240, 334), 38.0]]:
		var before: Vector2 = wire[0]
		for i in range(1, 33):
			var t := i / 32.0
			var at: Vector2 = wire[0].lerp(wire[1], t) + Vector2(0, wire[2] * 4.0 * t * (1.0 - t))
			_line(img, before, at, Color("5b6bb0", 0.7), 1)
			before = at


static func _town(img: Image) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	var x := 0
	while x < SIZE.x:
		var width := rng.randi_range(12, 24)
		var top := rng.randi_range(404, 440)
		img.fill_rect(Rect2i(x, top, width, SIZE.y - top).intersection(Rect2i(Vector2i.ZERO, SIZE)), RIDGES[2] if rng.randf() < 0.6 else Color("111634"))
		for wy in range(top + 4, 476, 6):
			for wx in range(x + 3, mini(x + width - 3, SIZE.x), 5):
				# Most of the town is dark. That is the player's job.
				var chance := rng.randf()
				if chance < 0.42:
					img.fill_rect(Rect2i(wx, wy, 2, 3).intersection(Rect2i(Vector2i.ZERO, SIZE)), Color("7a5a2e") if chance < 0.09 else Color("1c2350"))
		x += width
	for y in range(478, SIZE.y):
		for wx in SIZE.x:
			img.set_pixel(wx, y, _shade([Color("0b0f28"), Color("080a1c")], (y - 478) / 82.0, wx, y))
	for y in range(486, SIZE.y, 10):
		img.fill_rect(Rect2i(0, y, SIZE.x, 1), Color("171d47"))


# --- Lamps and parts ---------------------------------------------------------------

static func _tower(lit: bool) -> Image:
	var img := SpriteFormat.new_image(26, 34)
	var metal: Color = METAL[3] if lit else METAL[1]
	for side in [-1, 1]:
		_line(img, Vector2(12.5 + 8 * side, 32), Vector2(12.5 + 1.5 * side, 9), metal, 1)
		_line(img, Vector2(12.5, 14), Vector2(12.5 + 9 * side, 16), metal, 1)
	for y: int in [13, 19, 25]:
		var half := 2.0 + (y - 9) * 0.28
		_line(img, Vector2(12.5 - half, y), Vector2(12.5 + half, y + 6), metal, 1)
		_line(img, Vector2(12.5 + half, y), Vector2(12.5 - half, y + 6), metal, 1)
	_disc(img, Vector2(12.5, 6.5), 6.0, DARK)
	_disc(img, Vector2(12.5, 6.5), 4.6, AMBER if lit else Color("4a3a2a"))
	_disc(img, Vector2(11.5, 5.5), 2.0, Color("fff3c9") if lit else Color("6b543a"))
	return img


static func _bolt_lamp(lit: bool) -> Image:
	var rows := ["......kkkkkk", ".....kccccwk", "....kccccwk.", "...kccccwk..", "..kccccwkkkk", ".kcccccccwk.", ".kkkkkcccwk.",
		"....kcccwk..", "...kcccwk...", "...kccwk....", "..kccwk.....", "..kcwk......", ".kcwk.......", ".kkk........"]
	var colors := {"k": DARK, "c": CYAN if lit else Color("1f3f66"), "w": BOLT if lit else Color("315a86")}
	var img := SpriteFormat.new_image(12, rows.size())
	for y in rows.size():
		for x in 12:
			if rows[y][x] != ".":
				img.set_pixel(x, y, colors[rows[y][x]])
	return img


static func _core(frame: int) -> Image:
	var img := SpriteFormat.new_image(34, 34)
	var middle := Vector2(16.5, 16.5)
	_disc(img, middle, 16.5, DARK)
	_disc(img, middle, 15.0, METAL[1])
	_disc(img, middle, 13.0, METAL[0])
	_disc(img, middle, 11.0, Color("06122b"))
	for y in 34:
		for x in 34:
			var from := Vector2(x, y) - middle
			var r := from.length()
			if r > 10.5:
				continue
			# Two arms of plasma that turn a quarter of the way to the next every frame.
			var swirl := fposmod(from.angle() * 2.0 + r * 0.55 - TAU * frame / 4.0, TAU) / TAU
			if r < 3.0:
				img.set_pixel(x, y, BOLT)
			elif swirl < 0.3:
				img.set_pixel(x, y, CYAN)
			elif swirl < 0.55:
				img.set_pixel(x, y, Color("2a6fd1"))
	for i in 8:
		_disc(img, middle + Vector2.from_angle(TAU * i / 8.0) * 14.0, 1.0, METAL[3])
	return img


## A coil seen from above: windings around a glowing cap.
static func _coil(color: Color) -> Image:
	var img := SpriteFormat.new_image(37, 37)
	var middle := Vector2(18, 18)
	_disc(img, middle, 18.0, DARK)
	for i in 5:
		_disc(img, middle, 17.0 - i * 1.5, METAL[[2, 1, 3, 1, 0][i]])
	_disc(img, middle, 9.5, color.darkened(0.45))
	_disc(img, middle, 7.5, color)
	_disc(img, middle - Vector2(2, 2), 3.0, color.lightened(0.6))
	for i in 6:
		_line(img, middle + Vector2.from_angle(TAU * i / 6.0) * 10.0, middle + Vector2.from_angle(TAU * i / 6.0) * 16.0, DARK, 1)
	return img


## A cloud with a lightning bolt, the table's emblem.
static func _thunderhead(bolt: Color) -> Image:
	var img := SpriteFormat.new_image(48, 40)
	var shape := PackedVector2Array([Vector2(24, 10), Vector2(33, 10), Vector2(25, 21), Vector2(32, 21), Vector2(15, 39), Vector2(21, 25), Vector2(15, 25)])
	for y in 40:
		for x in 48:
			var at := Vector2(x, y)
			var edge := minf(at.distance_to(Vector2(24, 12)) - 11.0, minf(at.distance_to(Vector2(12, 16)), at.distance_to(Vector2(36, 16))) - 8.0)
			if edge <= 0.0:
				img.set_pixel(x, y, Color("65eaff") if edge > -2.0 else (Color("376eeb") if y < 16 else Color("203387")))
			if Geometry2D.is_point_in_polygon(at, shape):
				img.set_pixel(x, y, bolt)
	return img


# --- Brushes ----------------------------------------------------------------------------

static func _dot(img: Image, x: int, y: int, color: Color) -> void:
	if Rect2i(Vector2i.ZERO, img.get_size()).has_point(Vector2i(x, y)):
		img.set_pixel(x, y, img.get_pixel(x, y).blend(color))


static func _line(img: Image, from: Vector2, to: Vector2, color: Color, width: int) -> void:
	var steps := maxi(1, ceili(maxf(absf(to.x - from.x), absf(to.y - from.y))))
	var done := {}
	for i in steps + 1:
		var at := Vector2i(from.lerp(to, float(i) / steps).round())
		for dx in width:
			var x := at.x + dx - width / 2
			if not done.has(Vector2i(x, at.y)):
				done[Vector2i(x, at.y)] = true
				_dot(img, x, at.y, color)


static func _disc(img: Image, middle: Vector2, radius: float, color: Color) -> void:
	for y in range(floori(middle.y - radius), ceili(middle.y + radius) + 1):
		for x in range(floori(middle.x - radius), ceili(middle.x + radius) + 1):
			if Vector2(x, y).distance_to(middle) <= radius:
				_dot(img, x, y, color)


static func _ring(img: Image, middle: Vector2, radius: float, color: Color) -> void:
	for y in range(floori(middle.y - radius) - 1, ceili(middle.y + radius) + 2):
		for x in range(floori(middle.x - radius) - 1, ceili(middle.x + radius) + 2):
			if absf(Vector2(x, y).distance_to(middle) - radius) < 0.8:
				_dot(img, x, y, color)
