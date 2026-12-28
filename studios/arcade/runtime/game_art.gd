class_name GameArt
extends RefCounted
## What everything in one arcade game looks like: the game's PixelStudio sprites
## where it uses them, and the built-in pixel art everywhere else. The level map
## and the running game both draw through this, so they always match.

## How far a beat 'em up's own sprites lean in some poses (to the front, in radians).
const SPRITE_LEAN := {"held": 0.25, "hurt": -0.3, "fall": -1.1, "lie": -PI / 2, "rise": -0.6, "wind": -0.15, "lunge_wind": -0.2, "lunge": 0.5,
	"throw_wind": -0.25, "throw": 0.25, "slam_wind": -0.3, "slam": 0.4, "jump_kick": -0.35}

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
## In a beat 'em up everyone is a fighter (FighterArt) that stands on its feet.
var walks := false

## The game's own items (GameItems.catalog).
var item_types: Dictionary
## Its NPCs (GameNpcs.catalog).
var npc_types: Dictionary

var _player_sprite: String
## In Wave Survival the ship's own sprite can turn as well.
var _player_turns := false
var _tiles := {}
var _assets: Dictionary
var _stages := {}


func _init(definition: Dictionary = {}, assets: Dictionary = {}) -> void:
	enemy_types = ShooterBlocks.enemy_catalog(definition)
	block_types = ShooterBlocks.block_catalog(definition)
	item_types = GameItems.catalog(definition)
	npc_types = GameNpcs.catalog(definition)
	sprites = SpriteSet.new(assets)
	_assets = assets
	background = GameBackground.new(definition, sprites)
	sideways = ScrollFrame.is_sideways(definition)
	turns = ScrollFrame.is_still(definition)
	walks = ScrollFrame.is_walking(definition)
	_player_sprite = String(definition.get("player", {}).get("sprite", ""))
	_player_turns = turns and definition.get("player", {}).get("turns", false)


## [param state] and [param heading] (an angle) only matter for own sprites.
func draw_enemy(canvas: CanvasItem, type: String, center: Vector2, scale: float = 1.0, tint: Color = Color.WHITE, tick: int = 0, state: String = SpriteFormat.IDLE, heading: float = -PI / 2) -> void:
	var sprite := _sprite_of(enemy_types, type)
	if sprite != "":
		sprites.draw(canvas, sprite, center, scale, tint, tick, state, _eighth(heading) if enemy_turns(type) else 0)
	elif walks:
		draw_fighter(canvas, type, "idle", 0, center + Vector2(0, FighterArt.HALF * scale), -1.0, tint, scale)
	else:
		PixelSprites.draw(canvas, _base(enemy_types, type), center, scale, tint, sideways)


## A fighter of a beat 'em up in a pose of [FighterArt], with its feet on
## [param feet]. [param type] "" is the player, and an NPC goes by its id.
## [param facing]: 1.0 or -1.0.
## Own sprites are drawn facing right. They show the frames that fit the pose
## (FighterStates), and lean if they have none. [param part]: how much of the
## pose is over, from 0 to 1, or -1 if it repeats.
func draw_fighter(canvas: CanvasItem, type: String, pose: String, frame: int, feet: Vector2, facing := 1.0, tint := Color.WHITE, scale := 1.0, hands := "", tick := 0, state := SpriteFormat.IDLE, part := -1.0) -> void:
	var sprite := _fighter_sprite(type)
	if sprite == "":
		FighterArt.draw(canvas, _look_of(type), pose, frame, feet, facing, scale, tint, hands)
		return
	var own := FighterStates.pick(pose, sprites.states(sprite))
	var lean: float = SPRITE_LEAN.get(pose, 0.0) if own == "" else 0.0
	var ahead := 0.0
	if own == "" and frame == 1 and FighterArt.frames(pose) == 3:  # the moment a move hits
		lean = 0.2
		ahead = 5.0
	canvas.draw_set_transform((feet + Vector2(ahead * facing * scale, 0)).floor(), lean * facing, Vector2(facing * scale, scale))
	var art_size: Vector2 = sprites.art_size(sprite)
	# Lying down, it rests on its back instead of its feet.
	sprites.draw(canvas, sprite, Vector2(-art_size.x / 2.0 if absf(lean) > 1.0 else 0.0, -art_size.y / 2.0), 1.0, tint, tick,
		state if own == "" else own, 0, FighterStates.frame_of(own, pose, sprites.state_frames(sprite, own), part) if own != "" else -1)
	canvas.draw_set_transform(Vector2.ZERO)


