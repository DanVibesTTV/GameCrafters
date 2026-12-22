extends RefCounted
## Authoring script for "Static Hive", the second itch.io teaser. Bugs have
## nested inside cabinet 13, and the ship flies through its circuit boards to
## the Hive Queen.
##
## It shows what the editor gained since Comet Crown: own sprites for the ship,
## enemies and blocks, terrain with named sections, waves that wait or are sent
## by a rule, enemy hitpoints, and enemies that heal each other.
##
## Like Comet Crown, the result is an ordinary Arcade design. After this first
## version, static_hive.gwgame is the source of truth: open it in the editor
## (Import), change it, and export it back over the file. Run
## tools/build_teasers.gd only to start over from this script.
##
## Level timeline: the level scrolls 30 px a second, so at(t) puts something at
## the top edge of the screen t seconds after the start. The ship meets it about
## ten seconds later.

const SONG := preload("res://teasers/static_hive/static_hive_song.gd")
const SPRITES := preload("res://teasers/static_hive/static_hive_sprites.gd")
const TITLE := "Static Hive"
const GAME_ID := "teaser-static-hive"
const SCROLL := 30.0
## Seconds until the escort wave that brings the queen.
const BOSS_CALL_T := 124.0

## Own enemy types: id -> [name, sprite, built-in type it acts like, hit size, hitpoints, points].
const ENEMIES := {
	"mite": ["Mite", "hive-mite", "grunt", 6, 1, 100],
	"moth": ["Moth", "hive-moth", "zigzag", 7, 2, 250],
	"wasp": ["Wasp", "hive-wasp", "diver", 5, 1, 200],
	"beetle": ["Beetle", "hive-beetle", "tank", 9, 9, 900],
	"nurse": ["Nurse bug", "hive-nurse", "zigzag", 6, 4, 600],
	"egg": ["Egg sac", "hive-egg", "tank", 6, 5, 400],
	"queen": ["Hive Queen", "hive-queen", "boss", 16, 190, 30000],
}
## Own block types: letter on the maps below -> [id, name, sprite, acts like].
const BLOCKS := {
	"#": ["board", "Circuit board", "hive-board", "steel"],
	"F": ["fuse", "Fuse", "hive-fuse", "brick"],
	"H": ["wax", "Hive wax", "hive-comb", "brick"],
	"~": ["wire", "Live wire", "hive-wire", "spikes"],
}

var _def: Dictionary


static func build() -> Dictionary:
	return new()._build()


func _build() -> Dictionary:
	var doc := ArcadeFormat.new_document(TITLE)
	doc["manifest"]["game_id"] = GAME_ID
	doc["manifest"]["game_version"] = "1.1.0"
	_def = doc["definition"]
	_def["seed"] = 13
	_def["field"]["scroll_speed"] = SCROLL
	_def["field"]["level_length"] = int(_at(BOSS_CALL_T) - 300)
	_def["player"] = {"x": 120, "y": 290, "lives": 3, "speed": 120, "fire_cooldown": 7, "weapon": "single", "sprite": "hive-ship"}
	for list in ["enemies", "waves", "rules", "blocks", "sections"]:
		_def[list] = []
	var sprites := SPRITES.build()
	add_types(_def, sprites)
	_level()
	_rules()
	var song := SONG.build()
	_def["music"] = {"song": song["song_id"], "start_section": "intro"}
	doc["assets"] = {"songs": {song["song_id"]: song}, "sprites": sprites}
	SoundPanel.apply_default(doc)
	# The song has its own lose tune.
	_def["sounds"]["moments"].erase("lose")
	# Wasps buzz as they dive, and the queen's hive rumbles.
	_def["sounds"]["enemies"] = {"wasp": "builtin-bug-buzz", "queen": "builtin-deep-rumble"}
	SoundPanel.sync_assets(doc)
	return doc


## Gives a definition the hive's enemy and block types.
static func add_types(def: Dictionary, sprites: Dictionary) -> void:
	for id in ENEMIES:
		var e: Array = ENEMIES[id]
		var height := SpriteFormat.art_rect(SpriteFormat.images(sprites[e[1]])).size.y
		def["enemy_types"].append({"id": id, "name": e[0], "sprite": e[1], "base": e[2], "radius": e[3], "height": height})
		def["enemy_hp"][id] = e[4]
	for letter in BLOCKS:
		var b: Array = BLOCKS[letter]
		def["block_types"].append({"id": b[0], "name": b[1], "sprite": b[2], "base": b[3]})


static func _at(t: float) -> float:
	return 320.0 + SCROLL * t


# --- Level ---------------------------------------------------------------------

func _wave(id: String, name: String, settings: Dictionary = {}) -> String:
	var w := ShooterBlocks.default_wave(id, name)
	w.merge(settings, true)
	_def["waves"].append(w)
	return id


