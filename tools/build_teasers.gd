extends SceneTree
## Writes the teaser designs from their authoring scripts:
##   godot --headless --path . --script res://tools/build_teasers.gd
## This overwrites the .gwgame and .gwsong files, so any edits made in the
## editor since are lost. See teasers/comet_crown/comet_crown_design.gd.

const TEASERS := {
	"res://teasers/comet_crown/comet_crown_design.gd": "res://teasers/comet_crown/comet_crown",
}


func _initialize() -> void:
	var failed := false
	for script_path in TEASERS:
		var doc: Dictionary = load(script_path).build()
		var result := ArcadeFormat.prepare(doc)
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
			print("Wrote %s.%s and .%s (%d enemies, %d waves, %d rules)" % [base, GamePackage.EXTENSION, SongFormat.EXTENSION,
				doc["definition"]["enemies"].size(), doc["definition"]["waves"].size(), doc["definition"]["rules"].size()])
	quit(1 if failed else 0)
