class_name GamePackage
extends RefCounted
## A game package: one file (working extension .gwgame) holding the manifest and
## the game definition (logic rules included). Assets and a thumbnail join it
## later. A package needs only the shared runtime of its genre to play.
##
## On disk a package is a zip archive:
##   manifest.json    - format version, game id, genre, versions, features, player modes
##   definition.json  - the genre's game definition
##   assets/<kind>/<id>.json - shared assets the game uses: its TrackerStudio
##                      song (assets/songs/<song_id>.json) and sound effects
##                      (assets/sounds/<sound_id>.json), and its PixelStudio
##                      sprites (assets/sprites/<sprite_id>.json). Each asset
##                      carries its own format version.
##
## The manifest can also hold "author" and "guide", which an exported game shows.
##
## The document used in memory is:
##   { "format_version": int, "manifest": {...}, "definition": {...},
##     "assets": { "songs": { song_id: song }, "sprites": { sprite_id: sprite },
##                 "sounds": { sound_id: sound } } }   ("assets" is optional)

const EXTENSION := "gwgame"
const FORMAT_ID := "gamecrafters.game"
const MANIFEST_FILE := "manifest.json"
const DEFINITION_FILE := "definition.json"
const ASSETS_DIR := "assets/"
## Kinds of assets, and the field inside each asset that holds its id.
const ASSET_KINDS := {"songs": "song_id", "sprites": "sprite_id", "sounds": "sound_id"}

## Manifest keys every package must have, with their expected type.
const MANIFEST_SCHEMA := {
	"game_id": TYPE_STRING,
	"title": TYPE_STRING,
	"genre": TYPE_STRING,
	"game_version": TYPE_STRING,
	"min_runtime_version": TYPE_STRING,
	"required_features": TYPE_ARRAY,
	"player_modes": TYPE_ARRAY,
}


## How an exported pinball table looks: tilted in 3D, unless its maker chose "flat".
static func is_tilted(manifest: Dictionary) -> bool:
	return str(manifest.get("view", "")) != "flat"


static func new_manifest(genre: String, title: String) -> Dictionary:
	return {
		"format": FORMAT_ID,
		"game_id": _new_game_id(),
		"title": title,
		"genre": genre,
		"game_version": "0.1.0",
		"min_runtime_version": "0.1.0",
		"required_features": [],
		"player_modes": ["solo"],
	}


static func validate_manifest(manifest: Dictionary) -> PackedStringArray:
	var errors := PackedStringArray()
	for key in MANIFEST_SCHEMA:
		if not manifest.has(key):
			errors.append("Manifest is missing \"%s\"." % key)
		elif typeof(manifest[key]) != MANIFEST_SCHEMA[key]:
			errors.append("Manifest field \"%s\" has the wrong type." % key)
	return errors


## The genre a document says it is, or "".
static func genre_of(document: Dictionary) -> String:
	var manifest = document.get("manifest")
	var genre = manifest.get("genre") if typeof(manifest) == TYPE_DICTIONARY else null
	return genre if typeof(genre) == TYPE_STRING else ""


## The same game as a design of its own: saving it never touches the original.
static func make_copy(document: Dictionary, title: String) -> Dictionary:
	var copy := document.duplicate(true)
	copy["manifest"]["game_id"] = _new_game_id()
	copy["manifest"]["title"] = title
	return copy


## Serializes a document to package bytes (a zip archive).
static func to_bytes(document: Dictionary) -> PackedByteArray:
	var manifest: Dictionary = document.get("manifest", {}).duplicate()
	manifest["format_version"] = document.get("format_version", 0)
	var files := {
		MANIFEST_FILE: JSON.stringify(manifest, "\t").to_utf8_buffer(),
		DEFINITION_FILE: JSON.stringify(document.get("definition", {}), "\t").to_utf8_buffer(),
	}
	var assets: Dictionary = document.get("assets", {})
	for kind in ASSET_KINDS:
		var items: Dictionary = assets.get(kind, {})
		for id in items:
			files["%s%s/%s.json" % [ASSETS_DIR, kind, safe_id(id)]] = JSON.stringify(items[id]).to_utf8_buffer()
	return zip_bytes(files)


