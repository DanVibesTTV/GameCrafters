class_name FormatMigrator
extends RefCounted
## Upgrades saved documents step by step to the current format version.
##
## Every saved design carries a "format_version". Each genre registers one
## migration per version step (1 -> 2, 2 -> 3, ...). Loading an older design runs
## every step in order, so designs from any older editor keep working. Designs
## from a newer editor are refused with a clear message instead of being guessed at.

## Result of [method upgrade].
class Result:
	var document: Dictionary = {}
	var errors: PackedStringArray = PackedStringArray()
	var from_version := 0
	var to_version := 0

	func ok() -> bool:
		return errors.is_empty()

	func was_migrated() -> bool:
		return ok() and from_version != to_version


## [param migrations] maps a source version (int) to a Callable taking the
## document at that version and returning it at version + 1.
static func upgrade(document: Dictionary, current_version: int, migrations: Dictionary) -> Result:
	var result := Result.new()
	result.to_version = current_version
	var raw_version = document.get("format_version", null)
	if typeof(raw_version) != TYPE_INT and typeof(raw_version) != TYPE_FLOAT:
		result.errors.append("The file has no format version, so it is not a GameCrafters design.")
		return result
	var version := int(raw_version)
	result.from_version = version
	if version > current_version:
		result.errors.append("This design was made with a newer version of GameCrafters (format %d, this version reads up to %d). Update to open it." % [version, current_version])
		return result
	if version < 1:
		result.errors.append("Format version %d is not valid." % version)
		return result
	var doc: Dictionary = document.duplicate(true)
	while version < current_version:
		if not migrations.has(version):
			result.errors.append("No upgrade path from format %d to %d." % [version, version + 1])
			return result
		var migrate: Callable = migrations[version]
		doc = migrate.call(doc)
		version += 1
		doc["format_version"] = version
	result.document = doc
	return result
