class_name StarterTable
extends RefCounted
## The tables a new design can start from. "Starlight" is the pinball studio's
## benchmark: a classic table that uses only parts and blocks the editor offers.

const CLASSIC_TITLE := "Starlight"

## Kind -> how the "New" dialog describes it.
const KINDS := {
	"classic": ["Classic table", "A finished table called Starlight, with bumpers, targets, a ramp, a hole and multiball. Change whatever you like."],
	"decks": ["Two-layer table", "A smaller finished table called Sky Deck. A ramp leads to an upper floor with flippers of its own, a timer and a blinking jackpot, and a layer hole back down."],
	"space": ["Space table", "A finished table called Deep Space. Two wormholes lead to each other, a spinner feeds a growing jackpot, a gravity well catches the ball, and the bumpers change color as they get better."],
	"empty": ["Empty table", "Flippers, slingshots and the walls around them. Everything above is up to you."],
}


static func new_document(kind: String) -> Dictionary:
	var doc := PinballFormat.new_document({"classic": CLASSIC_TITLE, "decks": "Sky Deck", "space": "Deep Space"}.get(kind, "Untitled table"))
	var def: Dictionary = doc["definition"]
	_add_lower_part(def)
	if kind != "space":
		_rule(def, PinballBlocks.EVENT_BUMPER, [_score(100)])
	_rule(def, PinballBlocks.EVENT_SLING, [_score(25)])
	if kind == "classic":
		_add_upper_part(def)
	elif kind == "decks":
		_add_decks(def)
	elif kind == "space":
		_add_space(def)
	else:
		_rule(def, PinballBlocks.EVENT_TARGET, [_score(500)])
		_rule(def, PinballBlocks.EVENT_ROLLOVER, [_score(500)])
		_rule(def, PinballBlocks.EVENT_HOLE, [_score(2500)])
		_rule(def, PinballBlocks.EVENT_RAMP, [_score(3000)])
	def["sounds"]["moments"] = PinballBlocks.DEFAULT_SOUNDS.duplicate()
	var song := BuiltinSongs.neon_run()
	def["music"] = {"song": song["song_id"], "start_section": "intro"}
	doc["assets"] = {"songs": {song["song_id"]: song}}
	SoundPanel.sync_assets(doc, PinballFormat.sound_uses(def))
	return doc


## Flippers, slingshots, and the lanes beside them.
static func _add_lower_part(def: Dictionary) -> void:
	_wall(def, "Left lane", [Vector2(28, 385), Vector2(28, 446), Vector2(87, 485)])
	_wall(def, "Right lane", [Vector2(266, 385), Vector2(266, 446), Vector2(207, 485)])
	_add(def, "flipper", "Left flipper", Vector2(93, 492))
	_add(def, "flipper", "Right flipper", Vector2(201, 492), {"side": "right"})
	_add(def, "sling", "Left slingshot", Vector2(66, 401))
	_add(def, "sling", "Right slingshot", Vector2(228, 401), {"side": "right"})


