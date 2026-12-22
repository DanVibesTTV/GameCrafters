class_name GameArt
extends RefCounted
## What everything in one shooter looks like: the game's PixelStudio sprites
## where it uses them, and the built-in pixel art everywhere else. The level map
## and the running game both draw through this, so they always match.

## The game's enemy and block types, built-in and its own.
var enemy_types: Dictionary
var block_types: Dictionary
var sprites: SpriteSet
var background: GameBackground
## Built-in ships face right (and enemies left) in a side-scroller. The game's
## own sprites are always shown as they were drawn.
var sideways := false
## In Wave Survival the built-in ship turns to where it aims.
var turns := false

var _player_sprite: String
## In Wave Survival the ship's own sprite can turn as well.
var _player_turns := false
var _tiles := {}


func _init(definition: Dictionary = {}, assets: Dictionary = {}) -> void:
	enemy_types = ShooterBlocks.enemy_catalog(definition)
	block_types = ShooterBlocks.block_catalog(definition)
	sprites = SpriteSet.new(assets)
	background = GameBackground.new(definition, sprites)
	sideways = ScrollFrame.is_sideways(definition)
	turns = ScrollFrame.is_still(definition)
	_player_sprite = String(definition.get("player", {}).get("sprite", ""))
	_player_turns = turns and definition.get("player", {}).get("turns", false)


## [param state] and [param heading] (an angle) only matter for own sprites.
func draw_enemy(canvas: CanvasItem, type: String, center: Vector2, scale: float = 1.0, tint: Color = Color.WHITE, tick: int = 0, state: String = SpriteFormat.IDLE, heading: float = -PI / 2) -> void:
	var sprite := _sprite_of(enemy_types, type)
	if sprite != "":
		sprites.draw(canvas, sprite, center, scale, tint, tick, state, _eighth(heading) if enemy_turns(type) else 0)
	else:
		PixelSprites.draw(canvas, _base(enemy_types, type), center, scale, tint, sideways)


## [param heading]: where the ship aims, as an angle. Only used if [member turns].
## Own sprites stay as they were drawn, unless the game lets them turn.
func draw_player(canvas: CanvasItem, center: Vector2, scale: float = 1.0, tick: int = 0, heading: float = -PI / 2, state: String = SpriteFormat.IDLE) -> void:
	if sprites.has(_player_sprite):
		sprites.draw(canvas, _player_sprite, center, scale, Color.WHITE, tick, state, _eighth(heading) if _player_turns else 0)
	elif turns:
		PixelSprites.draw_ship_facing(canvas, center, scale, heading)
	else:
		PixelSprites.draw(canvas, "player", center, scale, Color.WHITE, sideways)


## True if this enemy type's own sprite turns to where it faces.
func enemy_turns(type: String) -> bool:
	return turns and enemy_types.get(type, {}).get("turns", false)


func player_turns() -> bool:
	return _player_turns


## The optional states of an enemy type's sprite. Built-in art has none.
func enemy_states(type: String) -> Array:
	var sprite := _sprite_of(enemy_types, type)
	return sprites.states(sprite) if sprite != "" else []


func player_states() -> Array:
	return sprites.states(_player_sprite) if sprites.has(_player_sprite) else []


## The nearest of eight directions, clockwise from up.
static func _eighth(heading: float) -> int:
	return posmod(roundi((heading + PI / 2) / (TAU / 8.0)), 8)


## The small ship that counts lives. A sprite is shrunk to fit.
func draw_life(canvas: CanvasItem, center: Vector2) -> void:
	if not sprites.has(_player_sprite):
		PixelSprites.draw(canvas, "player", center, 1.0, Color(1, 1, 1, 0.9), sideways)
		return
	var size := sprites.image(_player_sprite).get_size()
	sprites.draw(canvas, _player_sprite, center, minf(1.0, 9.0 / maxi(size.x, size.y)), Color(1, 1, 1, 0.9))


## Texture of a block, one grid square big. [param hits] is how many hits a
## breakable block has taken.
func block_texture(type: String, hits: int = 0, tick: int = 0) -> Texture2D:
	var sprite := _sprite_of(block_types, type)
	if sprite == "":
		return BlockTiles.texture(_base(block_types, type), hits)
	var key := [sprite, sprites.frame_at(sprite, tick), hits]
	if not _tiles.has(key):
		var img: Image = sprites.image(sprite, key[1]).duplicate()
		if img.get_size() != Vector2i(BlockTiles.SIZE, BlockTiles.SIZE):
			img.resize(BlockTiles.SIZE, BlockTiles.SIZE, Image.INTERPOLATE_NEAREST)
		BlockTiles.draw_cracks(img, hits)
		_tiles[key] = ImageTexture.create_from_image(img)
	return _tiles[key]


func enemy_color(type: String) -> Color:
	var sprite := _sprite_of(enemy_types, type)
	return sprites.color(sprite) if sprite != "" else PixelSprites.COLORS.get(_base(enemy_types, type), Color.WHITE)


func block_color(type: String) -> Color:
	var sprite := _sprite_of(block_types, type)
	return sprites.color(sprite) if sprite != "" else BlockTiles.COLORS.get(_base(block_types, type), Color.WHITE)


## The type's own sprite, or "" for built-in art.
func _sprite_of(types: Dictionary, type: String) -> String:
	var id: String = types.get(type, {}).get("sprite", "")
	return id if sprites.has(id) else ""


static func _base(types: Dictionary, type: String) -> String:
	return types.get(type, {}).get("base", type)
