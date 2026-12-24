extends RefCounted
## Storm Relay, the first pinball teaser. A storm has knocked out the power, and
## the ball charges the relay station again. The table and its rules were begun
## by Codex; see issue 33.
##
## The layout is a fan like on the great tables of the nineties (Attack from
## Mars, Medieval Madness): something big in the middle behind a bank of targets,
## a ramp on each side, all within reach of both flippers. The theme, art and
## music are our own.
##
##   Three breakers -> the reactor is open for 25 seconds -> shoot it: a jackpot, and one relay tower on
##   Three bolts    -> storm multiball (ramps and the top lanes light them): ramps and the reactor pay more
##   Three towers   -> the grid is restored: big bonus, and an extra ball the first time
##
## tools/build_teasers.gd writes the .gwgame from this. Only parts and rule
## blocks that the editor offers are used, so it opens in Pinball Studio.

const SONG := preload("res://teasers/storm_relay/storm_relay_song.gd")
const SPRITES := preload("res://teasers/storm_relay/storm_relay_sprites.gd")
const T := preload("res://studios/pinball/starter_table.gd")
const B := preload("res://studios/pinball/blocks/pinball_blocks.gd")

const GAME_ID := "storm-relay"
const LANES := "lanes"
const SHIELD := "shield"
const CHARGE := "charge"
const RELAYS := "relays"
const CONTACTS := "contacts"

## Sounds made for this table: id -> what differs from a new sound.
const SOUNDS := {
	"storm-thunder": {"title": "Thunder", "wave": "sine", "volume": 0.6, "noise": 0.85, "pitch": 62, "pitch_end": 24, "slide": 0.6, "swell": 0.3, "swell_speed": 11, "hold": 0.12, "fade": 1.2, "bright": 0.95, "bright_end": 0.15},
	"storm-zap": {"title": "Zap", "wave": "saw", "volume": 0.26, "noise": 0.35, "pitch": 88, "pitch_end": 58, "slide": 0.07, "wobble": 4.0, "wobble_speed": 30, "hold": 0.03, "fade": 0.11, "bright": 1.0, "bright_end": 0.6, "vary": 1.5},
	"storm-charge": {"title": "Charging up", "wave": "pulse25", "volume": 0.3, "pitch": 50, "pitch_end": 86, "slide": 0.4, "wobble": 0.6, "wobble_speed": 22, "hold": 0.3, "fade": 0.25},
	"storm-jackpot": {"title": "Jackpot", "wave": "square", "volume": 0.3, "pitch": 74, "pitch_end": 86, "slide": 0.3, "jump": 7, "jump_at": 0.14, "wobble": 0.4, "wobble_speed": 14, "hold": 0.3, "fade": 0.45},
	"storm-core-open": {"title": "Core open", "wave": "triangle", "volume": 0.45, "pitch": 45, "pitch_end": 69, "slide": 0.5, "wobble": 1.2, "wobble_speed": 12, "hold": 0.4, "fade": 0.4},
	"storm-wind": {"title": "Storm wind", "wave": "sine", "loop": true, "volume": 0.1, "noise": 1.0, "pitch": 70, "pitch_end": 70, "swell": 0.6, "swell_speed": 0.25, "bright": 0.4, "bright_end": 0.4, "attack": 1.5, "hold": 8.0, "fade": 1.5},
}


static func build() -> Dictionary:
	var doc := PinballFormat.new_document("Storm Relay")
	doc["manifest"].merge({"game_id": GAME_ID, "author": "GameCrafters"}, true)
	var def: Dictionary = doc["definition"]
	def["seed"] = 33
	def["ball_save"] = 8
	def["groups"] = [{"id": LANES, "name": "Cloud lanes"}, {"id": SHIELD, "name": "Circuit breakers"}, {"id": CHARGE, "name": "Relay charge"},
		{"id": RELAYS, "name": "Relay towers"}, {"id": CONTACTS, "name": "Contacts"}]
	var sprites := SPRITES.build()
	for tile in SPRITES.tiles(PinballCabinet.new(def["table"])):
		sprites[tile["id"]] = tile["sprite"]
		T._add(def, "picture", "Playfield", tile["at"], {"sprite": tile["id"]})
	T._add_lower_part(def)
	# A bit longer than usual, because most lost balls go down the middle.
	for part in def["parts"]:
		if part["type"] == "flipper":
			part["length"] = 47
	_table(def)
	_rules(def)
	def["sounds"]["moments"] = B.DEFAULT_SOUNDS.duplicate()
	def["sounds"]["moments"].merge({"bumper_hit": "storm-zap", "hole_entered": "storm-thunder", "ramp_made": "storm-charge", "group_complete": "builtin-coin"}, true)
	def["sounds"]["background"] = "storm-wind"
	var song := SONG.build()
	def["music"] = {"song": song["song_id"], "start_section": "standby"}
	doc["assets"] = {"songs": {song["song_id"]: song}, "sprites": sprites, "sounds": _sounds()}
	SoundPanel.sync_assets(doc, PinballFormat.sound_uses(def))
	return doc


