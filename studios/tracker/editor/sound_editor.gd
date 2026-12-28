class_name SoundEditor
extends Control
## TrackerStudio's Sounds page: short effects (shots, hits, explosions) and
## loops (wind, engines) made from the same kind of waves as the songs.
##
## Pick a pre-made sound as a starting point, move the sliders, and hear every
## change. A recording (WAV, MP3, OGG) works too: trim it on the waveform and
## set its volume, pitch and fades. Saved sounds show up in the Arcade editor's Sounds panel.

const STUDIO_NAME := "TrackerStudio"
const MAX_UNDO := 100
## How far "Change it a bit" moves a slider at most, as a part of its range.
const NUDGE := 0.08

var sound: Dictionary
var dirty := false

var _preview: SoundPreview
var _view: SoundView
var document_bar := StudioBar.new()
var _title_label: Label
var _status: Label
var _title_edit: LineEdit
var _wave_pick: OptionButton
var _loop_check: CheckBox
var _auto_play: CheckBox
var _play_button: Button
var _list: Tree
var _sliders := {}
var _values := {}
## PARAMS key or setting -> its controls, and group -> [heading, grid].
var _rows := {}
var _groups := {}
var _change_button: Button
## The recording whose samples are on the waveform, and those samples.
var _shown_recording := ""
var _shown_samples := PackedByteArray()
var _help: SoundHelp
var _confirm: ConfirmationDialog
var _file_dialog: FileDialog
var _undo: Array = []
var _redo: Array = []
var _js_import_callback  # JavaScriptObject, kept alive while the browser file picker is open


func _ready() -> void:
	_preview = SoundPreview.new()
	add_child(_preview)
	_build_ui()
	_open_sound(BuiltinSounds.by_id("builtin-laser"), "Opened the pre-made sound \"Laser\". Press Space to hear it, then move the sliders.", true)


func stop_audio() -> void:
	if _preview:
		_preview.stop_sound()


# --- Sound -------------------------------------------------------------------------

## Opens a sound. A pre-made one opens as an editable copy with its own id.
func _open_sound(p_sound: Dictionary, status: String, as_copy: bool) -> void:
	var result := SoundFormat.prepare(p_sound)
	if not result.ok():
		_set_status("Could not open the sound: %s" % " ".join(result.errors))
		return
	if as_copy:
		result.document["sound_id"] = SoundFormat.new_id()
		result.document["author"] = ""
	_show_sound(result.document, status)


func _show_sound(p_sound: Dictionary, status: String) -> void:
	sound = p_sound
	_undo.clear()
	_redo.clear()
	stop_audio()
	_load_into_ui()
	dirty = false
	_refresh_title()
	_set_status(status)


func _load_into_ui() -> void:
	_title_edit.text = sound["title"]
	_wave_pick.select(SoundFormat.WAVES.find(sound["wave"]))
	_loop_check.set_pressed_no_signal(sound["loop"])
	var used := _used_params()
	for key in _sliders:
		if used.has(key):
			_sliders[key].set_value_no_signal(float(sound[key]))
		for control: Control in _rows[key]:
			control.visible = used.has(key)
	var recorded := SoundFormat.is_recording(sound)
	for control: Control in _rows["wave"]:
		control.visible = not recorded
	for group in _groups:
		for control: Control in _groups[group]:
			control.visible = group == "Sound" or used.values().any(func(spec): return spec["group"] == group)
	_change_button.visible = not recorded
	_refresh()


## The sliders this sound has: [constant SoundFormat.PARAMS], or fewer for a recording.
func _used_params() -> Dictionary:
	if not SoundFormat.is_recording(sound):
		return SoundFormat.PARAMS
	var used := SoundFormat.RECORDING_PARAMS.duplicate()
	for key in SoundFormat.USED_BY_RECORDINGS:
		used[key] = SoundFormat.PARAMS[key]
	return used


## Shows the sound as it is now: numbers, waveform, title.
func _refresh() -> void:
	var used := _used_params()
	for key in used:
		_values[key].text = _value_text(key, used[key])
	if SoundFormat.is_recording(sound):
		if sound["recording"] != _shown_recording:
			_shown_recording = sound["recording"]
			_shown_samples = SoundClip.samples(_shown_recording)
		_view.show_recording(_shown_samples, sound["start"], sound["end"], SoundClip.speed(sound))
	else:
		_view.show_samples(SoundRenderer.render_samples(sound))
	_refresh_title()