static func _add_upper_part(def: Dictionary) -> void:
	def["groups"] = [{"id": "group-1", "name": "Top lanes"}, {"id": "group-2", "name": "Drop targets"},
		{"id": "group-3", "name": "Right targets"}, {"id": "group-4", "name": "Stars"}]
	_ramp(def, "Left ramp", [Vector2(112, 292), Vector2(92, 235), Vector2(58, 198), Vector2(28, 212), Vector2(21, 260), Vector2(22, 335), Vector2(39, 384)])
	_wall(def, "Left side", [Vector2(4, 212), Vector2(32, 250), Vector2(32, 348), Vector2(4, 366)])
	for i in 4:
		_wall(def, "Lane guide %d" % (i + 1), [Vector2(87 + i * 40, 76), Vector2(87 + i * 40, 102)])
	for i in 3:
		_add(def, "rollover", "Top lane %d" % (i + 1), Vector2(107 + i * 40, 89), {"group": "group-1"})
	_add(def, "bumper", "Red bumper", Vector2(97, 160))
	_add(def, "bumper", "Blue bumper", Vector2(197, 160), {"color": "blue"})
	_add(def, "bumper", "Yellow bumper", Vector2(147, 212), {"color": "yellow"})
	for i in 3:
		_add(def, "target", "Drop target %d" % (i + 1), Vector2(38, 272 + i * 25), {"drop": true, "length": 22, "group": "group-2"})
	for i in 3:
		_add(def, "target", "Right target %d" % (i + 1), Vector2(284, 262 + i * 25), {"length": 18, "color": "blue", "group": "group-3"})
	_add(def, "hole", "Star hole", Vector2(262, 196), {"angle": 145, "power": 70})
	_add(def, "post", "Hole post", Vector2(270, 226))
	for i in 3:
		_add(def, "light", "Star %d" % (i + 1), Vector2(117 + i * 30, 330 - 10 * (i % 2)), {"shape": "star", "group": "group-4"})
	_add(def, "light", "Hole arrow", Vector2(222, 262), {"shape": "arrow", "angle": 301, "color": "purple"})
	_add(def, "light", "Drop arrow", Vector2(72, 310), {"shape": "arrow", "angle": 180, "color": "orange"})

	_rule(def, PinballBlocks.EVENT_TARGET, [_score(500)])
	_rule(def, PinballBlocks.EVENT_ROLLOVER, [_score(500)])
	_rule(def, PinballBlocks.EVENT_RAMP, [_score(3000), _message("Ramp")])
	_rule(def, PinballBlocks.EVENT_HOLE, [_score(2500), _do("light_next", {"group": "group-4"})])
	_rule(def, PinballBlocks.EVENT_GROUP, [_score(5000), _do("add_multiplier", {"value": 1.0}), _message("Bonus up"),
		_do("reset_group", {"group": "group-1"})], _group("group-1"))
	_rule(def, PinballBlocks.EVENT_GROUP, [_score(10000), _do("save_ball", {"seconds": 15}), _message("Ball save on"),
		_do("reset_group", {"group": "group-2"})], _group("group-2"))
	_rule(def, PinballBlocks.EVENT_GROUP, [_score(7500), _do("light_next", {"group": "group-4"}), _message("Star lit"),
		_do("reset_group", {"group": "group-3"})], _group("group-3"))
	_rule(def, PinballBlocks.EVENT_GROUP, [_score(25000), _do("add_ball", {"count": 2}), _do("save_ball", {"seconds": 12}), _message("Multiball"),
		_do("reset_group", {"group": "group-4"}), _do("play_music_section", {"section": "boss", "switch": "bar"})], _group("group-4"))
	_rule(def, PinballBlocks.EVENT_LEFT, [_do("cycle_group", {"group": "group-1", "direction": "back"})])
	_rule(def, PinballBlocks.EVENT_RIGHT, [_do("cycle_group", {"group": "group-1", "direction": "next"})])
	_rule(def, PinballBlocks.EVENT_BALL_LOST, [_do("reset_multiplier"), _do("play_music_section", {"section": "intro", "switch": "bar"})])
	_rule(def, PinballBlocks.EVENT_EVERY_SECOND, [_do("extra_ball"), _message("Extra ball"), _do("set_var", {"var": "extra", "value": 1.0})],
		{"block": "all", "children": [{"block": "score_at_least", "params": {"amount": 150000}},
			{"block": "var_compare", "params": {"var": "extra", "op": "==", "value": 0.0}}]})
	_rule(def, PinballBlocks.EVENT_GAME_START, [_do("set_light", {"part": _id(def, "Hole arrow"), "state": "lit"}), _do("set_light", {"part": _id(def, "Drop arrow"), "state": "lit"})])


