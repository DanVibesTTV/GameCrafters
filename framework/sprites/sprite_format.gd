class_name SpriteFormat
extends RefCounted
## Versioned sprite asset for GameCrafters: PixelStudio.
##
## A sprite is a small JSON document that every studio can use. It travels
## inside .gwgame packages (assets/sprites/<sprite_id>.json) and is saved on its
## own by PixelStudio. Like songs, sprites carry their own format version,
## separate from the game's.
##
## A sprite is only a picture. What it does (enemy, block, player ship) is set
## in the game that uses it, so one sprite can have different roles.
##
## Version history:
##   1  First version: up to 4 frames of up to 64 x 64 pixels.
##   2  "states": optional extra frames for moving and turning (STATES).
##      Older sprites have none and look as before.
##   3  "use": what the sprite is drawn for (USES), and states for the moves of a
##      fighter. Older sprites are for "ship". Also the "stage": a picture for the
##      background of a beat 'em up, much bigger than a sprite, whose states are
##      its layers.
##
## Document:
##   { "format": "gamecrafters.sprite", "format_version": 3, "type": "sprite",
##     "sprite_id", "title", "author", "tags": [text], "source": "pixelstudio",
##     "version": 1,                 # goes up with every save
##     "use": "ship",                # which states PixelStudio offers for it
##     "width": 16, "height": 16,
##     "fps": 6,                     # animation speed, when there are several frames
##     "palette": "",                # SpritePalettes id the artist draws with, "" = any color
##     "frames": [ base64 text ],    # raw RGBA8 pixels, top row first
##     "states": { "left": [ base64 text ] } }   # the same for other states
##
## A stage is STAGE_HEIGHT high and has one frame per layer. Its pixels are
## deflated before they become text, because a layer alone has 300 KB.
##
## "frames" is the idle state, which every sprite has. A state that a sprite does
## not have shows the idle frames.
##
## Frames are raw pixels instead of PNG, so a shared file never reaches an
## image decoder and its exact size is checked before it is used.
##
## "title" and "tags" are plain text, where an upload check can read them.

const FORMAT_ID := "gamecrafters.sprite"
const CURRENT_VERSION := 3
const IDLE := "idle"
const SHIP := "ship"
const FIGHTER := "fighter"
const STAGE := "stage"
const USES := {SHIP: "Ship, enemy or block", FIGHTER: "Fighter (Beat 'em up)", STAGE: "Stage (Beat 'em up)"}
## The optional states. Those of a ship are directions, as seen from the
## picture's front; the others are what a fighter does.
const STATES := {"forward": "Forward", "back": "Back", "left": "Left", "right": "Right", "turn": "Turning",
	"walk": "Walk", "jump": "Jump", "punch": "Punch", "kick": "Kick", "jump_kick": "Jump kick", "special": "Special",
	"hold": "Hold", "throw": "Throw", "hurt": "Hurt", "fall": "Knocked down", "rise": "Get up", "win": "Win",
	"sky": "Background", "wall": "Wall", "front": "Foreground"}
const STATES_OF := {
	SHIP: ["forward", "back", "left", "right", "turn"],
	FIGHTER: ["walk", "jump", "punch", "kick", "jump_kick", "special", "hold", "throw", "hurt", "fall", "rise", "win"],
	STAGE: ["sky", "wall", "front"],
}
## The layers of a stage from back to front. The idle picture is the street,
## which every stage has.
const STAGE_LAYERS := ["sky", "wall", IDLE, "front"]
const STAGE_HEIGHT := 240
## A stage repeats sideways, so narrow ones are fine too.
const STAGE_WIDTHS := [80, 160, 240, 320]
const EXTENSION := "gwsprite"

const MAX_SIZE := 64
const MAX_FRAMES := 4
const MIN_FPS := 1
const MAX_FPS := 20
const MAX_TITLE := 40
const MAX_TAGS := 8
const MAX_TAG := 20
const MAX_ID := 64


static func migrations() -> Dictionary:
	return {1: _migrate_v1_to_v2, 2: _migrate_v2_to_v3}


static func _migrate_v1_to_v2(doc: Dictionary) -> Dictionary:
	doc["states"] = {}
	return doc


static func _migrate_v2_to_v3(doc: Dictionary) -> Dictionary:
	doc["use"] = SHIP
	return doc


