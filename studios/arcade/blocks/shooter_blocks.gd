class_name ShooterBlocks
extends RefCounted
## The space-shooter block set: enemy catalog plus the events, conditions and
## actions players can use in scoring and game rules.

const ENEMY_TYPES := {
	"grunt": {"label": "Grunt", "hp": 1, "speed": 45.0, "move": "straight", "fire_every": 0, "radius": 6.0},
	"zigzag": {"label": "Zigzag", "hp": 2, "speed": 35.0, "move": "zigzag", "fire_every": 110, "radius": 6.0},
	"diver": {"label": "Diver", "hp": 1, "speed": 70.0, "move": "dive", "fire_every": 0, "radius": 5.0},
	"tank": {"label": "Tank", "hp": 5, "speed": 22.0, "move": "straight", "fire_every": 70, "radius": 9.0},
	# A boss stays on screen until destroyed, survives ramming, shows a health
	# bar and goes through phases 2 and 3 at two thirds and one third of its health.
	"boss": {"label": "Boss", "hp": 120, "speed": 30.0, "move": "strafe", "fire_every": 50, "radius": 13.0, "boss": true},
}
## Bosses change phase when their health falls to these fractions (phase 2, phase 3).
const BOSS_PHASES := [0.66, 0.33]

## Terrain blocks: squares on a fixed grid that scroll with the level and close
## off parts of it. All of them stop the ship and shots. "hp" is how many hits
## break the block (0 = never); "hurts" costs the ship a life on contact.
const BLOCK_SIZE := 16
const BLOCK_TYPES := {
	"steel": {"label": "Steel block", "hp": 0, "hurts": false},
	"brick": {"label": "Brick block", "hp": 3, "hurts": false},
	"spikes": {"label": "Spike block", "hp": 0, "hurts": true},
}
## Points for destroying each enemy type, in a new design's rules.
const DEFAULT_POINTS := {"grunt": 100, "zigzag": 150, "diver": 200, "tank": 500, "boss": 10000}
## What blocks do to a wave's enemies. Bosses always pass.
const TERRAIN_MODES := ["blocked", "pass"]

