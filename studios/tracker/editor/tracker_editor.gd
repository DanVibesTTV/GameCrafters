class_name TrackerEditor
extends Control
## GameCrafters: TrackerStudio. A tracker-style editor for 8-bit music.
##
## Write patterns in the grid or in the piano roll (two views of the same cells), build instruments from code-generated waveforms
## (pulse/square, saw, triangle, sine, noise drums), and arrange patterns into
## named sections such as intro, loop and boss. Playback is live synthesis, so
## every edit is heard right away. Saved songs show up in every studio's music
## picker (the Arcade editor's Music panel), where games pre-render them.

const STUDIO_NAME := "TrackerStudio"
const MAX_UNDO := 100
const VIEWS := ["Tracker", "Piano roll"]
## The short list of keys for each view.
const KEYS := [
	"Z–M, Q–P: notes · 1: note off\n0–F: instrument / effect digits\nEffects: 0xy arp · 1xx/2xx slide\n4xy vibrato · Cxx volume (40 = full)\nDel: clear · Ctrl+Up/Down: octave\nSpace: play / stop · click header: mute\nMore under Help at the top",
	"Click: draw a note · drag: move it\nDrag its right end: length\nRight click or Del: delete\nShift+click or Shift+drag: select several\nCtrl+C, X, V: copy, cut, paste\nArrows: move, pitch · Z–M, Q–P: type\nSpace: play / stop · M: mute\nMore under Help at the top",
]
## The lengths a pattern can be switched to, in rows: 2 bars and 4 bars.
const PATTERN_LENGTHS := [2 * SongFormat.ROWS_PER_BAR, 4 * SongFormat.ROWS_PER_BAR]

var song: Dictionary
var dirty := false

var _player: LiveTrackerPlayer
var _grid: PatternGrid
var _roll: PianoRoll
var _note_bar: NoteBar
var _views: TabBar
var _keys: Label
var document_bar := StudioBar.new()
var _title_label: Label
var _status: Label
var _title_edit: LineEdit
var _pattern_list: ItemList
var _pattern_name: LineEdit
var _pattern_length: OptionButton
var _repeat_button: Button
var _inst_list: ItemList
var _inst_name: LineEdit
var _inst_wave: OptionButton
var _inst_vol: HSlider
var _inst_decay: SpinBox
var _sections_box: VBoxContainer
var _problems: Label
var _position_label: Label
var _bpm: SpinBox
var _speed: SpinBox
var _octave: SpinBox
var _step: SpinBox
var _open_dialog: AcceptDialog
var _open_list: ItemList
var _confirm: ConfirmationDialog
var _file_dialog: FileDialog
var _undo: Array = []
var _redo: Array = []
var _js_import_callback  # JavaScriptObject, kept alive while the browser file picker is open
var _js_midi_callback  # the same, for the MIDI file picker
var _help: SongHelp
var _midi_dialog: ConfirmationDialog
var _midi_file: MidiFile
var _midi_name := ""
var _midi_picks := {}


func _ready() -> void:
	_player = LiveTrackerPlayer.new()
	_player.volume_db = -4.0
	add_child(_player)
	_build_ui()
	_open_song(BuiltinSongs.neon_run(), "Opened the pre-made song \"Neon Run\". Make it yours, or press New.", true)


## Stops playback (the host calls this when another studio is shown).
func stop_audio() -> void:
	if _player and _player.synth:
		_player.synth.stop()


# --- Song --------------------------------------------------------------------------

func _new_song() -> void:
	_open_song(SongFormat.new_song(), "New song.", false)


## Opens a song. A pre-made song opens as an editable copy with its own id.
func _open_song(p_song: Dictionary, status: String, as_copy: bool) -> void:
	var result := SongFormat.prepare(p_song.duplicate(true))
	if not result.ok():
		_set_status("Could not open the song: %s" % " ".join(result.errors))
		return
	song = result.document
	if as_copy:
		song["song_id"] = SongFormat.new_song()["song_id"]
	_undo.clear()
	_redo.clear()
	_player.open(song)
	_grid.pattern_index = 0
	_grid.instrument = 0
	_grid.set_song(song)
	_load_into_ui()
	dirty = false
	_refresh_title()
	_set_status(status)


func _load_into_ui() -> void:
	_title_edit.text = song["title"]
	_bpm.set_value_no_signal(song["bpm"])
	_speed.set_value_no_signal(song["speed"])
	_rebuild_patterns()
	_rebuild_instruments()
	_rebuild_sections()
	_validate()


func _changed(rebuild_lists: bool = false) -> void:
	dirty = true
	_refresh_title()
	if rebuild_lists:
		_rebuild_patterns()
		_rebuild_instruments()
		_rebuild_sections()
	_grid.refresh()
	_validate()


func _validate() -> PackedStringArray:
	var errors := SongFormat.validate(song)
	if errors.is_empty():
		_problems.text = "No problems. Saved songs can be picked in the %s editor's Music panel." % Edition.builder()
		_problems.add_theme_color_override("font_color", Color("7ae582"))
	else:
		_problems.text = "\n".join(errors)
		_problems.add_theme_color_override("font_color", Color("ff7b7b"))
	return errors


func _refresh_title() -> void:
	_title_label.text = "%s  ·  %s%s" % [STUDIO_NAME, "* " if dirty else "", song.get("title", "")]


