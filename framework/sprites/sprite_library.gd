class_name SpriteLibrary
extends RefCounted
## The sprites a player saved in PixelStudio. Every studio's sprite picker reads
## from here; a game copies the sprites it uses into its own package, so it
## looks the same anywhere.
##
## Saved sprites are JSON files (.gwsprite) in user://sprites, named by sprite id.

const SPRITES_DIR := "user://sprites"


static func list_saved() -> Array:
	var out := []
	if not DirAccess.dir_exists_absolute(SPRITES_DIR):
		return out
	for f in DirAccess.get_files_at(SPRITES_DIR):
		if f.get_extension() != SpriteFormat.EXTENSION:
			continue
		var errors := PackedStringArray()
		var sprite := read_file(SPRITES_DIR.path_join(f), errors)
		if errors.is_empty():
			out.append(sprite)
	out.sort_custom(func(a, b): return String(a["title"]).naturalnocasecmp_to(b["title"]) < 0)
	return out


## The sprites a game can pick, without stages: saved ones first, then the ones
## that came with the game ([param own]: id -> sprite), then the pre-made ones.
## [{ "sprite": Dictionary, "builtin": bool }], each id once.
static func list_all(own: Dictionary = {}) -> Array:
	var out := []
	var ids := {}
	var add := func(sprites: Array, builtin: bool):
		for s: Dictionary in sprites:
			if not ids.has(s["sprite_id"]) and not SpriteFormat.is_stage(s):
				ids[s["sprite_id"]] = true
				out.append({"sprite": s, "builtin": builtin})
	add.call(list_saved(), false)
	add.call(own.values().filter(func(s): return SpriteFormat.prepare(s).ok()), false)
	add.call(BuiltinSprites.all(), true)
	return out


## A saved sprite by id, or {}.
static func find(sprite_id: String) -> Dictionary:
	var path := saved_path(sprite_id)
	return read_file(path, PackedStringArray()) if FileAccess.file_exists(path) else {}


static func saved_path(sprite_id: String) -> String:
	return SPRITES_DIR.path_join("%s.%s" % [sprite_id, SpriteFormat.EXTENSION])


static func save(sprite: Dictionary) -> Error:
	WebStorage.storing()
	DirAccess.make_dir_recursive_absolute(SPRITES_DIR)
	return write_file(saved_path(sprite["sprite_id"]), sprite)


static func to_text(sprite: Dictionary) -> String:
	return JSON.stringify(sprite, "", false)


## Parses sprite text and upgrades it to the current format. Errors go to [param errors].
static func from_text(text: String, errors: PackedStringArray) -> Dictionary:
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		errors.append("The file is not a GameCrafters sprite.")
		return {}
	var result := SpriteFormat.prepare(parsed)
	if not result.ok():
		errors.append_array(result.errors)
		return {}
	return result.document


static func write_file(path: String, sprite: Dictionary) -> Error:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(to_text(sprite))
	f.close()
	return OK


static func read_file(path: String, errors: PackedStringArray) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		errors.append("Cannot read %s." % path.get_file())
		return {}
	return from_text(text, errors)
