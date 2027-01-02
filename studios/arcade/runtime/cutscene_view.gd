class_name CutsceneView
extends Node2D
## Plays one of a game's cutscenes (see [GameCutscenes]) on the whole screen, while
## the game stands still behind it. The runtime runs it with [method step], like a
## conversation, and so does CutSceneStudio's preview. The studio also uses it to
## show a single moment: without [method play], it draws the scene at [member tick].

## Something in a fight is heard: one of the game's sound moments (BrawlerBlocks).
signal moment(id: String)

const SCREEN := Vector2(BrawlerFormat.SCREEN)
## How long the screen takes to come out of the dark, and to go back into it.
const FADE := 16
## Holding the jump button this long skips the rest.
const SKIP_TICKS := 36
## The way to skip shows this long at the start.
const HELP_TICKS := 150
## Pixels someone walks in each picture of a step.
const STRIDE := 7.0

## The scene is over, and the screen is dark.
var done := false
## Where the scene is. Speech bubbles stop it.
var tick := 0.0
## The speech bubble that shows, or null.
var talk: StoryView
## True from [method play] until the end.
var playing := false

var _scene: Dictionary
## All cutscenes of the game, to find the one that follows.
var _definition := {}
var _art: GameArt
## What boxes ask and do: name -> Callable(params, context), as for a [BlockInterpreter].
var _queries := {}
var _effects := {}
var _variables := {}
## Rules of the keyframe that have not run yet, and actions of the box that has.
var _boxes := []
var _todo := []
## Which picture of a movement shows, for sprites that repeat their frames.
var _clock := 0
var _fade_in := 0
var _fade_out := -1
var _held := 0
var _skipped := false


## [param scene] is only read, so the studio can change it while it shows.
## [param definition]: the game, if what follows this scene plays as well.
func setup(scene: Dictionary, art: GameArt, definition := {}) -> void:
	_scene = scene
	_definition = definition
	_art = art
	queue_redraw()


## Starts at a time of the scene: at a keyframe, its boxes run first.
## [param queries] and [param effects] are the game's own blocks, by name. "say" is
## done here. [param variables]: the game's variables, which boxes can change.
func play(from: float, queries: Dictionary, effects: Dictionary, variables: Dictionary) -> void:
	playing = true
	tick = from
	_queries = queries
	_effects = effects
	_variables = variables
	_fade_in = FADE if from == 0.0 else 0
	var i := GameCutscenes.key_at(_scene, from)
	if _scene["keys"][i]["at"] == from:
		_boxes = _scene["keys"][i]["boxes"].duplicate()
	queue_redraw()


## The cutscene that shows now. It changes when another one follows.
func scene() -> Dictionary:
	return _scene


## Goes on with the cutscene that follows. False if there is none.
func _go_on() -> bool:
	var next := GameCutscenes.after(_definition, _scene)
	if next.is_empty():
		return false
	_fade_in = FADE if _scene["next"]["how"] == "fade" else 0
	_fade_out = -1
	_scene = next
	tick = 0.0
	_reach_key()
	return true


## One tick. [param controls] as for the game: "fire" or "click" go on with the
## text, and "jump" held down skips the scene.
func step(controls: Dictionary) -> void:
	if done or not playing:
		return
	_clock += 1
	queue_redraw()
	if _fade_out >= 0:
		_fade_out += 1
		done = _fade_out >= FADE and (_skipped or not _go_on())
		return
	_held = _held + 1 if controls.get("jump", false) else 0
	if _held >= SKIP_TICKS:
		skip()
		return
	if _fade_in > 0:
		_fade_in -= 1
		return
	if not _run_boxes(controls):
		return
	if tick >= GameCutscenes.length(_scene):
		if not (_scene.has("next") and _scene["next"]["how"] == "cut" and _go_on()):
			_fade_out = 0
		return
	tick += 1.0
	_hear_fight()
	_reach_key()


## Goes to the end at once. What boxes change in the game still happens, but
## nobody speaks and nothing is heard.
func skip() -> void:
	_drop_talk()
	_skipped = true
	while true:
		_run_boxes({}, true)
		var next: int = _scene["keys"].find_custom(func(k): return k["at"] > tick)
		if next < 0:
			if _go_on():
				continue
			break
		tick = float(_scene["keys"][next]["at"])
		_reach_key()
	_fade_out = 0


