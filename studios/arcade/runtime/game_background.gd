class_name GameBackground
extends RefCounted
## What a game shows behind everything else: the standard stars or grid,
## built-in ground tiles, layers that move at different speeds (parallax), or a
## tile of the game's own from PixelStudio. It is only a picture and never
## changes how a game plays. The level map and the running game both use it.
##
## The definition's "background":
##   "style":      one of STYLES
##   "sprite":     an own sprite that is repeated instead of the style, or ""
##   "depth":      how the own sprite moves, one of DEPTHS
##   "brightness": percent. Darker backgrounds make shots easier to see.
## Games without the setting have the standard background.

const STYLES := {
	"standard": "Standard", "grass": "Grass", "sand": "Sand", "stone": "Stone floor", "snow": "Snow",
	"metal": "Metal plates", "space": "Deep space (parallax)", "clouds": "Clouds (parallax)",
}
## "ground" moves with the map, "far" slower, as if it were far below.
const DEPTHS := {"ground": "On the ground", "far": "Far away (parallax)"}
const MIN_BRIGHTNESS := 20
const MAX_BRIGHTNESS := 100

const BASE := Color("0b0d1f")
const FAR := 0.35
## How far a layer at the very back follows the ship in a game that does not scroll.
const SWAY := 0.3
const GROUND_SIZE := 64
const LAYER_SIZE := 128

## Pictures of the built-in layers made so far: name -> texture.
static var _made := {}

var _settings: Dictionary
var _sprites: SpriteSet
## Frames of the own sprite, repeated to a size that is quick to draw.
var _own: Array[Texture2D] = []


func _init(definition: Dictionary = {}, sprites: SpriteSet = null) -> void:
	_settings = settings_of(definition)
	if sprites != null and sprites.has(_settings["sprite"]):
		_sprites = sprites
		for i in sprites.frame_count(_settings["sprite"]):
			_own.append(_repeated(sprites.image(_settings["sprite"], i)))


static func default_settings() -> Dictionary:
	return {"style": "standard", "sprite": "", "depth": "ground", "brightness": MAX_BRIGHTNESS}


## The definition's settings, with the defaults for what it does not say.
static func settings_of(definition: Dictionary) -> Dictionary:
	var out := default_settings()
	out.merge(definition.get("background", {}), true)
	return out


## Readable problems with the "background" of a definition.
static func check(definition: Dictionary) -> PackedStringArray:
	var errors := PackedStringArray()
	if typeof(definition.get("background", {})) != TYPE_DICTIONARY:
		errors.append("The background settings are broken.")
		return errors
	var s := settings_of(definition)
	if typeof(s["sprite"]) != TYPE_STRING or not STYLES.has(s["style"]) or not DEPTHS.has(s["depth"]) \
			or not typeof(s["brightness"]) in [TYPE_INT, TYPE_FLOAT] or s["brightness"] < MIN_BRIGHTNESS or s["brightness"] > MAX_BRIGHTNESS:
		errors.append("The background settings are broken.")
	return errors


## True for the plain dark background, on which the game draws stars or a grid.
func is_standard() -> bool:
	return _own.is_empty() and _settings["style"] == "standard"


## Fills [param area] of the canvas.
## [param travel]: how far the map has moved from the area's upper left corner.
## [param sway]: how far the ship is from the middle, in games that do not scroll.
## [param scale]: canvas pixels per game pixel.
func draw(canvas: CanvasItem, area: Rect2, travel := Vector2.ZERO, sway := Vector2.ZERO, scale := 1.0, tick := 0) -> void:
	canvas.draw_rect(area, BASE)
	if is_standard():
		return
	var light := float(_settings["brightness"]) / 100.0
	for layer in _layers(tick):
		var speed: float = layer[1]
		var offset := travel * speed - sway * SWAY * (1.0 - speed) * scale
		_tile(canvas, layer[0], area, offset, scale, Color(light, light, light))


