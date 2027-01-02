class_name SoundLibrary
extends RefCounted
## Where sound effects live outside a game: the pre-made ones and those a player
## saved on TrackerStudio's Sounds page. A game copies the sounds it uses into
## its own package, so it plays the same anywhere.
##
## Saved sounds are JSON files (.gwsound) in user://sounds, named by sound id.

const SOUNDS_DIR := "user://sounds"

## Path -> {time, sound}. Editors list the saved sounds after every change, and
## recordings make their files big.
static var _read: Dictionary = {}


## Every sound a game can pick: [{ "sound": Dictionary, "builtin": bool }], pre-made first.
static func list_all() -> Array:
	var out := []
	for s in BuiltinSounds.all():
		out.append({"sound": s, "builtin": true})
	for s in list_saved():
		out.append({"sound": s, "builtin": false})
	return out


static func list_saved() -> Array:
	var out := []
	if not DirAccess.dir_exists_absolute(SOUNDS_DIR):
		return out
	for f in DirAccess.get_files_at(SOUNDS_DIR):
		if f.get_extension() != SoundFormat.EXTENSION:
			continue
		var sound := _read_saved(SOUNDS_DIR.path_join(f))
		if not sound.is_empty():
			out.append(sound)
	out.sort_custom(func(a, b): return String(a["title"]).naturalnocasecmp_to(b["title"]) < 0)
	return out


## Finds a sound by id: pre-made first, then saved. {} if there is none.
static func find(sound_id: String) -> Dictionary:
	var s := BuiltinSounds.by_id(sound_id)
	return s if not s.is_empty() else find_saved(sound_id)


static func find_saved(sound_id: String) -> Dictionary:
	var path := saved_path(sound_id)
	return _read_saved(path) if FileAccess.file_exists(path) else {}


## A saved sound, or {} if its file is broken. Always a copy of its own.
static func _read_saved(path: String) -> Dictionary:
	var time := FileAccess.get_modified_time(path)
	if not _read.has(path) or _read[path]["time"] != time:
		_read[path] = {"time": time, "sound": read_file(path, PackedStringArray())}
	return _read[path]["sound"].duplicate(true)


static func saved_path(sound_id: String) -> String:
	return SOUNDS_DIR.path_join("%s.%s" % [sound_id.validate_filename(), SoundFormat.EXTENSION])


static func save(sound: Dictionary) -> Error:
	WebStorage.storing()
	_read.erase(saved_path(sound["sound_id"]))
	DirAccess.make_dir_recursive_absolute(SOUNDS_DIR)
	var f := FileAccess.open(saved_path(sound["sound_id"]), FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(to_text(sound))
	f.close()
	return OK


static func to_text(sound: Dictionary) -> String:
	return JSON.stringify(sound, "\t", false)


## Parses sound text and upgrades it to the current format. Errors go to [param errors].
static func from_text(text: String, errors: PackedStringArray) -> Dictionary:
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		errors.append("The file is not a GameCrafters sound.")
		return {}
	var result := SoundFormat.prepare(parsed)
	if not result.ok():
		errors.append_array(result.errors)
		return {}
	return result.document


static func read_file(path: String, errors: PackedStringArray) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		errors.append("Cannot read %s." % path.get_file())
		return {}
	return from_text(text, errors)
