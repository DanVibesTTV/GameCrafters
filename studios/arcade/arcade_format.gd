class_name ArcadeFormat
extends RefCounted
## Versioned game definition for the arcade space shooter, with migrations.
##
## Version history:
##   1  First draft format: fixed points per enemy type ("points_per_enemy").
##   2  Scoring and game rules as block graphs ("rules"); field and scroll settings.
##
## To change the format: bump CURRENT_VERSION, add a _migrate_vN_to_vN+1
## function, register it in MIGRATIONS, and add a fixture test. Never edit an
## old migration once it has shipped.

const GENRE := "arcade.shooter"
const CURRENT_VERSION := 2
const FIELD_WIDTH := 240
const FIELD_HEIGHT := 320


static func migrations() -> Dictionary:
	return {1: _migrate_v1_to_v2}


static func new_document(title: String = "Untitled shooter") -> Dictionary:
	return {
		"format_version": CURRENT_VERSION,
		"manifest": GamePackage.new_manifest(GENRE, title),
		"definition": default_definition(),
	}


static func default_definition() -> Dictionary:
	return {
		"seed": 1,
		"field": {"width": FIELD_WIDTH, "height": FIELD_HEIGHT, "level_length": 1600, "scroll_speed": 30},
		"player": {"x": 120, "y": 290, "lives": 3, "speed": 100, "fire_cooldown": 8},
		"enemies": [],
		"rules": default_rules(),
	}


static func default_rules() -> Array:
	var rules := []
	for type in ShooterBlocks.enemy_type_ids():
		var points: int = {"grunt": 100, "zigzag": 150, "diver": 200, "tank": 500}.get(type, 100)
		rules.append(_points_rule(type, points))
	rules.append({"event": ShooterBlocks.EVENT_LEVEL_COMPLETE, "actions": [{"block": "win_game"}]})
	return rules


static func _points_rule(type: String, points: int) -> Dictionary:
	return {
		"event": ShooterBlocks.EVENT_ENEMY_DESTROYED,
		"condition": {"block": "enemy_type_is", "params": {"type": type}},
		"actions": [{"block": "add_score", "params": {"amount": points}}],
	}


## Upgrades and validates a loaded document. On success, result.document is
## ready for [ShooterRuntime]. Errors are readable by players.
static func prepare(document: Dictionary) -> FormatMigrator.Result:
	var result := FormatMigrator.upgrade(document, CURRENT_VERSION, migrations())
	if not result.ok():
		return result
	var manifest = result.document.get("manifest", {})
	if typeof(manifest) != TYPE_DICTIONARY:
		result.errors.append("The design has no manifest.")
		return result
	result.errors.append_array(GamePackage.validate_manifest(manifest))
	if manifest.get("genre", "") != GENRE:
		result.errors.append("This is a \"%s\" game, not a space shooter." % manifest.get("genre", "?"))
	if not result.ok():
		return result
	result.errors.append_array(validate_definition(result.document.get("definition", {})))
	return result


static func validate_definition(definition) -> PackedStringArray:
	var errors := PackedStringArray()
	if typeof(definition) != TYPE_DICTIONARY:
		errors.append("The game definition is missing.")
		return errors
	for key in ["field", "player", "enemies", "rules"]:
		if not definition.has(key):
			errors.append("The game definition is missing \"%s\"." % key)
	if not errors.is_empty():
		return errors
	var player: Dictionary = definition["player"]
	if int(player.get("lives", 0)) < 1:
		errors.append("The player needs at least one life.")
	var field: Dictionary = definition["field"]
	if int(field.get("level_length", 0)) < FIELD_HEIGHT:
		errors.append("The level must be at least %d pixels long." % FIELD_HEIGHT)
	if float(field.get("scroll_speed", 0)) <= 0.0:
		errors.append("The scroll speed must be above zero.")
	var enemies: Array = definition["enemies"]
	for i in enemies.size():
		var e = enemies[i]
		if typeof(e) != TYPE_DICTIONARY or not ShooterBlocks.ENEMY_TYPES.has(e.get("type", "")):
			errors.append("Enemy %d has an unknown type." % (i + 1))
	var compiled := BlockCompiler.new(ShooterBlocks.library()).compile(definition["rules"])
	errors.append_array(compiled.errors)
	return errors


# --- Migrations ---------------------------------------------------------------

## v1 stored fixed points per enemy type; v2 expresses scoring as rules and adds field settings.
static func _migrate_v1_to_v2(doc: Dictionary) -> Dictionary:
	var def: Dictionary = doc.get("definition", {})
	var rules := []
	var points: Dictionary = def.get("points_per_enemy", {})
	for type in points:
		rules.append(_points_rule(type, int(points[type])))
	rules.append({"event": ShooterBlocks.EVENT_LEVEL_COMPLETE, "actions": [{"block": "win_game"}]})
	def.erase("points_per_enemy")
	def["rules"] = rules
	def["field"] = {
		"width": FIELD_WIDTH,
		"height": FIELD_HEIGHT,
		"level_length": int(def.get("level_length", 1600)),
		"scroll_speed": 30,
	}
	def.erase("level_length")
	if not def.has("seed"):
		def["seed"] = 1
	var player: Dictionary = def.get("player", {})
	player["fire_cooldown"] = int(player.get("fire_cooldown", 8))
	def["player"] = player
	doc["definition"] = def
	return doc