func _value_text(key: String, spec: Dictionary) -> String:
	var value := float(sound[key])
	if key in ["pitch", "pitch_end"]:
		return SongFormat.note_name(int(value))
	if spec["max"] == 1.0 and not spec.has("unit"):
		return "%d%%" % roundi(value * 100.0)
	return "%s%s" % [snappedf(value, 0.01), " " + spec["unit"] if spec.has("unit") else ""]


func _edited(play: bool) -> void:
	dirty = true
	_refresh()
	if play and _auto_play.button_pressed:
		_preview.play_sound(sound)
	elif _preview.looping != "":
		stop_audio()


func _set_value(key: String, value) -> void:
	if sound[key] == value:
		return
	var dragging: bool = _sliders.has(key) and _sliders[key].has_meta("dragging")
	if not dragging:
		_snapshot()
	sound[key] = value
	_edited(not dragging)


func _trim(start: float, end: float) -> void:
	sound["start"] = start
	sound["end"] = end
	_edited(false)


func _play() -> void:
	_preview.toggle(sound)


## Moves some of the sliders a little: a quick way to a second gunshot or a
## slightly different explosion.
func change_a_bit(rng := RandomNumberGenerator.new()) -> void:
	_snapshot()
	for key in SoundFormat.PARAMS:
		var spec: Dictionary = SoundFormat.PARAMS[key]
		# Parts the sound does not use stay off, and the volume stays put.
		if key == "volume" or rng.randf() > 0.5 or (float(sound[key]) == spec["default"] and spec["default"] in [0.0, 1.0]):
			continue
		var moved: float = float(sound[key]) + rng.randf_range(-NUDGE, NUDGE) * (spec["max"] - spec["min"])
		if spec.has("unit"):
			moved = float(sound[key]) * rng.randf_range(0.7, 1.4)  # times and speeds change by ratio
		sound[key] = clampf(snappedf(moved, spec["step"]), spec["min"], spec["max"])
	_load_into_ui()
	_edited(true)


func _refresh_title() -> void:
	_title_label.text = "%s  ·  %s%s" % [STUDIO_NAME, "* " if dirty else "", sound["title"]]


func _set_status(text: String) -> void:
	_status.text = text


# --- Undo --------------------------------------------------------------------------

func _snapshot() -> void:
	_undo.append(sound.duplicate())
	if _undo.size() > MAX_UNDO:
		_undo.pop_front()
	_redo.clear()


func _undo_step(from: Array, to: Array, what: String) -> void:
	if from.is_empty():
		_set_status("Nothing to %s." % what)
		return
	to.append(sound)
	sound = from.pop_back()
	_load_into_ui()
	_edited(true)
	_set_status("%s." % what.capitalize())


# --- Save, open, export, import --------------------------------------------------------

## Cuts what was trimmed off a long recording, which would not fit in a game.
func _fit_recording() -> void:
	if not SoundFormat.is_recording(sound) or SoundClip.seconds(sound["recording"]) <= SoundClip.MAX_SECONDS:
		return
	_snapshot()
	SoundClip.fit(sound)
	_refresh()


func _save() -> void:
	_fit_recording()
	var errors := SoundFormat.validate(sound)
	if not errors.is_empty():
		_set_status(" ".join(errors))
		return
	var err := SoundLibrary.save(sound)
	if err != OK:
		_set_status("Could not save (error %d)." % err)
		return
	dirty = false
	_refresh_title()
	_rebuild_list()
	_set_status("Saved \"%s\". The %s editor's Sounds panel lists it now, under %s." % [sound["title"], Edition.builder(), "Background, movement" if sound["loop"] else "Game moments"])


## Pre-made sounds by group, then the player's own.
func _rebuild_list() -> void:
	_list.clear()
	var top := _list.create_item()
	var add_group := func(name: String, sounds: Array, builtin: bool):
		var group := _list.create_item(top)
		group.set_text(0, name)
		group.set_selectable(0, false)
		group.set_custom_color(0, Color("5fd3f3"))
		for s in sounds:
			var item := _list.create_item(group)
			item.set_text(0, s["title"])
			item.set_metadata(0, {"sound": s, "builtin": builtin})
	var saved := SoundLibrary.list_saved()
	if not saved.is_empty():
		add_group.call("My sounds", saved, false)
	for group in BuiltinSounds.GROUPS:
		add_group.call(group, BuiltinSounds.in_group(group), true)