func _put(type: String, x: float, t: float, wave: String = "") -> void:
	var e := {"type": type, "x": int(clampf(x, 8, 232)), "at": int(_at(t))}
	if wave != "":
		e["wave"] = wave
	_def["enemies"].append(e)


func _row(type: String, xs: Array, t: float, wave: String = "") -> void:
	for x in xs:
		_put(type, x, t, wave)


func _section(id: String, name: String) -> String:
	_def["sections"].append({"id": id, "name": name})
	return id


## Paints rows of blocks, top row first; the lowest row comes on screen at t.
func _map(section: String, t: float, rows: Array) -> void:
	var size := ShooterBlocks.BLOCK_SIZE
	var bottom := int(_at(t)) / size
	for r in rows.size():
		var line: String = rows[rows.size() - 1 - r]
		assert(line.length() == 15, line)
		for col in 15:
			if line[col] != ".":
				_def["blocks"].append({"type": BLOCKS[line[col]][0], "x": col * size, "at": (bottom + r) * size, "section": section})


func _level() -> void:
	# Part 1: the front panel. Learn the bugs, then shoot a way through the fuses.
	_row("mite", [40, 72, 104, 136, 168, 200], 2.5, _wave("scouts", "Scout mites"))
	_row("mite", [30, 30, 30, 30, 30], 7.0, _wave("swarm-r", "Right swarm", {"path": "swoop_right", "fire": "aimed", "gap": 0.35}))
	_row("mite", [210, 210, 210, 210, 210], 10.5, _wave("swarm-l", "Left swarm", {"path": "swoop_left", "fire": "aimed", "gap": 0.35}))
	_row("moth", [60, 120, 180], 14.0, _wave("moths-1", "Moths", {"shot_speed": 160}))
	var panel := _section("panel", "Front panel")
	_map(panel, 18.0, [
		"####FFFFFFF####",
		"###..FFFFF..###"])
	# These mites sit behind the fuses until the ship breaks through.
	_row("mite", [72, 104, 136, 168], 20.5, _wave("ambush", "Ambush", {"wait_section": panel, "path": "dive", "speed": 170, "gap": 0.2, "terrain": "pass"}))
	_row("wasp", [50, 190, 90, 150], 26.0, _wave("wasps-1", "First wasps", {"gap": 0.5}))

	# Part 2: the wiring. A slalom between live wires.
	var wiring := _section("wiring", "The wiring")
	_map(wiring, 31.0, ["########~......"])
	_row("moth", [180, 210], 32.5, _wave("wire-moths-1", "Wire moths", {"path": "hover", "fire": "aimed", "terrain": "pass", "speed": 90}))
	_map(wiring, 36.0, ["......~########"])
	_row("mite", [20, 45, 70], 38.0, _wave("wire-mites", "Wire mites", {"fire": "down", "shot_speed": 155}))
	_map(wiring, 41.0, ["####~.....~####", "####.......####"])
	_row("wasp", [120, 120, 120, 120], 43.5, _wave("wasps-2", "Tunnel wasps", {"gap": 0.4, "terrain": "pass", "speed": 120}))
	# The first nurse keeps two beetles alive: shoot the nurse first.
	_row("beetle", [75, 165], 48.0, _wave("clinic", "The clinic", {"fire": "spread3", "speed": 85, "shot_speed": 145}))
	_put("nurse", 120, 48.8, "clinic")

	# Part 3: the nest. Wax walls, and egg sacs that burst into shots.
	var nest := _section("nest", "The nest")
	_map(nest, 57.0, [
		"##HHHH...HHHH##",
		"#HHH.......HHH#"])
	_row("egg", [88, 120, 152], 59.0, _wave("eggs-1", "Egg sacs", {"fire": "none", "speed": 60, "terrain": "pass"}))
	# Comes only when every egg of the wave above was shot.
	_row("mite", [30, 60, 90, 120, 150, 180, 210], 62.0, _wave("hatched", "Hatchlings", {"on_cue": true, "fire": "aimed", "speed": 130, "terrain": "pass"}))
	_map(nest, 64.5, [
		"HHHHHHHHHHHHHHH",
		"##HHHHHHHHHHH##"])
	_row("moth", [70, 120, 170], 67.0, _wave("nest-moths", "Nest guards", {"path": "hover", "fire": "spread3", "speed": 80, "terrain": "pass", "shot_speed": 155}))
	_row("egg", [40, 200, 80, 160], 72.0, _wave("eggs-2", "More egg sacs", {"fire": "aimed", "speed": 70}))
	_put("nurse", 120, 73.0, "eggs-2")
	_map(nest, 77.0, [
		"~HH#.......#HH~"])
	_row("mite", [120, 120, 120, 120, 120, 120], 79.0, _wave("loopers", "Loopers", {"path": "loop", "fire": "aimed", "gap": 0.3, "speed": 125, "shot_speed": 180, "terrain": "pass"}))

	# Part 4: the power core. Everything at once.
	_row("wasp", [30, 210, 60, 180, 90, 150, 120, 120], 85.0, _wave("wasps-3", "Wasp swarm", {"gap": 0.28, "speed": 135, "shot_speed": 200, "fire": "aimed"}))
	var core := _section("core", "Power core")
	_map(core, 90.0, [
		"####~.....~####",
		"####.......####",
		"###.........###"])
	_row("beetle", [90, 150], 92.5, _wave("core-guards", "Core guards", {"fire": "ring8", "speed": 80, "terrain": "pass", "shot_speed": 140}))
	_put("nurse", 120, 93.0, "core-guards")
	_map(core, 98.0, [
		"......~#~......",
		"FFFFFF###FFFFFF"])
	_row("mite", [30, 30, 30, 30, 30], 101.0, _wave("cross-r", "Crossfire right", {"path": "swoop_right", "fire": "spread3", "gap": 0.3, "shot_speed": 165, "terrain": "pass"}))
	_row("mite", [210, 210, 210, 210, 210], 101.0, _wave("cross-l", "Crossfire left", {"path": "swoop_left", "fire": "spread3", "gap": 0.3, "shot_speed": 165, "terrain": "pass"}))
	_map(core, 107.0, ["#####~...~#####"])
	_row("moth", [60, 180], 110.0, _wave("spinners", "Spinner moths", {"path": "hover", "fire": "spiral", "speed": 70, "shot_speed": 135, "terrain": "pass"}))
	_row("wasp", [40, 200, 70, 170, 100, 140], 116.0, _wave("wasps-4", "Last swarm", {"gap": 0.3, "speed": 140, "fire": "aimed", "shot_speed": 200}))

	# The escort brings the queen. Destroyed or escaped, she comes next.
	_row("moth", [50, 190], BOSS_CALL_T, _wave("escort", "Royal escort", {"path": "hover", "fire": "spread5", "speed": 95, "shot_speed": 180}))
	_put("nurse", 120, BOSS_CALL_T + 0.6, "escort")
	_put("queen", 120, BOSS_CALL_T + 6.0, _wave("queen", "The Hive Queen", {"on_cue": true, "fire": "spread3", "shot_speed": 165}))


