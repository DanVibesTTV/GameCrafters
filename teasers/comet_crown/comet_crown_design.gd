extends RefCounted
## Authoring script for "Comet Crown", the first itch.io teaser.
##
## The teaser is an ordinary Arcade design: this script only writes the
## design file (comet_crown.gwgame) and its song (comet_crown.gwsong) with the
## same format the editor saves. The teaser build plays the .gwgame through
## ShooterRuntime, exactly like a playtest. After this first version, the
## .gwgame is the source of truth: open it in the editor (Import), change it,
## export it back over the file. Run tools/build_teasers.gd only to start over
## from this script.
##
## Level timeline: an enemy placed at "at" enters the screen at
## distance = at - 320. The level scrolls 30 px a second, so at(t) puts an
## enemy on screen t seconds after the start.

const TITLE := "Comet Crown"
const GAME_ID := "teaser-comet-crown"
const SONG_ID := "teaser-comet-crown-song"
const SCROLL := 30.0
## Seconds until the escort wave that brings the boss.
const BOSS_CALL_T := 132.0

var _def: Dictionary


static func build() -> Dictionary:
	return new()._build()


func _build() -> Dictionary:
	var doc := ArcadeFormat.new_document(TITLE)
	doc["manifest"]["game_id"] = GAME_ID
	doc["manifest"]["game_version"] = "1.1.0"
	_def = doc["definition"]
	_def["seed"] = 2027
	_def["field"]["scroll_speed"] = SCROLL
	_def["field"]["level_length"] = int(_at(BOSS_CALL_T) - 300)
	_def["player"] = {"x": 120, "y": 290, "lives": 3, "speed": 115, "fire_cooldown": 7, "weapon": "single"}
	_def["enemies"] = []
	_def["waves"] = []
	_def["rules"] = []
	_level()
	_rules()
	_def["music"] = {"song": SONG_ID, "start_section": "intro"}
	doc["assets"] = {"songs": {SONG_ID: song()}}
	SoundPanel.apply_default(doc)
	# The song has its own defeat tune.
	_def["sounds"]["moments"].erase("lose")
	# The Crown rumbles while it is on screen.
	_def["sounds"]["enemies"] = {"boss": "builtin-deep-rumble"}
	SoundPanel.sync_assets(doc)
	return doc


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


func _row(type: String, xs: Array, t: float, wave: String = "", dt: float = 0.0) -> void:
	for i in xs.size():
		_put(type, xs[i], t + dt * i, wave)