## [texture, speed] from back to front. Speed 1 moves with the map.
func _layers(tick: int) -> Array:
	if not _own.is_empty():
		return [[_own[_sprites.frame_at(_settings["sprite"], tick)], FAR if _settings["depth"] == "far" else 1.0]]
	match _settings["style"]:
		"space":
			return [[_layer("nebula"), 0.15], [_layer("small_stars"), 0.35], [_layer("big_stars"), 0.7]]
		"clouds":
			return [[_layer("sky"), 0.1], [_layer("far_clouds"), 0.35], [_layer("near_clouds"), 0.7]]
	return [[_layer(_settings["style"]), 1.0]]


## Repeats a texture over an area and cuts it off at the edges.
static func _tile(canvas: CanvasItem, texture: Texture2D, area: Rect2, offset: Vector2, scale: float, tint: Color) -> void:
	var size := texture.get_size() * scale
	var from := Vector2(fposmod(floorf(offset.x), size.x), fposmod(floorf(offset.y), size.y)) - size
	var y := from.y
	while y < area.size.y:
		var x := from.x
		while x < area.size.x:
			var part := Rect2(area.position + Vector2(x, y), size).intersection(area)
			if part.has_area():
				canvas.draw_texture_rect_region(texture, part, Rect2((part.position - area.position - Vector2(x, y)) / scale, part.size / scale), tint)
			x += size.x
		y += size.y


## A small tile is repeated first, so that a screen needs few draw calls.
static func _repeated(img: Image) -> Texture2D:
	var size := img.get_size()
	var times := Vector2i(ceili(float(GROUND_SIZE) / size.x), ceili(float(GROUND_SIZE) / size.y))
	var out := SpriteFormat.new_image(size.x * times.x, size.y * times.y)
	for y in times.y:
		for x in times.x:
			out.blit_rect(img, Rect2i(Vector2i.ZERO, size), Vector2i(x, y) * size)
	return ImageTexture.create_from_image(out)


# --- Built-in pictures ------------------------------------------------------------

static func _layer(id: String) -> Texture2D:
	if not _made.has(id):
		_made[id] = ImageTexture.create_from_image(make_image(id))
	return _made[id]


