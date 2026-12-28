class_name AssetChecks
extends RefCounted
## Checks every studio's format needs: the songs, sprites and sounds a game
## uses are in its assets and work, and its rules only name things that exist.
## Valid assets are upgraded to their current format in place.


## The game's song must be in its assets, play, and have the sections its rules name.
## [param checked] keeps the section names of songs that are fine (song id ->
## names), so a game that is checked level by level checks each song once.
static func check_music(document: Dictionary, lib: BlockLibrary, checked := {}) -> PackedStringArray:
	var errors := PackedStringArray()
	var definition: Dictionary = document["definition"]
	var music: Dictionary = definition.get("music", {})
	var song_id := String(music.get("song", ""))
	var sections := []
	if song_id != "":
		if not checked.has(song_id):
			var songs = document.get("assets", {}).get("songs", {})
			var song = songs.get(song_id) if typeof(songs) == TYPE_DICTIONARY else null
			if typeof(song) != TYPE_DICTIONARY:
				errors.append("The game's song is missing. Pick a song in Music.")
				return errors
			var prepared := SongFormat.prepare(song)
			if not prepared.ok():
				errors.append("The game's song is broken: %s" % prepared.errors[0])
				return errors
			songs[song_id] = prepared.document
			checked[song_id] = SongFormat.section_names(prepared.document)
		sections = checked[song_id]
		if not String(music.get("start_section", "")) in sections:
			errors.append("Music starts with a section the song does not have. Pick another start section.")
	var rules: Array = definition["rules"]
	for i in rules.size():
		for a in rules[i].get("actions", []):
			var spec: Dictionary = lib.actions.get(a.get("block", ""), {})
			for pname in spec.get("params", {}):
				if spec["params"][pname].get("type") != "section":
					continue
				var wanted := String(a.get("params", {}).get(pname, ""))
				if song_id == "":
					errors.append("Rule %d plays music, but the game has no song. Pick one in Music." % (i + 1))
				elif not wanted in sections:
					errors.append("Rule %d plays music section \"%s\", which the song does not have." % [i + 1, wanted])
	return errors


## Every sprite the game uses must be in its assets, and valid. [param uses]:
## [{"name", "sprite"}], with "stage": true where a stage is meant.
## [param fix] tells the player what to do about a missing one.
static func check_sprites(document: Dictionary, uses: Array, fix: String) -> PackedStringArray:
	var errors := PackedStringArray()
	var sprites = document.get("assets", {}).get("sprites", {})
	for use in uses:
		var sprite = sprites.get(use["sprite"]) if typeof(sprites) == TYPE_DICTIONARY else null
		if typeof(sprite) != TYPE_DICTIONARY:
			errors.append("%s uses a sprite that is missing. %s" % [use["name"], fix])
			continue
		var prepared := SpriteFormat.prepare(sprite)
		if prepared.ok():
			sprites[use["sprite"]] = prepared.document
			if SpriteFormat.is_stage(prepared.document) != use.get("stage", false):
				errors.append("%s uses %s. %s" % [use["name"], "a sprite that is not a stage" if use.get("stage", false) else "a stage as its sprite", fix])
		else:
			errors.append("%s uses a broken sprite: %s" % [use["name"], prepared.errors[0]])
	return errors


## Every sound the game uses must be in its assets, valid, and loop or play
## once as its place needs. (A loop in place of a shot would never end.)
## [param uses]: [{"name", "sound", "loop"}].
static func check_sounds(document: Dictionary, uses: Array) -> PackedStringArray:
	var errors := PackedStringArray()
	var sounds = document.get("assets", {}).get("sounds", {})
	var recorded := {}
	for use in uses:
		var sound = sounds.get(use["sound"]) if typeof(sounds) == TYPE_DICTIONARY else null
		if typeof(sound) != TYPE_DICTIONARY:
			errors.append("%s uses a sound that is missing. Pick another one." % use["name"])
			continue
		var prepared := SoundFormat.prepare(sound)
		if not prepared.ok():
			errors.append("%s uses a broken sound: %s" % [use["name"], prepared.errors[0]])
			continue
		sounds[use["sound"]] = prepared.document
		if prepared.document["loop"] != use["loop"]:
			errors.append("%s needs a sound that %s, and \"%s\" does not." % [use["name"], "loops" if use["loop"] else "plays once", prepared.document["title"]])
		if SoundFormat.is_recording(prepared.document):
			recorded[use["sound"]] = SoundClip.seconds(prepared.document["recording"])
	var total: float = recorded.values().reduce(func(a, b): return a + b, 0.0)
	if total > SoundClip.MAX_GAME_SECONDS:
		errors.append("The recordings in this game are %d seconds long together. The limit is %d, so use fewer or shorter ones." % [ceili(total), SoundClip.MAX_GAME_SECONDS])
	return errors


## Rule blocks that name something in the game (a wave, a bumper) must name one
## that exists. [param names]: parameter type -> known ids. [param kinds]:
## parameter type -> how a message calls it ("a wave").
static func check_names(rules: Array, lib: BlockLibrary, names: Dictionary, kinds: Dictionary) -> PackedStringArray:
	var errors := PackedStringArray()
	for i in rules.size():
		var blocks: Array = rules[i].get("actions", []).duplicate()
		var stack: Array = [rules[i].get("condition")] if rules[i].get("condition") != null else []
		while not stack.is_empty():
			var c: Dictionary = stack.pop_back()
			blocks.append(c)
			stack.append_array(c.get("children", []))
		for b in blocks:
			var id: String = b.get("block", "")
			var spec: Dictionary = lib.conditions.get(id, lib.actions.get(id, {}))
			for pname in spec.get("params", {}):
				var type: String = spec["params"][pname].get("type", "")
				if names.has(type) and not names[type].has(b.get("params", {}).get(pname, "")):
					errors.append("Rule %d names %s that no longer exists. Pick another one." % [i + 1, kinds[type]])
	return errors