func _hear_fight() -> void:
	var i := GameCutscenes.key_at(_scene, tick)
	if not CutsceneFight.is_on(_scene, i):
		return
	var since := tick - float(_scene["keys"][i]["at"])
	for hit in CutsceneFight.plan(_scene, i)["hits"]:
		if hit["at"] > since - 1.0 and hit["at"] <= since:
			moment.emit("heavy_hit" if hit["heavy"] else "hit")
		var down: float = hit["at"] + CutsceneFight.FALL
		if hit["heavy"] and _scene["keys"][i]["fight"]["losers"] == "lie" and down > since - 1.0 and down <= since:
			moment.emit("enemy_down")


func _reach_key() -> void:
	var key: Dictionary = _scene["keys"][GameCutscenes.key_at(_scene, tick)]
	if key["at"] == tick:
		_boxes = key["boxes"].duplicate()


## True when everything in the keyframe is done, and time can go on.
func _run_boxes(controls: Dictionary, quiet := false) -> bool:
	while true:
		if talk:
			talk.step(controls)
			if not talk.done:
				return false
			_drop_talk()
		elif not _todo.is_empty():
			var action: Array = _todo.pop_front()
			if action[0] == "say":
				if not quiet:
					_say(action[1])
			elif _effects.has(action[0]) and not (quiet and action[0] == "play_sound"):
				_effects[action[0]].call(action[1], {})
		elif not _boxes.is_empty():
			_run_box(_boxes.pop_front())
		else:
			return true
	return true


## Asks the conditions of one box now, after what the boxes above it did.
func _run_box(box: Dictionary) -> void:
	var lib := GameCutscenes.library()
	var compiled := BlockCompiler.new(lib).compile([box])
	if not compiled.ok():
		return  # only in the studio, which shows what is wrong
	var actions := {}
	for id in lib.actions:
		actions[id] = func(params, _context): _todo.append([id, params])
	var interpreter := BlockInterpreter.new(compiled.program, _queries, actions)
	interpreter.variables = _variables
	interpreter.dispatch(GameCutscenes.EVENT)


func _say(params: Dictionary) -> void:
	var id: String = params["who"]
	var at: int = _scene["cast"].find_custom(func(a): return a["id"] == id)
	var actor: Dictionary = _scene["cast"][at] if at >= 0 else {"who": "", "name": ""}
	talk = StoryView.new()
	talk.setup({"lines": [{"who": actor["who"], "name": actor["name"], "text": params["text"]}]}, _art, SCREEN, func(_who): return speaker_rect(id))
	add_child(talk)


func _drop_talk() -> void:
	if talk:
		talk.queue_free()
	talk = null


## True while time stands still for what happens in a keyframe.
func _is_waiting() -> bool:
	if not playing:
		# A keyframe on its own shows the poses in it, not the first step after it.
		return _scene["keys"][GameCutscenes.key_at(_scene, tick)]["at"] == tick
	return talk != null or not _todo.is_empty() or not _boxes.is_empty()


# --- Drawing --------------------------------------------------------------------------

## Where someone is on the screen, without an area if they are beside it.
func speaker_rect(actor: String) -> Rect2:
	var r := body(actor)
	return r if r.get_center().x > 0.0 and r.get_center().x < SCREEN.x else Rect2()


## The place someone takes up now, also beside the screen.
func body(actor: String) -> Rect2:
	var at: int = _scene["cast"].find_custom(func(a): return a["id"] == actor)
	if at < 0:
		return Rect2()
	var size := _art.actor_size(_scene["cast"][at]["who"])
	var pos: Vector2 = GameCutscenes.state(_scene, actor, tick, _is_waiting())["pos"]
	return Rect2(pos - Vector2(size.x / 2.0, size.y), size)


