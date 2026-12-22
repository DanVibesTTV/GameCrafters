class_name FacingGuide
extends Control
## Three small pictures: which way ships and enemies face in each kind of game.

const SHIP := [
	"....#....",
	"...###...",
	"...#w#...",
	"..##w##..",
	"..#####..",
	".#######.",
	"#########",
	"##.###.##",
	"#...o...#",
]
## Drawn facing up, like the ship.
const ENEMY := [
	"#.......#",
	"##.....##",
	".#######.",
	".#w###w#.",
	"#########",
	"#########",
	".#######.",
	"..##.##..",
	"..#...#..",
]
const SHIP_COLOR := Color("5fd3f3")
const ENEMY_COLOR := Color("ef476f")
const SCALE := 5
const CARD_H := 218.0
const GAP := 12.0
## Title, direction the ship faces, direction the enemy faces, text below.
const CARDS := [
	["Shooter, scrolling up", Vector2.UP, Vector2.DOWN, "Ship up, enemies down"],
	["Side-scroller", Vector2.RIGHT, Vector2.LEFT, "Ship right, enemies left"],
	["Wave Survival, with \"Turns\"", Vector2.UP, Vector2.UP, "Everything up"],
]

var _pictures := {}


func _init() -> void:
	custom_minimum_size.y = CARD_H
	mouse_filter = Control.MOUSE_FILTER_PASS
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _draw() -> void:
	var font := ThemeDB.fallback_font
	var w := (size.x - GAP * (CARDS.size() - 1)) / CARDS.size()
	for i in CARDS.size():
		var card: Array = CARDS[i]
		var x := i * (w + GAP)
		draw_rect(Rect2(x, 0, w, CARD_H), Color("1f2240"))
		draw_string(font, Vector2(x, 24), card[0], HORIZONTAL_ALIGNMENT_CENTER, w, 14, Color("5fd3f3"))
		draw_string(font, Vector2(x, CARD_H - 12), card[3], HORIZONTAL_ALIGNMENT_CENTER, w, 14, Color.WHITE)

		_figure(SHIP, SHIP_COLOR, card[1], Vector2(x + w * 0.27, 110))
		_figure(ENEMY, ENEMY_COLOR, card[2], Vector2(x + w * 0.73, 110))


## A picture with an arrow in front of it.
func _figure(rows: Array, color: Color, facing: Vector2, center: Vector2) -> void:
	var texture := _picture(rows, color, facing)
	var side := texture.get_size() * SCALE
	draw_texture_rect(texture, Rect2((center - side / 2.0).floor(), side), false)
	var tip := center + facing * 50.0
	var side_way := facing.orthogonal() * 8.0
	draw_line(center + facing * 30.0, tip - facing * 8.0, Color("ffd166"), 3.0)
	draw_colored_polygon(PackedVector2Array([tip, tip - facing * 11.0 + side_way, tip - facing * 11.0 - side_way]), Color("ffd166"))


func _picture(rows: Array, color: Color, facing: Vector2) -> Texture2D:
	var key := [color, facing]
	if not _pictures.has(key):
		var img := Image.create(rows[0].length(), rows.size(), false, Image.FORMAT_RGBA8)
		var colors := {"#": color, "w": Color.WHITE, "o": Color("ffd166")}
		for y in rows.size():
			for x in rows[y].length():
				if colors.has(rows[y][x]):
					img.set_pixel(x, y, colors[rows[y][x]])
		for i in [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT].find(facing):
			img.rotate_90(CLOCKWISE)
		_pictures[key] = ImageTexture.create_from_image(img)
	return _pictures[key]
