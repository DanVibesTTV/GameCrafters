class_name OffAirBoard
extends RefCounted
## Writes the level code on the boards that hang on the walls of OFF AIR. The
## design holds six empty ones (gear.cjs draws them), one for each world.

const SPRITE := "oa-code-%d"
const WORLDS := 6
## Two rows of three characters, each pixel of a glyph 2 x 2.
const FIRST := Vector2i(7, 14)
const STEP := Vector2i(13, 17)
const COLORS := ["58fce9", "ffcc6d", "baff68", "fff3d3", "ffd24a", "ff6f86"]
## 5 x 7 pixels, a row each.
const GLYPHS := {
	"C": [15, 16, 16, 16, 16, 16, 15], "D": [30, 17, 17, 17, 17, 17, 30], "F": [31, 16, 16, 30, 16, 16, 16],
	"G": [15, 16, 16, 23, 17, 17, 14], "H": [17, 17, 17, 31, 17, 17, 17], "J": [7, 2, 2, 2, 18, 18, 12],
	"K": [17, 18, 20, 24, 20, 18, 17], "M": [17, 27, 21, 21, 17, 17, 17], "N": [17, 25, 25, 21, 19, 19, 17],
	"P": [30, 17, 17, 30, 16, 16, 16], "Q": [14, 17, 17, 17, 21, 18, 13], "R": [30, 17, 17, 30, 20, 18, 17],
	"T": [31, 4, 4, 4, 4, 4, 4], "V": [17, 17, 17, 17, 17, 10, 4], "W": [17, 17, 17, 21, 21, 21, 10],
	"X": [17, 17, 10, 4, 10, 17, 17], "Y": [17, 17, 10, 4, 4, 4, 4], "2": [14, 17, 1, 2, 4, 8, 31],
	"3": [30, 1, 1, 6, 1, 1, 30], "4": [2, 6, 10, 18, 31, 2, 2], "5": [31, 16, 30, 1, 1, 17, 14],
	"6": [14, 16, 16, 30, 17, 17, 14], "7": [31, 1, 2, 4, 8, 8, 8], "8": [14, 17, 17, 14, 17, 17, 14],
	"9": [14, 17, 17, 15, 1, 1, 14]}

## The boards as they were drawn, by id.
var _empty := {}


func _init(sprites: Dictionary) -> void:
	for world in WORLDS:
		_empty[SPRITE % world] = sprites[SPRITE % world]


## Puts boards with [param code] into the sprites of the game.
func write(sprites: Dictionary, code: String) -> void:
	for world in WORLDS:
		var id := SPRITE % world
		var board: Dictionary = _empty[id].duplicate(true)
		var frames := SpriteFormat.images(board)
		for img in frames:
			for i in code.length():
				_stamp(img, code[i], FIRST + Vector2i(i % 3, i / 3) * STEP, Color(COLORS[world]))
		SpriteFormat.set_images(board, frames)
		sprites[id] = board


func _stamp(img: Image, letter: String, at: Vector2i, color: Color) -> void:
	for y in 7:
		for x in 5:
			if GLYPHS[letter][y] & (16 >> x):
				img.fill_rect(Rect2i(at + Vector2i(x, y) * 2, Vector2i(2, 2)), color)