## Shows what layers, timers, blinking lights and variables of parts are for.
static func _add_decks(def: Dictionary) -> void:
	def["table"]["theme"] = "candy"
	def["groups"] = [{"id": "group-1", "name": "Deck lanes"}, {"id": "group-2", "name": "Cellar targets"}]
	# The table, partly under the upper floor.
	_add(def, "bumper", "Cellar bumper 1", Vector2(76, 170))
	_add(def, "bumper", "Cellar bumper 2", Vector2(150, 200), {"color": "orange"})
	_add(def, "bumper", "Low bumper", Vector2(252, 232), {"color": "pink"})
	for i in 3:
		_add(def, "target", "Cellar target %d" % (i + 1), Vector2(14, 282 + i * 26), {"length": 20, "group": "group-2"})
	_add(def, "hole", "Turning hole", Vector2(268, 318), {"angle": 180, "power": 80, "color": "green"})
	_ramp(def, "Deck ramp", [Vector2(184, 304), Vector2(206, 240), Vector2(226, 180), Vector2(218, 116), Vector2(168, 96)], {"to": "upper", "climb": 30})
	_add(def, "light", "Ramp arrow", Vector2(172, 336), {"shape": "arrow", "angle": 290, "start": "blinking"})
	# The upper floor.
	def["parts"].append(PinballParts.make_line("floor", "part-%d" % (def["parts"].size() + 1), "Sky deck",
		[Vector2(14, 126), Vector2(60, 66), Vector2(196, 66), Vector2(196, 232), Vector2(144, 266), Vector2(144, 292), Vector2(66, 292), Vector2(66, 266), Vector2(14, 232)]))
	var up := func(type: String, name: String, at: Vector2, settings: Dictionary = {}):
		_add(def, type, name, at, settings.merged({"layer": "upper"}))
	up.call("flipper", "Deck flipper left", Vector2(73, 270), {"length": 26})
	up.call("flipper", "Deck flipper right", Vector2(137, 270), {"side": "right", "length": 26})
	for i in 3:
		up.call("rollover", "Deck lane %d" % (i + 1), Vector2(65 + i * 40, 128), {"group": "group-1"})
	for i in 2:
		up.call("post", "Deck post %d" % (i + 1), Vector2(85 + i * 40, 128))
	up.call("bumper", "Deck bumper", Vector2(105, 176), {"radius": 13, "color": "blue"})
	_add(def, "layer_hole", "Jackpot hole", Vector2(174, 166))
	up.call("light", "Jackpot light", Vector2(174, 192), {"shape": "star"})

	up.call("text", "Jackpot time", Vector2(105, 222), {"text": "{time.Jackpot}", "hide_zero": true})

	_rule(def, PinballBlocks.EVENT_TARGET, [_score(500)])
	_rule(def, PinballBlocks.EVENT_ROLLOVER, [_score(500)])
	_rule(def, PinballBlocks.EVENT_RAMP, [_score(3000), _message("Jackpot open: {time.Jackpot}"), _do("start_timer", {"timer": "Jackpot", "seconds": 20.0}),
		_do("set_light", {"part": _id(def, "Jackpot light"), "state": "blinking"})])
	_rule(def, PinballBlocks.EVENT_LAYER_HOLE, [_score(25000), _message("Jackpot"), _do("stop_timer", {"timer": "Jackpot"}),
		_do("set_light", {"part": _id(def, "Jackpot light"), "state": "lit"})],
		{"block": "light_is", "params": {"part": _id(def, "Jackpot light"), "state": "blinking"}})
	_rule(def, PinballBlocks.EVENT_TIMER, [_do("set_light", {"part": _id(def, "Jackpot light"), "state": "off"}), _message("Too late")],
		{"block": "timer_is", "params": {"timer": "Jackpot"}})
	_rule(def, PinballBlocks.EVENT_LEFT, [_do("cycle_group", {"group": "group-1", "direction": "back"})])
	_rule(def, PinballBlocks.EVENT_RIGHT, [_do("cycle_group", {"group": "group-1", "direction": "next"})])
	_rule(def, PinballBlocks.EVENT_GROUP, [_score(5000), _do("add_multiplier", {"value": 1.0}), _message("Bonus up"),
		_do("reset_group", {"group": "group-1"})], _group("group-1"))
	_rule(def, PinballBlocks.EVENT_GROUP, [_score(10000), _do("add_ball", {"count": 1}), _message("Multiball"),
		_do("reset_group", {"group": "group-2"})], _group("group-2"))
	_rule(def, PinballBlocks.EVENT_HOLE, [_score(1500), _do("add_var", {"var": "direction.Turning hole", "value": 20.0})])
	_rule(def, PinballBlocks.EVENT_BALL_LOST, [_do("reset_multiplier"), _do("set_var", {"var": "direction.Turning hole", "value": 180.0})])


