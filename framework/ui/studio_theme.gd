class_name StudioTheme
extends Theme
## A shared editor theme. Keep Godot's control metrics, including the space
## for option arrows. Local overrides (e.g. palette swatches) take precedence.

const CYAN := Color("69e5ed")
const LILAC := Color("c6afff")
const GOLD := Color("ffcd73")
const MUTED := Color("acbad4")


static func box(fill: String, edge := "", radius := 4) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(fill)
	style.set_corner_radius_all(radius)
	if edge != "":
		style.border_color = Color(edge)
		style.set_border_width_all(1)
	return style


func _skin(type: StringName, state: StringName, style: StyleBoxFlat, base: StringName = &"") -> void:
	var original := ThemeDB.get_default_theme().get_stylebox(state, type if base == &"" else base)
	for side in 4:
		style.set_content_margin(side, original.get_margin(side))
	set_stylebox(state, type, style)


func _primary(type: StringName, fill: String) -> void:
	set_type_variation(type, "Button")
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		var style := box(fill)
		if state == "hover":
			style.bg_color = style.bg_color.lightened(0.2)
		elif state != "normal":
			style.bg_color = style.bg_color.darkened(0.12)
		_skin(type, state, style, "Button")
		set_color("font_color" if state == "normal" else "font_" + state + "_color", type, Color("081422"))


func _init() -> void:
	_skin("PanelContainer", "panel", box("141b2e", "", 0))
	for type in ["Button", "OptionButton"]:
		var field: bool = type == "OptionButton"
		_skin(type, "normal", box("101729", "34425c") if field else box("1d2940", "30405a"))
		_skin(type, "hover", box("263852", "547198"))
		_skin(type, "disabled", box("151d31"))
		for state in ["pressed", "hover_pressed"]:
			var selected := box("174358", "55c7d5")
			selected.border_width_left = 4
			_skin(type, state, selected)
		set_color("font_color", type, Color("e1e9fa"))
		set_color("font_disabled_color", type, Color("8997b2"))
		set_color("font_pressed_color", type, Color("b8ffff"))
	# Avoid inheriting the tool selection fill on ordinary checkmarks.
	for state in ["normal", "pressed", "hover", "hover_pressed", "disabled"]:
		set_stylebox(state, "CheckBox", ThemeDB.get_default_theme().get_stylebox(state, "CheckBox"))
	_primary("StudioPlay", "6ae6e1")
	_primary("StudioStop", "ffb68e")
	_skin("LineEdit", "normal", box("0e1526", "32435e"))
	for state in ["selected", "selected_focus"]:
		_skin("ItemList", state, box("184457", "4a9fb8"))
	set_color("font_color", "ItemList", Color("c4d2ec"))
	for type in ["VScrollBar", "HScrollBar"]:
		_skin(type, "grabber", box("45587a"))
	_skin("TabBar", "tab_hovered", box("1f314a"))
	for state in ["tab_unselected", "tab_disabled"]:
		_skin("TabBar", state, box("101626", "", 0))
	var active := box("17384b", "", 0)
	active.border_color = CYAN
	active.border_width_bottom = 3
	_skin("TabBar", "tab_selected", active)
	set_color("font_selected_color", "TabBar", CYAN)
	set_color("font_unselected_color", "TabBar", Color("bbc7df"))