func _level() -> void:
	# Stage 1: warm-up. Learn to move, shoot, and grab the double shot.
	_row("grunt", [40, 72, 104, 136, 168, 200], 3.0, _wave("scouts", "Scouts"))
	_row("grunt", [30, 30, 30, 30, 30], 8.0, _wave("swoop-r1", "Right swoop", {"path": "swoop_right", "fire": "aimed", "gap": 0.35}))
	_row("grunt", [210, 210, 210, 210, 210], 12.0, _wave("swoop-l1", "Left swoop", {"path": "swoop_left", "fire": "aimed", "gap": 0.35}))
	_row("zigzag", [60, 120, 180], 16.0, _wave("weavers", "Weavers", {"shot_speed": 130}))
	_row("diver", [50, 190, 90, 150], 21.0, _wave("divers-1", "First divers", {"gap": 0.5}))

	# Stage 2: enemies shoot back for real. The spread shot is on offer.
	_row("zigzag", [50, 120, 190], 27.0, _wave("hover-1", "Hover gunners", {"path": "hover", "fire": "spread3", "speed": 80, "shot_speed": 130}))
	_put("tank", 120, 33.0, _wave("tank-1", "Lone tank", {"fire": "spread3", "shot_speed": 120}))
	_row("grunt", [80, 160], 33.5, "tank-1")
	_row("grunt", [120, 120, 120, 120, 120, 120], 38.0, _wave("loopers", "Loopers", {"path": "loop", "fire": "aimed", "gap": 0.3, "speed": 120, "shot_speed": 150}))
	_row("grunt", [30, 60, 90, 120, 150, 180, 210], 45.0, _wave("rain", "Rain", {"fire": "down", "speed": 160, "shot_speed": 160}))
	_row("grunt", [210, 180, 150, 120, 90, 60, 30], 47.0, "rain")
	_row("tank", [70, 170], 51.0, _wave("tanks-2", "Twin tanks", {"fire": "spread5", "shot_speed": 130}))
	_row("diver", [40, 200, 80, 160, 120, 120], 56.0, _wave("divers-2", "Diver pack", {"gap": 0.3, "speed": 130, "fire": "aimed", "shot_speed": 170}))

	# Stage 3: crossfire. Two sides at once, spirals and a tank wall.
	_row("grunt", [30, 30, 30, 30, 30, 30], 62.0, _wave("cross-r", "Crossfire right", {"path": "swoop_right", "fire": "spread3", "gap": 0.3, "shot_speed": 140}))
	_row("grunt", [210, 210, 210, 210, 210, 210], 62.0, _wave("cross-l", "Crossfire left", {"path": "swoop_left", "fire": "spread3", "gap": 0.3, "shot_speed": 140}))
	_row("zigzag", [70, 170], 69.0, _wave("spinners", "Spinners", {"path": "hover", "fire": "spiral", "speed": 60, "shot_speed": 110}))
	_row("tank", [50, 120, 190], 76.0, _wave("tank-wall", "Tank wall", {"fire": "ring16", "speed": 70, "shot_speed": 120}))
	_row("diver", [30, 210, 60, 180, 90, 150, 120, 120], 83.0, _wave("swarm", "Swarm", {"gap": 0.25, "speed": 140, "fire": "aimed", "shot_speed": 180}))
	_row("zigzag", [40, 200, 120], 88.0, _wave("hover-2", "Hover gunners II", {"path": "hover", "fire": "spread5", "speed": 70, "shot_speed": 150}))

	# Stage 4: the gauntlet. Everything together, faster.
	_row("grunt", [120, 120, 120, 120, 120, 120, 120, 120], 95.0, _wave("loopers-2", "Loop storm", {"path": "loop", "fire": "spread3", "gap": 0.25, "speed": 140, "shot_speed": 160}))
	_row("tank", [40, 200], 101.0, _wave("tanks-3", "Gate tanks", {"fire": "ring16", "speed": 60, "shot_speed": 130}))
	_row("zigzag", [80, 160], 102.0, _wave("spinners-2", "Spinners II", {"path": "hover", "fire": "spiral", "speed": 60, "shot_speed": 130}))
	_row("grunt", [20, 50, 80, 110, 140, 170, 200, 230], 109.0, _wave("rain-2", "Downpour", {"fire": "aimed", "speed": 190, "shot_speed": 190}))
	_row("grunt", [230, 200, 170, 140, 110, 80, 50, 20], 110.5, "rain-2")
	_row("diver", [40, 200, 70, 170, 100, 140, 120, 60, 180, 120], 116.0, _wave("swarm-2", "Last swarm", {"gap": 0.22, "speed": 150, "fire": "aimed", "shot_speed": 190}))
	_row("grunt", [30, 30, 30, 30, 30], 122.0, _wave("cross-r2", "Crossfire right II", {"path": "swoop_right", "fire": "spread3", "gap": 0.3, "speed": 120, "shot_speed": 170}))
	_row("grunt", [210, 210, 210, 210, 210], 124.0, _wave("cross-l2", "Crossfire left II", {"path": "swoop_left", "fire": "spread3", "gap": 0.3, "speed": 120, "shot_speed": 170}))

	# The escort calls the boss. Destroyed or escaped, the Crown comes next.
	_row("zigzag", [40, 100, 140, 200], BOSS_CALL_T, _wave("escort", "Crown escort", {"path": "hover", "fire": "spread5", "speed": 90, "shot_speed": 160}))
	_put("boss", 120, BOSS_CALL_T + 6.0, _wave("crown", "The Crown", {"on_cue": true, "fire": "spread3", "shot_speed": 140}))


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
	_rule(E.EVENT_GAME_START, [_a("show_message", {"text": "DEFEND THE CAFE"})])
	# Points per enemy type. The multiplier counts.
	var points := {"grunt": 100, "zigzag": 250, "diver": 200, "tank": 800, "boss": 25000}
	for type in points:
		_rule(E.EVENT_ENEMY_DESTROYED, [_a("add_score", {"amount": points[type]})], _a("enemy_type_is", {"type": type}))
	# Chain bonus: every wave cleared whole adds x0.25. Getting hit or letting a
	# wave through resets it.
	_rule(E.EVENT_WAVE_DESTROYED, [_a("add_multiplier", {"value": 0.25}), _a("add_score", {"amount": 500})])
	_rule(E.EVENT_WAVE_ESCAPED, [_a("reset_multiplier")])
	_rule(E.EVENT_PLAYER_HIT, [_a("reset_multiplier"), _a("clear_bullets")])
	# Power-ups, earned by clearing waves whole.
	_drop_on("scouts", "double")
	_drop_on("divers-1", "shield")
	_drop_on("hover-1", "spread")
	_drop_on("tanks-2", "bomb")
	_drop_on("divers-2", "shield")
	_drop_on("cross-l", "double")
	_drop_on("tank-wall", "rapid")
	_drop_on("hover-2", "shield")
	_drop_on("tanks-3", "life")
	_drop_on("swarm-2", "spread")
	_drop_on("escort", "shield")
	# Tanks sometimes leave a bomb behind.
	_rule(E.EVENT_ENEMY_DESTROYED, [_a("drop_powerup", {"kind": "bomb"})],
		_all([_a("enemy_type_is", {"type": "tank"}), _a("chance", {"percent": 20})]))
	# One extra life at 60,000 points.
	_rule(E.EVENT_ENEMY_DESTROYED, [_a("set_var", {"var": "bonus_life", "value": 1.0}), _a("add_lives", {"amount": 1}), _a("show_message", {"text": "EXTRA LIFE"})],
		_all([_a("score_at_least", {"amount": 60000}), _a("var_compare", {"var": "bonus_life", "op": "==", "value": 0.0})]))
	# Spinners leave a ring of shots behind.
	_rule(E.EVENT_ENEMY_DESTROYED, [_a("fire_bullets", {"pattern": "ring8", "speed": 70})],
		_all([_a("wave_is", {"wave": "spinners-2"})]))

	# The boss. The escort leaving, either way, sends the Crown and switches
	# the music to the warning, which runs into the boss loop.
	for ev in [E.EVENT_WAVE_DESTROYED, E.EVENT_WAVE_ESCAPED]:
		_rule(ev, [_a("show_message", {"text": "WARNING"}), _a("play_music_section", {"section": "warning", "switch": "bar"}), _a("send_wave", {"wave": "crown"})],
			_a("wave_is", {"wave": "escort"}))
	_rule(E.EVENT_BOSS_ARRIVES, [_a("show_message", {"text": "THE CROWN"}), _a("set_scroll_speed", {"speed": 70})])
	# Phase 1: aimed spreads, plus a ring every few seconds.
	_rule(E.EVENT_EVERY_SECOND, [_a("boss_fires", {"pattern": "ring16", "speed": 90})],
		_all([_a("boss_on_screen"), _a("chance", {"percent": 55})]))
	# Phase 2: faster, five-way spreads, bigger rings.
	_rule(E.EVENT_BOSS_PHASE, [
		_a("show_message", {"text": "PHASE 2"}), _a("set_boss_attack", {"fire": "spread5"}),
		_a("set_boss_speed", {"percent": 150}), _a("boss_fires", {"pattern": "ring16", "speed": 80}),
		_a("drop_powerup", {"kind": "shield"}),
	], _a("boss_phase_is", {"phase": 2}))
	_rule(E.EVENT_EVERY_SECOND, [_a("boss_fires", {"pattern": "spread3", "speed": 170})],
		_all([_a("boss_on_screen"), _a("chance", {"percent": 70})]))
	# Phase 3: spiral, rage tempo.
	_rule(E.EVENT_BOSS_PHASE, [
		_a("show_message", {"text": "FINAL PHASE"}), _a("set_boss_attack", {"fire": "spiral"}),
		_a("set_boss_speed", {"percent": 190}), _a("clear_bullets"), _a("set_music_speed", {"percent": 112}),
		_a("drop_powerup", {"kind": "bomb"}),
	], _a("boss_phase_is", {"phase": 3}))
	_rule(E.EVENT_ENEMY_DESTROYED, [
		_a("clear_bullets"), _a("set_music_speed", {"percent": 100}), _a("play_music_section", {"section": "victory", "switch": "beat"}),
		_a("show_message", {"text": "CROWN SHATTERED"}), _a("set_scroll_speed", {"speed": 30}),
	], _a("enemy_type_is", {"type": "boss"}))
	# Lives left at the end are worth points.
	_rule(E.EVENT_LEVEL_COMPLETE, [_a("add_score", {"amount": 5000}), _a("win_game")])
	_rule(E.EVENT_PLAYER_HIT, [_a("set_music_speed", {"percent": 100}), _a("play_music_section", {"section": "defeat", "switch": "now"})],
		_a("lives_at_most", {"amount": 0}))