## Shows what teleporting holes, spinners, magnets, changing colors and a score
## from a variable are for.
static func _add_space(def: Dictionary) -> void:
	def["table"]["theme"] = "midnight"
	def["table"]["shell"]["color"] = "purple"
	def["groups"] = [{"id": "group-1", "name": "Re-entry lanes"}, {"id": "group-2", "name": "Gravity targets"}]
	_ramp(def, "Launch ramp", [Vector2(112, 292), Vector2(92, 235), Vector2(58, 198), Vector2(28, 212), Vector2(21, 260), Vector2(22, 335), Vector2(39, 384)], {"color": "purple"})
	_wall(def, "Left side", [Vector2(4, 212), Vector2(32, 250), Vector2(32, 348), Vector2(4, 366)])
	_add(def, "spinner", "Fuel spinner", Vector2(118, 312), {"angle": 340, "length": 36})
	for i in 4:
		_wall(def, "Lane guide %d" % (i + 1), [Vector2(87 + i * 40, 76), Vector2(87 + i * 40, 102)])
	for i in 3:
		_add(def, "rollover", "Lane %d" % (i + 1), Vector2(107 + i * 40, 89), {"group": "group-1"})
	for i in 3:
		_add(def, "bumper", "Bumper %d" % (i + 1), [Vector2(97, 160), Vector2(197, 160), Vector2(147, 212)][i], {"color": "blue"})
	for i in 3:
		_add(def, "target", "Gravity target %d" % (i + 1), Vector2(38, 272 + i * 25), {"drop": true, "length": 22, "group": "group-2"})
	_add(def, "hole", "Red wormhole", Vector2(262, 196), {"angle": 145, "power": 70, "color": "red"})
	_add(def, "hole", "Green wormhole", Vector2(272, 316), {"angle": 200, "power": 80, "color": "green"})
	def["parts"][-1]["exit"] = _id(def, "Red wormhole")
	def["parts"][-2]["exit"] = _id(def, "Green wormhole")
	_add(def, "post", "Wormhole post", Vector2(270, 226))
	_add(def, "magnet", "Gravity well", Vector2(176, 318), {"on": false, "power": 60, "color": "orange"})
	_add(def, "text", "Jackpot value", Vector2(147, 262), {"text": "{jackpot}", "size": "small"})
	_add(def, "light", "Gravity arrow", Vector2(72, 310), {"shape": "arrow", "angle": 180, "color": "orange", "start": "blinking"})

	var bumpers := range(3).map(func(i): return _id(def, "Bumper %d" % (i + 1)))
	var levels := ["blue", "green", "yellow", "red"]
	var paint := func(color: String): return bumpers.map(func(id): return _do("set_color", {"part": id, "color": color}))
	var is_color := func(color: String): return {"block": "color_is", "params": {"part": bumpers[0], "color": color}}
	for i in 4:
		_rule(def, PinballBlocks.EVENT_BUMPER, [_score([100, 200, 400, 800][i])], is_color.call(levels[i]))
	# From the top level down, so one completed set of lanes is one step.
	for i in [2, 1, 0]:
		_rule(def, PinballBlocks.EVENT_GROUP, paint.call(levels[i + 1]) + [_message("Bumpers level %d" % (i + 2))],
			{"block": "all", "children": [_group("group-1"), is_color.call(levels[i])]})
	_rule(def, PinballBlocks.EVENT_GROUP, [_score(5000), _do("reset_group", {"group": "group-1"})], _group("group-1"))
	_rule(def, PinballBlocks.EVENT_GROUP, [_do("set_magnet", {"magnet": _id(def, "Gravity well"), "state": "on"}), _message("Gravity well open"),
		_do("set_light", {"part": _id(def, "Gravity arrow"), "state": "off"})], _group("group-2"))
	_rule(def, PinballBlocks.EVENT_MAGNET, [_score(15000), _do("add_ball", {"count": 1}), _do("save_ball", {"seconds": 10}), _message("Multiball")])
	# The well closes a little later, so it can hold the ball first.
	_rule(def, PinballBlocks.EVENT_MAGNET, [_do("start_timer", {"timer": "Well", "seconds": 2.5})])
	_rule(def, PinballBlocks.EVENT_TIMER, [_do("set_magnet", {"magnet": _id(def, "Gravity well"), "state": "off"}), _do("reset_group", {"group": "group-2"}),
		_do("set_light", {"part": _id(def, "Gravity arrow"), "state": "blinking"})], {"block": "timer_is", "params": {"timer": "Well"}})
	_rule(def, PinballBlocks.EVENT_TARGET, [_score(500)])
	_rule(def, PinballBlocks.EVENT_ROLLOVER, [_score(500)])
	_rule(def, PinballBlocks.EVENT_HOLE, [_score(2500), _message("Wormhole")])
	_rule(def, PinballBlocks.EVENT_SPINNER, [_score(50), _do("add_var", {"var": "jackpot", "value": 250.0})])
	_rule(def, PinballBlocks.EVENT_RAMP, [_do("add_score_var", {"var": "jackpot", "times": 1.0}), _message("Jackpot {added}"), _do("set_var", {"var": "jackpot", "value": 5000.0})])
	_rule(def, PinballBlocks.EVENT_LEFT, [_do("cycle_group", {"group": "group-1", "direction": "back"})])
	_rule(def, PinballBlocks.EVENT_RIGHT, [_do("cycle_group", {"group": "group-1", "direction": "next"})])
	_rule(def, PinballBlocks.EVENT_BALL_LOST, paint.call("blue"))
	_rule(def, PinballBlocks.EVENT_GAME_START, [_do("set_var", {"var": "jackpot", "value": 5000.0})])


