class_name StudioBar
extends VBoxContainer
## Each editor owns its document controls. In the app their parent is the
## header, so mirror the editor's visibility (including Songs vs Sounds).

var title := Label.new()
var actions := HBoxContainer.new()


func _init() -> void:
	add_theme_constant_override("separation", 0)
	var line := HBoxContainer.new()
	line.custom_minimum_size.y = 31
	line.add_theme_constant_override("separation", 6)
	add_child(line)
	title.clip_text = true
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_color_override("font_color", Color("d4dff4"))
	line.add_child(title)
	var icon := TextureRect.new()
	icon.texture = preload("res://app/branding/icon.png")
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size.x = 27
	line.add_child(icon)
	var brand := Label.new()
	brand.text = "GAMECRAFTERS"
	brand.add_theme_font_override("font", preload("res://app/intro/VT323-Regular.ttf"))
	brand.add_theme_font_size_override("font_size", 25)
	brand.add_theme_color_override("font_color", Color("c8daff"))
	line.add_child(brand)
	var panel := PanelContainer.new()
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	actions.alignment = BoxContainer.ALIGNMENT_END
	margin.add_child(actions)
	panel.add_child(margin)
	add_child(panel)


func mount(slot: Control, editor: Control) -> void:
	reparent(slot, false)
	visible = editor.is_visible_in_tree()
	editor.visibility_changed.connect(func(): visible = editor.is_visible_in_tree())


func finish() -> StudioBar:
	for child in actions.get_children():
		if child is Button and child.theme_type_variation == &"":
			child.flat = true
	return self