func _set_status(text: String) -> void:
	_status.text = text


# --- Undo --------------------------------------------------------------------------

func _snapshot() -> void:
	_undo.append(song.duplicate(true))
	if _undo.size() > MAX_UNDO:
		_undo.pop_front()
	_redo.clear()


func _undo_step(from: Array, to: Array, what: String) -> void:
	if from.is_empty():
		_set_status("Nothing to %s." % what)
		return
	to.append(song.duplicate(true))
	# Restore into the same dictionary: the synth and the grid keep their reference.
	var snap: Dictionary = from.pop_back()
	song.clear()
	song.merge(snap)
	_grid.set_song(song)
	_load_into_ui()
	_changed()
	_set_status("%s." % what.capitalize())


# --- Transport ---------------------------------------------------------------------

func _play_pattern() -> void:
	_player.synth.play_pattern(_grid.pattern_index)
	_set_status("Playing pattern %s on a loop. Space stops." % SongFormat.hex2(_grid.pattern_index))


func _play_section(index: int) -> void:
	if not SongFormat.validate(song).is_empty():
		_set_status("Fix the problems on the right first.")
		return
	_player.synth.play_section(index)
	_set_status("Playing section \"%s\"." % song["sections"][index]["name"])


func _toggle_pattern() -> void:
	if _player.synth.playing:
		_stop()
	else:
		_play_pattern()


func _stop() -> void:
	_player.synth.stop()
	_grid.play_row = -1
	_grid.refresh()
	_set_status("Stopped.")


func _process(_delta: float) -> void:
	if not _player or not _player.synth:
		return
	var synth := _player.synth
	var row := synth.row if synth.playing and synth.pattern_index == _grid.pattern_index else -1
	if row != _grid.play_row:
		_grid.play_row = row
		_grid.refresh()
	if synth.playing:
		var where := "section \"%s\", order %d" % [synth.current_section_name(), synth.order_pos] if synth.section >= 0 else "pattern loop"
		_position_label.text = "Playing %s · pattern %s · row %02X" % [where, SongFormat.hex2(synth.pattern_index), synth.row]
	else:
		_position_label.text = "Stopped" + ("  (song ended)" if synth.finished else "")


# --- Patterns ----------------------------------------------------------------------

func _rebuild_patterns() -> void:
	_pattern_list.clear()
	for i in song["patterns"].size():
		_pattern_list.add_item("%s  %s" % [SongFormat.hex2(i), song["patterns"][i].get("name", "")])
	_pattern_list.select(_grid.pattern_index)
	_show_pattern()


func _select_pattern(i: int) -> void:
	_grid.pattern_index = i
	_show_pattern()


func _show_pattern() -> void:
	_grid.set_song(song)  # keeps the cursor inside a shorter pattern
	_pattern_name.text = song["patterns"][_grid.pattern_index].get("name", "")
	var rows := _grid.rows()
	# A length that is neither (from an imported song) shows as no choice.
	_pattern_length.select(PATTERN_LENGTHS.find(rows))
	_pattern_length.text = _length_label(rows)
	_repeat_button.disabled = rows != PATTERN_LENGTHS[1]


static func _length_label(rows: int) -> String:
	return "%d bars" % (rows / SongFormat.ROWS_PER_BAR) if rows in PATTERN_LENGTHS else "%d rows" % rows


func _set_pattern_length(rows: int) -> void:
	if rows == _grid.rows():
		return
	_snapshot()
	var result := SongFormat.set_pattern_rows(song, _grid.pattern_index, rows)
	if result["error"] != "":
		_undo.pop_back()
		_show_pattern()
		_set_status(result["error"])
		return
	song["rows"] = rows  # new patterns get the length used last
	_changed(true)
	var name := "Pattern %s has %s now." % [SongFormat.hex2(_grid.pattern_index), _length_label(rows)]
	if result["split"] >= 0:
		name += " Its second half moved to pattern %s, which plays right after it." % SongFormat.hex2(result["split"])
	_set_status(name + " Undo with Ctrl+Z.")


## Copies the first half of a 4-bar pattern over its second half.
func _repeat_first_half() -> void:
	_snapshot()
	var cells := _grid.cells()
	var half := cells.size() / 2
	for r in half:
		cells[half + r] = cells[r].duplicate(true)
	_changed()
	_set_status("Copied bars 1-2 to bars 3-4. Undo with Ctrl+Z.")


func _add_pattern(copy: bool) -> void:
	if song["patterns"].size() >= SongFormat.MAX_PATTERNS:
		_set_status("A song can have up to %d patterns." % SongFormat.MAX_PATTERNS)
		return
	_snapshot()
	var p: Dictionary
	if copy:
		p = song["patterns"][_grid.pattern_index].duplicate(true)
		p["name"] = "%s copy" % p.get("name", "")
	else:
		p = SongFormat.new_pattern(song, "Pattern %d" % (song["patterns"].size() + 1))
	song["patterns"].append(p)
	_grid.pattern_index = song["patterns"].size() - 1
	_changed(true)


