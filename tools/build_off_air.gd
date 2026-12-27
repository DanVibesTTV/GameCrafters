extends SceneTree
## Packs OFF AIR from what its scripts in teasers/off_air/source make:
##   node teasers/off_air/source/build.cjs /tmp/off-air.json
##   godot --headless --path . --script res://tools/build_off_air.gd -- /tmp/off-air.json
## This overwrites changes made to the game in the editor.

const GAME := "res://teasers/off_air/off-air.gwgame"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var doc = JSON.parse_string(FileAccess.get_file_as_string(args[0])) if args.size() == 1 else null
	if typeof(doc) != TYPE_DICTIONARY:
		printerr("Give it the file that build.cjs wrote.")
		quit(1)
		return
	var result := ArcadeFormat.prepare(doc)
	if not result.ok():
		printerr("\n".join(result.errors))
		quit(1)
		return
	for hint in ArcadeFormat.hints(result.document["definition"]):
		print("Hint: ", hint)
	var error := GamePackage.write_file(GAME, result.document)
	print("Wrote %s: %s" % [GAME, error_string(error)])
	quit(1 if error else 0)