## Draws a built-in picture. The edges fit together when it is repeated.
static func make_image(id: String) -> Image:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var side := LAYER_SIZE if id in ["nebula", "small_stars", "big_stars", "sky", "far_clouds", "near_clouds"] else GROUND_SIZE
	var img := SpriteFormat.new_image(side, side)
	match id:
		"grass":
			img.fill(Color("1c3a26"))
			_specks(img, rng, 260, [Color("183321"), Color("21432c")])
			for i in 26:  # tufts
				var at := Vector2i(rng.randi() % side, rng.randi() % side)
				for p: Vector2i in [Vector2i(0, 0), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(1, -2)]:
					_dot(img, at + p, Color("2c5738"))
		"sand":
			img.fill(Color("4b3d29"))
			_specks(img, rng, 200, [Color("453825"), Color("54452f")])
			for i in 9:  # ripples
				var at := Vector2i(rng.randi() % side, rng.randi() % side)
				for x in rng.randi_range(8, 18):
					_dot(img, at + Vector2i(x, roundi(sin(x * 0.5) * 1.2)), Color("5c4c34"))
		"stone":
			img.fill(Color("2b2e3a"))
			for row in 4:
				for col in 2:
					var slab := Rect2i(col * 32 + (16 if row % 2 == 1 else 0), row * 16, 31, 15)
					var shade := Color("2f3340").lightened(rng.randf() * 0.06)
					for y in slab.size.y:
						for x in slab.size.x:
							_dot(img, slab.position + Vector2i(x, y), shade.lightened(0.07) if y == 0 or x == 0 else shade)
			for y in side:
				for x in side:
					if rng.randf() < 0.05:
						_dot(img, Vector2i(x, y), Color("262934"))
		"snow":
			img.fill(Color("56657c"))
			_specks(img, rng, 160, [Color("5d6d85"), Color("506077")])
			for i in 14:
				_blob(img, Vector2(rng.randf(), rng.randf()) * side, rng.randf_range(2, 5), Color("5f7089"))
			_specks(img, rng, 14, [Color("8796ad")])
		"metal":
			img.fill(Color("242a36"))
			_specks(img, rng, 90, [Color("272e3b"), Color("212631")])
			for plate in [Rect2i(0, 0, 32, 32), Rect2i(32, 0, 32, 32), Rect2i(0, 32, 64, 32)]:
				for x in plate.size.x:
					_dot(img, plate.position + Vector2i(x, 0), Color("343c4d"))
					_dot(img, plate.position + Vector2i(x, plate.size.y - 1), Color("181c25"))
				for y in plate.size.y:
					_dot(img, plate.position + Vector2i(0, y), Color("343c4d"))
					_dot(img, plate.position + Vector2i(plate.size.x - 1, y), Color("181c25"))
				for corner in [Vector2i(3, 3), Vector2i(plate.size.x - 4, 3), Vector2i(3, plate.size.y - 4), plate.size - Vector2i(4, 4)]:
					_dot(img, plate.position + corner, Color("4a5468"))
		"nebula":
			img.fill(BASE)
			for step in [[Color("12132c"), 26], [Color("1a1638"), 16], [Color("221a45"), 9]]:
				rng.seed = 5
				for i in 9:
					_blob(img, Vector2(rng.randf(), rng.randf()) * side, step[1] * rng.randf_range(0.6, 1.2), step[0], true)
		"small_stars":
			_specks(img, rng, 34, [Color(1, 1, 1, 0.3), Color(0.7, 0.8, 1, 0.4)])
		"big_stars":
			_specks(img, rng, 12, [Color(1, 1, 1, 0.7), Color(1, 0.9, 0.7, 0.7)])
			for i in 2:
				var at := Vector2i(rng.randi() % side, rng.randi() % side)
				_dot(img, at, Color.WHITE)
				for p: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					_dot(img, at + p, Color(0.7, 0.8, 1, 0.35))
		"sky":
			img.fill(Color("1d3350"))
			for i in 7:
				_blob(img, Vector2(rng.randf(), rng.randf()) * side, rng.randf_range(12, 24), Color("203858"), true)
		"far_clouds":
			_clouds(img, rng, 4, Color("2c4a6e"), Color("33547b"), 0.7)
		"near_clouds":
			rng.seed = 23
			_clouds(img, rng, 2, Color("3d5f87"), Color("4a6f99"), 1.1)
	return img


## Puffs in a row, lighter at the top.
static func _clouds(img: Image, rng: RandomNumberGenerator, count: int, low: Color, high: Color, size: float) -> void:
	for i in count:
		var at := Vector2(rng.randf() * img.get_width(), (i + rng.randf_range(0.2, 0.8)) * img.get_height() / count)
		var puffs := []
		for k in 5:
			puffs.append([at + Vector2((k - 2) * 7, rng.randf_range(-2, 2)) * size, (9.0 - absf(k - 2) * 2.0) * size])
		for p in puffs:
			_blob(img, p[0], p[1], low)
		for p in puffs:
			_blob(img, p[0] - Vector2(0, 2), p[1] - 2.0, high)


static func _specks(img: Image, rng: RandomNumberGenerator, count: int, colors: Array) -> void:
	for i in count:
		_dot(img, Vector2i(rng.randi() % img.get_width(), rng.randi() % img.get_height()), colors[rng.randi() % colors.size()])


## A filled circle. [param rough] scatters every other pixel near its edge.
static func _blob(img: Image, at: Vector2, radius: float, color: Color, rough := false) -> void:
	for y in range(floori(at.y - radius), ceili(at.y + radius) + 1):
		for x in range(floori(at.x - radius), ceili(at.x + radius) + 1):
			var far := Vector2(x, y).distance_to(at)
			if far <= radius and not (rough and far > radius * 0.8 and (x + y) % 2 == 0):
				_dot(img, Vector2i(x, y), color)


## Sets a pixel. What leaves the picture comes in on the other side.
static func _dot(img: Image, at: Vector2i, color: Color) -> void:
	img.set_pixel(posmod(at.x, img.get_width()), posmod(at.y, img.get_height()), color)