func _delete_pattern() -> void:
	if song["patterns"].size() <= 1:
		_set_status("A song needs at least one pattern.")
		return
	_snapshot()
	var gone := _grid.pattern_index
	song["patterns"].remove_at(gone)
	# Section orders keep pointing at the same patterns; ones that played the deleted pattern lose it.
	for s in song["sections"]:
		var order := []
		for p in s["order"]:
			if p != gone:
				order.append(p - 1 if p > gone else p)
		if order.is_empty():
			order.append(0)
		s["order"] = order
	_grid.pattern_index = clampi(gone, 0, song["patterns"].size() - 1)
	_stop()
	_changed(true)


# --- Instruments -------------------------------------------------------------------

func _rebuild_instruments() -> void:
	_inst_list.clear()
	for i in song["instruments"].size():
		var inst: Dictionary = song["instruments"][i]
		_inst_list.add_item("%s  %s  (%s)" % [SongFormat.hex2(i), inst.get("name", ""), SongFormat.WAVE_LABELS.get(inst["wave"], inst["wave"])])
	_grid.instrument = clampi(_grid.instrument, 0, song["instruments"].size() - 1)
	_inst_list.select(_grid.instrument)
	_show_instrument()


func _show_instrument() -> void:
	var inst: Dictionary = song["instruments"][_grid.instrument]
	_inst_name.text = inst.get("name", "")
	_inst_wave.select(SongFormat.WAVES.find(inst["wave"]))
	_inst_vol.set_value_no_signal(float(inst["vol"]))
	_inst_decay.set_value_no_signal(float(inst.get("decay", 0.0)))


func _select_instrument(i: int) -> void:
	_grid.instrument = i
	_show_instrument()


func _edit_instrument(key: String, value) -> void:
	var inst: Dictionary = song["instruments"][_grid.instrument]
	if inst.get(key) == value:
		return
	_snapshot()
	inst[key] = value
	var sel := _grid.instrument
	_inst_list.set_item_text(sel, "%s  %s  (%s)" % [SongFormat.hex2(sel), inst.get("name", ""), SongFormat.WAVE_LABELS.get(inst["wave"], inst["wave"])])
	_changed()


func _add_instrument() -> void:
	if song["instruments"].size() >= SongFormat.MAX_INSTRUMENTS:
		_set_status("A song can have up to %d instruments." % SongFormat.MAX_INSTRUMENTS)
		return
	_snapshot()
	var inst: Dictionary = song["instruments"][_grid.instrument].duplicate(true)
	inst["name"] = "%s 2" % inst.get("name", "Instrument")
	song["instruments"].append(inst)
	_grid.instrument = song["instruments"].size() - 1
	_changed(true)


func _delete_instrument() -> void:
	var gone := _grid.instrument
	for p in song["patterns"]:
		for row in p["cells"]:
			for cell in row:
				if cell[0] > 0 and cell[1] == gone:
					_set_status("Instrument %s is still used in pattern \"%s\". Change those notes first." % [SongFormat.hex2(gone), p.get("name", "")])
					return
	if song["instruments"].size() <= 1:
		_set_status("A song needs at least one instrument.")
		return
	_snapshot()
	song["instruments"].remove_at(gone)
	for p in song["patterns"]:
		for row in p["cells"]:
			for cell in row:
				if cell[1] > gone:
					cell[1] -= 1
	_grid.instrument = clampi(gone, 0, song["instruments"].size() - 1)
	_changed(true)


func _preview_instrument() -> void:
	_player.synth.preview_note(_grid.cursor_ch, (_grid.octave + 1) * 12, _grid.instrument, 18)


# --- Sections ----------------------------------------------------------------------

func _rebuild_sections() -> void:
	for c in _sections_box.get_children():
		c.queue_free()
	var names := SongFormat.section_names(song)
	for i in song["sections"].size():
		_sections_box.add_child(_section_row(i, names))


func _section_row(i: int, names: Array) -> Control:
	var s: Dictionary = song["sections"][i]
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("1f2240")
	style.set_corner_radius_all(4)
	style.set_content_margin_all(6)
	panel.add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	panel.add_child(box)
	var top := HBoxContainer.new()
	box.add_child(top)
	var name_edit := LineEdit.new()
	name_edit.text = s["name"]
	name_edit.max_length = 20
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.tooltip_text = "Section name. Game rules use it, for example \"boss\"."
	name_edit.text_submitted.connect(func(_t): name_edit.release_focus())
	name_edit.focus_exited.connect(func(): _rename_section(i, name_edit.text.strip_edges()))
	top.add_child(name_edit)
	top.add_child(_button("Play", func(): _play_section(i), "Play this section"))
	top.add_child(_button("x", func(): _delete_section(i), "Delete this section"))
	var order_row := HBoxContainer.new()
	box.add_child(order_row)
	var ol := Label.new()
	ol.text = "Patterns"
	order_row.add_child(ol)
	var order_edit := LineEdit.new()
	order_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	order_edit.tooltip_text = "Pattern numbers in play order, for example: 02 03 02 04"
	var parts := PackedStringArray()
	for p in s["order"]:
		parts.append(SongFormat.hex2(p))
	order_edit.text = " ".join(parts)
	order_edit.text_submitted.connect(func(_t): order_edit.release_focus())
	order_edit.focus_exited.connect(func(): _set_order(i, order_edit.text))
	order_row.add_child(order_edit)
	var next_row := HBoxContainer.new()
	box.add_child(next_row)
	var nl := Label.new()
	nl.text = "Then"
	next_row.add_child(nl)
	var next_pick := OptionButton.new()
	next_pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	next_pick.add_item("Stop the music")
	for n in names:
		next_pick.add_item("Loop" if n == s["name"] else "Go to \"%s\"" % n)
	next_pick.select(names.find(s.get("next", "")) + 1)
	next_pick.item_selected.connect(func(k):
		_snapshot()
		s["next"] = "" if k == 0 else names[k - 1]
		_changed())
	next_row.add_child(next_pick)
	return panel