## A zip archive of files (name -> bytes), or no bytes if it can't be written.
static func zip_bytes(files: Dictionary) -> PackedByteArray:
	var path := _temp_path("package_tmp")
	var zip := ZIPPacker.new()
	if zip.open(path) != OK:
		push_error("GamePackage: cannot write temporary package.")
		return PackedByteArray()
	for name: String in files:
		zip.start_file(name)
		zip.write_file(files[name])
		zip.close_file()
	zip.close()
	var bytes := FileAccess.get_file_as_bytes(path)
	DirAccess.remove_absolute(path)
	return bytes


## Parses package bytes into an (unmigrated) document. Errors go to [param errors].
static func from_bytes(bytes: PackedByteArray, errors: PackedStringArray) -> Dictionary:
	var path := _temp_path("package_tmp_read")
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		errors.append("Cannot read the package.")
		return {}
	f.store_buffer(bytes)
	f.close()
	var doc := read_file(path, errors)
	DirAccess.remove_absolute(path)
	return doc


## Zip archives need a file to work on. It stays out of user://: a browser stores
## that folder in the background, and fails when a file vanishes meanwhile.
static func _temp_path(name: String) -> String:
	return OS.get_temp_dir().path_join("gamecrafters_%d_%s.%s" % [OS.get_process_id(), name, EXTENSION])


static func write_file(path: String, document: Dictionary) -> Error:
	var bytes := to_bytes(document)
	if bytes.is_empty():
		return ERR_CANT_CREATE
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_buffer(bytes)
	f.close()
	return OK


## Reads a package file into an (unmigrated) document. Errors go to [param errors].
static func read_file(path: String, errors: PackedStringArray) -> Dictionary:
	var zip := ZIPReader.new()
	if zip.open(path) != OK:
		errors.append("The file is not a GameCrafters package.")
		return {}
	var files := zip.get_files()
	for required in [MANIFEST_FILE, DEFINITION_FILE]:
		if not files.has(required):
			errors.append("The package is missing %s." % required)
	if not errors.is_empty():
		zip.close()
		return {}
	var manifest = JSON.parse_string(zip.read_file(MANIFEST_FILE).get_string_from_utf8())
	var definition = JSON.parse_string(zip.read_file(DEFINITION_FILE).get_string_from_utf8())
	var assets := {}
	for f in files:
		if not f.begins_with(ASSETS_DIR) or f.get_extension() != "json":
			continue
		var kind := f.trim_prefix(ASSETS_DIR).get_slice("/", 0)
		if not kind in ASSET_KINDS:
			continue
		var item = JSON.parse_string(zip.read_file(f).get_string_from_utf8())
		if typeof(item) != TYPE_DICTIONARY:
			errors.append("%s is not valid JSON." % f)
			continue
		if not assets.has(kind):
			assets[kind] = {}
		# Assets are keyed by the id inside them, so a renamed file still matches.
		assets[kind][String(item.get(ASSET_KINDS[kind], f.get_file().get_basename()))] = item
	zip.close()
	if typeof(manifest) != TYPE_DICTIONARY:
		errors.append("manifest.json is not valid JSON.")
		return {}
	if typeof(definition) != TYPE_DICTIONARY:
		errors.append("definition.json is not valid JSON.")
		return {}
	if manifest.get("format", "") != FORMAT_ID:
		errors.append("The manifest is not a GameCrafters game manifest.")
		return {}
	var version = manifest.get("format_version", null)
	manifest.erase("format_version")
	var doc := {"format_version": version, "manifest": manifest, "definition": definition}
	if not assets.is_empty():
		doc["assets"] = assets
	return doc


## Ids become file names inside the zip: keep letters, digits, "-" and "_".
static func safe_id(id: String) -> String:
	var out := ""
	for ch in id:
		out += ch if ch.is_valid_identifier() or ch == "-" or (ch >= "0" and ch <= "9") else "_"
	return out


static func _new_game_id() -> String:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return "game-%08x%08x" % [rng.randi(), Time.get_unix_time_from_system()]
