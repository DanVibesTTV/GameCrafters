class_name ArcadeControls
extends RefCounted
## Shared input service. Registers the arcade control actions (keyboard and
## gamepad), so every runtime reads the same named actions and the
## simulator can later map cabinet controls onto them.

const ACTIONS := {
	"arcade_left": [KEY_LEFT, KEY_A],
	"arcade_right": [KEY_RIGHT, KEY_D],
	"arcade_up": [KEY_UP, KEY_W],
	"arcade_down": [KEY_DOWN, KEY_S],
	"arcade_fire": [KEY_SPACE, KEY_J],
	"arcade_pause": [KEY_ESCAPE, KEY_P],
}
const PAD_BUTTONS := {
	"arcade_left": JOY_BUTTON_DPAD_LEFT,
	"arcade_right": JOY_BUTTON_DPAD_RIGHT,
	"arcade_up": JOY_BUTTON_DPAD_UP,
	"arcade_down": JOY_BUTTON_DPAD_DOWN,
	"arcade_fire": JOY_BUTTON_A,
	"arcade_pause": JOY_BUTTON_START,
}


static func register_actions() -> void:
	for action in ACTIONS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for key in ACTIONS[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)
		var pad := InputEventJoypadButton.new()
		pad.button_index = PAD_BUTTONS[action]
		InputMap.action_add_event(action, pad)


## Snapshot of the controls for one simulation tick.
static func read_controls() -> Dictionary:
	return {
		"x": Input.get_axis("arcade_left", "arcade_right"),
		"y": Input.get_axis("arcade_up", "arcade_down"),
		"fire": Input.is_action_pressed("arcade_fire"),
	}