## An own item with its middle on [param center]. [param room]: it is made smaller
## to fit into a square of this size (0 = never).
func draw_item(canvas: CanvasItem, id: String, center: Vector2, scale := 1.0, room := 0.0, tint := Color.WHITE, tick := 0) -> void:
	var size := item_size(id)
	if room > 0.0:
		scale *= minf(1.0, room / maxf(size.x, size.y))
	var item: Dictionary = item_types[id]
	if sprites.has(item["sprite"]):
		sprites.draw(canvas, item["sprite"], center, scale, tint, tick)
	else:
		ItemArt.draw(canvas, item["look"], center + Vector2(0, size.y / 2.0 * scale), scale, tint)


func item_size(id: String) -> Vector2:
	var item: Dictionary = item_types[id]
	return sprites.art_size(item["sprite"]) if sprites.has(item["sprite"]) else ItemArt.texture(item["look"]).get_size()


## A square picture of an own item, for lists.
func item_icon(id: String) -> Texture2D:
	var item: Dictionary = item_types[id]
	return SpriteSet.icon(sprites.image(item["sprite"]) if sprites.has(item["sprite"]) else ItemArt.make_image(item["look"]))


## Whoever speaks in a story text (see [GameStory]), to fit into [param area].
func draw_portrait(canvas: CanvasItem, who: String, area: Rect2) -> void:
	var sprite := who
	if who == "player":
		sprite = _player_sprite
	elif enemy_types.has(who):
		sprite = _sprite_of(enemy_types, who)
	elif npc_types.has(who):
		sprite = _sprite_of(npc_types, who)
	if sprites.has(sprite):
		var size := sprites.art_size(sprite)
		sprites.draw(canvas, sprite, area.get_center(), area.size.x / maxf(size.x, size.y) * 0.9, Color.WHITE, 0)
	elif walks and (who == "player" or enemy_types.has(who) or npc_types.has(who)):
		draw_face(canvas, "" if who == "player" else who, area)
	elif who == "player":
		draw_player(canvas, area.get_center(), 2.0)
	elif enemy_types.has(who):
		draw_enemy(canvas, who, area.get_center(), minf(2.0, area.size.x / (float(enemy_types[who].get("radius", 8)) * 2.4)))
	elif npc_types.has(who):
		draw_npc(canvas, who, area.get_center(), minf(2.0, area.size.x / (float(npc_types[who]["radius"]) * 2.4)))


## An NPC with its middle on [param center]. In a beat 'em up it stands still
## there; the running game uses [method draw_fighter].
func draw_npc(canvas: CanvasItem, id: String, center: Vector2, scale := 1.0, tint := Color.WHITE, tick := 0, state := SpriteFormat.IDLE) -> void:
	var sprite := _sprite_of(npc_types, id)
	if sprite != "":
		sprites.draw(canvas, sprite, center, scale, tint, tick, state)
	elif walks:
		draw_fighter(canvas, id, "stand", 0, center + Vector2(0, npc_size(id).y / 2.0 * scale), -1.0, tint, scale)
	else:
		PixelSprites.draw(canvas, npc_types[id]["look"], center, scale, tint, sideways)


func npc_size(id: String) -> Vector2:
	var sprite := _sprite_of(npc_types, id)
	if sprite != "":
		return sprites.art_size(sprite)
	if walks:
		return FighterArt.size_of(npc_types[id]["look"])
	var size := PixelSprites.size_of(npc_types[id]["look"])
	return Vector2(size.y, size.x) if sideways else size


## The optional states of an NPC's sprite. Built-in art has none.
func npc_states(id: String) -> Array:
	var sprite := _sprite_of(npc_types, id)
	return sprites.states(sprite) if sprite != "" else []


## A square picture of an NPC, for lists.
func npc_icon(id: String) -> Texture2D:
	var sprite := _sprite_of(npc_types, id)
	return SpriteSet.icon(sprites.image(sprite)) if sprite != "" else npc_look_icon(npc_types[id]["look"])


## The same for a built-in look.
func npc_look_icon(look: String) -> Texture2D:
	return FighterArt.icon(look) if walks else SpriteSet.icon(PixelSprites.make_image(look, 1, sideways))


## A decoration of a beat 'em up, with the middle of its lower edge on [param foot].
func draw_decor(canvas: CanvasItem, piece: Dictionary, foot: Vector2, scale := 1.0, tint := Color.WHITE, tick := 0) -> void:
	var sprite: String = piece["sprite"]
	if not sprites.has(sprite):
		return
	canvas.draw_set_transform(foot.floor(), 0.0, Vector2(-scale if piece["flip"] else scale, scale))
	sprites.draw(canvas, sprite, Vector2(0, -sprites.art_size(sprite).y / 2.0), 1.0, tint, tick)
	canvas.draw_set_transform(Vector2.ZERO)