func _rename_section(i: int, new_name: String) -> void:
	var s: Dictionary = song["sections"][i]
	if new_name == s["name"]:
		return
	if new_name.is_empty() or SongFormat.find_section(song, new_name) >= 0:
		_set_status("Section names must be unique and not empty.")
		_rebuild_sections.call_deferred()
		return
	_snapshot()
	for other in song["sections"]:
		if other.get("next", "") == s["name"]:
			other["next"] = new_name
	s["name"] = new_name
	_changed()
	_rebuild_sections.call_deferred()


func _set_order(i: int, text: String) -> void:
	var order := []
	for part in text.replace(",", " ").split(" ", false):
		if not part.is_valid_hex_number():
			_set_status("\"%s\" is not a pattern number. Use numbers like 00 01 02." % part)
			_rebuild_sections.call_deferred()
			return
		order.append(part.hex_to_int())
	if order == song["sections"][i]["order"]:
		return
	_snapshot()
	song["sections"][i]["order"] = order
	_changed()
	_rebuild_sections.call_deferred()


func _add_section() -> void:
	if song["sections"].size() >= SongFormat.MAX_SECTIONS:
		_set_status("A song can have up to %d sections." % SongFormat.MAX_SECTIONS)
		return
	_snapshot()
	var n := 1
	while SongFormat.find_section(song, "section %d" % n) >= 0:
		n += 1
	var name := "section %d" % n
	song["sections"].append({"name": name, "order": [_grid.pattern_index], "next": name})
	_changed(true)


func _delete_section(i: int) -> void:
	if song["sections"].size() <= 1:
		_set_status("A song needs at least one section.")
		return
	_snapshot()
	var gone: String = song["sections"][i]["name"]
	song["sections"].remove_at(i)
	for s in song["sections"]:
		if s.get("next", "") == gone:
			s["next"] = ""
	_stop()
	_changed(true)


# --- Save, open, export, import ------------------------------------------------------

func _save() -> void:
	var errors := _validate()
	if not errors.is_empty():
		_set_status("Fix the problems on the right before saving.")
		return
	var err := SongLibrary.save(song)
	if err != OK:
		_set_status("Could not save (error %d)." % err)
		return
	dirty = false
	_refresh_title()
	_set_status("Saved \"%s\". The %s editor's Music panel lists it now." % [song["title"], Edition.builder()])


func _show_open_dialog() -> void:
	_open_list.clear()
	for entry in SongLibrary.list_all():
		var s: Dictionary = entry["song"]
		_open_list.add_item("%s%s" % [s["title"], "   (pre-made, opens a copy)" if entry["builtin"] else ""])
		_open_list.set_item_metadata(_open_list.item_count - 1, entry)
	_open_dialog.popup_centered(Vector2i(520, 360))


func _open_selected() -> void:
	var sel := _open_list.get_selected_items()
	if sel.is_empty():
		return
	var entry: Dictionary = _open_list.get_item_metadata(sel[0])
	_open_dialog.hide()
	_ask_discard(func():
		var s: Dictionary = entry["song"]
		_open_song(s, "Opened \"%s\"." % s["title"], entry["builtin"]))


func _export() -> void:
	var bytes := SongLibrary.to_text(song).to_utf8_buffer()
	var file_name := "%s.%s" % [_safe_name(song["title"]), SongFormat.EXTENSION]
	if OS.has_feature("web"):
		JavaScriptBridge.download_buffer(bytes, file_name, "application/json")
		_set_status("Exported %s to your downloads." % file_name)
		return
	_file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_file_dialog.current_file = file_name
	_file_dialog.set_meta("bytes", bytes)
	_file_dialog.popup_centered_ratio(0.6)


func _import() -> void:
	if OS.has_feature("web"):
		_web_pick_file()
		return
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_file_dialog.popup_centered_ratio(0.6)


func _on_file_dialog_file(path: String) -> void:
	if _file_dialog.has_meta("midi"):
		_file_dialog.remove_meta("midi")
		_file_dialog.filters = PackedStringArray(["*.gwsong ; GameCrafters song"])
		_open_midi(FileAccess.get_file_as_bytes(path), path.get_file())
		return
	if _file_dialog.file_mode == FileDialog.FILE_MODE_SAVE_FILE:
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f == null:
			_set_status("Could not write %s." % path)
			return
		f.store_buffer(_file_dialog.get_meta("bytes"))
		f.close()
		_set_status("Exported to %s." % path)
	else:
		_ask_discard(func(): _import_text(FileAccess.get_file_as_string(path), path.get_file()))