## How a wave's enemies move. "default" keeps each enemy type's own movement.
const PATHS := ["default", "straight", "zigzag", "dive", "swoop_left", "swoop_right", "loop", "hover", "strafe"]
## Enemy shot patterns. "default" keeps each enemy type's own (aimed, or none).
const FIRE_PATTERNS := ["default", "none", "aimed", "down", "spread3", "spread5", "ring8", "ring16", "spiral"]
## How a Wave Survival wave's enemies move. "default" keeps each type's own (ARENA_MOVES).
const ARENA_PATHS := ["default", "chase", "weave", "charge", "keep_away", "wander"]
## What an enemy type's own movement means on a map that does not scroll.
const ARENA_MOVES := {"straight": "chase", "zigzag": "weave", "dive": "charge", "strafe": "chase"}
## Shot patterns there: "down" has no meaning when enemies come from everywhere.
const ARENA_FIRE_PATTERNS := ["default", "none", "aimed", "spread3", "spread5", "ring8", "ring16", "spiral"]
## Where a Wave Survival wave's enemies appear.
const SPAWN_PLACES := ["around", "edges", "top", "bottom", "left", "right"]
## How the Wave Survival ship aims: with the mouse or the right stick, where it
## flies, or by itself at the nearest enemy (it fires by itself too).
const AIM_MODES := ["free", "move", "auto"]
## How long the ship drifts on when the player lets go: seconds from full speed
## to a stop. "none" stops at once.
const INERTIA := {"none": 0.0, "light": 0.3, "medium": 0.7, "strong": 1.5}
const INERTIA_LABELS := {"none": "Off", "light": "A little", "medium": "Medium", "strong": "A lot"}
## Patterns the "Fire bullets" action can use.
const SHOT_PATTERNS := ["aimed", "down", "spread3", "spread5", "ring8", "ring16"]
## Player weapons. A power-up of the same name switches to it.
const WEAPONS := ["single", "double", "spread", "rapid"]
## Pickups. Weapons switch the ship's gun; shield takes one hit; life adds a
## life; bomb clears enemy shots and damages every enemy on screen.
## Who "Add hitpoints" heals. "this", "near" and "wave" start from the enemy in the event.
const HEAL_TARGETS := ["this", "near", "wave", "all", "bosses"]
## How far "near" reaches, in pixels.
const HEAL_RANGE := 64.0
const MAX_HITPOINTS := 999
const POWERUPS := ["double", "spread", "rapid", "shield", "life", "bomb"]
## Labels for enum values the editor shows. Unlisted values are capitalized.
const VALUE_LABELS := {
	"default": "Type default", "swoop_left": "Swoop left", "swoop_right": "Swoop right",
	"loop": "Loop", "hover": "Hover", "strafe": "Strafe (stays)", "none": "No shots", "aimed": "Aimed", "down": "Straight down",
	"spread3": "Spread 3", "spread5": "Spread 5", "ring8": "Ring 8", "ring16": "Ring 16", "spiral": "Spiral",
	"single": "Single shot", "double": "Double shot", "spread": "Spread shot", "rapid": "Rapid fire",
	"blocked": "Stopped by blocks", "pass": "Fly through blocks",
	"this": "This enemy", "near": "Others near it", "wave": "Its whole wave", "all": "All enemies", "bosses": "All bosses",
	"shield": "Shield", "life": "Extra life", "bomb": "Bomb",
	"chase": "Chase the ship", "weave": "Chase in curves", "charge": "Charge", "keep_away": "Keep away", "wander": "Wander",
	"around": "Around the ship", "edges": "All edges", "top": "Top edge", "bottom": "Bottom edge", "left": "Left edge", "right": "Right edge",
	"free": "Mouse, right stick", "move": "Where it flies", "auto": "By itself",
	"enemies": "Enemies", "player": "The player", "on": "On", "off": "Off", "stop": "Stop at friends", "through": "Pass through friends",
	"stay": "Stays in place", "pace": "Goes up and down", "follow": "Follows the player",
	"now": "Right away", "beat": "At the next beat", "bar": "At the next bar", "pattern": "At the pattern's end",
}

## Labels that read differently in a side-scroller, where the field is turned.
const SIDEWAYS_LABELS := {"swoop_left": "Swoop up", "swoop_right": "Swoop down", "down": "Straight ahead"}

## Moments of the game that can have a sound effect ("sounds.moments", format
## 11): id -> label. [ShooterSounds] maps the simulation's events to these.
const SOUND_MOMENTS := {
	"shot_single": "Single shot", "shot_double": "Double shot", "shot_spread": "Spread shot", "shot_rapid": "Rapid fire",
	"enemy_shot": "Enemy shoots", "enemy_hit": "Shot hits enemy", "enemy_destroyed": "Enemy explodes", "boss_destroyed": "Boss explodes",
	"block_hit": "Shot hits block", "block_destroyed": "Block breaks",
	"player_hit": "Ship gets hit", "shield_lost": "Shield takes hit", "powerup": "Power-up collected", "bomb": "Bomb goes off",
	"enemy_healed": "Enemy is healed", "win": "Game won", "lose": "Game lost",
}
## The sounds a new design starts with.
const DEFAULT_SOUNDS := {
	"shot_single": "builtin-pulse-shot", "shot_double": "builtin-twin-shot", "shot_spread": "builtin-spread-shot", "shot_rapid": "builtin-rapid-shot",
	"enemy_shot": "builtin-enemy-shot", "enemy_hit": "builtin-hit", "enemy_destroyed": "builtin-explosion", "boss_destroyed": "builtin-big-explosion",
	"block_hit": "builtin-clank", "block_destroyed": "builtin-brick-break",
	"player_hit": "builtin-ship-hit", "shield_lost": "builtin-shield-down", "powerup": "builtin-power-up", "bomb": "builtin-bomb",
	"enemy_healed": "builtin-heal", "lose": "builtin-game-over",
}

