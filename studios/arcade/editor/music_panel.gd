class_name MusicPanel
extends VBoxContainer
## The Arcade editor's music picker: one song per level, picked from the
## pre-made GameCrafters soundtracks or from songs saved in TrackerStudio.
##
## Picking a song copies it into the design's assets, so the exported .gwgame
## plays its music anywhere, even where the song was never saved. Rules switch
## sections with the music blocks ("Play music section", for example "boss").

signal changed

var document: Dictionary

var _song_pick: OptionButton
var _start_pick: OptionButton
var _info: Label
var _preview_button: Button
var _preview: MusicPlayer
## Song entries in _song_pick order (index 0 is "No music"): song dictionaries.
var _songs: Array = []


func _ready() -> void:
	add_child(_heading("Music"))
	_song_pick = OptionButton.new()
	_song_pick.fit_to_longest_item = false
	_song_pick.focus_mode = Control.FOCUS_NONE
	_song_pick.item_selected.connect(_on_song_selected)
	add_child(_song_pick)
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = "Starts with"
	row.add_child(l)
	_start_pick = OptionButton.new()
	_start_pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_start_pick.focus_mode = Control.FOCUS_NONE
	_start_pick.item_selected.connect(_on_start_selected)
	row.add_child(_start_pick)
	add_child(row)
	_preview_button = Button.new()
	_preview_button.text = "Listen"
	_preview_button.focus_mode = Control.FOCUS_NONE
	_preview_button.pressed.connect(_toggle_preview)
	add_child(_preview_button)
	_info = Label.new()
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD
	_info.add_theme_color_override("font_color", Color(1, 1, 1, 0.5))
	_info.add_theme_font_size_override("font_size", 12)
	add_child(_info)
	_preview = MusicPlayer.new()
	add_child(_preview)


## Gives a new design the "Neon Run" soundtrack, with a boss switch after the
## first wave (in Wave Survival, when the last wave begins; in a beat 'em up,
## when a boss walks in) and a victory jingle at the end.
static func apply_default(doc: Dictionary) -> void:
	_set_song(doc, BuiltinSongs.neon_run())
	doc["definition"]["music"]["start_section"] = "intro"
	var to_boss := {"event": ShooterBlocks.EVENT_WAVE_DESTROYED,
		"actions": [{"block": "play_music_section", "params": {"section": "boss", "switch": "bar"}}]}
	if ArcadeFormat.is_arena(doc["definition"]):
		to_boss["event"] = ShooterBlocks.EVENT_WAVE_STARTED
		to_boss["condition"] = {"block": "wave_is", "params": {"wave": doc["definition"]["waves"].back()["id"]}}
	elif ScrollFrame.is_walking(doc["definition"]):
		to_boss["event"] = ShooterBlocks.EVENT_BOSS_ARRIVES
	doc["definition"]["rules"].append(to_boss)
	doc["definition"]["rules"].append({"event": ShooterBlocks.EVENT_LEVEL_COMPLETE,
		"actions": [{"block": "play_music_section", "params": {"section": "victory", "switch": "beat"}}]})


## Section names of the design's song ([] without music).
static func section_names(doc: Dictionary) -> Array:
	var song := current_song(doc)
	return SongFormat.section_names(song) if not song.is_empty() else []


static func current_song(doc: Dictionary) -> Dictionary:
	var id := String(doc.get("definition", {}).get("music", {}).get("song", ""))
	var songs = doc.get("assets", {}).get("songs", {})
	var song = songs.get(id) if typeof(songs) == TYPE_DICTIONARY and id != "" else null
	return song if typeof(song) == TYPE_DICTIONARY else {}


static func _set_song(doc: Dictionary, song: Dictionary) -> void:
	var def: Dictionary = doc["definition"]
	if not doc.has("assets"):
		doc["assets"] = {}
	def["music"] = ArcadeFormat.no_music() if song.is_empty() else {"song": song["song_id"], "start_section": SongFormat.section_names(song)[0]}
	# The design keeps its own copy.
	if not song.is_empty():
		doc["assets"].get_or_add("songs", {})[song["song_id"]] = song.duplicate(true)
	drop_unused(doc)


## Takes songs out of the assets that no level plays.
static func drop_unused(doc: Dictionary) -> void:
	var songs: Dictionary = doc.get("assets", {}).get("songs", {})
	var used := GameLevels.parts(doc["definition"]).map(func(p): return p["music"]["song"])
	for id in songs.keys():
		if not id in used:
			songs.erase(id)
	if songs.is_empty():
		doc.get("assets", {}).erase("songs")


func set_document(doc: Dictionary) -> void:
	document = doc
	stop_preview()
	refresh()


## Rebuilds the song list (call when a song may have been saved in TrackerStudio).
func refresh() -> void:
	if document.is_empty() or _song_pick == null:
		return
	_song_pick.clear()
	_songs = [{}]
	_song_pick.add_item("No music")
	var current := current_song(document)
	var found := current.is_empty()
	for entry in SongLibrary.list_all():
		var s: Dictionary = entry["song"]
		_songs.append(s)
		_song_pick.add_item("%s%s" % [s["title"], " (pre-made)" if entry["builtin"] else ""])
		if not found and s["song_id"] == current["song_id"]:
			found = true
			_song_pick.select(_songs.size() - 1)
	if not found:
		# A song that came with an imported game, not in this browser's library.
		_songs.append(current)
		_song_pick.add_item("%s (in this game)" % current.get("title", "Song"))
		_song_pick.select(_songs.size() - 1)
	if current.is_empty():
		_song_pick.select(0)
	_rebuild_sections()


func _rebuild_sections() -> void:
	_start_pick.clear()
	var names := section_names(document)
	for n in names:
		_start_pick.add_item(n)
	_start_pick.disabled = names.is_empty()
	_preview_button.disabled = names.is_empty()
	var start := String(document["definition"]["music"].get("start_section", ""))
	_start_pick.select(names.find(start))
	var song := current_song(document)
	if song.is_empty():
		_info.text = "No music. Pick a pre-made song, or write one in TrackerStudio under Shared Tools."
	else:
		_info.text = "Sections: %s. Rules can switch them with \"Play music section\"." % ", ".join(PackedStringArray(names))


func _on_song_selected(i: int) -> void:
	stop_preview()
	var song: Dictionary = _songs[i]
	if not song.is_empty():
		var result := SongFormat.prepare(song)
		if not result.ok():
			_info.text = "That song has problems: %s" % result.errors[0]
			refresh()
			return
		song = result.document
	_set_song(document, song)
	_rebuild_sections()
	changed.emit()


func _on_start_selected(i: int) -> void:
	var names := section_names(document)
	if i >= 0 and i < names.size():
		document["definition"]["music"]["start_section"] = names[i]
		if _preview.current_section != "":
			_preview.play_section(names[i])
		changed.emit()


func _toggle_preview() -> void:
	if _preview.current_section != "":
		stop_preview()
		return
	var song := current_song(document)
	if song.is_empty():
		return
	var errors := _preview.load_song(song, String(document["definition"]["music"].get("start_section", "")))
	if not errors.is_empty():
		_info.text = "Cannot play: %s" % errors[0]
		return
	_preview.reset()
	_preview.start()
	_preview_button.text = "Stop listening"


func stop_preview() -> void:
	if _preview:
		_preview.reset()
	if _preview_button:
		_preview_button.text = "Listen"


func _heading(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 15)
	l.add_theme_color_override("font_color", Color("5fd3f3"))
	return l
