class_name PinballBlocks
extends RefCounted
## The rule blocks of the pinball studio, and its sound moments.

const EVENT_GAME_START := "game_start"
const EVENT_BALL_LAUNCHED := "ball_launched"
const EVENT_BUMPER := "bumper_hit"
const EVENT_SLING := "sling_hit"
const EVENT_TARGET := "target_hit"
const EVENT_ROLLOVER := "rollover"
const EVENT_HOLE := "hole_entered"
const EVENT_RAMP := "ramp_made"
const EVENT_ONE_WAY := "one_way_passed"
const EVENT_LAYER_HOLE := "layer_hole"
const EVENT_FELL := "fell_down"
const EVENT_SPINNER := "spinner_turned"
const EVENT_MAGNET := "magnet_caught"
const EVENT_LEFT := "left_pressed"
const EVENT_RIGHT := "right_pressed"
const EVENT_TIMER := "timer_done"
const EVENT_NUDGED := "nudged"
const EVENT_WARNING := "tilt_warning"
const EVENT_TILTED := "tilted"
const EVENT_GROUP := "group_complete"
const EVENT_BALL_LOST := "ball_lost"
const EVENT_EVERY_SECOND := "every_second"

const VALUE_LABELS := {
	"now": "Right away", "beat": "At the next beat", "bar": "At the next bar", "pattern": "At the pattern's end",
	"next": "Forward", "back": "Backward",
}

## Moments of the game that can have a sound: id -> label.
const SOUND_MOMENTS := {
	"flipper": "Flipper moves", "launched": "Ball is launched", "bumper_hit": "Bumper hit", "sling_hit": "Slingshot hit",
	"target_hit": "Target hit", "rollover": "Rollover", "hole_entered": "Ball falls in a hole", "hole_left": "Hole throws the ball out",
	"teleported": "Ball comes out of another hole", "spinner_turned": "Spinner turns", "magnet_caught": "Magnet holds a ball",
	"ramp_made": "Ramp made", "one_way_passed": "Ball passes a one-way wall", "layer_hole": "Ball drops through a layer hole", "fell_down": "Ball rolls off the upper floor", "timer_done": "Timer runs out", "group_complete": "Group complete", "nudged": "Table is nudged", "tilt_warning": "Tilt warning", "tilted": "Tilt", "ball_saved": "Ball saved", "extra_ball": "Extra ball", "ball_lost": "Ball lost",
	"win": "Game won", "lose": "Game over",
}
const DEFAULT_SOUNDS := {
	"flipper": "builtin-flipper", "launched": "builtin-plunger", "bumper_hit": "builtin-pop-bumper", "sling_hit": "builtin-slingshot",
	"target_hit": "builtin-hit", "rollover": "builtin-chime", "hole_entered": "builtin-shield-down", "hole_left": "builtin-laser",
	"teleported": "builtin-power-up", "spinner_turned": "builtin-clank", "magnet_caught": "builtin-heavy-laser",
	"ramp_made": "builtin-coin", "layer_hole": "builtin-shield-down", "group_complete": "builtin-power-up", "nudged": "builtin-plunger", "tilt_warning": "builtin-alarm", "tilted": "builtin-shield-down", "ball_saved": "builtin-heal", "extra_ball": "builtin-coin", "ball_lost": "builtin-ball-lost",
	"win": "builtin-level-won", "lose": "builtin-game-over",
}

static var _library: BlockLibrary


static func value_label(value) -> String:
	return VALUE_LABELS.get(value, String(value).capitalize())


