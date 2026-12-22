extends RefCounted
## Authoring script for the rule showcase: a short level in which one rule after
## the other fires, in order. rule_showcase.tscn plays it next to the rules, for
## videos and slides about the editor. It borrows Static Hive's art and song.
##
## The rules the showcase explains come first in the design, so STEPS[i]
## belongs to rule i + 1.

const HIVE := preload("res://teasers/static_hive/static_hive_design.gd")
const HIVE_SPRITES := preload("res://teasers/static_hive/static_hive_sprites.gd")
const HIVE_SONG := preload("res://teasers/static_hive/static_hive_song.gd")

## What each step says. "needs" is an event that must happen in the same moment,
## so the step waits until there is something to see.
const STEPS := [
	{"short": "Wave", "title": "Wave #1 is destroyed", "text": "The last bug of the wave is gone, so the rule shows a message and drops a power-up."},
	{"short": "Power-up", "title": "The ship picks it up", "text": "Collecting the spread shot is an event too. This rule pays out bonus points for it."},
	{"short": "Healing", "title": "The nurse heals the beetles", "text": "Every two seconds, each nurse bug gives hitpoints back to the bugs around it.", "needs": "enemy_healed"},
	{"short": "Next wave", "title": "The clinic is destroyed", "text": "A rule can send in another wave. The ambush only comes because the clinic fell."},
	{"short": "Terrain", "title": "The ship is through the gate", "text": "The blocks of the gate are a named section. Passing it doubles every score from here on."},
	{"short": "Boss", "title": "The boss arrives", "text": "The moment she comes on screen, the rule switches the music and shows the warning."},
	{"short": "Phase 2", "title": "The boss gets angry", "text": "At two thirds of her health, phase 2 begins: a new attack, and she moves faster."},
	{"short": "Win", "title": "The boss is destroyed", "text": "Her shots disappear, the win music starts, and a bonus is added to the score."},
]

var _def: Dictionary


static func build() -> Dictionary:
	return new()._build()


func _build() -> Dictionary:
	var doc := ArcadeFormat.new_document("Rule showcase")
	doc["manifest"]["game_id"] = "showcase-rules"
	doc["manifest"]["game_version"] = "1.0.0"
	_def = doc["definition"]
	_def["seed"] = 4
	_def["field"]["scroll_speed"] = 40
	_def["field"]["level_length"] = 2350
	_def["player"].merge({"speed": 120, "fire_cooldown": 9, "sprite": "hive-ship"}, true)
	_def["enemies"] = []
	_def["rules"] = []
	var sprites := HIVE_SPRITES.build()
	HIVE.add_types(_def, sprites)
	_def["enemy_hp"].merge({"beetle": 18, "nurse": 14, "queen": 60}, true)
	_level()
	_rules()
	var song := HIVE_SONG.build()
	_def["music"] = {"song": song["song_id"], "start_section": "stage"}
	doc["assets"] = {"songs": {song["song_id"]: song}, "sprites": sprites}
	return doc


func _wave(id: String, name: String, settings: Dictionary, members: Array) -> void:
	var w := ShooterBlocks.default_wave(id, name)
	w.merge(settings, true)
	_def["waves"].append(w)
	for m in members:
		_def["enemies"].append({"type": m[0], "x": m[1], "at": m[2], "wave": id})


func _level() -> void:
	_wave("wave-1", "Wave #1", {"fire": "none", "speed": 80}, [["mite", 60, 380], ["mite", 90, 380], ["mite", 120, 380], ["mite", 150, 380], ["mite", 180, 380]])
	_wave("clinic", "The clinic", {"path": "hover", "fire": "aimed", "speed": 130, "shot_speed": 70, "terrain": "pass"},
		[["beetle", 90, 700], ["beetle", 150, 700], ["nurse", 120, 760]])
	_wave("ambush", "Ambush", {"on_cue": true, "path": "swoop_right", "fire": "none", "gap": 0.35}, [["mite", 50, 720], ["mite", 50, 721], ["mite", 50, 722], ["mite", 50, 723]])
	_wave("queen", "The Hive Queen", {"fire": "spread3", "shot_speed": 80, "speed": 130}, [["queen", 120, 1480]])
	_def["sections"].append({"id": "gate", "name": "The gate"})
	for col in 15:
		var letter: String = "####~.....~####"[col]
		if letter != ".":
			_def["blocks"].append({"type": HIVE.BLOCKS[letter][0], "x": col * ShooterBlocks.BLOCK_SIZE, "at": 1040, "section": "gate"})


func _rules() -> void:
	var E := ShooterBlocks
	_rule(E.EVENT_WAVE_DESTROYED, HIVE._a("wave_is", {"wave": "wave-1"}),
		[HIVE._a("show_message", {"text": "WAVE #1 DESTROYED"}), HIVE._a("drop_powerup", {"kind": "spread"})])
	_rule(E.EVENT_POWERUP_COLLECTED, HIVE._a("powerup_is", {"kind": "spread"}),
		[HIVE._a("add_score", {"amount": 1000}), HIVE._a("show_message", {"text": "SPREAD SHOT BONUS"})])
	_rule(E.EVENT_ENEMY_SECOND, HIVE._all([HIVE._a("enemy_type_is", {"type": "nurse"}), HIVE._a("cooldown", {"seconds": 2})]),
		[HIVE._a("add_hitpoints", {"to": "near", "amount": 4})])
	_rule(E.EVENT_WAVE_DESTROYED, HIVE._a("wave_is", {"wave": "clinic"}),
		[HIVE._a("show_message", {"text": "AMBUSH!"}), HIVE._a("send_wave", {"wave": "ambush"})])
	_rule(E.EVENT_SECTION_PASSED, HIVE._a("section_is", {"section": "gate"}),
		[HIVE._a("set_multiplier", {"value": 2.0}), HIVE._a("show_message", {"text": "DOUBLE SCORE"})])
	_rule(E.EVENT_BOSS_ARRIVES, null,
		[HIVE._a("play_music_section", {"section": "warning", "switch": "bar"}), HIVE._a("show_message", {"text": "THE HIVE QUEEN"})])
	_rule(E.EVENT_BOSS_PHASE, HIVE._a("boss_phase_is", {"phase": 2}),
		[HIVE._a("set_boss_attack", {"fire": "ring8"}), HIVE._a("set_boss_speed", {"percent": 170}), HIVE._a("show_message", {"text": "PHASE 2"})])
	_rule(E.EVENT_ENEMY_DESTROYED, HIVE._a("enemy_type_is", {"type": "queen"}),
		[HIVE._a("clear_bullets"), HIVE._a("play_music_section", {"section": "win", "switch": "beat"}), HIVE._a("add_score", {"amount": 25000}), HIVE._a("show_message", {"text": "HIVE SHUT DOWN"})])
	# Points for the bigger bugs. The showcase does not explain these. Mites give
	# none, so no number covers the power-up that Wave #1 drops.
	for type in ["beetle", "nurse"]:
		_rule(E.EVENT_ENEMY_DESTROYED, HIVE._a("enemy_type_is", {"type": type}), [HIVE._a("add_score", {"amount": HIVE.ENEMIES[type][5]})])
	_rule(E.EVENT_LEVEL_COMPLETE, null, [HIVE._a("win_game")])


func _rule(event: String, condition, actions: Array) -> void:
	var r := {"event": event, "actions": actions}
	if condition != null:
		r["condition"] = condition
	_def["rules"].append(r)