static func new_sprite(title: String = "Untitled sprite", width: int = 16, height: int = 16) -> Dictionary:
	var sprite := {
		"format": FORMAT_ID,
		"format_version": CURRENT_VERSION,
		"type": "sprite",
		"sprite_id": new_id(),
		"title": title,
		"author": "",
		"tags": [],
		"source": "pixelstudio",
		"version": 0,
		"use": SHIP,
		"width": width,
		"height": height,
		"fps": 6,
		"palette": "",
		"frames": [],
		"states": {},
	}
	set_images(sprite, [new_image(width, height)])
	return sprite


static func new_id() -> String:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return "sprite-%08x%08x" % [rng.randi(), int(Time.get_unix_time_from_system())]


static func new_image(width: int, height: int) -> Image:
	return Image.create(width, height, false, Image.FORMAT_RGBA8)


## The frames of one of the sprite's states as images. Expects a valid sprite
## that has this state.
static func images(sprite: Dictionary, state: String = IDLE) -> Array[Image]:
	var out: Array[Image] = []
	for f in sprite["frames"] if state == IDLE else sprite["states"][state]:
		out.append(Image.create_from_data(int(sprite["width"]), int(sprite["height"]), false, Image.FORMAT_RGBA8, _pixels(sprite, f)))
	return out


static func is_stage(sprite) -> bool:
	return typeof(sprite) == TYPE_DICTIONARY and typeof(sprite.get("use")) == TYPE_STRING and sprite["use"] == STAGE


## One picture that shows the sprite in a list. Expects a valid sprite.
static func cover(sprite: Dictionary) -> Image:
	if not is_stage(sprite):
		return images(sprite)[0]
	var layers := {}
	for s in STAGE_LAYERS:
		if s == IDLE or sprite["states"].has(s):
			layers[s] = images(sprite, s)[0]
	return stack(layers)


## The layers of a stage ({state: image}) on top of each other.
static func stack(layers: Dictionary) -> Image:
	var size: Vector2i = layers[IDLE].get_size()
	var out := new_image(size.x, size.y)
	for s in STAGE_LAYERS:
		if layers.has(s):
			out.blend_rect(layers[s], Rect2i(Vector2i.ZERO, size), Vector2i.ZERO)
	return out


## Stores [param frames] (RGBA8 images of one size) in the sprite.
static func set_images(sprite: Dictionary, frames: Array) -> void:
	sprite["width"] = frames[0].get_width()
	sprite["height"] = frames[0].get_height()
	sprite["frames"] = _to_text(sprite, frames)


## Stores the frames of an optional state. They have the size of the idle ones.
static func set_state_images(sprite: Dictionary, state: String, frames: Array) -> void:
	sprite.get_or_add("states", {})[state] = _to_text(sprite, frames)


static func _to_text(sprite: Dictionary, frames: Array) -> Array:
	return frames.map(func(img): return frame_text(sprite, img))


## One frame as it is saved in [param sprite].
static func frame_text(sprite: Dictionary, img: Image) -> String:
	var bytes := img.get_data()
	return Marshalls.raw_to_base64(bytes.compress(FileAccess.COMPRESSION_DEFLATE) if is_stage(sprite) else bytes)


## The raw pixels of a frame. Of a broken one, the size is wrong.
static func _pixels(sprite: Dictionary, text: String) -> PackedByteArray:
	var bytes := Marshalls.base64_to_raw(text)
	# Never unpacks more than the picture needs, whatever the file claims.
	return bytes.decompress(int(sprite["width"]) * int(sprite["height"]) * 4, FileAccess.COMPRESSION_DEFLATE) if is_stage(sprite) else bytes


## The smallest box around everything drawn, over all frames.
static func art_rect(frames: Array) -> Rect2i:
	var box := Rect2i()
	for img: Image in frames:
		var used := img.get_used_rect()
		if used.has_area():
			box = box.merge(used) if box.has_area() else used
	return box


## Upgrades and validates a loaded sprite.
static func prepare(document: Dictionary) -> FormatMigrator.Result:
	var result := FormatMigrator.upgrade(document, CURRENT_VERSION, migrations())
	if result.ok():
		result.errors.append_array(validate(result.document))
	return result


