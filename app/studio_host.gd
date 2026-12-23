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

## Greys out the Pinball tab. GameCrafters: Arcade on the web shows it as an
## upcoming feature until Pinball is released; the pinball build and the
## project run from Godot have it open. Tests set it before the app starts.
var pinball_locked := OS.has_feature("web") and not OS.has_feature("pinball")
var _tabs: TabBar
var _studios: Array[Control] = []
var _current := -1
var _started: Array[int] = []


func _ready() -> void:
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 0)
	add_child(root)
	var bar := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("0a0b18")
	bar.add_theme_stylebox_override("panel", style)
	root.add_child(bar)
	_tabs = TabBar.new()
	_tabs.focus_mode = Control.FOCUS_NONE
	bar.add_child(_tabs)
	var area := Control.new()
	area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(area)
	for entry in STUDIOS:
		_tabs.add_tab(entry[0])
		var studio: Control = load(entry[1]).new()
		studio.set_anchors_preset(Control.PRESET_FULL_RECT)
		studio.visible = false
		studio.process_mode = Node.PROCESS_MODE_DISABLED
		area.add_child(studio)
		_studios.append(studio)
	if pinball_locked:
		_tabs.set_tab_disabled(PINBALL, true)
		_tabs.set_tab_tooltip(PINBALL, "Upcoming feature")
	_tabs.tab_changed.connect(show_studio)
	# The build of GameCrafters: Pinball opens on its own studio.
	show_studio(PINBALL if OS.has_feature("pinball") else 0)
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
	if _tabs.current_tab != index:
		_tabs.current_tab = index