func _import_text(text: String, name: String) -> void:
	var errors := PackedStringArray()
	var s := SongLibrary.from_text(text, errors)
	if not errors.is_empty():
		_set_status("Could not open %s: %s" % [name, " ".join(errors)])
		return
	_open_song(s, "Imported \"%s\". Save to keep it." % s["title"], false)
	dirty = true
	_refresh_title()


## Browser file picker (itch.io cannot store player files, so songs travel as files).
func _web_pick_file() -> void:
	_js_import_callback = JavaScriptBridge.create_callback(_on_web_file)
	JavaScriptBridge.get_interface("window").gcSongImportCallback = _js_import_callback
	JavaScriptBridge.eval("""
		(function () {
			var input = document.createElement('input');
			input.type = 'file';
			input.accept = '.gwsong,.json';
			input.onchange = function () {
				var file = input.files[0];
				if (!file) { return; }
				var reader = new FileReader();
				reader.onload = function () { window.gcSongImportCallback(reader.result, file.name); };
				reader.readAsText(file);
			};
			input.click();
		})();
	""", true)


func _on_web_file(args: Array) -> void:
	var text := String(args[0])
	var name := String(args[1]) if args.size() > 1 else "file"
	_ask_discard(func(): _import_text(text, name))


# --- MIDI import ----------------------------------------------------------------------

func _import_midi() -> void:
	if OS.has_feature("web"):
		_web_pick_midi()
		return
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_file_dialog.filters = PackedStringArray(["*.mid, *.midi ; MIDI file"])
	_file_dialog.set_meta("midi", true)
	_file_dialog.popup_centered_ratio(0.6)


## Browser file picker for MIDI. The file comes back as base64 text, because
## the JavaScript bridge passes strings, not byte arrays.
func _web_pick_midi() -> void:
	_js_midi_callback = JavaScriptBridge.create_callback(func(args: Array):
		_open_midi(Marshalls.base64_to_raw(String(args[0])), String(args[1]) if args.size() > 1 else "file"))
	JavaScriptBridge.get_interface("window").gcMidiImportCallback = _js_midi_callback
	JavaScriptBridge.eval("""
		(function () {
			var input = document.createElement('input');
			input.type = 'file';
			input.accept = '.mid,.midi,audio/midi';
			input.onchange = function () {
				var file = input.files[0];
				if (!file) { return; }
				var reader = new FileReader();
				reader.onload = function () {
					var bytes = new Uint8Array(reader.result);
					var text = '';
					for (var i = 0; i < bytes.length; i += 0x8000) {
						text += String.fromCharCode.apply(null, bytes.subarray(i, i + 0x8000));
					}
					window.gcMidiImportCallback(btoa(text), file.name);
				};
				reader.readAsArrayBuffer(file);
			};
			input.click();
		})();
	""", true)


## Reads a MIDI file and shows the import choices.
func _open_midi(bytes: PackedByteArray, name: String) -> void:
	var midi := MidiFile.parse(bytes)
	if not midi.ok():
		_set_status("Could not import %s: %s" % [name, " ".join(midi.errors)])
		return
	_midi_file = midi
	_midi_name = name
	for c in _midi_dialog.get_children():
		if c is GridContainer:
			_midi_dialog.remove_child(c)
			c.queue_free()
	var grid := GridContainer.new()
	grid.columns = 2
	_midi_dialog.add_child(grid)
	_midi_picks.clear()
	var add_pick := func(key: String, label: String, items: Array, selected: int, tip: String):
		var l := Label.new()
		l.text = label
		grid.add_child(l)
		var pick := OptionButton.new()
		pick.tooltip_text = tip
		for it in items:
			pick.add_item(it)
		pick.select(clampi(selected, 0, items.size() - 1))
		grid.add_child(pick)
		_midi_picks[key] = pick
	var tracks := []
	for i in midi.tracks.size():
		tracks.append(midi.track_label(i))
	add_pick.call("track", "MIDI track", tracks, 0, "The track to import. Tracks without notes are not listed.")
	var channels := []
	for c in int(song["channels"]):
		channels.append("Channel %d" % (c + 1))
	add_pick.call("channel", "Into channel", channels, _grid.cursor_ch, "Its notes in the patterns below are replaced")
	var insts := []
	for i in song["instruments"].size():
		insts.append("%s  %s" % [SongFormat.hex2(i), song["instruments"][i]["name"]])
	add_pick.call("instrument", "Instrument", insts, _grid.instrument, "Drum tracks (MIDI channel 10) use the song's kick, snare and hi-hat instruments instead")
	var patterns := []
	for i in song["patterns"].size():
		patterns.append("%s  %s" % [SongFormat.hex2(i), song["patterns"][i].get("name", "")])
	add_pick.call("pattern", "Start at pattern", patterns, _grid.pattern_index, "The track fills this pattern and the ones after it; new patterns are added if needed")
	add_pick.call("keep", "Chords keep", ["Highest note", "Lowest note"], 0, "A channel plays one note at a time")
	var octaves := ["-2 octaves", "-1 octave", "As written", "+1 octave", "+2 octaves"]
	add_pick.call("transpose", "Transpose", octaves, 2, "Move the notes up or down")
	var vel := CheckBox.new()
	vel.text = "Note volumes from velocity"
	vel.tooltip_text = "Writes volume effects (Cxx) where the MIDI velocity changes"
	grid.add_child(vel)
	_midi_picks["velocity"] = vel
	var tempo := CheckBox.new()
	tempo.text = "Use the MIDI tempo (%d BPM)" % roundi(midi.bpm)
	tempo.tooltip_text = "Sets the song's tempo to the MIDI file's"
	grid.add_child(tempo)
	_midi_picks["tempo"] = tempo
	_midi_dialog.popup_centered(Vector2i(620, 0))


