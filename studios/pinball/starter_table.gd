class_name StarterTable
extends RefCounted
## The tables a new design can start from. "Starlight" is the pinball studio's
## benchmark: a classic table that uses only parts and blocks the editor offers.

const CLASSIC_TITLE := "Starlight"

## Kind -> how the "New" dialog describes it.
const KINDS := {
	"classic": ["Classic table", "A finished table called Starlight, with bumpers, targets, a ramp, a hole and multiball. Change whatever you like."],
	"empty": ["Empty table", "Flippers, slingshots and the walls around them. Everything above is up to you."],
}


static func new_document(kind: String) -> Dictionary:
	var doc := PinballFormat.new_document(CLASSIC_TITLE if kind == "classic" else "Untitled table")
	var def: Dictionary = doc["definition"]
	_add_lower_part(def)
	_rule(def, PinballBlocks.EVENT_BUMPER, [_score(100)])
	_rule(def, PinballBlocks.EVENT_SLING, [_score(25)])
	if kind == "classic":
		_add_upper_part(def)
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
	_rule(def, PinballBlocks.EVENT_BALL_LOST, [_do("reset_multiplier"), _do("play_music_section", {"section": "intro", "switch": "bar"})])
	_rule(def, PinballBlocks.EVENT_EVERY_SECOND, [_do("extra_ball"), _message("Extra ball"), _do("set_var", {"var": "extra", "value": 1.0})],
		{"block": "all", "children": [{"block": "score_at_least", "params": {"amount": 150000}},
			{"block": "var_compare", "params": {"var": "extra", "op": "==", "value": 0.0}}]})
	_rule(def, PinballBlocks.EVENT_GAME_START, [_do("light", {"part": _id(def, "Hole arrow")}), _do("light", {"part": _id(def, "Drop arrow")})])


static func _add(def: Dictionary, type: String, name: String, at: Vector2, settings: Dictionary = {}) -> void:
	var part := PinballParts.make(type, "part-%d" % (def["parts"].size() + 1), name, at)
	part.merge(settings, true)
	def["parts"].append(part)


static func _wall(def: Dictionary, name: String, points: Array) -> void:
	def["parts"].append(PinballParts.make_wall("part-%d" % (def["parts"].size() + 1), name, points))


static func _ramp(def: Dictionary, name: String, points: Array) -> void:
	def["parts"].append(PinballParts.make_line("ramp", "part-%d" % (def["parts"].size() + 1), name, points))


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