func _open_from_list() -> void:
	var item := _list.get_selected()
	if item == null or item.get_metadata(0) == null:
		return
	var entry: Dictionary = item.get_metadata(0)
	_ask_discard(func():
		_open_sound(entry["sound"], "Opened \"%s\"%s." % [entry["sound"]["title"], " as a copy to change" if entry["builtin"] else ""], entry["builtin"])
		_preview.play_sound(sound))


func _new_sound() -> void:
	_open_sound(SoundFormat.new_sound(), "New sound.", false)


func _export() -> void:
	_fit_recording()
	var bytes := SoundLibrary.to_text(sound).to_utf8_buffer()
	_save_file(bytes, SoundFormat.EXTENSION, "application/json")


## A plain audio file, for use outside GameCrafters (a video, for example).
func _export_wav() -> void:
	var path := "user://.sound_export.wav"
	if SoundRenderer.render(sound).save_to_wav(path) != OK:
		_set_status("Could not make the audio file.")
		return
	var bytes := FileAccess.get_file_as_bytes(path)
	DirAccess.remove_absolute(path)
	_save_file(bytes, "wav", "audio/wav")


func _save_file(bytes: PackedByteArray, extension: String, mime: String) -> void:
	var file_name := "%s.%s" % [TrackerEditor._safe_name(sound["title"]), extension]
	if OS.has_feature("web"):
		JavaScriptBridge.download_buffer(bytes, file_name, mime)
		_set_status("Exported %s to your downloads." % file_name)
		return
	_file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_file_dialog.filters = PackedStringArray(["*.%s" % extension])
	_file_dialog.current_file = file_name
	_file_dialog.set_meta("bytes", bytes)
	_file_dialog.popup_centered_ratio(0.6)


func _import() -> void:
	_pick_file([SoundFormat.EXTENSION], "GameCrafters sound")


func _import_audio() -> void:
	_pick_file(SoundClip.AUDIO_EXTENSIONS, "Recordings")


func _pick_file(extensions: Array, what: String) -> void:
	if OS.has_feature("web"):
		_web_pick_file(",".join(extensions.map(func(e): return "." + e)))
		return
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_file_dialog.filters = PackedStringArray(["%s ; %s" % [", ".join(extensions.map(func(e): return "*." + e)), what]])
	_file_dialog.popup_centered_ratio(0.6)


func _on_file_dialog_file(path: String) -> void:
	if _file_dialog.file_mode == FileDialog.FILE_MODE_OPEN_FILE:
		_ask_discard(func(): _import_bytes(FileAccess.get_file_as_bytes(path), path.get_file()))
		return
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		_set_status("Could not write %s." % path)
		return
	f.store_buffer(_file_dialog.get_meta("bytes"))
	f.close()
	_set_status("Exported to %s." % path)


## Opens a file of either kind, whichever button was used.
func _import_bytes(bytes: PackedByteArray, name: String) -> void:
	if not SoundClip.is_audio(bytes) and not name.get_extension().to_lower() in SoundClip.AUDIO_EXTENSIONS:
		_import_text(bytes.get_string_from_utf8(), name)
		return
	var errors := PackedStringArray()
	var clip := SoundClip.import_file(bytes, errors)
	if not errors.is_empty():
		_set_status("Could not open %s: %s" % [name, " ".join(errors)])
		return
	var title := name.get_basename().strip_edges().left(40)
	var status := "Opened %s. Drag the yellow handles to trim it, then save it to use it in a game." % name
	if clip["cut"]:
		status = "Opened the first %d seconds of %s. Drag the yellow handles to choose up to %d seconds." % [SoundClip.MAX_IMPORT_SECONDS, name, SoundClip.MAX_SECONDS]
	elif SoundClip.seconds(clip["recording"]) > SoundClip.MAX_SECONDS:
		status = "Opened %s. A sound can be up to %d seconds long: drag the yellow handles to choose the part." % [name, SoundClip.MAX_SECONDS]
	_show_sound(SoundFormat.new_recording(title if title != "" else "Recording", clip), status)
	dirty = true
	_refresh_title()
	if _auto_play.button_pressed:
		_preview.play_sound(sound)


func _import_text(text: String, name: String) -> void:
	var errors := PackedStringArray()
	var s := SoundLibrary.from_text(text, errors)
	if not errors.is_empty():
		_set_status("Could not open %s: %s" % [name, " ".join(errors)])
		return
	# A pre-made sound someone exported unchanged must not take its id.
	_open_sound(s, "Imported \"%s\". Save to keep it." % s["title"], not BuiltinSounds.by_id(s["sound_id"]).is_empty())
	dirty = true
	_refresh_title()


