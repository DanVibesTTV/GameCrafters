class_name BrawlerBlocks
extends RefCounted
## What beat 'em ups are made of: enemy types, the moves of a combo, items,
## things to smash, looks of a stage segment, and the blocks for their rules.
##
## [ShooterBlocks] hands these out for a game that walks (ScrollFrame.WALK), so
## the editor and the format ask there and work for every genre.

## "hp" against the damage of MOVES. "damage" is what one hit takes from the
## player's health. "attacks" are used in turn. "tough" enemies do not stagger
## from light hits, and bosses never fall over. "reach" is where a punch
## still hits, "tall" the height of the figure in pixels.
const ENEMY_TYPES := {
	"thug": {"label": "Thug", "hp": 24, "speed": 42.0, "move": "brawl", "attacks": ["punch"], "damage": 6, "reach": 24.0, "rest": 70, "tall": 42, "radius": 7.0, "fire_every": 0},
	"slasher": {"label": "Slasher", "hp": 18, "speed": 66.0, "move": "rush", "attacks": ["lunge"], "damage": 8, "reach": 26.0, "rest": 85, "tall": 41, "radius": 7.0, "fire_every": 0},
	"thrower": {"label": "Bottle thrower", "hp": 16, "speed": 48.0, "move": "keep_away", "attacks": ["throw"], "damage": 7, "reach": 22.0, "rest": 110, "tall": 41, "radius": 7.0, "fire_every": 0},
	"brute": {"label": "Brute", "hp": 60, "speed": 30.0, "move": "brawl", "attacks": ["punch", "slam"], "damage": 14, "reach": 32.0, "rest": 95, "tall": 52, "radius": 11.0, "fire_every": 0, "tough": true},
	"boss": {"label": "Boss", "hp": 260, "speed": 46.0, "move": "brawl", "attacks": ["punch", "lunge", "slam"], "damage": 14, "reach": 34.0, "rest": 60, "tall": 56, "radius": 11.0, "fire_every": 0, "tough": true, "boss": true},
}
const DEFAULT_POINTS := {"thug": 100, "slasher": 150, "thrower": 150, "brute": 400, "boss": 5000}
const COLORS := {"thug": Color("e0653f"), "slasher": Color("c77dff"), "thrower": Color("7ae582"), "brute": Color("ffb84d"), "boss": Color("f15bb5")}

## How a wave's enemies fight. "default" keeps each type's own way.
const PATHS := ["default", "brawl", "rush", "keep_away", "ambush"]
## Where a wave's enemies walk in.
const SPAWN_PLACES := ["right", "left", "both"]

## The moves a combo can be made of. "hit_at": the tick it lands, "ticks": how
## long it takes. "effect" is what it does to who it hits: "stagger", "down"
## (knocks over) or "launch" (sends flying). "around" also hits behind.
## "step" is how far the fighter moves forward with it.
const MOVES := {
	"jab": {"label": "Jab", "damage": 4, "reach": 25.0, "hit_at": 4, "ticks": 13, "effect": "stagger", "step": 2.0},
	"hook": {"label": "Hook", "damage": 6, "reach": 24.0, "hit_at": 6, "ticks": 17, "effect": "stagger", "step": 4.0},
	"knee": {"label": "Knee", "damage": 7, "reach": 19.0, "hit_at": 5, "ticks": 16, "effect": "stagger", "step": 7.0},
	"kick": {"label": "Kick", "damage": 8, "reach": 31.0, "hit_at": 7, "ticks": 22, "effect": "stagger", "step": 3.0},
	"sweep": {"label": "Leg sweep", "damage": 6, "reach": 30.0, "hit_at": 7, "ticks": 24, "effect": "down", "step": 2.0},
	"uppercut": {"label": "Uppercut", "damage": 10, "reach": 24.0, "hit_at": 7, "ticks": 28, "effect": "launch", "step": 5.0},
	"spin_kick": {"label": "Spin kick", "damage": 9, "reach": 31.0, "hit_at": 9, "ticks": 32, "effect": "down", "around": true, "step": 4.0},
}
## Moves a combo cannot pick: they have a button or an item of their own.
const OTHER_MOVES := {
	"jump_kick": {"label": "Jump kick", "damage": 8, "reach": 24.0, "hit_at": 0, "ticks": 0, "effect": "down", "step": 0.0},
	"pipe": {"label": "Pipe", "damage": 12, "reach": 38.0, "hit_at": 8, "ticks": 24, "effect": "down", "step": 3.0},
	"hold_knee": {"label": "Knee in a hold", "damage": 5, "reach": 0.0, "hit_at": 6, "ticks": 16, "effect": "stagger", "step": 0.0},
	"toss": {"label": "Throw", "damage": 10, "reach": 0.0, "hit_at": 12, "ticks": 26, "effect": "down", "step": 0.0},
	"spin": {"label": "Spin attack", "damage": 14, "reach": 36.0, "hit_at": 6, "ticks": 34, "effect": "launch", "around": true, "step": 0.0},
	"shockwave": {"label": "Shockwave", "damage": 10, "reach": 20.0, "hit_at": 10, "ticks": 30, "effect": "down", "step": 0.0},
}
const DEFAULT_COMBO := ["jab", "jab", "hook", "uppercut"]
const MAX_COMBO := 6
## The special attack. It costs a little health when it hits someone.
const SPECIALS := ["spin", "shockwave", "none"]
const SPECIAL_COST := 8

