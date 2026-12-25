class_name FighterTemplate
extends RefCounted
## A fighter for beat 'em ups to start from in PixelStudio: the built-in one,
## with every frame type already drawn.

## The part of FighterArt's pictures that fits all poses on one canvas.
const CUT := Rect2i(12, 14, 64, 64)
## State -> [pose, frame] of FighterArt for each of its frames.
const FRAMES := {
	"idle": [["idle", 0]],
	"walk": [["walk", 0], ["walk", 1], ["walk", 3], ["walk", 4]],
	"jump": [["jump", 0]],
	"punch": [["hook", 0], ["hook", 1], ["hook", 2]],
	"kick": [["kick", 0], ["kick", 1], ["kick", 2]],
	"jump_kick": [["jump_kick", 0]],
	"special": [["shockwave", 0], ["shockwave", 1], ["shockwave", 2]],
	"hold": [["hold", 0]],
	"throw": [["toss", 0], ["toss", 1], ["toss", 2]],
	"hurt": [["hurt", 0], ["hurt", 1]],
	"fall": [["fall", 0], ["lie", 0]],
	"rise": [["rise", 0]],
	"win": [["win", 0]],
}


static func build() -> Dictionary:
	var sprite := SpriteFormat.new_sprite("My fighter")
	sprite["use"] = SpriteFormat.FIGHTER
	sprite["fps"] = 8
	sprite["tags"] = ["fighter"]
	for state in FRAMES:
		var images: Array = FRAMES[state].map(func(f): return FighterArt.make_image("player", f[0], f[1]).get_region(CUT))
		if state == SpriteFormat.IDLE:
			SpriteFormat.set_images(sprite, images)
		else:
			SpriteFormat.set_state_images(sprite, state, images)
	return sprite