func _apply_midi() -> void:
	if _midi_file == null:
		return
	var p := _midi_picks
	var track: int = p["track"].selected
	var channel: int = p["channel"].selected
	_snapshot()
	if p["tempo"].button_pressed:
		song["bpm"] = clampi(roundi(_midi_file.bpm), SongFormat.MIN_BPM, SongFormat.MAX_BPM)
		_bpm.set_value_no_signal(song["bpm"])
	var converted := MidiImport.track_to_rows(_midi_file, track, song, {
		"instrument": p["instrument"].selected,
		"transpose": (p["transpose"].selected - 2) * 12,
		"keep": "highest" if p["keep"].selected == 0 else "lowest",
		"velocity": p["velocity"].button_pressed,
	})
	var result := MidiImport.write(song, converted["rows"], channel, p["pattern"].selected)
	_grid.pattern_index = result["first"]
	_grid.cursor_ch = channel
	_player.open(song)
	_changed(true)
	var msg := "Imported \"%s\" into channel %d, patterns %s to %s" % [
		_midi_file.tracks[track]["name"] if _midi_file.tracks[track]["name"] != "" else _midi_name, channel + 1,
		SongFormat.hex2(result["first"]), SongFormat.hex2(result["last"])]
	if result["created"] > 0:
		msg += " (%d new; add them to a section to hear them in the song)" % result["created"]
	msg += "."
	if converted["dropped"] > 0:
		msg += " %d notes left out (chords or out of range)." % converted["dropped"]
	if result["cut"] > 0:
		msg += " The end did not fit: a song has at most %d patterns." % SongFormat.MAX_PATTERNS
	_set_status(msg + " Undo with Ctrl+Z.")


func _ask_discard(then: Callable) -> void:
	if not dirty:
		then.call()
		return
	for c in _confirm.confirmed.get_connections():
		_confirm.confirmed.disconnect(c["callable"])
	_confirm.confirmed.connect(then, CONNECT_ONE_SHOT)
	_confirm.popup_centered()


static func _safe_name(title: String) -> String:
	var out := ""
	for ch in title.to_lower():
		out += ch if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") else "-"
	out = out.strip_edges().trim_prefix("-").trim_suffix("-")
	return out if not out.is_empty() else "song"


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
	root.add_child(_build_transport_bar())
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)
	var left_scroll := ScrollContainer.new()
	left_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_scroll.add_child(_margin(_build_left_panel(), 8))
	body.add_child(left_scroll)
	_grid = PatternGrid.new()
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_grid.about_to_edit.connect(_snapshot)
	_grid.edited.connect(_changed)
	_grid.note_entered.connect(func(c, n, inst): _player.synth.preview_note(c, n, inst))
	_grid.play_toggled.connect(_toggle_pattern)
	_grid.mute_toggled.connect(_toggle_mute)
	_grid.cursor_moved.connect(func(): _octave.set_value_no_signal(_grid.octave))
	body.add_child(_margin(_build_views(), 8))
	body.add_child(_margin(_build_right_panel(), 8))
	var status_bar := PanelContainer.new()
	var status_row := HBoxContainer.new()
	status_bar.add_child(_margin(status_row, 4))
	_status = Label.new()
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_row.add_child(_status)
	_position_label = Label.new()
	_position_label.add_theme_color_override("font_color", Color("7ae582"))
	status_row.add_child(_position_label)
	root.add_child(status_bar)
	_build_dialogs()


## The tracker grid and the piano roll, one visible at a time. The roll works on
## the grid's pattern and cursor, so switching changes nothing in the song.
func _build_views() -> Control:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_views = TabBar.new()
	_views.focus_mode = Control.FOCUS_NONE
	for v in VIEWS:
		_views.add_tab(v)
	box.add_child(_views)
	# Keep the hint above the cells, even when all eight channels are visible.
	var hint := Label.new()
	hint.text = "Click the pattern to type notes."
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", StudioTheme.MUTED)
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_views.add_child(hint)
	hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	var refresh_hint := func(): hint.visible = _grid.visible and not _grid.has_focus()
	_grid.focus_entered.connect(refresh_hint)
	_grid.focus_exited.connect(refresh_hint)
	_grid.visibility_changed.connect(refresh_hint)
	box.add_child(_grid)
	_roll = PianoRoll.new(_grid)
	_roll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_roll.visible = false
	_roll.message.connect(_set_status)
	_roll.instrument_picked.connect(func(i):
		_inst_list.select(i)
		_select_instrument(i))
	box.add_child(_roll)
	_note_bar = NoteBar.new(_roll)
	_note_bar.visible = false
	box.add_child(_note_bar)
	_views.tab_changed.connect(_show_view)
	return box


func _show_view(index: int) -> void:
	var roll := index == 1
	_grid.visible = not roll
	_roll.visible = roll
	_note_bar.visible = roll
	_keys.text = KEYS[index]
	if roll:
		_roll.open()
		_note_bar.refresh()
		_roll.grab_focus()
	else:
		_grid.grab_focus()
	if _views.current_tab != index:
		_views.current_tab = index