## Readable problems, or an empty list when the sprite can be used in games.
static func validate(sprite: Dictionary) -> PackedStringArray:
	var errors := PackedStringArray()
	if sprite.get("format", "") is not String or sprite.get("format", "") != FORMAT_ID:
		errors.append("This is not a GameCrafters sprite.")
		return errors
	if not is_valid_id(sprite.get("sprite_id")):
		errors.append("The sprite's id is broken.")
	var title = sprite.get("title")
	if typeof(title) != TYPE_STRING or title.strip_edges().is_empty() or title.length() > MAX_TITLE:
		errors.append("The sprite needs a name of up to %d characters." % MAX_TITLE)
	if typeof(sprite.get("author", "")) != TYPE_STRING or typeof(sprite.get("palette", "")) != TYPE_STRING:
		errors.append("The sprite's details are broken.")
	var tags = sprite.get("tags", [])
	if typeof(tags) != TYPE_ARRAY or tags.size() > MAX_TAGS or not tags.all(func(t): return t is String and t.length() <= MAX_TAG):
		errors.append("A sprite can have up to %d tags of up to %d characters." % [MAX_TAGS, MAX_TAG])
	if typeof(sprite.get("use")) != TYPE_STRING or not USES.has(sprite["use"]):
		errors.append("What the sprite is drawn for is unknown.")
	if not _is_whole(sprite.get("version"), 0, 1 << 30):
		errors.append("The sprite's version number is broken.")
	if not _is_whole(sprite.get("fps"), MIN_FPS, MAX_FPS):
		errors.append("The animation speed must be between %d and %d frames per second." % [MIN_FPS, MAX_FPS])
	var stage := is_stage(sprite)
	if stage and (not _is_whole(sprite.get("width"), 1, STAGE_WIDTHS.back()) or not int(sprite["width"]) in STAGE_WIDTHS or not _is_whole(sprite.get("height"), STAGE_HEIGHT, STAGE_HEIGHT)):
		errors.append("A stage is %d pixels high and up to %d wide." % [STAGE_HEIGHT, STAGE_WIDTHS.back()])
		return errors
	if not stage and (not _is_whole(sprite.get("width"), 1, MAX_SIZE) or not _is_whole(sprite.get("height"), 1, MAX_SIZE)):
		errors.append("A sprite can be up to %d x %d pixels." % [MAX_SIZE, MAX_SIZE])
		return errors
	var frames = sprite.get("frames")
	var most := 1 if stage else MAX_FRAMES
	if typeof(frames) != TYPE_ARRAY or frames.is_empty() or frames.size() > most:
		errors.append("A layer of a stage has one picture." if stage else "A sprite needs 1 to %d frames." % MAX_FRAMES)
		return errors
	for i in frames.size():
		if not _is_frame(sprite, frames[i]):
			errors.append("Frame %d is broken." % (i + 1))
	var states = sprite.get("states")
	if typeof(states) != TYPE_DICTIONARY or not states.keys().all(func(s): return STATES.has(s) and (not stage or s in STAGE_LAYERS)):
		errors.append("The sprite's states are broken.")
		return errors
	for s in states:
		if typeof(states[s]) != TYPE_ARRAY or states[s].is_empty() or states[s].size() > most \
				or not states[s].all(func(f): return _is_frame(sprite, f)):
			errors.append("The frames of \"%s\" are broken." % STATES[s])
		elif errors.is_empty() and not art_rect(images(sprite, s)).has_area():
			errors.append("Nothing is drawn for \"%s\" yet. Draw it, or remove this state." % STATES[s])
	if errors.is_empty() and not art_rect(images(sprite)).has_area():
		errors.append("Nothing is drawn on the street yet. Every stage needs one." if stage else "Nothing is drawn yet.")
	return errors


static func _is_frame(sprite: Dictionary, text) -> bool:
	var byte_count := int(sprite["width"]) * int(sprite["height"]) * 4
	var text_length := ceili(byte_count / 3.0) * 4
	if typeof(text) != TYPE_STRING or text.is_empty():
		return false
	# Deflated noise can be a little longer than the pixels themselves.
	if text.length() > text_length + 512 if is_stage(sprite) else text.length() != text_length:
		return false
	return _pixels(sprite, text).size() == byte_count


## Ids become file names, so only letters, digits, "-" and "_" are allowed.
static func is_valid_id(id) -> bool:
	if typeof(id) != TYPE_STRING or id.is_empty() or id.length() > MAX_ID:
		return false
	for ch: String in id:
		if not ((ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9") or ch == "-" or ch == "_"):
			return false
	return true


static func _is_whole(value, lo: int, hi: int) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and value >= lo and value <= hi and value == floorf(value)
