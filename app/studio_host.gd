extends Control
## The browser app: GameCrafters studios side by side, one visible at a time.
## Arcade and Pinball are where games are built; PixelStudio draws the
## sprites and TrackerStudio makes the songs and sounds they use.
## Hidden studios stop processing, so their keys and audio stay quiet.

const STUDIOS := [
	["Arcade", "res://studios/arcade/editor/arcade_editor.gd"],
	["TrackerStudio", "res://studios/tracker/editor/tracker_studio.gd"],
	["PixelStudio", "res://studios/pixel/editor/pixel_editor.gd"],
	["Pinball", "res://studios/pinball/editor/pinball_editor.gd"],
]

## Where Pinball is in STUDIOS.
const PINBALL := 3

## Greys out the Pinball button. GameCrafters: Arcade on the web shows it as an
## upcoming feature until Pinball is released; the pinball build and the
## project run from Godot have it open. Tests set it before the app starts.
var pinball_locked := OS.has_feature("web") and not OS.has_feature("pinball")
## GameCrafters: Pinball leaves arcade games to GameCrafters: Arcade, which has a
## page and saved games of its own. Its button opens that page.
var arcade_elsewhere := Edition.pinball
var _studio_buttons: Array[Button]
var _studios: Array[Control] = []
var _current := -1
var _started: Array[int] = []


func _ready() -> void:
	theme = StudioTheme.new()
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 0)
	add_child(root)
	var header := PanelContainer.new()
	header.add_theme_stylebox_override("panel", StudioTheme.box("10182b", "", 0))
	root.add_child(header)
	var layout := HBoxContainer.new()
	layout.add_theme_constant_override("separation", 12)
	header.add_child(layout)
	layout.add_child(_switcher())
	var slot := MarginContainer.new()
	slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slot.add_theme_constant_override("margin_right", 6)
	layout.add_child(slot)
	var area := Control.new()
	area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(area)
	for entry in STUDIOS:
		var studio: Control = load(entry[1]).new()
		studio.set_anchors_preset(Control.PRESET_FULL_RECT)
		studio.visible = false
		studio.process_mode = Node.PROCESS_MODE_DISABLED
		area.add_child(studio)
		_studios.append(studio)
		if studio is TrackerStudio:
			studio.songs.document_bar.mount(slot, studio.songs, _branding())
			studio.sounds.document_bar.mount(slot, studio.sounds, _branding())
		else:
			studio.document_bar.mount(slot, studio, _branding())
	if pinball_locked:
		_studio_buttons[PINBALL].disabled = true
		_studio_buttons[PINBALL].tooltip_text = "Upcoming feature"
	# The build of GameCrafters: Pinball opens on its own studio.
	show_studio(PINBALL if Edition.pinball else 0)
	var problem := WebStorage.problem()
	if problem != "":
		var notice := AcceptDialog.new()
		notice.title = "Your work can't be saved here"
		notice.dialog_text = problem
		notice.dialog_autowrap = true
		add_child(notice)
		# After the first frame, on top of the welcome dialog.
		notice.popup_centered.call_deferred(Vector2i(460, 0))


func _process(_delta: float) -> void:
	WebStorage.set_unsaved(_studios.any(func(s): return s.has_unsaved()))


func show_studio(index: int) -> void:
	if index == _current:
		return
	if _current >= 0:
		var old := _studios[_current]
		if old.has_method("studio_hidden"):
			old.studio_hidden()
		if old.has_method("stop_audio"):
			old.stop_audio()
		old.visible = false
		old.process_mode = Node.PROCESS_MODE_DISABLED
	_current = index
	var studio := _studios[index]
	studio.process_mode = Node.PROCESS_MODE_INHERIT
	studio.visible = true
	if studio.has_method("studio_shown"):
		studio.studio_shown()
	# Game studios bring back the player's last design when they are first seen.
	if not index in _started and studio.has_method("start_session"):
		_started.append(index)
		studio.start_session()
	_studio_buttons[index].button_pressed = true