func _toggle_mute(c: int) -> void:
	var m := _player.synth.muted
	m[c] = 0 if m[c] else 1
	_player.synth.muted = m
	_grid.muted = m
	_grid.refresh()


func _build_top_bar() -> Control:
	var row := document_bar.actions
	_title_label = document_bar.title
	row.add_child(_button("New", func(): _ask_discard(_new_song), "Start a new song"))
	row.add_child(_button("Open…", _show_open_dialog, "Open a saved or pre-made song"))
	row.add_child(_button("Save", _save, "Save this song (Ctrl+S). Saved songs can be used in games."))
	row.add_child(VSeparator.new())
	row.add_child(_button("Export file", _export, "Download this song as a .gwsong file to share"))
	row.add_child(_button("Import file", _import, "Open a .gwsong file someone shared"))
	row.add_child(_button("Import MIDI…", _import_midi, "Put one track of a .mid file into a channel of this song"))
	row.add_child(VSeparator.new())
	row.add_child(_button("Help", _show_help, "What the effects do, how to read their numbers, and all keys"))
	return document_bar.finish()


## Opens the help. With the cursor on an effect, it explains that one.
func _show_help() -> void:
	var cell: Array = _grid.cells()[_grid.cursor_row][_grid.cursor_ch]
	if _grid.cursor_field == 2 and cell[2] != "":
		_help.open_effect(cell[2], cell[3])
	else:
		_help.open()


func _build_transport_bar() -> Control:
	var bar := PanelContainer.new()
	var row := HBoxContainer.new()
	bar.add_child(_margin(row, 4))
	for play: Button in [_button("Play pattern", _play_pattern, "Loop the pattern you are editing (Space)"),
			_button("Play song", func(): _play_section(0), "Play from the first section")]:
		play.theme_type_variation = "StudioPlay"
		row.add_child(play)
	row.add_child(_button("Stop", _stop, "Stop (Space)"))
	row.add_child(VSeparator.new())
	_bpm = _spin(row, "Tempo (BPM)", SongFormat.MIN_BPM, SongFormat.MAX_BPM, 1, func(v):
		_snapshot()
		song["bpm"] = int(v)
		_changed())
	_speed = _spin(row, "Ticks per row", 1, 31, 1, func(v):
		_snapshot()
		song["speed"] = int(v)
		_changed())
	row.add_child(VSeparator.new())
	_octave = _spin(row, "Octave", 0, 8, 1, func(v): _grid.octave = int(v))
	_octave.set_value_no_signal(4)
	_step = _spin(row, "Step", 0, 16, 1, func(v): _grid.step = int(v))
	_step.set_value_no_signal(1)
	row.add_child(VSeparator.new())
	row.add_child(_button("Undo", func(): _undo_step(_undo, _redo, "undo"), "Undo (Ctrl+Z)"))
	row.add_child(_button("Redo", func(): _undo_step(_redo, _undo, "redo"), "Redo (Ctrl+Y)"))
	return bar


func _build_left_panel() -> Control:
	var panel := VBoxContainer.new()
	panel.custom_minimum_size.x = 240
	panel.add_child(_heading("Song"))
	_title_edit = LineEdit.new()
	_title_edit.placeholder_text = "Title"
	_title_edit.max_length = 40
	_title_edit.text_changed.connect(func(t):
		song["title"] = t if not t.strip_edges().is_empty() else "Untitled song"
		_changed())
	panel.add_child(_title_edit)
	panel.add_child(_heading("Patterns"))
	_pattern_list = ItemList.new()
	_pattern_list.custom_minimum_size.y = 150
	_pattern_list.item_selected.connect(_select_pattern)
	panel.add_child(_pattern_list)
	_pattern_name = LineEdit.new()
	_pattern_name.placeholder_text = "Pattern name"
	_pattern_name.max_length = 24
	_pattern_name.text_changed.connect(func(t):
		song["patterns"][_grid.pattern_index]["name"] = t
		_pattern_list.set_item_text(_grid.pattern_index, "%s  %s" % [SongFormat.hex2(_grid.pattern_index), t])
		_changed())
	panel.add_child(_pattern_name)
	var lrow := HBoxContainer.new()
	var ll := Label.new()
	ll.text = "Length"
	lrow.add_child(ll)
	_pattern_length = OptionButton.new()
	_pattern_length.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pattern_length.focus_mode = Control.FOCUS_NONE
	_pattern_length.tooltip_text = "How long this pattern is. 2-bar and 4-bar patterns can be mixed in one song."
	for rows in PATTERN_LENGTHS:
		_pattern_length.add_item(_length_label(rows))
	_pattern_length.item_selected.connect(func(i): _set_pattern_length(PATTERN_LENGTHS[i]))
	lrow.add_child(_pattern_length)
	_repeat_button = _button("1-2 to 3-4", _repeat_first_half, "Copy bars 1-2 over bars 3-4")
	lrow.add_child(_repeat_button)
	panel.add_child(lrow)
	var prow := HBoxContainer.new()
	prow.add_child(_button("+ New", func(): _add_pattern(false), "Add an empty pattern"))
	prow.add_child(_button("Copy", func(): _add_pattern(true), "Duplicate this pattern"))
	prow.add_child(_button("Delete", _delete_pattern, "Delete this pattern"))
	panel.add_child(prow)
	panel.add_child(HSeparator.new())
	panel.add_child(_heading("Instruments"))
	_inst_list = ItemList.new()
	_inst_list.custom_minimum_size.y = 150
	_inst_list.item_selected.connect(_select_instrument)
	_inst_list.tooltip_text = "Notes you type use the selected instrument."
	panel.add_child(_inst_list)
	_inst_name = LineEdit.new()
	_inst_name.max_length = 20
	_inst_name.text_changed.connect(func(t): _edit_instrument("name", t))
	panel.add_child(_inst_name)
	_inst_wave = OptionButton.new()
	for w in SongFormat.WAVES:
		_inst_wave.add_item(SongFormat.WAVE_LABELS[w])
	_inst_wave.item_selected.connect(func(i): _edit_instrument("wave", SongFormat.WAVES[i]))
	panel.add_child(_inst_wave)
	var vrow := HBoxContainer.new()
	var vl := Label.new()
	vl.text = "Volume"
	vrow.add_child(vl)
	_inst_vol = HSlider.new()
	_inst_vol.min_value = 0.0
	_inst_vol.max_value = 1.0
	_inst_vol.step = 0.01
	_inst_vol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inst_vol.value_changed.connect(func(v): _edit_instrument("vol", v))
	vrow.add_child(_inst_vol)
	panel.add_child(vrow)
	_inst_decay = _spin(panel, "Fade (0 = hold)", 0, 80, 0.5, func(v): _edit_instrument("decay", v))
	var irow := HBoxContainer.new()
	irow.add_child(_button("Preview", _preview_instrument, "Play a C in the current octave"))
	irow.add_child(_button("+ Copy", _add_instrument, "Add a copy of this instrument"))
	irow.add_child(_button("Delete", _delete_instrument, "Delete this instrument"))
	panel.add_child(irow)
	return panel


