class_name PixelSprites
extends RefCounted
## Tiny built-in pixel sprites, drawn rect by rect. Placeholder art until the
## asset manager imports PNG sprite sheets.

const PLAYER := [
	"...#...",
	"...#...",
	"..###..",
	".##.##.",
	"#######",
	"##.#.##",
	"#.....#",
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

const SPRITES := {"player": PLAYER, "grunt": GRUNT, "zigzag": ZIGZAG, "diver": DIVER, "tank": TANK, "boss": BOSS}
const COLORS := {
	"player": Color("5fd3f3"),
	"grunt": Color("ff5a5a"),
	"zigzag": Color("ffb84d"),
	"diver": Color("c77dff"),
	"tank": Color("7ae582"),
	"boss": Color("f15bb5"),
}


static func size_of(id: String) -> Vector2:
	var rows: Array = SPRITES.get(id, PLAYER)
	return Vector2(rows[0].length(), rows.size())


## Draws sprite [param id] centred on [param center] at integer [param scale].
## [param sideways] turns it by 90 degrees, so what points up points right.
static func draw(canvas: CanvasItem, id: String, center: Vector2, scale: float = 1.0, tint: Color = Color.WHITE, sideways := false) -> void:
	var rows: Array = SPRITES.get(id, PLAYER)
	var color: Color = COLORS.get(id, Color.WHITE) * tint
	var size := size_of(id)
	var origin := (center - (Vector2(size.y, size.x) if sideways else size) * scale / 2.0).floor()
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			if row[x] == "#":
				var at := Vector2(rows.size() - 1 - y, x) if sideways else Vector2(x, y)
				canvas.draw_rect(Rect2(origin + at * scale, Vector2(scale, scale)), color)


## Bakes sprite [param id] into a texture, for editor buttons and lists.
static func make_texture(id: String, scale: int = 3, sideways := false) -> ImageTexture:
	return ImageTexture.create_from_image(make_image(id, scale, sideways))


static func make_image(id: String, scale: int = 3, sideways := false) -> Image:
	var rows: Array = SPRITES.get(id, PLAYER)
	var size := size_of(id)
	var img := Image.create(int(size.x) * scale, int(size.y) * scale, false, Image.FORMAT_RGBA8)
	var color: Color = COLORS.get(id, Color.WHITE)
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			if row[x] == "#":
				img.fill_rect(Rect2i(x * scale, y * scale, scale, scale), color)
	if sideways:
		img.rotate_90(CLOCKWISE)
	return img
