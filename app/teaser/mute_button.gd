class_name MuteButton
extends Button
## A small button that mutes one audio bus of a game: its music or its sounds
## (see default_bus_layout.tres).

const PICTURES := {
	&"Music": ["...#####", "...#####", "...#...#", "...#...#", "...#...#", ".###.###", "####.###", ".##...#."],
	&"Sounds": ["...#....", "..##..#.", "####.#.#", "####...#", "####...#", "####.#.#", "..##..#.", "...#...."],
}
const TIPS := {&"Music": "Music", &"Sounds": "Sounds"}

var _bus: StringName


func _init(bus: StringName) -> void:
	_bus = bus
	toggle_mode = true
	# Or Space would press it in the middle of a game.
	focus_mode = Control.FOCUS_NONE
	flat = true
	action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	toggled.connect(func(_on): _apply())
	_apply()


func is_muted() -> bool:
	return button_pressed


func set_muted(muted: bool) -> void:
	set_pressed_no_signal(muted)
	_apply()


func _apply() -> void:
	AudioServer.set_bus_mute(AudioServer.get_bus_index(_bus), button_pressed)
	tooltip_text = "%s %s" % [TIPS[_bus], "off" if button_pressed else "on"]
	queue_redraw()


func _draw() -> void:
	# Whole pixels, with room around the picture so it is easy to hit.
	var pixel := maxf(1.0, floorf(size.x / 14.0))
	var corner := ((size - Vector2.ONE * 8.0 * pixel) / 2.0).floor()
	var color := Color(1, 1, 1, 0.35 if button_pressed else (1.0 if is_hovered() else 0.75))
	for y in 8:
		for x in 8:
			if PICTURES[_bus][y][x] == "#":
				draw_rect(Rect2(corner + Vector2(x, y) * pixel, Vector2.ONE * pixel), color)
	if button_pressed:
		for i in 10:
			draw_rect(Rect2(corner + Vector2(i - 1, 8 - i) * pixel, Vector2.ONE * pixel), Color("ff5d6c"))
