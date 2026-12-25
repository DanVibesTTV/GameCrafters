class_name MuteButton
extends PixelButton
## A small button that mutes one audio bus of a game: its music or its sounds
## (see default_bus_layout.tres).

const PICTURES := {
	&"Music": ["...#####", "...#####", "...#...#", "...#...#", "...#...#", ".###.###", "####.###", ".##...#."],
	&"Sounds": ["...#....", "..##..#.", "####.#.#", "####...#", "####...#", "####.#.#", "..##..#.", "...#...."],
}
const TIPS := {&"Music": "Music", &"Sounds": "Sounds"}

var _bus: StringName


func _init(bus: StringName) -> void:
	super()
	_bus = bus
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


func _picture() -> Array:
	return PICTURES[_bus]


func _color() -> Color:
	return Color(1, 1, 1, 0.35) if button_pressed else super()


func _draw() -> void:
	super()
	if button_pressed:
		for i in 10:
			draw_rect(Rect2(_corner() + Vector2(i - 1, 8 - i) * _pixel(), Vector2.ONE * _pixel()), Color("ff5d6c"))