const EVENT_GAME_START := "game_start"
const EVENT_LEVEL_START := "level_start"
const EVENT_EXIT_TAKEN := "exit_taken"
const EVENT_MOVED_ON := "moved_on"
const EVENT_ITEM_TAKEN := "item_taken"
const EVENT_ITEM_USED := "item_used"
const EVENT_STORY_ENDED := "story_ended"
const EVENT_CUTSCENE_ENDED := "cutscene_ended"
const EVENT_NPC_MET := "npc_met"
const EVENT_NPC_HELPED := "npc_helped"
const EVENT_NPC_HIT := "npc_hit"
const EVENT_NPC_LOST := "npc_lost"
const EVENT_ENEMY_DESTROYED := "enemy_destroyed"
const EVENT_ENEMY_SECOND := "enemy_second"
const EVENT_ENEMY_ESCAPED := "enemy_escaped"
const EVENT_PLAYER_HIT := "player_hit"
const EVENT_EVERY_SECOND := "every_second"
const EVENT_LEVEL_COMPLETE := "level_complete"
const EVENT_WAVE_DESTROYED := "wave_destroyed"
const EVENT_WAVE_ESCAPED := "wave_escaped"
const EVENT_POWERUP_COLLECTED := "powerup_collected"
const EVENT_BOSS_ARRIVES := "boss_arrives"
const EVENT_BOSS_PHASE := "boss_phase"
const EVENT_BLOCK_DESTROYED := "block_destroyed"
const EVENT_SECTION_PASSED := "section_passed"
const EVENT_WAVE_STARTED := "wave_started"

## What can hurt an NPC.
const HIT_BY := ["enemies", "player"]
## "on": the player's own shots and attacks hurt NPCs. "off" is how a game begins.
const FRIENDLY_FIRE := ["on", "off"]
## What an NPC does to them without friendly fire. A game begins with "through".
const FRIEND_SHOTS := ["stop", "through"]

static var _library: BlockLibrary
static var _arena_library: BlockLibrary


static func enemy_type_ids() -> Array:
	return ENEMY_TYPES.keys()


## The built-in enemy types of a game's genre.
static func builtin_enemies(definition: Dictionary) -> Dictionary:
	return BrawlerBlocks.ENEMY_TYPES if ScrollFrame.is_walking(definition) else ENEMY_TYPES


## Points for each built-in enemy type in a new design of the same genre.
static func default_points(definition: Dictionary) -> Dictionary:
	return BrawlerBlocks.DEFAULT_POINTS if ScrollFrame.is_walking(definition) else DEFAULT_POINTS


## Moments that can have a sound in a game of this genre.
static func sound_moments(definition: Dictionary) -> Dictionary:
	return BrawlerBlocks.SOUND_MOMENTS if ScrollFrame.is_walking(definition) else SOUND_MOMENTS


static func default_sounds(definition: Dictionary) -> Dictionary:
	return BrawlerBlocks.DEFAULT_SOUNDS if ScrollFrame.is_walking(definition) else DEFAULT_SOUNDS


static func value_label(value, sideways := false) -> String:
	var v := String(value)
	if sideways and SIDEWAYS_LABELS.has(v):
		return SIDEWAYS_LABELS[v]
	if ENEMY_TYPES.has(v):
		return ENEMY_TYPES[v]["label"]
	return VALUE_LABELS.get(v, v.capitalize())


## The enemy types a game can use: the built-in ones, and its own
## ("enemy_types", format 9). An own type behaves like its "base" type, with its
## own name, sprite and hit size. "enemy_hp" (format 10) sets the hitpoints of
## any type. "height" and "width" are the size of its art. "length" is its size
## along the flight path (its width in a side-scroller), so the simulation can
## bring big enemies in from fully off screen.
static func enemy_catalog(definition: Dictionary) -> Dictionary:
	var out := _catalog(builtin_enemies(definition), definition.get("enemy_types", []), ["sprite", "radius", "height"])
	for t in definition.get("enemy_types", []):
		out[t["id"]]["width"] = t.get("width", t["height"])
		out[t["id"]]["turns"] = t.get("turns", false)
		out[t["id"]]["length"] = out[t["id"]]["width" if ScrollFrame.is_sideways(definition) else "height"]
	var hitpoints: Dictionary = definition.get("enemy_hp", {})
	for type in hitpoints:
		var spec: Dictionary = out[type].duplicate()
		spec["hp"] = int(hitpoints[type])
		spec["own_hp"] = true
		out[type] = spec
	return out


