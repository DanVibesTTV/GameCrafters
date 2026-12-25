class_name StagePicture
extends RefCounted
## A stage drawn in PixelStudio, ready to show in a beat 'em up.

const MAX_KEPT := 24
## Pixels around a fighter in which the foreground comes back to full strength.
const FADE_FROM := 4.0
const FADE_OVER := 20.0

static var _kept := {}

## State -> texture, from back to front.
var layers := {}
## Top and bottom of what is drawn in each strip of the foreground.
var _heights: Array[Vector2i] = []


## The stage of a game's asset, or null if it is missing or broken.
static func of(sprite) -> StagePicture:
	if not SpriteFormat.is_stage(sprite):
		return null
	# The editor builds its art anew with every change; the pictures stay.
	var key: int = sprite.hash()
	if not _kept.has(key):
		if _kept.size() >= MAX_KEPT:
			_kept.clear()
		var result := SpriteFormat.prepare(sprite)
		_kept[key] = StagePicture.new(result.document) if result.ok() else null
	return _kept[key]


func _init(sprite: Dictionary) -> void:
	for s in SpriteFormat.STAGE_LAYERS:
		if s == SpriteFormat.IDLE or sprite["states"].has(s):
			var img := SpriteFormat.images(sprite, s)[0]
			layers[s] = ImageTexture.create_from_image(img)
			if s == "front":
				for x in range(0, img.get_width(), StageArt.STRIP):
					var used := img.get_region(Rect2i(x, 0, StageArt.STRIP, img.get_height())).get_used_rect()
					_heights.append(Vector2i(used.position.y, used.end.y) if used.has_area() else Vector2i(-1, -1))


## How strong a strip of the foreground shows at [param x], in eighths. It fades
## where it would cover one of [param behind].
func strength(strip: int, x: float, behind: Array[Rect2]) -> float:
	var high := _heights[strip]
	if high.y < 0:
		return 1.0
	var nearest := FADE_FROM + FADE_OVER
	for r in behind:
		var aside := maxf(r.position.x - x, x - r.end.x)
		var apart := maxf(r.position.y - high.y, high.x - r.end.y)
		nearest = minf(nearest, maxf(aside, apart))
	return _faded(nearest)


## The same for a single piece in front of the fighters.
static func strength_of(piece: Rect2, behind: Array[Rect2]) -> float:
	var nearest := FADE_FROM + FADE_OVER
	for r in behind:
		var aside := maxf(r.position.x - piece.end.x, piece.position.x - r.end.x)
		var apart := maxf(r.position.y - piece.end.y, piece.position.y - r.end.y)
		nearest = minf(nearest, maxf(aside, apart))
	return _faded(nearest)


static func _faded(distance: float) -> float:
	return lerpf(StageArt.FADED, 1.0, roundf(clampf((distance - FADE_FROM) / FADE_OVER, 0.0, 1.0) * 8.0) / 8.0)