func _open_arcade_page() -> void:
	if not Edition.open_page(Edition.ARCADE_PAGE):
		_studio_buttons[0].tooltip_text = "Your browser blocked the new tab. Visit %s" % Edition.ARCADE_PAGE.trim_prefix("https://")


func _branding() -> Control:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 6)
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
	return line


func _switcher() -> Control:
	var panel := PanelContainer.new()
	var bg := StudioTheme.box("10182b", "", 0)
	bg.border_width_right = 1
	bg.border_color = Color("35435b")
	bg.content_margin_left = 12
	bg.content_margin_right = 12
	bg.content_margin_top = 4
	bg.content_margin_bottom = 4
	panel.add_theme_stylebox_override("panel", bg)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	panel.add_child(grid)
	var group := ButtonGroup.new()
	_studio_buttons.resize(STUDIOS.size())
	var tips := ["Build an arcade game", "Make music and sounds for any game", "Draw sprites for any game", "Build a pinball table"]
	for row in 2:
		var accent := StudioTheme.CYAN if row == 0 else StudioTheme.LILAC
		var heading := Label.new()
		heading.text = "GAME BUILDERS" if row == 0 else "SHARED TOOLS"
		heading.custom_minimum_size.x = 119
		heading.add_theme_font_size_override("font_size", 13)
		heading.add_theme_color_override("font_color", accent)
		grid.add_child(heading)
		for index: int in ([0, PINBALL] if row == 0 else [1, 2]):
			var button := Button.new()
			button.text = STUDIOS[index][0]
			button.tooltip_text = tips[index]
			button.focus_mode = Control.FOCUS_NONE
			var link := index == 0 and arcade_elsewhere
			button.toggle_mode = not link
			button.button_group = null if link else group
			button.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
			button.pressed.connect(_open_arcade_page if link else show_studio.bind(index))
			if link:
				button.tooltip_text = "GameCrafters: Arcade has a page of its own. Opens in a new tab."
			button.custom_minimum_size = Vector2(151, 30)
			button.icon = _nav_icon(index, accent)
			button.alignment = HORIZONTAL_ALIGNMENT_LEFT
			button.add_theme_font_size_override("font_size", 15)
			button.add_theme_constant_override("h_separation", 9)
			button.add_theme_color_override("font_pressed_color", accent)
			button.add_theme_color_override("font_hover_pressed_color", accent)
			for state in ["normal", "hover", "disabled", "pressed", "hover_pressed"]:
				var style := StudioTheme.box("1c2840", "2b3a56")
				if state == "hover":
					style = StudioTheme.box("263852", "547198")
				elif state == "disabled":
					style = StudioTheme.box("171e30", "232c40")
				elif state != "normal":
					style = StudioTheme.box("163c4e" if row == 0 else "382e59", accent.to_html(false))
					style.border_width_left = 4
				style.content_margin_left = 12
				style.content_margin_right = 6
				button.add_theme_stylebox_override(state, style)
			grid.add_child(button)
			_studio_buttons[index] = button
	return panel


func _nav_icon(id: int, accent: Color) -> Texture2D:
	var pixels = [
		["..####..", ".######.", ".#....#.", ".######.", "..####..", ".#.####.", "########", ".#....#."],
		[".....#..", "..#..#..", "..#.##..", "#.#.##.#", "#.#.##.#", "..#.##..", "..#..#..", ".....#.."],
		["......#.", ".....#.#", "....#.#.", "...###..", "..###...", ".###....", ".##.....", "##......"],
		["...##...", "..####..", "..####..", "...##...", "........", "##....##", ".##..##.", "..#..#.."]][id]
	var tex = Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for y in 8:
		for x in 8:
			if pixels[y][x] == "#":
				tex.fill_rect(Rect2i(2 * x, 2 * y, 2, 2), accent)
	return ImageTexture.create_from_image(tex)
