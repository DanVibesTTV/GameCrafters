class_name PixelSprites
extends RefCounted
## Tiny built-in sprites. Shading changes only the colors of existing pixels.

const PLAYER := [
	"...#...",
	"...#...",
	"..###..",
	".##.##.",
	"#######",
	"##.#.##",
	"#.....#",
]
## The ship flying to the upper right, for games where it turns.
const PLAYER_DIAGONAL := [
	".....##",
	"..#####",
	"####.#.",
	".#####.",
	"...###.",
	"...##..",
	"....#..",
]
const GRUNT := [
	"#.....#",
	"##...##",
	"#######",
	"##.#.##",
	".#####.",
	"..#.#..",
]
const ZIGZAG := [
	"..###..",
	".#####.",
	"##.#.##",
	"#######",
	"#.#.#.#",
	"#.....#",
]
const DIVER := [
	"#...#",
	"##.##",
	"#####",
	".###.",
	"..#..",
]
const TANK := [
	".#########.",
	"###########",
	"##.##.##.##",
	"###########",
	"#.#######.#",
	"..#.###.#..",
	"....###....",
]

const BOSS := [
	"......##.......##......",
	".....####.....####.....",
	"....##..##...##..##....",
	"...##################..",
	"..####################.",
	".###...##########...###",
	"#####.############.####",
	"#######################",
	"##.#.##.#########.##.##",
	"#..#..###..###..###..##",
	"...#...###.###.###...#.",
	"..###...#########...###",
	"........##.#.#.##......",
	".........#.....#.......",
]

## Friendly ships (see [GameNpcs]).
const FREIGHTER := [
	"......#......",
	".....###.....",
	"....#####....",
	"....##.##....",
	"#############",
	"###.##.##.###",
	"#############",
	"###.##.##.###",
	"#############",
	"....#####....",
	"....#.#.#....",
]
const SCOUT := [
	"....#....",
	"...###...",
	"...#.#...",
	"#..###..#",
	"#.#####.#",
	"#########",
	"#..#.#..#",
]
const POD := [
	"...###...",
	"..#####..",
	".##...##.",
	".##...##.",
	".#######.",
	".#.###.#.",
	"##..#..##",
]
const STATION := [
	"........###........",
	".......#####.......",
	"........###........",
	"...####..#..####...",
	"..##..#######..##..",
	".##..##.###.##..##.",
	"##..###.###.###..##",
	"##.####.###.####.##",
	"##..###.###.###..##",
	".##..##.###.##..##.",
	"..##..#######..##..",
	"...####..#..####...",
	"........###........",
	".......#####.......",
	"........###........",
]

const SPRITES := {"freighter": FREIGHTER, "scout": SCOUT, "pod": POD, "station": STATION, "player": PLAYER, "player_diagonal": PLAYER_DIAGONAL, "grunt": GRUNT, "zigzag": ZIGZAG, "diver": DIVER, "tank": TANK, "boss": BOSS}
const COLORS := {
	"freighter": Color("d9c7a0"),
	"scout": Color("8fe3b0"),
	"pod": Color("ffb27a"),
	"station": Color("a9b8e0"),
	"player": Color("5fd3f3"),
	"player_diagonal": Color("5fd3f3"),
	"grunt": Color("ff5a5a"),
	"zigzag": Color("ffb84d"),
	"diver": Color("c77dff"),
	"tank": Color("7ae582"),
	"boss": Color("f15bb5"),
}


## Highlight and shadow pairs. COLORS stays the base for game effects.
const TONES := {
	"freighter": [Color("fff4d2"), Color("9a8260")],
	"scout": [Color("e3ffe9"), Color("3f9a78")],
	"pod": [Color("ffe9cf"), Color("cc6a4a")],
	"station": [Color("f0f5ff"), Color("5f6fa8")],
	"player": [Color("dbfbff"), Color("3480cf")],
	"player_diagonal": [Color("dbfbff"), Color("3480cf")],
	"grunt": [Color("ffcf90"), Color("cb305e")],
	"zigzag": [Color("fff5af"), Color("e3713e")],
	"diver": [Color("f6d5ff"), Color("8948cf")],
	"tank": [Color("d8ffac"), Color("2baf88")],
	"boss": [Color("ffb9cf"), Color("b33891")],
}