func _build_right_panel() -> Control:
	var panel := VBoxContainer.new()
	panel.custom_minimum_size.x = 290
	panel.add_child(_heading("Sections"))
	var hint := Label.new()
	hint.text = "Games switch between sections with music blocks, for example to \"boss\"."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD
	hint.add_theme_color_override("font_color", StudioTheme.MUTED)
	panel.add_child(hint)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_sections_box = VBoxContainer.new()
	_sections_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_sections_box)
	panel.add_child(scroll)
	panel.add_child(_button("+ Add section", _add_section, "Add a section that plays the current pattern"))
	panel.add_child(HSeparator.new())
	panel.add_child(_heading("Problems"))
	_problems = Label.new()
	_problems.autowrap_mode = TextServer.AUTOWRAP_WORD
	_problems.custom_minimum_size.y = 40
	panel.add_child(_problems)
	_keys = Label.new()
	_keys.text = KEYS[0]
	_keys.add_theme_color_override("font_color", StudioTheme.MUTED)
	_keys.add_theme_font_size_override("font_size", 12)
	panel.add_child(_keys)
	return panel


func _build_dialogs() -> void:
	_open_dialog = AcceptDialog.new()
	_open_dialog.title = "Open song"
	_open_dialog.ok_button_text = "Open"
	_open_list = ItemList.new()
	_open_list.item_activated.connect(func(_i): _open_selected())
	_open_dialog.add_child(_open_list)
	_open_dialog.confirmed.connect(_open_selected)
	add_child(_open_dialog)
	_confirm = ConfirmationDialog.new()
	_confirm.title = "Unsaved changes"
	_confirm.dialog_text = "This song has unsaved changes. Discard them?"
	_confirm.ok_button_text = "Discard"
	add_child(_confirm)
	_file_dialog = FileDialog.new()
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.filters = PackedStringArray(["*.gwsong ; GameCrafters song"])
	_file_dialog.file_selected.connect(_on_file_dialog_file)
	add_child(_file_dialog)
	_midi_dialog = ConfirmationDialog.new()
	_midi_dialog.title = "Import MIDI track"
	_midi_dialog.ok_button_text = "Import"
	_midi_dialog.confirmed.connect(_apply_midi)
	add_child(_midi_dialog)
	_help = SongHelp.new(func(): return song)
	_help.about_to_play.connect(_stop)
	add_child(_help)


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.ctrl_pressed and event.keycode == KEY_S:
		_save()
	elif event.ctrl_pressed and event.keycode == KEY_Z:
		_undo_step(_undo, _redo, "undo")
	elif event.ctrl_pressed and event.keycode == KEY_Y:
		_undo_step(_redo, _undo, "redo")
	elif event.keycode == KEY_ESCAPE:
		_stop()
	else:
		return
	get_viewport().set_input_as_handled()


# --- Small helpers -------------------------------------------------------------------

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


func _spin(parent: Control, label: String, lo: float, hi: float, step: float, apply: Callable) -> SpinBox:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	if parent is VBoxContainer:
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var spin := SpinBox.new()
	spin.min_value = lo
	spin.max_value = hi
	spin.step = step
	spin.custom_minimum_size.x = 80
	spin.value_changed.connect(apply)
	row.add_child(spin)
	parent.add_child(row)
	return spin
