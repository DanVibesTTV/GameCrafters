class_name DepthButton
extends PixelButton
## Switches a pinball table between its 3D view and the flat one. Shows the view
## it leads to. Pressed is flat.

const TO_FLAT := ["........", "###.##..", "..#.#.#.", "###.#.#.", "#...#.#.", "###.##..", "........", "........"]
const TO_3D := ["........", "###.##..", "..#.#.#.", ".##.#.#.", "..#.#.#.", "###.##..", "........", "........"]


func _init() -> void:
	super()
	toggled.connect(func(_on): _apply())
	_apply()


## Without telling anyone, for a stored choice.
func set_flat_view(on: bool) -> void:
	set_pressed_no_signal(on)
	_apply()


func _apply() -> void:
	tooltip_text = "Show in 3D (V)" if button_pressed else "Show flat (V)"
	queue_redraw()


func _picture() -> Array:
	return TO_3D if button_pressed else TO_FLAT
