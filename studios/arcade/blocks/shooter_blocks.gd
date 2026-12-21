class_name ShooterBlocks
extends RefCounted
## The space-shooter block set: enemy catalog plus the events, conditions and
## actions players can use in scoring and game rules.

const ENEMY_TYPES := {
	"grunt": {"label": "Grunt", "hp": 1, "speed": 45.0, "move": "straight", "fire_every": 0, "radius": 6.0},
	"zigzag": {"label": "Zigzag", "hp": 2, "speed": 35.0, "move": "zigzag", "fire_every": 110, "radius": 6.0},
	"diver": {"label": "Diver", "hp": 1, "speed": 70.0, "move": "dive", "fire_every": 0, "radius": 5.0},
	"tank": {"label": "Tank", "hp": 5, "speed": 22.0, "move": "straight", "fire_every": 70, "radius": 9.0},
}

const EVENT_GAME_START := "game_start"
const EVENT_ENEMY_DESTROYED := "enemy_destroyed"
const EVENT_ENEMY_ESCAPED := "enemy_escaped"
const EVENT_PLAYER_HIT := "player_hit"
const EVENT_EVERY_SECOND := "every_second"
const EVENT_LEVEL_COMPLETE := "level_complete"
const EVENT_WAVE_DESTROYED := "wave_destroyed"
const EVENT_WAVE_ESCAPED := "wave_escaped"

static var _library: BlockLibrary


static func enemy_type_ids() -> Array:
	return ENEMY_TYPES.keys()


static func library() -> BlockLibrary:
	if _library:
		return _library
	var types := enemy_type_ids()
	var lib := BlockLibrary.new("arcade.shooter")
	lib.add_event(EVENT_GAME_START, "Game starts")
	lib.add_event(EVENT_ENEMY_DESTROYED, "Enemy destroyed", ["enemy_type", "wave"])
	lib.add_event(EVENT_ENEMY_ESCAPED, "Enemy escapes", ["enemy_type", "wave"])
	lib.add_event(EVENT_WAVE_DESTROYED, "Wave destroyed", ["wave"])
	lib.add_event(EVENT_WAVE_ESCAPED, "Wave escapes", ["wave"])
	lib.add_event(EVENT_PLAYER_HIT, "Player is hit")
	lib.add_event(EVENT_EVERY_SECOND, "Every second", ["seconds"])
	lib.add_event(EVENT_LEVEL_COMPLETE, "Level complete")
	lib.add_condition("enemy_type_is", "Enemy is", {"type": {"type": "enum", "values": types}})
	# "wave" params name a wave of this game; ArcadeFormat checks that it exists.
	lib.add_condition("wave_is", "Wave is", {"wave": {"type": "wave"}})
	lib.add_condition("score_at_least", "Score at least", {"amount": {"type": "int", "min": 0, "max": 9999999}})
	lib.add_condition("lives_at_most", "Lives at most", {"amount": {"type": "int", "min": 0, "max": 99}})
	lib.add_action("add_score", "Add score", {"amount": {"type": "int", "min": -100000, "max": 100000}})
	lib.add_action("add_lives", "Add lives", {"amount": {"type": "int", "min": -9, "max": 9}})
	lib.add_action("add_multiplier", "Add to score multiplier", {"value": {"type": "float", "min": -10.0, "max": 10.0}})
	lib.add_action("reset_multiplier", "Reset score multiplier")
	lib.add_action("set_multiplier", "Set score multiplier", {"value": {"type": "float", "min": 0.0, "max": 10.0}})
	lib.add_action("spawn_enemy", "Spawn enemy", {
		"type": {"type": "enum", "values": types},
		"x": {"type": "int", "min": 8, "max": 232},
	})
	lib.add_action("show_message", "Show message", {"text": {"type": "string"}})
	lib.add_action("win_game", "Win the game")
	lib.add_action("lose_game", "Lose the game")
	# Music triggers. "section" params name a section of the game's song; ArcadeFormat checks it.
	lib.add_action("play_music_section", "Play music section", {"section": {"type": "section", "default": "boss"}})
	lib.add_action("stop_music", "Stop the music")
	lib.add_action("set_music_speed", "Set music speed (%)", {"percent": {"type": "int", "min": 50, "max": 200, "default": 125}})
	_library = lib
	return lib