static func _add(def: Dictionary, type: String, name: String, at: Vector2, settings: Dictionary = {}) -> void:
	var part := PinballParts.make(type, "part-%d" % (def["parts"].size() + 1), name, at)
	part.merge(settings, true)
	def["parts"].append(part)


static func _wall(def: Dictionary, name: String, points: Array) -> void:
	def["parts"].append(PinballParts.make_wall("part-%d" % (def["parts"].size() + 1), name, points))


static func _ramp(def: Dictionary, name: String, points: Array, settings: Dictionary = {}) -> void:
	def["parts"].append(PinballParts.make_line("ramp", "part-%d" % (def["parts"].size() + 1), name, points).merged(settings, true))


static func _id(def: Dictionary, name: String) -> String:
	return def["parts"][def["parts"].find_custom(func(p): return p["name"] == name)]["id"]


static func _rule(def: Dictionary, event: String, actions: Array, condition: Dictionary = {}) -> void:
	var rule := {"event": event, "actions": actions}
	if not condition.is_empty():
		rule["condition"] = condition
	def["rules"].append(rule)


static func _do(block: String, params: Dictionary = {}) -> Dictionary:
	return {"block": block, "params": params} if not params.is_empty() else {"block": block}


static func _score(amount: int) -> Dictionary:
	return _do("add_score", {"amount": amount})


static func _message(text: String) -> Dictionary:
	return _do("show_message", {"text": text})


static func _group(id: String) -> Dictionary:
	return {"block": "group_is", "params": {"group": id}}
