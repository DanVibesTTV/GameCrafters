class_name StarterStage
extends RefCounted
## The game a new beat 'em up starts with: four segments that bring in one
## enemy type after the other, crates to smash, and a boss in the arcade.

const SEGMENTS := [["street", "Main street", 600], ["alley", "Back alley", 680], ["harbor", "The docks", 720], ["arcade", "The old arcade", 560]]
## [type, x, y, holds]
const PROPS := [
	["crate", 250, 158, ""], ["crate", 420, 160, "snack"], ["barrel", 540, 216, ""],
	["crate", 760, 156, "pipe"], ["crate", 786, 162, ""], ["barrel", 1010, 160, "snack"], ["crate", 1180, 218, ""],
	["barrel", 1420, 158, ""], ["crate", 1500, 214, "meal"], ["crate", 1700, 158, "power"], ["barrel", 1880, 220, ""],
	["crate", 2120, 160, "meal"], ["crate", 2150, 222, "pipe"],
]


static func fill(def: Dictionary) -> void:
	def["segments"] = []
	for i in SEGMENTS.size():
		var segment := BrawlerBlocks.default_segment("segment-%d" % (i + 1), SEGMENTS[i][1], SEGMENTS[i][0])
		segment["length"] = SEGMENTS[i][2]
		def["segments"].append(segment)
	for p in PROPS:
		def["props"].append({"type": p[0], "x": p[1], "y": p[2], "holds": p[3]})
	def["waves"] = [
		_wave(1, 1, "Welcome", [["thug", 2]], {}),
		_wave(2, 1, "From behind", [["thug", 3]], {"spawn": "both"}),
		_wave(3, 2, "Knives", [["slasher", 2], ["thug", 1]], {"next_left": 1}),
		_wave(4, 2, "Ambush", [["thug", 3], ["slasher", 2]], {"spawn": "both"}),
		_wave(5, 3, "Bottles", [["thrower", 2], ["thug", 2]], {"next_left": 1}),
		_wave(6, 3, "The big one", [["brute", 1], ["thrower", 1]], {"spawn": "both", "delay": 2}),
		_wave(7, 4, "Last guards", [["thug", 2], ["slasher", 2]], {"spawn": "both"}),
		_wave(8, 4, "The boss", [["boss", 1]], {"delay": 2}),
		_wave(9, 1, "Boss's friends", [["thug", 2], ["slasher", 1]], {"on_cue": true, "spawn": "both"}),
	]
	def["waves"][8]["segment"] = ""
	var rules: Array = def["rules"]
	rules.append_array([
		{"event": BrawlerBlocks.EVENT_SEGMENT_CLEARED, "actions": [{"block": "add_score", "params": {"amount": 1000}}]},
		# Long hit streaks and big finishers pay off.
		{"event": BrawlerBlocks.EVENT_COMBO_ENDED, "condition": {"block": "hits_at_least", "params": {"hits": 8}},
			"actions": [{"block": "add_score", "params": {"amount": 500}}]},
		{"event": BrawlerBlocks.EVENT_MOVE_HITS, "condition": {"block": "move_is", "params": {"move": "uppercut"}},
			"actions": [{"block": "add_score", "params": {"amount": 50}}]},
		{"event": ShooterBlocks.EVENT_ENEMY_DESTROYED, "condition": {"block": "chance", "params": {"percent": 12}},
			"actions": [{"block": "drop_powerup", "params": {"kind": "snack"}}]},
		{"event": ShooterBlocks.EVENT_BOSS_ARRIVES, "actions": [{"block": "show_message", "params": {"text": "THE BOSS"}}]},
		{"event": ShooterBlocks.EVENT_BOSS_PHASE, "condition": {"block": "boss_phase_is", "params": {"phase": 2}},
			"actions": [{"block": "send_wave", "params": {"wave": "wave-9"}}, {"block": "drop_powerup", "params": {"kind": "snack"}}]},
	])


static func _wave(number: int, segment: int, name: String, groups: Array, settings: Dictionary) -> Dictionary:
	var wave := BrawlerBlocks.default_wave("wave-%d" % number, name, "segment-%d" % segment)
	wave["groups"] = groups.map(func(g): return {"type": g[0], "count": g[1]})
	wave.merge(settings, true)
	return wave