static var _shades := {}
## The ship in the directions drawn so far.
static var _ships := {}


## Compute once for each built-in. In-game drawing and editor icons share the result.
static func _colors_for(id: String, rows: Array) -> Array:
	if not _shades.has(id):
		var colors := []
		for y in rows.size():
			var line := PackedColorArray()
			for x in rows[y].length():
				line.append(_shade(id, rows, x, y))
			colors.append(line)
		_shades[id] = colors
	return _shades[id]


static func _shade(id: String, rows: Array, x: int, y: int) -> Color:
	if not TONES.has(id):
		return COLORS.get(id, Color.WHITE)
	var high: Color = TONES[id][0]
	var low: Color = TONES[id][1]
	if id == "player":
		if x == 3 and y < 3:
			return high
		if y >= 5 or (x == 3 and y == 4):
			return low
	if id == "boss":
		var distance := absi(x - 11) + absi(y - 6)
		if distance <= 2:
			return high if distance <= 1 else low
	if y == 0 or (rows[y - 1][x] == "." and y < rows.size() * 0.55):
		return high
	if y == rows.size() - 1 or rows[y + 1][x] == ".":
		return low
	return COLORS[id]


static func size_of(id: String) -> Vector2:
	var rows: Array = SPRITES.get(id, PLAYER)
	return Vector2(rows[0].length(), rows.size())


## Draws sprite [param id] centred on [param center] at integer [param scale].
## [param sideways] turns it by 90 degrees, so what points up points right.
static func draw(canvas: CanvasItem, id: String, center: Vector2, scale: float = 1.0, tint: Color = Color.WHITE, sideways := false) -> void:
	var rows: Array = SPRITES.get(id, PLAYER)
	var colors := _colors_for(id, rows)
	var size := size_of(id)
	var origin := (center - (Vector2(size.y, size.x) if sideways else size) * scale / 2.0).floor()
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			if row[x] == "#":
				var at := Vector2(rows.size() - 1 - y, x) if sideways else Vector2(x, y)
				canvas.draw_rect(Rect2(origin + at * scale, Vector2(scale, scale)), colors[y][x] * tint)


## Bakes sprite [param id] into a texture, for editor buttons and lists.
static func make_texture(id: String, scale: int = 3, sideways := false) -> ImageTexture:
	return ImageTexture.create_from_image(make_image(id, scale, sideways))


## The ship facing [param heading] (an angle), in the nearest of eight directions.
static func draw_ship_facing(canvas: CanvasItem, center: Vector2, scale: float, heading: float) -> void:
	var eighth := posmod(roundi((heading + PI / 2) / (TAU / 8.0)), 8)  # 0 is up, then clockwise
	if not _ships.has(eighth):
		var img := make_image("player_diagonal" if eighth % 2 == 1 else "player", 1)
		for i in eighth / 2:
			img.rotate_90(CLOCKWISE)
		_ships[eighth] = ImageTexture.create_from_image(img)
	var size: Vector2 = _ships[eighth].get_size() * scale
	canvas.draw_texture_rect(_ships[eighth], Rect2((center - size / 2.0).floor(), size), false)


static func make_image(id: String, scale: int = 3, sideways := false) -> Image:
	var rows: Array = SPRITES.get(id, PLAYER)
	var size := size_of(id)
	var img := Image.create(int(size.x) * scale, int(size.y) * scale, false, Image.FORMAT_RGBA8)
	var colors := _colors_for(id, rows)
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			if row[x] == "#":
				img.fill_rect(Rect2i(x * scale, y * scale, scale, scale), colors[y][x])
	if sideways:
		img.rotate_90(CLOCKWISE)
	return img