func _draw() -> void:
	var screen := Rect2(Vector2.ZERO, SCREEN)
	var stage := [{"look": _scene["look"], "picture": _scene["picture"], "length": SCREEN.x}]
	StageArt.draw(self, stage, 0.0, screen, 1.0, _art, StageArt.SKY)
	var waiting := _is_waiting()
	var shown := func(layer: String) -> Array:
		return _scene["cast"].filter(func(a): return GameCutscenes.layer_of(a) == layer).map(func(a): return [a["who"], GameCutscenes.state(_scene, a["id"], tick, waiting), body(a["id"])])
	for one in shown.call("sky"):
		_draw_actor(one[0], one[1], one[2], false)
	StageArt.draw(self, stage, 0.0, screen, 1.0, _art, StageArt.STREET)
	var all: Array = shown.call("street")
	all.sort_custom(func(a, b): return a[1]["pos"].y < b[1]["pos"].y)
	var bodies: Array[Rect2] = []
	for one in all:
		_draw_actor(one[0], one[1], one[2])
		bodies.append(one[2])
	if not waiting:
		_draw_hits()
	StageArt.draw_front(self, stage, 0.0, screen, 1.0, _art, bodies)
	if playing:
		var dark := float(_fade_out) / (FADE - 4) if _fade_out >= 0 else float(_fade_in) / FADE
		dark = ceilf(clampf(dark, 0.0, 1.0) * 5.0) / 5.0
		if dark > 0.0:
			draw_rect(screen, Color(0, 0, 0, dark))
		if _fade_out < 0 and (_held > 0 or _clock < HELP_TICKS):
			_draw_skip()


func _draw_hits() -> void:
	var i := GameCutscenes.key_at(_scene, tick)
	if CutsceneFight.is_on(_scene, i):
		for hit in CutsceneFight.plan(_scene, i)["hits"]:
			var gone: float = tick - float(_scene["keys"][i]["at"]) - hit["at"]
			if gone >= 0.0 and gone < CutsceneFight.FLASH:
				BrawlerView.draw_hit(self, hit["pos"].floor(), 1.0 - gone / CutsceneFight.FLASH, hit["heavy"])


func _draw_actor(who: String, now: Dictionary, area: Rect2, shadow := true) -> void:
	var feet: Vector2 = now["pos"].floor()
	if _art.item_types.has(who):
		_art.draw_item(self, who, area.get_center().floor(), 1.0, 0.0, Color.WHITE, _clock)
		return
	if shadow and _art.is_person(who):
		var half := minf(13.0, area.size.x * 0.45)
		draw_rect(Rect2(feet + Vector2(-half, -1), Vector2(half * 2, 3)), Color(0, 0, 0, 0.3))
		draw_rect(Rect2(feet + Vector2(-half + 2, -2), Vector2(half * 2 - 4, 5)), Color(0, 0, 0, 0.2))
	if now.has("frame"):  # in a fight
		_art.draw_fighter(self, "" if who == "player" else who, now["pose"], now["frame"], feet - Vector2(0, now["z"]), now["face"],
			Color(2.4, 2.4, 2.4) if now["flash"] else Color.WHITE, 1.0, "", _clock, "forward" if now["moving"] else SpriteFormat.IDLE, now["part"])
		return
	var pose: String = "stroll" if now["walking"] else now["pose"]
	var frame := 0
	var part := -1.0
	match pose:
		"stroll": frame = int(now["gone"] / STRIDE) % 6
		"stand", "idle": frame = _clock / 26 % 2
		"win": frame = _clock / 12 % 2
		"hurt": frame = 1
	if pose in ["hurt", "rise", "lie"]:
		part = 0.0 if pose == "rise" else 1.0
	_art.draw_fighter(self, "" if who == "player" else who, pose, frame, feet, now["face"], Color.WHITE, 1.0, "", _clock,
		"forward" if now["moving"] else SpriteFormat.IDLE, part)


func _draw_skip() -> void:
	var text := "HOLD X TO SKIP"
	var wide := StoryView._wide(text)
	var at := Vector2(SCREEN.x - wide - 6, 14)
	draw_string_outline(StoryView.FONT, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, StoryView.SIZE, 4, StoryView.INK)
	draw_string(StoryView.FONT, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, StoryView.SIZE, Color(1, 1, 1, 0.8))
	if _held > 0:
		draw_rect(Rect2(at.x, 17, wide * _held / SKIP_TICKS, 2), Color("5fd3f3"))