## Items that lie on the floor. They act like the shooter's power-ups.
const ITEMS := ["snack", "meal", "life", "power", "pipe"]
const SNACK_HEALTH := 30
## Things to smash. "holds" on a placed one says which item it leaves.
const PROPS := {
	"crate": {"label": "Crate", "hp": 2},
	"barrel": {"label": "Barrel", "hp": 3},
}

const LOOKS := {"street": "Night street", "alley": "Back alley", "harbor": "Harbor", "rooftop": "Rooftop", "arcade": "Arcade hall"}

const VALUE_LABELS := {
	"default": "Type default", "brawl": "Close in", "rush": "Rush in", "keep_away": "Keep away", "ambush": "Wait, then attack",
	"right": "From the right", "left": "From the left", "both": "From both sides",
	"snack": "Snack", "meal": "Full meal", "life": "Extra life", "power": "Double damage", "pipe": "Pipe",
	"none": "None", "enemies": "Enemies", "player": "The player", "on": "On", "off": "Off", "stop": "Stop at friends", "through": "Pass through friends",
	"stay": "Stays in place", "pace": "Goes up and down", "follow": "Follows the player",
}

const SOUND_MOMENTS := {
	"swing": "Attack swings", "hit": "Light hit lands", "heavy_hit": "Heavy hit lands", "jump": "Fighter jumps", "special": "Special attack",
	"grab": "Enemy is grabbed", "throw": "Enemy is thrown",
	"enemy_attack": "Enemy attacks", "enemy_down": "Enemy hits the floor", "enemy_destroyed": "Enemy is beaten", "boss_destroyed": "Boss is beaten",
	"prop_hit": "Crate or barrel is hit", "prop_broken": "Crate or barrel breaks",
	"player_hit": "Fighter gets hit", "life_lost": "Fighter loses a life", "powerup": "Item picked up", "go": "Segment cleared",
	"enemy_healed": "Enemy is healed", "win": "Game won", "lose": "Game lost",
}
const DEFAULT_SOUNDS := {
	"swing": "builtin-whoosh", "hit": "builtin-punch", "heavy_hit": "builtin-heavy-punch", "jump": "builtin-hop", "special": "builtin-spin-attack",
	"grab": "builtin-grab", "throw": "builtin-low-whoosh",
	"enemy_attack": "builtin-low-whoosh", "enemy_down": "builtin-body-fall", "enemy_destroyed": "builtin-knock-out", "boss_destroyed": "builtin-big-explosion",
	"prop_hit": "builtin-wood-knock", "prop_broken": "builtin-crate-break",
	"player_hit": "builtin-ouch", "life_lost": "builtin-shield-down", "powerup": "builtin-power-up", "go": "builtin-go",
	"enemy_healed": "builtin-heal", "lose": "builtin-game-over",
}

const EVENT_SEGMENT_STARTED := "segment_started"
const EVENT_SEGMENT_CLEARED := "segment_cleared"
const EVENT_MOVE_HITS := "move_hits"
const EVENT_COMBO_ENDED := "combo_ended"
const EVENT_PROP_BROKEN := "prop_broken"
const EVENT_LIFE_LOST := "life_lost"

static var _library: BlockLibrary


static func move(id: String) -> Dictionary:
	return MOVES.get(id, OTHER_MOVES.get(id, {}))


