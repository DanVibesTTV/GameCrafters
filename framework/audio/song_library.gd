class_name SongLibrary
extends RefCounted
## Where songs live outside a game: the pre-made GameCrafters soundtracks and
## the songs a player saved in TrackerStudio. Every studio's music picker reads
## from here; a game copies its chosen song into its own package so it plays
## anywhere.
##
## Saved songs are JSON files (.gwsong) in user://songs, named by song id.

const SONGS_DIR := "user://songs"


## Every song a game can pick: [{ "song": Dictionary, "builtin": bool }], pre-made first.
static func list_all() -> Array:
	var out := []
	for s in BuiltinSongs.all():
		out.append({"song": s, "builtin": true})
	for s in list_saved():
		out.append({"song": s, "builtin": false})
	return out


static func list_saved() -> Array:
	var out := []
	if not DirAccess.dir_exists_absolute(SONGS_DIR):
		return out
	for f in DirAccess.get_files_at(SONGS_DIR):
		if f.get_extension() != SongFormat.EXTENSION:
			continue
		var errors := PackedStringArray()
		var song := read_file(SONGS_DIR.path_join(f), errors)
		if errors.is_empty():
			out.append(song)
	out.sort_custom(func(a, b): return String(a["title"]).naturalnocasecmp_to(b["title"]) < 0)
	return out


## Finds a song by id: pre-made first, then saved songs.
static func find(song_id: String) -> Dictionary:
	var s := BuiltinSongs.by_id(song_id)
	if not s.is_empty():
		return s
	var errors := PackedStringArray()
	var path := saved_path(song_id)
	return read_file(path, errors) if FileAccess.file_exists(path) else {}


static func saved_path(song_id: String) -> String:
	return SONGS_DIR.path_join("%s.%s" % [song_id, SongFormat.EXTENSION])


static func save(song: Dictionary) -> Error:
	WebStorage.storing()
	DirAccess.make_dir_recursive_absolute(SONGS_DIR)
	return write_file(saved_path(song["song_id"]), song)


static func to_text(song: Dictionary) -> String:
	return JSON.stringify(song, "", false)


## Parses song text and upgrades it to the current format. Errors go to [param errors].
static func from_text(text: String, errors: PackedStringArray) -> Dictionary:
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		errors.append("The file is not a GameCrafters song.")
		return {}
	var result := SongFormat.prepare(parsed)
	if not result.ok():
		errors.append_array(result.errors)
		return {}
	return result.document


static func write_file(path: String, song: Dictionary) -> Error:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(to_text(song))
	f.close()
	return OK


static func read_file(path: String, errors: PackedStringArray) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		errors.append("Cannot read %s." % path.get_file())
		return {}
	return from_text(text, errors)
