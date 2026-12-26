class_name BuiltinSprites
extends RefCounted
## Pre-made sprites that every creator can use in games of their own.
##
## They are the sprites of Midnight Circuit, read from the table itself, so
## there is one copy of each. Builds that offer them include the table
## (include_filter in export_presets.cfg); others have none.

const SOURCE := "res://teasers/midnight_circuit/midnight_circuit.gwgame"

static var _sprites: Array = []
static var _loaded := false


static func all() -> Array:
	if not _loaded:
		_loaded = true
		if FileAccess.file_exists(SOURCE):
			var doc := GamePackage.read_file(SOURCE, PackedStringArray())
			for sprite in doc.get("assets", {}).get("sprites", {}).values():
				var result := SpriteFormat.prepare(sprite)
				if result.ok():
					_sprites.append(result.document)
			_sprites.sort_custom(func(a, b): return String(a["title"]).naturalnocasecmp_to(b["title"]) < 0)
	return _sprites.duplicate(true)
