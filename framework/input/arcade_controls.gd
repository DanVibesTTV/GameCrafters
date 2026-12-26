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
	"arcade_jump": [KEY_X, KEY_K],
	"arcade_special": [KEY_C, KEY_L],
	"arcade_bag": [KEY_I],
	"arcade_pause": [KEY_ESCAPE, KEY_P],
	"arcade_nudge_left": [KEY_Q],
	"arcade_nudge_right": [KEY_E],
}
const PAD_BUTTONS := {
	"arcade_left": JOY_BUTTON_DPAD_LEFT,
	"arcade_right": JOY_BUTTON_DPAD_RIGHT,
	"arcade_up": JOY_BUTTON_DPAD_UP,
	"arcade_down": JOY_BUTTON_DPAD_DOWN,
	"arcade_fire": JOY_BUTTON_A,
	"arcade_jump": JOY_BUTTON_B,
	"arcade_special": JOY_BUTTON_X,
	"arcade_bag": JOY_BUTTON_Y,
	"arcade_pause": JOY_BUTTON_START,
	"arcade_nudge_left": JOY_BUTTON_LEFT_SHOULDER,
	"arcade_nudge_right": JOY_BUTTON_RIGHT_SHOULDER,
}
## The left stick moves like the direction buttons: action -> [axis, direction].
const PAD_STICK := {
	"arcade_left": [JOY_AXIS_LEFT_X, -1.0],
	"arcade_right": [JOY_AXIS_LEFT_X, 1.0],
	"arcade_up": [JOY_AXIS_LEFT_Y, -1.0],
	"arcade_down": [JOY_AXIS_LEFT_Y, 1.0],
}
const STICK_DEADZONE := 0.35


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
		if PAD_STICK.has(action):
			var stick := InputEventJoypadMotion.new()
			stick.axis = PAD_STICK[action][0]
			stick.axis_value = PAD_STICK[action][1]
			InputMap.action_add_event(action, stick)


## Snapshot of the controls for one simulation tick. "aim_x" and "aim_y" are the
## right stick, for games that aim apart from moving.
static func read_controls() -> Dictionary:
	var aim := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if aim.length() < STICK_DEADZONE:
		aim = Vector2.ZERO
	return {
		"x": Input.get_axis("arcade_left", "arcade_right"),
		"y": Input.get_axis("arcade_up", "arcade_down"),
		"fire": Input.is_action_pressed("arcade_fire"),
		"jump": Input.is_action_pressed("arcade_jump"),
		"special": Input.is_action_pressed("arcade_special"),
		"bag": Input.is_action_pressed("arcade_bag"),
		"aim_x": aim.x,
		"aim_y": aim.y,
	}


## Where the mouse is on a game screen that [param shown] shows centred and with
## its proportions kept, for GameRuntime hosts: {"pos", "fire"}, or {} off it.
static func pointer_on(shown: TextureRect) -> Dictionary:
	if shown.texture == null or shown.size.x < 1.0 or shown.size.y < 1.0:
		return {}
	var screen := shown.texture.get_size()
	var scale := minf(shown.size.x / screen.x, shown.size.y / screen.y)
	var mouse := shown.get_local_mouse_position()
	var on_it := Rect2(Vector2.ZERO, shown.size).has_point(mouse)
	return {"pos": (mouse - (shown.size - screen * scale) / 2.0) / scale,
		"fire": on_it and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)}