static func _sounds() -> Dictionary:
	var out := {}
	for id in SOUNDS:
		var sound := SoundFormat.new_sound(SOUNDS[id]["title"])
		sound.merge({"sound_id": id, "author": "GameCrafters"}, true)
		sound.merge(SOUNDS[id], true)
		out[id] = sound
	return out


## The middle of the table is x = 147, and most things are mirrored around it.
static func _table(def: Dictionary) -> void:
	for i in 4:
		T._wall(def, "Divider %d" % (i + 1), [Vector2(87 + i * 40, 68), Vector2(87 + i * 40, 93)])
	# Stops a launched ball over the lanes. A softer launch picks the lane.
	T._wall(def, "Storm wall", [Vector2(60, 38), Vector2(87, 68)])
	for i in 3:
		T._add(def, "rollover", "Cloud lane %d" % (i + 1), Vector2(107 + i * 40, 81), {"group": LANES})
	T._add(def, "bumper", "North coil", Vector2(147, 136), {"color": "yellow", "sprite": "storm-coil-amber"})
	T._add(def, "bumper", "West coil", Vector2(83, 174), {"color": "blue", "sprite": "storm-coil-cyan"})
	T._add(def, "bumper", "East coil", Vector2(211, 174), {"color": "blue", "sprite": "storm-coil-cyan"})

	# The reactor: a house open at the front, with three breakers as its door.
	T._wall(def, "Reactor house", [Vector2(111, 252), Vector2(111, 208), Vector2(124, 190), Vector2(147, 182), Vector2(170, 190), Vector2(183, 208), Vector2(183, 252)])
	T._add(def, "hole", "Reactor", Vector2(147, 217), {"angle": 90, "power": 75, "hold": 1.4, "color": "blue", "sprite": "storm-core"})
	for i in 3:
		T._add(def, "target", "Breaker %d" % (i + 1), Vector2(124 + i * 23, 257), {"angle": 0, "length": 21, "drop": true, "color": "orange", "group": SHIELD})
	T._add(def, "text", "Window", Vector2(147, 284), {"text": "OPEN {time.Surge}", "hide_zero": true, "color": "green"})

	for s: int in [-1, 1]:
		var side := "West" if s < 0 else "East"
		T._wall(def, side + " guard", [Vector2(147 + s * 143, 233), Vector2(147 + s * 125, 270), Vector2(147 + s * 125, 338), Vector2(147 + s * 117, 357), Vector2(147 + s * 143, 374)])
		T._ramp(def, side + " arc", [Vector2(147 + s * 76, 296), Vector2(147 + s * 88, 250), Vector2(147 + s * 109, 216), Vector2(147 + s * 131, 227),
			Vector2(147 + s * 133, 288), Vector2(147 + s * 129, 346), Vector2(147 + s * 108, 384)], {"color": "purple", "width": 28})
		T._add(def, "light", side + " arrow", Vector2(147 + s * 68, 320), {"shape": "arrow", "angle": 270 + s * 20, "color": "purple", "start": "lit"})
		T._add(def, "target", side + " contact", Vector2(147 + s * 119, 318), {"length": 30, "color": "green", "group": CONTACTS})

	# What the player has done so far, in the middle where it is easy to see.
	for i in 3:
		T._add(def, "light", "Charge %d" % (i + 1), Vector2(123 + i * 24, 318), {"color": "blue", "group": CHARGE, "sprite": "storm-bolt", "sprite_lit": "storm-bolt-lit"})
	for i in 3:
		T._add(def, "light", "Relay tower %d" % (i + 1), Vector2(113 + i * 34, 352), {"color": "yellow", "group": RELAYS, "sprite": "storm-tower", "sprite_lit": "storm-tower-lit"})
	T._add(def, "text", "Logo", Vector2(147, 388), {"text": "STORM RELAY", "color": "white"})
	T._add(def, "text", "Goal", Vector2(147, 405), {"text": "3 BOLTS = MULTIBALL", "size": "small", "color": "blue"})
	T._add(def, "picture", "Thunderhead", Vector2(147, 440), {"sprite": "storm-mark"})