## The terrain block types a game can use, built-in and its own ("block_types").
static func block_catalog(definition: Dictionary) -> Dictionary:
	return _catalog(BLOCK_TYPES, definition.get("block_types", []), ["sprite"])


static func _catalog(builtin: Dictionary, own: Array, copied: Array) -> Dictionary:
	var out := builtin.duplicate()
	for t in own:
		var spec: Dictionary = builtin[t["base"]].duplicate()
		spec["label"] = t["name"]
		spec["base"] = t["base"]
		for key in copied:
			spec[key] = t[key]
		out[t["id"]] = spec
	return out


static func is_boss(type: String) -> bool:
	return ENEMY_TYPES.get(type, {}).get("boss", false)


## Default settings of a wave. Format v4 fills these into older waves, and v6
## adds "shot_speed". Format v7 adds "terrain" (TERRAIN_MODES) and "wait_at": the
## wave holds its place on the map until the ship passes this level distance
## (0 = does not wait). Format v8 adds "wait_section": wait for this section of
## blocks instead ("" = none).
static func default_wave(id: String, name: String) -> Dictionary:
	return {"id": id, "name": name, "path": "default", "fire": "default", "speed": 100, "gap": 0.0, "on_cue": false, "shot_speed": 100,
		"terrain": "blocked", "wait_at": 0, "wait_section": ""}


## Default settings of a Wave Survival wave (format 14). It comes "delay"
## seconds after the wave before it is cleared, or at the latest "next_after"
## seconds after that one began (its own setting, 0 = no limit). "groups" come
## in one after the other, "gap" seconds between enemies.
static func default_arena_wave(id: String, name: String) -> Dictionary:
	return {"id": id, "name": name, "groups": [{"type": "grunt", "count": 6}], "spawn": "around", "delay": 3, "next_after": 0,
		"path": "default", "fire": "default", "speed": 100, "gap": 0.5, "on_cue": false, "shot_speed": 100, "terrain": "blocked"}


## The blocks a game's rules can use.
static func library_for(definition: Dictionary) -> BlockLibrary:
	if ScrollFrame.is_walking(definition):
		return BrawlerBlocks.library()
	return _survival_library() if ScrollFrame.is_still(definition) else library()


## Wave Survival has the shooter's blocks without those about scrolling, and its own.
static func _survival_library() -> BlockLibrary:
	if _arena_library:
		return _arena_library
	var base := library()
	var lib := BlockLibrary.new("arcade.survival")
	for id in base.events:
		if id == EVENT_WAVE_DESTROYED:
			lib.add_event(EVENT_WAVE_STARTED, "Wave begins", ["wave"])
		if not id in [EVENT_ENEMY_ESCAPED, EVENT_WAVE_ESCAPED, EVENT_SECTION_PASSED]:
			lib.events[id] = base.events[id].duplicate(true)
	lib.events[EVENT_LEVEL_COMPLETE]["label"] = "All waves cleared"
	for id in base.conditions:
		if not id in ["section_is", "section_was_passed", "ship_passed"]:
			lib.conditions[id] = base.conditions[id].duplicate(true)
		if id == "wave_is":
			lib.add_condition("wave_number", "Wave number at least", {"number": {"type": "int", "min": 1, "max": 999, "default": 5}})
	for id in base.actions:
		if id == "set_scroll_speed":
			continue
		lib.actions[id] = base.actions[id].duplicate(true)
		for p in lib.actions[id].get("params", {}).values():
			if p.has("values"):
				p["values"] = p["values"].filter(func(v): return not (v is String and v == "down"))
	lib.add_action("spawn_enemy", "Spawn enemies", {
		"type": {"type": "enemy_type", "default": "grunt"},
		"count": {"type": "int", "min": 1, "max": 50, "default": 1},
		"from": {"type": "enum", "values": SPAWN_PLACES},
	})
	_arena_library = lib
	return lib