## Browser file picker (itch.io cannot store player files, so sounds travel as files).
func _web_pick_file(accept: String) -> void:
	_js_import_callback = JavaScriptBridge.create_callback(func(args: Array):
		_ask_discard(func(): _import_bytes(JavaScriptBridge.js_buffer_to_packed_byte_array(args[0]), String(args[1]))))
	JavaScriptBridge.get_interface("window").gcSoundImportCallback = _js_import_callback
	JavaScriptBridge.eval("""
		(function () {
			var input = document.createElement('input');
			input.type = 'file';
			input.accept = %s;
			input.onchange = function () {
				var file = input.files[0];
				if (!file) { return; }
				var reader = new FileReader();
				reader.onload = function () { window.gcSoundImportCallback(reader.result, file.name); };
				reader.readAsArrayBuffer(file);
			};
			input.click();
		})();
	""" % JSON.stringify(accept), true)


func _ask_discard(then: Callable) -> void:
	if not dirty:
		then.call()
		return
	for c in _confirm.confirmed.get_connections():
		_confirm.confirmed.disconnect(c["callable"])
	_confirm.confirmed.connect(then, CONNECT_ONE_SHOT)
	_confirm.popup_centered()


# --- UI construction -------------------------------------------------------------------

func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color("101225")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 0)
	add_child(root)
	root.add_child(_build_top_bar())
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 230
	left.add_child(_heading("Start from"))
	_list = Tree.new()
	_list.hide_root = true
	_list.focus_mode = Control.FOCUS_NONE
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.tooltip_text = "Click a sound to hear it and change it"
	_list.item_selected.connect(_open_from_list)
	left.add_child(_list)
	_rebuild_list()
	body.add_child(_margin(left, 8))
	body.add_child(_margin(_build_main(), 8))
	var status_bar := PanelContainer.new()
	_status = Label.new()
	status_bar.add_child(_margin(_status, 4))
	root.add_child(status_bar)
	_help = SoundHelp.new()
	add_child(_help)
	_confirm = ConfirmationDialog.new()
	_confirm.title = "Unsaved changes"
	_confirm.dialog_text = "This sound has unsaved changes. Discard them?"
	_confirm.ok_button_text = "Discard"
	add_child(_confirm)
	_file_dialog = FileDialog.new()
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.file_selected.connect(_on_file_dialog_file)
	add_child(_file_dialog)


func _build_top_bar() -> Control:
	var row := document_bar.actions
	_title_label = document_bar.title
	row.add_child(_button("New", func(): _ask_discard(_new_sound), "Start from a plain beep"))
	row.add_child(_button("Save", _save, "Save this sound (Ctrl+S). Saved sounds can be used in games."))
	row.add_child(VSeparator.new())
	row.add_child(_button("Export file", _export, "Download this sound as a .gwsound file to share"))
	row.add_child(_button("Export WAV", _export_wav, "Download it as an ordinary audio file"))
	row.add_child(_button("Import file", _import, "Open a .gwsound file someone shared"))
	row.add_child(_button("Import audio", _import_audio, "Use a recording as a sound: a WAV, MP3 or OGG file, up to %d seconds of it. Use only recordings you are allowed to use." % SoundClip.MAX_SECONDS))
	row.add_child(VSeparator.new())
	row.add_child(_button("Help", func(): _help.open(), "What every slider does, and how to make common sounds"))
	return document_bar.finish()


func _build_main() -> Control:
	var main := VBoxContainer.new()
	main.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_view = SoundView.new()
	_view.trim_started.connect(_snapshot)
	_view.trimmed.connect(_trim)
	_view.trim_ended.connect(func(): _edited(true))
	main.add_child(_view)
	var row := HBoxContainer.new()
	main.add_child(row)
	_play_button = _button("Play", _play, "Hear it (Space). A loop plays until you press again.")
	_play_button.custom_minimum_size.x = 100
	row.add_child(_play_button)
	_change_button = _button("Change it a bit", func(): change_a_bit(), "Moves some sliders a little, for a similar sound")
	row.add_child(_change_button)
	row.add_child(_button("Undo", func(): _undo_step(_undo, _redo, "undo"), "Undo (Ctrl+Z)"))
	row.add_child(_button("Redo", func(): _undo_step(_redo, _undo, "redo"), "Redo (Ctrl+Y)"))
	_auto_play = CheckBox.new()
	_auto_play.text = "Play after every change"
	_auto_play.button_pressed = true
	_auto_play.focus_mode = Control.FOCUS_NONE
	row.add_child(_auto_play)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 28)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(_margin(columns, 4))
	columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.get_child(0).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main.add_child(scroll)
	var boxes := {}
	for names: Array in [["Sound", "Pitch"], ["Tone", "Movement", "Length"]]:
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		columns.add_child(column)
		for name: String in names:
			var heading := _heading(name)
			column.add_child(heading)
			var grid := GridContainer.new()
			grid.columns = 3
			column.add_child(grid)
			boxes[name] = grid
			_groups[name] = [heading, grid]
	_build_sound_settings(boxes["Sound"])
	for params: Dictionary in [SoundFormat.PARAMS, SoundFormat.RECORDING_PARAMS]:
		for key in params:
			_add_slider(boxes[params[key]["group"]], key, params[key])
	return main