# --- Rules -----------------------------------------------------------------------

func _rule(event: String, actions: Array, condition = null) -> void:
	var r := {"event": event, "actions": actions}
	if condition != null:
		r["condition"] = condition
	_def["rules"].append(r)


static func _a(block: String, params: Dictionary = {}) -> Dictionary:
	return {"block": block, "params": params} if not params.is_empty() else {"block": block}


static func _all(children: Array) -> Dictionary:
	return {"block": "all", "children": children}


func _rules() -> void:
	var E := ShooterBlocks
	_rule(E.EVENT_GAME_START, [_a("show_message", {"text": "CABINET 13 IS BUGGED"})])
	for id in ENEMIES:
		_rule(E.EVENT_ENEMY_DESTROYED, [_a("add_score", {"amount": ENEMIES[id][5]})], _a("enemy_type_is", {"type": id}))
	_rule(E.EVENT_BLOCK_DESTROYED, [_a("add_score", {"amount": 10})])
	# Chain bonus, as in Comet Crown.
	_rule(E.EVENT_WAVE_DESTROYED, [_a("add_multiplier", {"value": 0.25}), _a("add_score", {"amount": 500})])
	_rule(E.EVENT_WAVE_ESCAPED, [_a("reset_multiplier")])
	_rule(E.EVENT_PLAYER_HIT, [_a("reset_multiplier"), _a("clear_bullets")])

	# Nurses patch up the bugs around them every two seconds.
	_rule(E.EVENT_ENEMY_SECOND, [_a("add_hitpoints", {"to": "near", "amount": 2})],
		_all([_a("enemy_type_is", {"type": "nurse"}), _a("cooldown", {"seconds": 2})]))
	# Egg sacs burst into a ring of shots. The first nest hatches when it is cleared.
	_rule(E.EVENT_ENEMY_DESTROYED, [_a("fire_bullets", {"pattern": "ring8", "speed": 65})], _a("enemy_type_is", {"type": "egg"}))
	_rule(E.EVENT_WAVE_DESTROYED, [_a("show_message", {"text": "THEY ARE HATCHING"}), _a("send_wave", {"wave": "hatched"})], _a("wave_is", {"wave": "eggs-1"}))

	# Power-ups for clearing whole waves.
	var drops := {"scouts": "double", "wasps-1": "spread", "wasps-2": "shield", "clinic": "bomb",
		"hatched": "rapid", "eggs-2": "double", "loopers": "spread", "wasps-3": "bomb", "core-guards": "life",
		"cross-l": "rapid", "wasps-4": "spread", "escort": "shield"}
	for wave in drops:
		_rule(E.EVENT_WAVE_DESTROYED, [_a("drop_powerup", {"kind": drops[wave]})], _a("wave_is", {"wave": wave}))

	# Each part of the cabinet pays out when the ship is through it.
	_rule(E.EVENT_SECTION_PASSED, [_a("add_score", {"amount": 1000}), _a("show_message", {"text": "FRONT PANEL OPEN"})], _a("section_is", {"section": "panel"}))
	_rule(E.EVENT_SECTION_PASSED, [_a("add_score", {"amount": 2000}), _a("show_message", {"text": "INTO THE NEST"}), _a("play_music_section", {"section": "bridge", "switch": "pattern"})],
		_a("section_is", {"section": "wiring"}))
	_rule(E.EVENT_SECTION_PASSED, [_a("add_score", {"amount": 3000}), _a("show_message", {"text": "NEST CLEARED"})], _a("section_is", {"section": "nest"}))
	_rule(E.EVENT_SECTION_PASSED, [_a("add_score", {"amount": 4000}), _a("show_message", {"text": "CORE REACHED"})], _a("section_is", {"section": "core"}))
	_rule(E.EVENT_ENEMY_DESTROYED, [_a("set_var", {"var": "bonus_life", "value": 1.0}), _a("add_lives", {"amount": 1}), _a("show_message", {"text": "EXTRA LIFE"})],
		_all([_a("score_at_least", {"amount": 60000}), _a("var_compare", {"var": "bonus_life", "op": "==", "value": 0.0})]))

	# The queen.
	for ev in [E.EVENT_WAVE_DESTROYED, E.EVENT_WAVE_ESCAPED]:
		_rule(ev, [_a("show_message", {"text": "WARNING"}), _a("play_music_section", {"section": "warning", "switch": "bar"}), _a("send_wave", {"wave": "queen"})],
			_a("wave_is", {"wave": "escort"}))
	_rule(E.EVENT_BOSS_ARRIVES, [_a("show_message", {"text": "THE HIVE QUEEN"})])
	_rule(E.EVENT_EVERY_SECOND, [_a("boss_fires", {"pattern": "ring16", "speed": 100})],
		_all([_a("boss_on_screen"), _a("cooldown", {"seconds": 2})]))
	_rule(E.EVENT_EVERY_SECOND, [_a("spawn_enemy", {"type": "mite", "x": 40}), _a("spawn_enemy", {"type": "mite", "x": 200})],
		_all([_a("boss_on_screen"), _a("cooldown", {"seconds": 5})]))
	# A ship that lost its weapon gets a new one now and then.
	_rule(E.EVENT_EVERY_SECOND, [_a("drop_powerup", {"kind": "rapid"})], _all([_a("boss_on_screen"), _a("cooldown", {"seconds": 20})]))
	_rule(E.EVENT_BOSS_PHASE, [
		_a("show_message", {"text": "NURSES HEAL HER"}), _a("set_boss_attack", {"fire": "spread5"}), _a("set_boss_speed", {"percent": 140}),
		_a("spawn_enemy", {"type": "nurse", "x": 70}), _a("spawn_enemy", {"type": "nurse", "x": 170}), _a("drop_powerup", {"kind": "shield"}),
	], _a("boss_phase_is", {"phase": 2}))
	_rule(E.EVENT_BOSS_PHASE, [
		_a("show_message", {"text": "THE HIVE RAGES"}), _a("play_music_section", {"section": "rage", "switch": "bar"}), _a("clear_bullets"),
		_a("set_boss_attack", {"fire": "spiral"}), _a("set_boss_speed", {"percent": 180}), _a("drop_powerup", {"kind": "bomb"}),
	], _a("boss_phase_is", {"phase": 3}))
	_rule(E.EVENT_ENEMY_DESTROYED, [
		_a("clear_bullets"), _a("play_music_section", {"section": "win", "switch": "beat"}), _a("show_message", {"text": "HIVE SHUT DOWN"}),
	], _a("enemy_type_is", {"type": "queen"}))
	_rule(E.EVENT_LEVEL_COMPLETE, [_a("add_score", {"amount": 5000}), _a("win_game")])
	_rule(E.EVENT_PLAYER_HIT, [_a("play_music_section", {"section": "lose", "switch": "now"})], _a("lives_at_most", {"amount": 0}))
