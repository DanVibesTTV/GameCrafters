class_name CharacterTryOut
extends RefCounted
## Sprites of slider characters in a real beat 'em up: the same sprite documents
## PixelStudio saves, in a small level.

const COUNT := 4


## All frame types of a fighter, like [FighterTemplate]. [param step] is called after each frame.
static func sprite(maker: SpriteMakerTest, c: Dictionary, title: String, step := Callable()) -> Dictionary:
	var out := SpriteFormat.new_sprite(title)
	out["use"] = SpriteFormat.FIGHTER
	out["fps"] = 8
	out["tags"] = ["fighter"]
	for state in FighterTemplate.FRAMES:
		var images := []
		for f in FighterTemplate.FRAMES[state]:
			images.append(await maker.make(c, f[0], f[1]))
			if step.is_valid():
				step.call()
		if state == SpriteFormat.IDLE:
			SpriteFormat.set_images(out, images)
		else:
			SpriteFormat.set_state_images(out, state, images)
	return out


static func frame_count() -> int:
	var n := 0
	for state in FighterTemplate.FRAMES:
		n += FighterTemplate.FRAMES[state].size()
	return n


## A saved sprite can have four frames per move, so the longer walk only goes into
## the running game. [param walks]: sprite id -> its images.
static func add_walks(view: ShooterView, walks: Dictionary) -> void:
	for id in walks:
		var own: Dictionary = view.art.sprites._sprites[id]
		var images: Array[Image] = []
		images.assign(walks[id])
		own["states"]["walk"] = SpriteSet._look(images)
		own["fps"] = images.size() * 2  # half a second, like the built-in walk


static func walk(maker: SpriteMakerTest, c: Dictionary, frames: int) -> Array:
	var out := []
	for f in CharacterTest.WALKS[frames]:
		out.append(await maker.make(c, "walk", f))
	return out


## A level with [param sprites]: the first one is the player, the others are enemies.
static func level(sprites: Array) -> Dictionary:
	var def := BrawlerFormat.default_definition()
	def["player"]["sprite"] = sprites[0]["sprite_id"]
	var bases := ["thug", "slasher", "brute"]
	var assets := {}
	for i in sprites.size():
		assets[sprites[i]["sprite_id"]] = sprites[i]
		if i > 0:
			def["enemy_types"].append({"id": "my-enemy-%d" % i, "name": sprites[i]["title"], "sprite": sprites[i]["sprite_id"], "base": bases[i - 1], "radius": 8, "width": 24, "height": 44})
			def["rules"].append(ArcadeFormat.points_rule("my-enemy-%d" % i, 200))
	def["segments"] = []
	def["waves"] = []
	for i in 3:
		def["segments"].append(BrawlerBlocks.default_segment("segment-%d" % (i + 1), "Segment %d" % (i + 1)))
		var wave := BrawlerBlocks.default_wave("wave-%d" % (i + 1), "Wave %d" % (i + 1), "segment-%d" % (i + 1))
		var group: Dictionary = wave["groups"][0]
		wave["groups"] = []
		for k in i + 1:
			var g := group.duplicate(true)
			g["type"] = "my-enemy-%d" % (k + 1)
			g["count"] = 2 if k == 0 else 1
			wave["groups"].append(g)
		def["waves"].append(wave)
	var doc := ArcadeFormat.new_document("Slider street", ScrollFrame.WALK)
	doc["definition"] = def
	doc["assets"] = {"sprites": assets}
	return doc