## "part", "lamp", "colored", "hole", "magnet" and "group" params name a part, a part
## that can be lit, one with a color rules can change, and so on, of this table. [PinballFormat] checks that they exist. "timer" params
## are names that the player makes up.
static func library() -> BlockLibrary:
	if _library:
		return _library
	var lib := BlockLibrary.new("pinball")
	var part := ["part", "group"]
	var state := {"type": "enum", "values": ["lit", "blinking", "off"], "default": "lit"}
	var color := {"type": "enum", "values": PinballParts.COLORS.keys(), "default": "red"}
	var timer := {"type": "timer", "default": "Timer 1"}
	lib.add_event(EVENT_BUMPER, "Bumper is hit", part)
	lib.add_event(EVENT_SLING, "Slingshot is hit", part)
	lib.add_event(EVENT_TARGET, "Target is hit", part)
	lib.add_event(EVENT_ROLLOVER, "Ball rolls over a rollover", part)
	lib.add_event(EVENT_HOLE, "Ball falls in a hole", part)
	lib.add_event(EVENT_RAMP, "Ball makes a ramp", part)
	lib.add_event(EVENT_ONE_WAY, "Ball passes a one-way wall", part)
	lib.add_event(EVENT_LAYER_HOLE, "Ball drops through a layer hole", part)
	lib.add_event(EVENT_FELL, "Ball rolls off the upper floor")
	lib.add_event(EVENT_SPINNER, "Spinner turns", part)
	lib.add_event(EVENT_MAGNET, "Magnet holds a ball", part)
	lib.add_event(EVENT_LEFT, "Left flipper button is pressed")
	lib.add_event(EVENT_RIGHT, "Right flipper button is pressed")
	lib.add_event(EVENT_NUDGED, "Table is nudged")
	lib.add_event(EVENT_WARNING, "Tilt warning")
	lib.add_event(EVENT_TILTED, "Table tilts")
	lib.add_event(EVENT_TIMER, "Timer runs out", ["timer"])
	lib.add_event(EVENT_GROUP, "All of a group is lit", ["group"])
	lib.add_event(EVENT_BALL_LAUNCHED, "Ball is launched")
	lib.add_event(EVENT_BALL_LOST, "Ball is lost")
	lib.add_event(EVENT_GAME_START, "Game starts")
	lib.add_event(EVENT_EVERY_SECOND, "Every second")
	lib.add_condition("part_is", "Part is", {"part": {"type": "part"}}, "part")
	lib.add_condition("group_is", "Group is", {"group": {"type": "group"}}, "group")
	lib.add_condition("timer_is", "Timer is", {"timer": timer}, "timer")
	lib.add_condition("timer_running", "Timer is running", {"timer": timer})
	lib.add_condition("light_is", "Light is", {"part": {"type": "lamp"}, "state": state})
	lib.add_condition("group_lit", "Whole group is lit", {"group": {"type": "group"}})
	lib.add_condition("color_is", "Color is", {"part": {"type": "colored"}, "color": color})
	lib.add_condition("magnet_on", "Magnet is on", {"magnet": {"type": "magnet"}})
	lib.add_condition("score_at_least", "Score at least", {"amount": {"type": "int", "min": 0, "max": 999999999, "default": 10000}})
	lib.add_condition("balls_in_play", "Balls in play at least", {"amount": {"type": "int", "min": 1, "max": 5, "default": 2}})
	lib.add_condition("balls_left", "Balls left at most", {"amount": {"type": "int", "min": 0, "max": 9, "default": 1}})
	lib.add_condition("chance", "Random chance (%)", {"percent": {"type": "int", "min": 1, "max": 100, "default": 25}})
	lib.add_action("add_score", "Add score", {"amount": {"type": "int", "min": -1000000, "max": 1000000, "default": 100}})
	lib.add_action("add_score_var", "Add variable to score", {"var": {"type": "string"}, "times": {"type": "float", "min": -1000000.0, "max": 1000000.0, "default": 1.0}})
	lib.add_action("add_multiplier", "Add to score multiplier", {"value": {"type": "float", "min": -10.0, "max": 10.0}})
	lib.add_action("reset_multiplier", "Reset score multiplier")
	lib.add_action("set_light", "Set light", {"part": {"type": "lamp"}, "state": state})
	lib.add_action("set_group", "Set all lights of group", {"group": {"type": "group"}, "state": state})
	lib.add_action("light_next", "Light the next in group", {"group": {"type": "group"}})
	lib.add_action("cycle_group", "Cycle lights of group", {"group": {"type": "group"}, "direction": {"type": "enum", "values": ["next", "back"], "default": "next"}})
	lib.add_action("reset_group", "Reset group", {"group": {"type": "group"}})
	lib.add_action("set_color", "Set color", {"part": {"type": "colored"}, "color": color})
	lib.add_action("set_magnet", "Switch magnet", {"magnet": {"type": "magnet"}, "state": {"type": "enum", "values": ["on", "off"], "default": "on"}})
	lib.add_action("set_exit", "Set exit of hole", {"hole": {"type": "hole"}, "exit": {"type": "hole"}})
	lib.add_action("start_timer", "Start timer", {"timer": timer, "seconds": {"type": "float", "min": 0.1, "max": 600.0, "default": 10.0}})
	lib.add_action("stop_timer", "Stop timer", {"timer": timer})
	lib.add_action("add_ball", "Add a ball (multiball)", {"count": {"type": "int", "min": 1, "max": 4, "default": 1}})
	lib.add_action("extra_ball", "Give an extra ball")
	lib.add_action("save_ball", "Save lost balls for (seconds)", {"seconds": {"type": "int", "min": 1, "max": 60, "default": 10}})
	lib.add_action("show_message", "Show message", {"text": {"type": "string"}})
	lib.add_action("win_game", "Win the game")
	lib.add_action("end_game", "End the game")
	lib.add_action("play_music_section", "Play music section", {
		"section": {"type": "section", "default": "boss"},
		"switch": {"type": "enum", "values": MusicPlayer.SWITCH_TIMES, "default": "bar"},
	})
	lib.add_action("stop_music", "Stop the music")
	lib.add_action("set_music_speed", "Set music speed (%)", {"percent": {"type": "int", "min": 50, "max": 200, "default": 125}})
	lib.add_action("play_sound", "Play sound", {"sound": {"type": "sound", "default": "builtin-alarm"}})
	_library = lib
	return lib
