class_name TrackerStudio
extends Control
## GameCrafters: TrackerStudio. Two pages that share one synth style: Songs (the
## tracker, [TrackerEditor]) and Sounds (short effects and loops, [SoundEditor]).
## The hidden page stops processing, so its keys and audio stay quiet.

var songs: TrackerEditor
var sounds: SoundEditor

var _tabs: TabBar


func _ready() -> void:
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 0)
	add_child(root)
	_tabs = TabBar.new()
	_tabs.focus_mode = Control.FOCUS_NONE
	var strip := PanelContainer.new()
	strip.add_child(_tabs)
	root.add_child(strip)
	var area := Control.new()
	area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(area)
	songs = TrackerEditor.new()
	sounds = SoundEditor.new()
	for page: Array in [["Songs", songs], ["Sounds", sounds]]:
		_tabs.add_tab(page[0])
		page[1].set_anchors_preset(Control.PRESET_FULL_RECT)
		area.add_child(page[1])
	_tabs.tab_changed.connect(show_page)
	show_page(0)


func show_page(index: int) -> void:
	stop_audio()
	for i in 2:
		var page: Control = [songs, sounds][i]
		page.visible = i == index
		page.process_mode = Node.PROCESS_MODE_INHERIT if i == index else Node.PROCESS_MODE_DISABLED
	if _tabs.current_tab != index:
		_tabs.current_tab = index


func has_unsaved() -> bool:
	return songs.dirty or sounds.dirty


## The host calls this when another studio is shown.
func stop_audio() -> void:
	songs.stop_audio()
	sounds.stop_audio()