static func library() -> BlockLibrary:
	if _library:
		return _library
	# "enemy_type" params name one of the game's enemy types; ArcadeFormat checks that it exists.
	var enemy_param := {"type": "enemy_type", "default": "grunt"}
	var lib := BlockLibrary.new("arcade.shooter")
	lib.add_event(EVENT_GAME_START, "Game starts")
	# Sent at the start of every level. "Game starts" comes once, before it.
	lib.add_event(EVENT_LEVEL_START, "Level begins")
	lib.add_event(EVENT_ENEMY_DESTROYED, "Enemy destroyed", ["enemy_type", "wave"])
	lib.add_event(EVENT_ENEMY_ESCAPED, "Enemy escapes", ["enemy_type", "wave"])
	lib.add_event(EVENT_WAVE_DESTROYED, "Wave destroyed", ["wave"])
	lib.add_event(EVENT_WAVE_ESCAPED, "Wave escapes", ["wave"])
	lib.add_event(EVENT_PLAYER_HIT, "Player is hit")
	lib.add_event(EVENT_EVERY_SECOND, "Every second", ["seconds"])
	# Sent for each enemy on its own, counting the seconds that enemy has been on screen.
	lib.add_event(EVENT_ENEMY_SECOND, "Each second an enemy is on screen", ["enemy_type", "wave", "seconds", "enemy"])
	lib.add_event(EVENT_LEVEL_COMPLETE, "Level complete")
	lib.add_event(EVENT_POWERUP_COLLECTED, "Power-up collected", ["powerup"])
	lib.add_event(EVENT_BOSS_ARRIVES, "Boss arrives", ["wave", "enemy"])
	lib.add_event(EVENT_BOSS_PHASE, "Boss phase begins", ["phase", "wave", "enemy"])
	lib.add_event(EVENT_BLOCK_DESTROYED, "Block destroyed")
	lib.add_event(EVENT_SECTION_PASSED, "Section passed", ["section"])
	lib.add_event(EVENT_EXIT_TAKEN, "Exit taken", ["exit"])
	# Sent once at the very end of a level that was not lost, whether the player
	# leaves it by an exit or the usual way. "Level complete" comes before that.
	lib.add_event(EVENT_MOVED_ON, "Player moves on from the level")
	lib.add_event(EVENT_ITEM_TAKEN, "Own item picked up", ["item"])
	lib.add_event(EVENT_ITEM_USED, "Own item used", ["item"])
	# A conversation was clicked away, or a ticker has gone by.
	lib.add_event(EVENT_STORY_ENDED, "Story text finished", ["story"])
	# NPCs: met for the first time, given what they wanted, hurt, or beaten.
	lib.add_event(EVENT_NPC_MET, "NPC is met", ["npc"])
	lib.add_event(EVENT_NPC_HELPED, "NPC gets what it wants", ["npc"])
	lib.add_event(EVENT_NPC_HIT, "NPC is hit", ["npc", "hit_by"])
	lib.add_event(EVENT_NPC_LOST, "NPC is lost", ["npc", "hit_by"])
	lib.add_condition("enemy_type_is", "Enemy is", {"type": enemy_param}, "enemy_type")
	lib.add_condition("cooldown", "Cooldown (seconds)", {"seconds": {"type": "int", "min": 1, "max": 120, "default": 5}}, "seconds")
	lib.add_condition("enemy_health", "Enemy health at most (%)", {"percent": {"type": "int", "min": 1, "max": 100, "default": 50}}, "enemy")
	# "wave" params name a wave of this game; ArcadeFormat checks that it exists.
	lib.add_condition("wave_is", "Wave is", {"wave": {"type": "wave"}}, "wave")
	lib.add_condition("powerup_is", "Power-up is", {"kind": {"type": "enum", "values": POWERUPS}}, "powerup")
	lib.add_condition("boss_phase_is", "Boss phase is", {"phase": {"type": "int", "min": 2, "max": 3, "default": 2}}, "phase")
	lib.add_condition("boss_on_screen", "A boss is on screen")
	# "block_section" params name a section of terrain blocks; ArcadeFormat checks that it exists.
	lib.add_condition("section_is", "Section is", {"section": {"type": "block_section"}}, "section")
	lib.add_condition("section_was_passed", "Section was passed", {"section": {"type": "block_section"}})
	# "exit" params name an exit of this level; ArcadeFormat checks that it exists.
	lib.add_condition("exit_is", "Exit is", {"exit": {"type": "exit"}}, "exit")
	# "item" params name one of the game's own items; ArcadeFormat checks that it exists.
	lib.add_condition("own_item_is", "Own item is", {"item": {"type": "item"}}, "item")
	lib.add_condition("has_own_item", "Player has own item", {"item": {"type": "item"}, "count": {"type": "int", "min": 1, "max": GameItems.MAX_COUNT, "default": 1}})
	# "story" params name one of the game's story texts; ArcadeFormat checks that it exists.
	lib.add_condition("story_is", "Story text is", {"story": {"type": "story"}}, "story")
	# "npc" params name one of the game's NPCs; ArcadeFormat checks that it exists.
	lib.add_condition("npc_is", "NPC is", {"npc": {"type": "npc"}}, "npc")
	lib.add_condition("hit_by_is", "Hit by", {"by": {"type": "enum", "values": HIT_BY}}, "hit_by")
	lib.add_condition("npc_is_there", "NPC is in the level", {"npc": {"type": "npc"}})
	lib.add_condition("npc_was_helped", "NPC has what it wanted", {"npc": {"type": "npc"}})
	lib.add_condition("npc_was_met", "NPC was met in this level", {"npc": {"type": "npc"}})
	# "switch" params name one of the game's story switches; ArcadeFormat checks that it exists.
	lib.add_condition("switch_is", "Story switch is", {"switch": {"type": "switch"}, "state": {"type": "enum", "values": GameSwitches.STATES}})
	lib.add_condition("level_was_beaten", "Level was beaten before")
	lib.add_condition("ship_passed", "Ship has passed distance", {"distance": {"type": "int", "min": 0, "max": 20000, "default": 600}})
	lib.add_condition("chance", "Random chance (%)", {"percent": {"type": "int", "min": 1, "max": 100, "default": 25}})
	lib.add_condition("weapon_is", "Ship weapon is", {"weapon": {"type": "enum", "values": WEAPONS}})
	lib.add_condition("score_at_least", "Score at least", {"amount": {"type": "int", "min": 0, "max": 9999999}})
	lib.add_condition("lives_at_most", "Lives at most", {"amount": {"type": "int", "min": 0, "max": 99}})
	lib.add_action("add_score", "Add score", {"amount": {"type": "int", "min": -100000, "max": 100000}})
	lib.add_action("add_lives", "Add lives", {"amount": {"type": "int", "min": -9, "max": 9}})
	lib.add_action("add_multiplier", "Add to score multiplier", {"value": {"type": "float", "min": -10.0, "max": 10.0}})
	lib.add_action("reset_multiplier", "Reset score multiplier")
	lib.add_action("set_multiplier", "Set score multiplier", {"value": {"type": "float", "min": 0.0, "max": 10.0}})
	lib.add_action("spawn_enemy", "Spawn enemy", {
		"type": enemy_param,
		"x": {"type": "int", "min": 8, "max": 232},
	})
	lib.add_action("add_hitpoints", "Add hitpoints", {
		"to": {"type": "enum", "values": HEAL_TARGETS},
		"amount": {"type": "int", "min": 1, "max": MAX_HITPOINTS, "default": 1},
	})
	lib.add_action("drop_powerup", "Drop power-up", {"kind": {"type": "enum", "values": POWERUPS}})
	lib.add_action("give_powerup", "Give power-up", {"kind": {"type": "enum", "values": POWERUPS}})
	lib.add_action("set_weapon", "Set ship weapon", {"weapon": {"type": "enum", "values": WEAPONS}})
	lib.add_action("fire_bullets", "Fire bullets", {
		"pattern": {"type": "enum", "values": SHOT_PATTERNS},
		"speed": {"type": "int", "min": 30, "max": 240, "default": 110},
	})
	lib.add_action("boss_fires", "Boss fires", {
		"pattern": {"type": "enum", "values": SHOT_PATTERNS},
		"speed": {"type": "int", "min": 30, "max": 240, "default": 100},
	})
	lib.add_action("set_boss_attack", "Set boss attack", {"fire": {"type": "enum", "values": FIRE_PATTERNS}})
	lib.add_action("set_boss_speed", "Set boss speed (%)", {"percent": {"type": "int", "min": 25, "max": 300, "default": 150}})
	lib.add_action("clear_bullets", "Clear enemy shots")
	lib.add_action("send_wave", "Send wave", {"wave": {"type": "wave"}})
	lib.add_action("open_exit", "Open exit", {"exit": {"type": "exit"}})
	lib.add_action("drop_own_item", "Drop own item", {"item": {"type": "item"}})
	for id in ["give_own_item", "take_own_item"]:
		lib.add_action(id, "Give own item" if id == "give_own_item" else "Take own item away",
			{"item": {"type": "item"}, "count": {"type": "int", "min": 1, "max": GameItems.MAX_COUNT, "default": 1}})
	lib.add_action("set_scroll_speed", "Set scroll speed", {"speed": {"type": "int", "min": 5, "max": 200, "default": 30}})
	lib.add_action("show_message", "Show message", {"text": {"type": "string"}})
	lib.add_action("show_story", "Show story text", {"story": {"type": "story"}})
	lib.add_action("set_switch", "Set story switch", {"switch": {"type": "switch"}, "to": {"type": "enum", "values": GameSwitches.STATES}})
	# Both stay as they are until a rule changes them, in later levels as well.
	lib.add_action("set_friendly_fire", "Set friendly fire", {"fire": {"type": "enum", "values": FRIENDLY_FIRE}})
	lib.add_action("set_friend_shots", "Set shots at friends", {"shots": {"type": "enum", "values": FRIEND_SHOTS}})
	lib.add_action("set_npc_move", "Set NPC movement", {"npc": {"type": "npc"}, "move": {"type": "enum", "values": GameNpcs.MOVES.keys()}})
	lib.add_action("heal_npc", "Heal NPC", {"npc": {"type": "npc"}, "amount": {"type": "int", "min": 1, "max": GameNpcs.MAX_HEALTH, "default": 1}})
	lib.add_action("win_game", "Win the game")
	lib.add_action("lose_game", "Lose the game")
	# Music triggers. "section" params name a section of the game's song; ArcadeFormat checks it.
	lib.add_action("play_music_section", "Play music section", {
		"section": {"type": "section", "default": "boss"},
		"switch": {"type": "enum", "values": MusicPlayer.SWITCH_TIMES, "default": "bar"},
	})
	lib.add_action("stop_music", "Stop the music")
	lib.add_action("set_music_speed", "Set music speed (%)", {"percent": {"type": "int", "min": 50, "max": 200, "default": 125}})
	# Sound effects. "sound" and "loop_sound" params name a sound in the game's
	# assets; ArcadeFormat checks that it exists and that it plays once or loops.
	lib.add_action("play_sound", "Play sound", {"sound": {"type": "sound", "default": "builtin-alarm"}})
	lib.add_action("set_background_sound", "Set background sound", {"sound": {"type": "loop_sound", "default": "builtin-space-wind"}})
	lib.add_action("stop_background_sound", "Stop the background sound")
	_library = lib
	return lib