func _drop_on(wave: String, kind: String) -> void:
	_rule(ShooterBlocks.EVENT_WAVE_DESTROYED, [_a("drop_powerup", {"kind": kind})], _a("wave_is", {"wave": wave}))


# --- Soundtrack --------------------------------------------------------------------

## "Comet Crown": D-minor stage theme, a warning siren, a boss loop and two
## jingles. Written in BuiltinSongs' lane notation (see there).
static func song() -> Dictionary:
	var B := BuiltinSongs
	var s := B._song(SONG_ID, "Comet Crown", 165, [
		{"name": "Lead", "wave": "square", "vol": 0.19, "decay": 0.5},
		{"name": "Chords", "wave": "pulse25", "vol": 0.10, "decay": 0.0},
		{"name": "Bass", "wave": "triangle", "vol": 0.44, "decay": 0.0},
		{"name": "Kick", "wave": "kick", "vol": 0.55, "decay": 9.0},
		{"name": "Snare", "wave": "snare", "vol": 0.26, "decay": 13.0},
		{"name": "Hi-hat", "wave": "hihat", "vol": 0.10, "decay": 45.0},
		{"name": "Boss lead", "wave": "saw", "vol": 0.15, "decay": 0.0},
		{"name": "Siren", "wave": "pulse12", "vol": 0.17, "decay": 0.0},
	])
	s["author"] = "GameCrafters"
	var beat := "K . H . S . H . K . H K S . H . "
	var fill := "K . H . S . H . K K S . S S S S "
	var four := "K . . . K . . . K . . . K . H . "
	var boss_beat := "K . H H S . H H K . H H S . S H "
	# 0
	B._add(s, "Intro", [
		[0, B._rest(32)],
		[1, B._arp("D4", "037", 16) + B._arp("A#3", "047", 16)],
		[2, B._oct_bass("D2") + B._oct_bass("A#1")],
		[3, four + "K . H . S . H . K K S . S S S S "],
	])
	# 1-6: stage loop
	B._add(s, "Stage A", [
		[0, "D5 . F5 . A5 . . . G5 . F5 . E5 . F5 . | D5 . . . A#4 . . . F4 . A#4 . D5 . F5 ."],
		[1, B._arp("D4", "037", 16) + B._arp("A#3", "047", 16)],
		[2, B._oct_bass("D2") + B._oct_bass("A#1")],
		[3, beat + beat],
	])
	B._add(s, "Stage B", [
		[0, "E5 . . . G5 . E5 . C5 . . . D5 . E5 . | C5 . . . A4 . . . E4 . A4 . C5 . E5 ."],
		[1, B._arp("C4", "047", 16) + B._arp("A3", "037", 16)],
		[2, B._oct_bass("C2") + B._oct_bass("A1")],
		[3, beat + beat],
	])
	B._add(s, "Stage C", [
		[0, "A5 . . . G5 . A5 . D6 . . . C6 . A5 . | A#5 . A5 . G5 . . . F5 . G5 . A#5 . D6 ."],
		[1, B._arp("D4", "037", 16) + B._arp("A#3", "047", 16)],
		[2, B._oct_bass("D2") + B._oct_bass("A#1")],
		[3, beat + beat],
	])
	B._add(s, "Stage D", [
		[0, "G5 . . . D5 . . . A#4 . D5 . G5 . A#5 . | A5 . . . C#6 . . . E6 . . . C#6 . == ."],
		[1, B._arp("G3", "037", 16) + B._arp("A3", "047", 16)],
		[2, B._oct_bass("G1") + B._oct_bass("A1")],
		[3, beat + fill],
	])
	B._add(s, "Stage E", [
		[0, "D6 C6 A5 F5 D5 F5 A5 C6 D6 C6 A5 F5 D5 F5 A5 C6 | A#5 A5 F5 D5 A#4 D5 F5 A5 A#5 A5 F5 D5 A#4 D5 F5 A5"],
		[1, B._arp("D4", "037", 16) + B._arp("A#3", "047", 16)],
		[2, B._oct_bass("D2") + B._oct_bass("A#1")],
		[3, beat + beat],
	])
	B._add(s, "Stage F", [
		[0, "C6 A#5 G5 E5 C5 E5 G5 A#5 C6 A#5 G5 E5 C5 E5 G5 A#5 | C#6 . . . A5 . . . E5 . . . A4 . == ."],
		[1, B._arp("C4", "047", 16) + B._arp("A3", "047", 16)],
		[2, B._oct_bass("C2") + B._oct_bass("A1")],
		[3, beat + fill],
	])
	# 7: warning siren, runs into the boss loop
	B._add(s, "Warning", [
		[7, "A5:102" + " :102".repeat(7) + " A5:202" + " :202".repeat(7) + " A5:102" + " :102".repeat(7) + " A5:202" + " :202".repeat(7)],
		[1, B._rest(32)],
		[2, "D2 . . . . . . . D2 . . . . . . . | D2 . . . D2 . . . D2 . D2 . D2 D2 D2 D2"],
		[3, "K . . . . . . . K . . . . . . . | K . . . K . . . S . S . S S S S"],
	])
	# 8-10: boss
	B._add(s, "Boss A", [
		[6, "D5 . . . A5 . D6 . C6 . A5 . F5 . E5 . | D5 . E5 . F5 . G5 . A5 . . . C#5 . E5 ."],
		[1, B._arp("D4", "037", 32)],
		[2, B._pump("D1", "D2", 32)],
		[3, boss_beat + boss_beat],
	])
	B._add(s, "Boss B", [
		[6, "F5 . . . A#5 . D6 . F6 . E6 . D6 . A#5 . | A5 . . . C#6 . E6 . A5:444 :444 :444 :444 E5 . C#5 ."],
		[1, B._arp("A#3", "047", 16) + B._arp("A3", "047", 16)],
		[2, B._pump("A#1", "A#2", 16) + B._pump("A1", "A2", 16)],
		[3, boss_beat + boss_beat],
	])
	B._add(s, "Boss C", [
		[6, "G5 A#5 D6 G6 . . D6 . A#5 . G5 . D6 . A#5 . | A5 C#6 E6 A6 . . E6 . C#6 . A5 . E5 . == ."],
		[1, B._arp("G3", "037", 16) + B._arp("A3", "047", 16)],
		[2, B._pump("G1", "G2", 16) + B._pump("A1", "A2", 16)],
		[3, boss_beat + "K . S . S . S S S S S S S S S S"],
	])
	# 11-12: jingles
	B._add(s, "Victory", [
		[0, "D5 . F#5 . A5 . D6 . . . A5 . D6 . . . | . . . . . . . . . . . . == . . ."],
		[1, B._arp("D4", "047", 24) + "== . . . . . . ."],
		[2, "D2 . . . D2 . . . D2 . . . D2 . . . | D1 . . . . . . . . . . . == . . ."],
		[3, "K . . . S . . . K . S . S S S S | K . . . . . . . . . . . . . . ."],
	])
	B._add(s, "Defeat", [
		[0, "A4 . . . . . G#4 . . . . . G4 . . . | F#4:204 :204 :204 :204 :204 :204 :204 :204 == . . . . . . ."],
		[1, B._rest(32)],
		[2, "D2 . . . . . . . . . . . . . . . | D1 . . . . . . . == . . . . . . ."],
		[3, "K . . . . . . . . . . . . . . . | K . . . . . . . . . . . . . . ."],
	])
	s["sections"] = [
		{"name": "intro", "order": [0], "next": "loop"},
		{"name": "loop", "order": [1, 2, 3, 4, 5, 6], "next": "loop"},
		{"name": "warning", "order": [7], "next": "boss"},
		{"name": "boss", "order": [8, 9, 8, 10], "next": "boss"},
		{"name": "victory", "order": [11], "next": ""},
		{"name": "defeat", "order": [12], "next": ""},
	]
	return s