static func _rules(def: Dictionary) -> void:
	var calm := _var("storm", "==", 0)
	var storm := _var("storm", "==", 1)
	var open := T._do("timer_running", {"timer": "Surge"})
	var last_ball := T._do("balls_left", {"amount": 0})
	var charge := T._do("light_next", {"group": CHARGE})

	T._rule(def, B.EVENT_GAME_START, [T._message("Restore the grid")])
	T._rule(def, B.EVENT_BUMPER, [T._score(250)])
	T._rule(def, B.EVENT_SLING, [T._score(50)])
	T._rule(def, B.EVENT_TARGET, [T._score(1000)])
	T._rule(def, B.EVENT_ROLLOVER, [T._score(500)])

	# Launch into the middle lane.
	T._rule(def, B.EVENT_BALL_LAUNCHED, [T._do("start_timer", {"timer": "Skill", "seconds": 4.0})], calm)
	T._rule(def, B.EVENT_ROLLOVER, [T._score(10000), T._message("Skill shot"), T._do("stop_timer", {"timer": "Skill"})],
		_all([T._do("part_is", {"part": T._id(def, "Cloud lane 2")}), T._do("timer_running", {"timer": "Skill"})]))
	T._rule(def, B.EVENT_LEFT, [T._do("cycle_group", {"group": LANES, "direction": "back"})])
	T._rule(def, B.EVENT_RIGHT, [T._do("cycle_group", {"group": LANES, "direction": "next"})])
	T._rule(def, B.EVENT_GROUP, [T._score(5000), T._do("add_multiplier", {"value": 1.0}), T._message("Voltage x{multiplier}"), _reset(LANES)], T._group(LANES))
	T._rule(def, B.EVENT_GROUP, [T._score(5000), T._do("save_ball", {"seconds": 6}), T._message("Ball save on"), _reset(CONTACTS)], T._group(CONTACTS))

	# Ramps and the top lanes charge the relay. During the storm, ramps are jackpots and charge nothing.
	T._rule(def, B.EVENT_RAMP, [T._score(25000), T._message("Jackpot"), T._do("play_sound", {"sound": "storm-jackpot"})], storm)
	T._rule(def, B.EVENT_RAMP, [T._score(5000), T._message("Arc charged"), charge], calm)
	T._rule(def, B.EVENT_GROUP, [charge], _all([T._group(LANES), calm]))
	for event in [B.EVENT_RAMP, B.EVENT_GROUP]:
		T._rule(def, event, [_music("charge")], _all([calm, _not(open), _light(def, "Charge 2", "lit"), _light(def, "Charge 3", "off")]))
	T._rule(def, B.EVENT_GROUP, [T._score(20000), _store("storm", 1), T._message("Storm multiball"), T._do("play_sound", {"sound": "storm-thunder"}),
		T._do("add_ball", {"count": 2}), T._do("save_ball", {"seconds": 6}), T._do("start_timer", {"timer": "Storm start", "seconds": 10.0}),
		T._do("set_group", {"group": CHARGE, "state": "blinking"}), _lamp(def, "West arrow", "blinking"), _lamp(def, "East arrow", "blinking"), _music("storm")], T._group(CHARGE))
	# It ends when one ball is left, but not while the table still serves them.
	T._rule(def, B.EVENT_EVERY_SECOND, _end_storm(def) + [T._message("The storm passes"), _music("standby")],
		_all([storm, _not(T._do("timer_running", {"timer": "Storm start"})), _not(T._do("balls_in_play", {"amount": 2}))]))

	# All breakers down: the core is open for a while.
	T._rule(def, B.EVENT_GROUP, [T._score(10000), T._do("start_timer", {"timer": "Surge", "seconds": 25.0}), T._message("Shoot the core"), T._do("play_sound", {"sound": "storm-core-open"})], T._group(SHIELD))
	T._rule(def, B.EVENT_GROUP, [_music("core")], _all([T._group(SHIELD), calm]))
	T._rule(def, B.EVENT_HOLE, [T._score(100000), T._message("Super jackpot"), T._do("play_sound", {"sound": "storm-jackpot"})], _all([open, storm]))
	T._rule(def, B.EVENT_HOLE, [T._score(50000), T._message("Core jackpot"), T._do("play_sound", {"sound": "storm-jackpot"})], _all([open, calm]))
	T._rule(def, B.EVENT_HOLE, [T._do("light_next", {"group": RELAYS}), T._do("start_timer", {"timer": "Breakers", "seconds": 3.0})], open)
	T._rule(def, B.EVENT_HOLE, [_music("charge")], _all([open, calm, _light(def, "Charge 2", "lit")]))
	T._rule(def, B.EVENT_HOLE, [_music("standby")], _all([open, calm, _light(def, "Charge 2", "off")]))
	T._rule(def, B.EVENT_HOLE, [T._do("stop_timer", {"timer": "Surge"})])
	# The breakers close behind the ball, after the core has thrown it out.
	T._rule(def, B.EVENT_TIMER, [_reset(SHIELD)], T._do("timer_is", {"timer": "Breakers"}))
	T._rule(def, B.EVENT_TIMER, [_reset(SHIELD), T._message("Core sealed")], T._do("timer_is", {"timer": "Surge"}))
	T._rule(def, B.EVENT_TIMER, [_music("standby")], _all([T._do("timer_is", {"timer": "Surge"}), calm]))

	# Three cores: every tower is on.
	T._rule(def, B.EVENT_GROUP, [T._score(150000), T._message("Grid restored"), T._do("play_sound", {"sound": "builtin-level-won"}),
		T._do("set_group", {"group": RELAYS, "state": "blinking"}), T._do("start_timer", {"timer": "Grid", "seconds": 6.0})], T._group(RELAYS))
	T._rule(def, B.EVENT_GROUP, [_music("restored")], _all([T._group(RELAYS), calm]))
	T._rule(def, B.EVENT_GROUP, [T._do("extra_ball"), _store("extra", 1)], _all([T._group(RELAYS), _var("extra", "==", 0)]))
	T._rule(def, B.EVENT_TIMER, [_reset(RELAYS)], T._do("timer_is", {"timer": "Grid"}))

	# A lost ball. Bolts and towers stay for the next one.
	T._rule(def, B.EVENT_BALL_LOST, _end_storm(def), storm)
	T._rule(def, B.EVENT_BALL_LOST, [T._do("stop_timer", {"timer": "Surge"}), _reset(SHIELD)], open)
	T._rule(def, B.EVENT_BALL_LOST, [T._do("reset_multiplier")])
	T._rule(def, B.EVENT_BALL_LOST, [_music("standby")], _not(last_ball))
	T._rule(def, B.EVENT_BALL_LOST, [_music("blackout", "now"), T._message("Blackout")], last_ball)


static func _end_storm(def: Dictionary) -> Array:
	return [_store("storm", 0), T._do("set_group", {"group": CHARGE, "state": "off"}), _lamp(def, "West arrow", "lit"), _lamp(def, "East arrow", "lit")]


static func _all(children: Array) -> Dictionary:
	return {"block": "all", "children": children}


static func _not(child: Dictionary) -> Dictionary:
	return {"block": "not", "children": [child]}


static func _var(name: String, op: String, value: float) -> Dictionary:
	return T._do("var_compare", {"var": name, "op": op, "value": value})


static func _store(name: String, value: float) -> Dictionary:
	return T._do("set_var", {"var": name, "value": value})


static func _lamp(def: Dictionary, name: String, state: String) -> Dictionary:
	return T._do("set_light", {"part": T._id(def, name), "state": state})


static func _light(def: Dictionary, name: String, state: String) -> Dictionary:
	return T._do("light_is", {"part": T._id(def, name), "state": state})


static func _reset(group: String) -> Dictionary:
	return T._do("reset_group", {"group": group})


static func _music(section: String, switch := "bar") -> Dictionary:
	return T._do("play_music_section", {"section": section, "switch": switch})