static func value_label(value) -> String:
	var v := String(value)
	for from in [MOVES, OTHER_MOVES, ENEMY_TYPES, PROPS]:
		if from.has(v) and v != "pipe":
			return from[v]["label"]
	return VALUE_LABELS.get(v, v.capitalize())


## Default settings of a wave. The first one comes when its segment's fight
## begins, the others after the one before, "delay" seconds later. A wave with
## "next_left" does not have to be beaten for that: so many of its enemies may
## be left. "strength" is the damage of its enemies in percent.
static func default_wave(id: String, name: String, segment: String) -> Dictionary:
	return {"id": id, "name": name, "segment": segment, "groups": [{"type": "thug", "count": 3}], "spawn": "right", "delay": 1, "next_left": 0,
		"path": "default", "speed": 100, "strength": 100, "gap": 0.8, "on_cue": false}


static func default_segment(id: String, name: String, look := "street") -> Dictionary:
	return {"id": id, "name": name, "look": look, "length": 480}


## The rule blocks: the shooter's, without flying and shooting, and its own.
static func library() -> BlockLibrary:
	if _library:
		return _library
	var base := ShooterBlocks.library()
	var lib := BlockLibrary.new("arcade.brawler")
	var take := func(kind: String, id: String, label := ""):
		lib.get(kind)[id] = base.get(kind)[id].duplicate(true)
		if label != "":
			lib.get(kind)[id]["label"] = label
	take.call("events", ShooterBlocks.EVENT_GAME_START)
	take.call("events", ShooterBlocks.EVENT_LEVEL_START)
	lib.add_event(EVENT_SEGMENT_STARTED, "Segment begins", ["segment"])
	lib.add_event(EVENT_SEGMENT_CLEARED, "Segment cleared", ["segment"])
	lib.add_event(ShooterBlocks.EVENT_WAVE_STARTED, "Wave begins", ["wave"])
	take.call("events", ShooterBlocks.EVENT_WAVE_DESTROYED, "Wave beaten")
	take.call("events", ShooterBlocks.EVENT_ENEMY_DESTROYED, "Enemy beaten")
	lib.add_event(EVENT_MOVE_HITS, "A move hits an enemy", ["move", "hits", "enemy_type", "wave", "enemy"])
	lib.add_event(EVENT_COMBO_ENDED, "Hit streak ends", ["hits"])
	take.call("events", ShooterBlocks.EVENT_PLAYER_HIT)
	lib.add_event(EVENT_LIFE_LOST, "Player loses a life")
	take.call("events", ShooterBlocks.EVENT_POWERUP_COLLECTED, "Item picked up")
	lib.add_event(EVENT_PROP_BROKEN, "Crate or barrel breaks", ["prop"])
	for id in [ShooterBlocks.EVENT_EXIT_TAKEN, ShooterBlocks.EVENT_ITEM_TAKEN, ShooterBlocks.EVENT_ITEM_USED, ShooterBlocks.EVENT_STORY_ENDED,
			ShooterBlocks.EVENT_NPC_MET, ShooterBlocks.EVENT_NPC_HELPED, ShooterBlocks.EVENT_NPC_HIT, ShooterBlocks.EVENT_NPC_LOST]:
		take.call("events", id)
	# A cutscene is over, or was not shown again because it plays once in a game.
	lib.add_event(ShooterBlocks.EVENT_CUTSCENE_ENDED, "Cutscene finished", ["cutscene"])
	take.call("events", ShooterBlocks.EVENT_MOVED_ON)
	take.call("events", ShooterBlocks.EVENT_EVERY_SECOND)
	take.call("events", ShooterBlocks.EVENT_ENEMY_SECOND)
	take.call("events", ShooterBlocks.EVENT_BOSS_ARRIVES)
	take.call("events", ShooterBlocks.EVENT_BOSS_PHASE)
	take.call("events", ShooterBlocks.EVENT_LEVEL_COMPLETE, "Stage cleared")
	take.call("conditions", "enemy_type_is")
	lib.add_condition("move_is", "Move is", {"move": {"type": "enum", "values": MOVES.keys() + OTHER_MOVES.keys()}}, "move")
	lib.add_condition("hits_at_least", "Hits in a row at least", {"hits": {"type": "int", "min": 1, "max": 999, "default": 10}}, "hits")
	# "segment" params name a stage segment of this game; ArcadeFormat checks that it exists.
	lib.add_condition("segment_is", "Segment is", {"segment": {"type": "segment"}}, "segment")
	take.call("conditions", "wave_is")
	lib.add_condition("health_at_most", "Player health at most (%)", {"percent": {"type": "int", "min": 1, "max": 100, "default": 30}})
	take.call("conditions", "lives_at_most")
	take.call("conditions", "enemy_health")
	take.call("conditions", "cooldown")
	take.call("conditions", "powerup_is", "Item is")
	lib.conditions["powerup_is"]["params"]["kind"]["values"] = ITEMS
	lib.add_condition("prop_is", "It was a", {"prop": {"type": "enum", "values": PROPS.keys()}}, "prop")
	for id in ["exit_is", "own_item_is", "has_own_item", "story_is", "npc_is", "hit_by_is", "npc_is_there", "npc_was_helped", "npc_was_met", "switch_is", "level_was_beaten"]:
		take.call("conditions", id)
	# "cutscene" params name one of the game's cutscenes; BrawlerFormat checks that it exists.
	lib.add_condition("cutscene_is", "Cutscene is", {"cutscene": {"type": "cutscene"}}, "cutscene")
	take.call("conditions", "boss_phase_is")
	take.call("conditions", "boss_on_screen")
	take.call("conditions", "score_at_least")
	take.call("conditions", "chance")
	for id in ["add_score", "add_lives"]:
		take.call("actions", id)
	lib.add_action("add_health", "Add player health", {"amount": {"type": "int", "min": -200, "max": 200, "default": 20}})
	for id in ["add_multiplier", "reset_multiplier", "set_multiplier"]:
		take.call("actions", id)
	lib.add_action("spawn_enemy", "Spawn enemies", {
		"type": {"type": "enemy_type", "default": "thug"},
		"count": {"type": "int", "min": 1, "max": 20, "default": 1},
		"from": {"type": "enum", "values": SPAWN_PLACES},
	})
	take.call("actions", "send_wave")
	for id in ["open_exit", "drop_own_item", "give_own_item", "take_own_item"]:
		take.call("actions", id)
	take.call("actions", "add_hitpoints", "Add enemy hitpoints")
	for id in ["drop_powerup", "give_powerup"]:
		take.call("actions", id, "Drop item" if id == "drop_powerup" else "Give item")
		lib.actions[id]["params"]["kind"]["values"] = ITEMS
	for id in ["set_boss_speed", "show_message", "show_story", "set_switch", "set_friendly_fire", "set_friend_shots", "set_npc_move", "heal_npc", "win_game", "lose_game", "play_music_section", "stop_music", "set_music_speed",
			"play_sound", "set_background_sound", "stop_background_sound"]:
		take.call("actions", id)
	lib.add_action("play_cutscene", "Play cutscene", {"cutscene": {"type": "cutscene"}})
	# Stays as it is until a rule changes it, in later levels as well.
	lib.add_action("set_walk_back", "Set walking back", {"walk": {"type": "enum", "values": GameSwitches.STATES}})
	lib.actions["set_friend_shots"]["label"] = "Set attacks on friends"
	lib.conditions["enemy_type_is"]["params"]["type"]["default"] = "thug"
	_library = lib
	return lib


## The entry of SOUND_MOMENTS an event stands for, or "".
static func moment_of(event: GameEvent) -> String:
	match event.type:
		&"player_swings": return "special" if event.data["move"] in SPECIALS else "swing"
		&"player_jumps": return "jump"
		&"player_grabs": return "grab"
		&"player_throws": return "throw"
		&"enemy_hurt": return "hit" if event.data["effect"] == "stagger" else "heavy_hit"
		&"enemy_attacks": return "enemy_attack"
		&"enemy_lands": return "enemy_down"
		&"enemy_destroyed": return "boss_destroyed" if event.data["boss"] else "enemy_destroyed"
		&"powerup_collected", &"item_taken", &"item_used", &"npc_helped": return "powerup"
		&"npc_hurt": return "heavy_hit" if event.data["lost"] else "hit"
		&"npc_healed": return "enemy_healed"
		&"segment_cleared", &"exit_opened", &"exit_taken": return "go"
		&"game_over": return event.data["outcome"]
		&"prop_hit", &"prop_broken", &"player_hit", &"life_lost", &"enemy_healed": return event.type
	return ""