## The place a decoration covers on the stage.
func decor_rect(piece: Dictionary) -> Rect2:
	var size: Vector2 = sprites.art_size(piece["sprite"]) if sprites.has(piece["sprite"]) else Vector2(16, 16)
	return Rect2(Vector2(piece["x"], piece["y"]) - Vector2(size.x / 2.0, size.y), size)


## The own picture of a stage segment, or null for the built-in look.
func stage(segment: Dictionary) -> StagePicture:
	var id: String = segment.get("picture", "")
	if id == "":
		return null
	if not _stages.has(id):
		var own = _assets.get("sprites", {})
		_stages[id] = StagePicture.of(own.get(id) if typeof(own) == TYPE_DICTIONARY else null)
	return _stages[id]


## The head of a fighter for the health bars. "" is the player.
func draw_face(canvas: CanvasItem, type: String, area: Rect2) -> void:
	canvas.draw_rect(area.grow(1), Color("0c0a18"))
	canvas.draw_rect(area, Color("3a3560"))
	canvas.draw_texture_rect(fighter_icon(type), area, false)


## A square picture of a fighter, for lists and bars. "" is the player.
func fighter_icon(type: String) -> Texture2D:
	var key := "icon:%s" % type
	if not _tiles.has(key):
		var sprite := _fighter_sprite(type)
		_tiles[key] = SpriteSet.icon(sprites.image(sprite)) if sprite != "" else FighterArt.icon(_look_of(type))
	return _tiles[key]


## Someone in a cutscene: "player", an enemy type, an NPC, an own item or a sprite.
func actor_size(who: String) -> Vector2:
	if item_types.has(who):
		return item_size(who)
	var sprite := _fighter_sprite("" if who == "player" else who)
	return sprites.art_size(sprite) if sprite != "" else FighterArt.size_of(_look_of("" if who == "player" else who))


## True for someone with feet on the ground: everyone but items and sprites that are
## no fighters.
func is_person(who: String) -> bool:
	if who == "player" or enemy_types.has(who) or npc_types.has(who):
		return true
	return sprites.has(who) and sprites.states(who).any(func(s): return s in SpriteFormat.STATES_OF[SpriteFormat.FIGHTER])


## A square picture of someone in a cutscene, for lists.
func actor_icon(who: String) -> Texture2D:
	return item_icon(who) if item_types.has(who) else fighter_icon("" if who == "player" else who)


func _fighter_sprite(type: String) -> String:
	if type == "":
		return _player_sprite if sprites.has(_player_sprite) else ""
	if not npc_types.has(type) and not enemy_types.has(type):
		return type if sprites.has(type) else ""
	return _sprite_of(npc_types if npc_types.has(type) else enemy_types, type)


## The FighterArt look of someone without an own sprite.
func _look_of(type: String) -> String:
	if npc_types.has(type):
		return npc_types[type]["look"]
	return "player" if type == "" else _base(enemy_types, type)


## [param heading]: where the ship aims, as an angle. Only used if [member turns].
## Own sprites stay as they were drawn, unless the game lets them turn.
func draw_player(canvas: CanvasItem, center: Vector2, scale: float = 1.0, tick: int = 0, heading: float = -PI / 2, state: String = SpriteFormat.IDLE) -> void:
	if sprites.has(_player_sprite):
		sprites.draw(canvas, _player_sprite, center, scale, Color.WHITE, tick, state, _eighth(heading) if _player_turns else 0)
	elif walks:
		draw_fighter(canvas, "", "idle", 0, center + Vector2(0, FighterArt.HALF * scale), 1.0, Color.WHITE, scale)
	elif turns:
		PixelSprites.draw_ship_facing(canvas, center, scale, heading)
	else:
		PixelSprites.draw(canvas, "player", center, scale, Color.WHITE, sideways)


## True if this enemy type's own sprite turns to where it faces.
func enemy_turns(type: String) -> bool:
	return turns and enemy_types.get(type, {}).get("turns", false)


## True if the player looks like a sprite of the game's own.
func has_player_sprite() -> bool:
	return sprites.has(_player_sprite)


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
	if walks:
		draw_face(canvas, "", Rect2(center - Vector2(4, 4), Vector2(9, 9)))
		return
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
	if sprite != "":
		return sprites.color(sprite)
	return (BrawlerBlocks.COLORS if walks else PixelSprites.COLORS).get(_base(enemy_types, type), Color.WHITE)


func block_color(type: String) -> Color:
	var sprite := _sprite_of(block_types, type)
	return sprites.color(sprite) if sprite != "" else BlockTiles.COLORS.get(_base(block_types, type), Color.WHITE)


## The type's own sprite, or "" for built-in art.
func _sprite_of(types: Dictionary, type: String) -> String:
	var id: String = types.get(type, {}).get("sprite", "")
	return id if sprites.has(id) else ""


static func _base(types: Dictionary, type: String) -> String:
	return types.get(type, {}).get("base", type)
