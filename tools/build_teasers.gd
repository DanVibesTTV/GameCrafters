extends SceneTree
## Writes the teaser designs from their authoring scripts:
##   godot --headless --path . --script res://tools/build_teasers.gd
## This overwrites the .gwgame and .gwsong files, so any edits made in the
## editor since are lost. See the *_design.gd script in each teaser's folder.
## Add a name to write only that teaser:  ... build_teasers.gd -- static_hive

const TEASERS := {
	"res://teasers/comet_crown/comet_crown_design.gd": "res://teasers/comet_crown/comet_crown",
	"res://teasers/static_hive/static_hive_design.gd": "res://teasers/static_hive/static_hive",
	"res://teasers/storm_relay/storm_relay_design.gd": "res://teasers/storm_relay/storm_relay",
	"res://showcase/rule_showcase_design.gd": "res://showcase/rule_showcase",
}


func _initialize() -> void:
	var failed := false
	var only := OS.get_cmdline_user_args()
	for script_path: String in TEASERS:
		if not only.is_empty() and not TEASERS[script_path].get_file() in only:
			continue
		var doc: Dictionary = load(script_path).build()
		var pinball := GamePackage.genre_of(doc) == PinballFormat.GENRE
		var result := PinballFormat.prepare(doc) if pinball else ArcadeFormat.prepare(doc)
		if not result.ok():
			printerr("%s is not valid:\n  %s" % [script_path, "\n  ".join(result.errors)])
			failed = true
			continue
		var base: String = TEASERS[script_path]
		var err := GamePackage.write_file(base + "." + GamePackage.EXTENSION, doc)
		var song: Dictionary = doc["assets"]["songs"].values()[0]
		var err2 := SongLibrary.write_file(base + "." + SongFormat.EXTENSION, song)
		if err != OK or err2 != OK:
			printerr("Could not write %s (%d, %d)" % [base, err, err2])
			failed = true
		else:
			var def: Dictionary = doc["definition"]
			var size := "%d parts" % def["parts"].size() if pinball else "%d enemies, %d waves" % [def["enemies"].size(), def["waves"].size()]
			print("Wrote %s.%s and .%s (%s, %d rules)" % [base, GamePackage.EXTENSION, SongFormat.EXTENSION, size, def["rules"].size()])
			if pinball:
				for hint in PinballFormat.hints(def):
					print("  Hint: ", hint)
	quit(1 if failed else 0)