func _build_sound_settings(grid: GridContainer) -> void:
	_title_edit = LineEdit.new()
	_title_edit.max_length = 40
	_title_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_edit.text_changed.connect(func(t):
		sound["title"] = t if not t.strip_edges().is_empty() else "Untitled sound"
		dirty = true
		_refresh_title())
	_title_edit.text_submitted.connect(func(_t): _title_edit.release_focus())
	_wave_pick = OptionButton.new()
	_wave_pick.focus_mode = Control.FOCUS_NONE
	for w in SoundFormat.WAVES:
		_wave_pick.add_item(SongFormat.WAVE_LABELS[w])
	_wave_pick.item_selected.connect(func(i): _set_value("wave", SoundFormat.WAVES[i]))
	_loop_check = CheckBox.new()
	_loop_check.text = "Repeats without a gap"
	_loop_check.tooltip_text = "For background and movement sounds. \"Hold\" sets how long it runs before it repeats."
	_loop_check.focus_mode = Control.FOCUS_NONE
	_loop_check.toggled.connect(func(on): _set_value("loop", on))
	for pair: Array in [["Name", _title_edit], ["Wave", _wave_pick], ["Loop", _loop_check]]:
		var label := Label.new()
		label.text = pair[0]
		var filler := Control.new()
		for control: Control in [label, pair[1], filler]:
			grid.add_child(control)
		_rows[pair[0].to_lower()] = [label, pair[1], filler]


func _add_slider(grid: GridContainer, key: String, spec: Dictionary) -> void:
	var label := Label.new()
	label.text = spec["label"]
	label.tooltip_text = spec["tip"]
	label.mouse_filter = Control.MOUSE_FILTER_STOP
	label.custom_minimum_size.x = 130
	grid.add_child(label)
	var slider := HSlider.new()
	slider.min_value = spec["min"]
	slider.max_value = spec["max"]
	slider.step = spec["step"]
	# Short times matter most, so seconds and speeds get finer steps at the low end.
	slider.exp_edit = spec.has("unit") and spec["min"] > 0.0
	slider.tooltip_text = spec["tip"]
	slider.focus_mode = Control.FOCUS_NONE
	slider.scrollable = false
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.drag_started.connect(func():
		_snapshot()
		slider.set_meta("dragging", true))
	slider.value_changed.connect(func(v): _set_value(key, v))
	slider.drag_ended.connect(func(value_changed):
		slider.remove_meta("dragging")
		if value_changed:
			_edited(true)
		else:
			_undo.pop_back())
	grid.add_child(slider)
	_sliders[key] = slider
	var value := Label.new()
	value.custom_minimum_size.x = 64
	grid.add_child(value)
	_values[key] = value
	_rows[key] = [label, slider, value]


func _process(_delta: float) -> void:
	_play_button.text = "Stop" if _preview.looping != "" else "Play"


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.ctrl_pressed and event.keycode == KEY_S:
		_save()
	elif event.ctrl_pressed and event.keycode == KEY_Z:
		_undo_step(_undo, _redo, "undo")
	elif event.ctrl_pressed and event.keycode == KEY_Y:
		_undo_step(_redo, _undo, "redo")
	elif event.keycode == KEY_SPACE:
		_play()
	elif event.keycode == KEY_ESCAPE:
		stop_audio()
	else:
		return
	get_viewport().set_input_as_handled()


func _button(text: String, on_press: Callable, tip: String = "") -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_press)
	return b


func _heading(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 15)
	l.add_theme_color_override("font_color", Color("5fd3f3"))
	return l


func _margin(child: Control, m: int) -> MarginContainer:
	var c := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		c.add_theme_constant_override("margin_" + side, m)
	c.add_child(child)
	if child.size_flags_horizontal & Control.SIZE_EXPAND:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c
