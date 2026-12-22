class_name StarterArena
extends RefCounted
## The game a new Wave Survival design starts with: six short waves that show
## each way of moving, a few walls for cover, power-ups and a boss.

const STEEL := [[3, 3], [4, 3], [3, 4], [14, 3], [13, 3], [14, 4], [3, 14], [4, 14], [3, 13], [14, 14], [13, 14], [14, 13]]
const BRICK := [[8, 3], [9, 3], [8, 14], [9, 14], [3, 8], [3, 9], [14, 8], [14, 9]]


static func fill(def: Dictionary) -> void:
	for kind in [["steel", STEEL], ["brick", BRICK]]:
		for cell in kind[1]:
			def["blocks"].append({"type": kind[0], "x": cell[0] * ShooterBlocks.BLOCK_SIZE, "at": cell[1] * ShooterBlocks.BLOCK_SIZE})
	def["enemy_hp"]["boss"] = 80
	def["waves"] = [
		_wave(1, "First contact", [["grunt", 10]], {}),
		_wave(2, "From all sides", [["grunt", 16], ["zigzag", 8]], {"spawn": "edges", "gap": 0.25, "speed": 115}),
		_wave(3, "Chargers", [["diver", 16]], {"gap": 0.2}),
		_wave(4, "Crowd", [["grunt", 30], ["zigzag", 10]], {"gap": 0.15, "speed": 120, "next_after": 30}),
		_wave(5, "Heavy guns", [["tank", 6], ["diver", 16], ["tank", 4]], {"gap": 0.4, "spawn": "edges"}),
		_wave(6, "The boss", [["boss", 1], ["grunt", 30], ["zigzag", 12]], {"gap": 0.4, "speed": 120, "spawn": "edges", "delay": 5}),
	]
	var rules: Array = def["rules"]
	rules.append({"event": ShooterBlocks.EVENT_WAVE_DESTROYED, "actions": [{"block": "add_score", "params": {"amount": 500}}]})
	for reward in [["wave-1", "spread"], ["wave-2", "shield"], ["wave-3", "rapid"], ["wave-4", "life"], ["wave-5", "bomb"]]:
		rules.append({"event": ShooterBlocks.EVENT_WAVE_DESTROYED,
			"condition": {"block": "wave_is", "params": {"wave": reward[0]}},
			"actions": [{"block": "drop_powerup", "params": {"kind": reward[1]}}]})
	# Now and then an enemy leaves something behind.
	rules.append({"event": ShooterBlocks.EVENT_ENEMY_DESTROYED,
		"condition": {"block": "chance", "params": {"percent": 5}},
		"actions": [{"block": "drop_powerup", "params": {"kind": "double"}}]})


static func _wave(number: int, name: String, groups: Array, settings: Dictionary) -> Dictionary:
	var wave := ShooterBlocks.default_arena_wave("wave-%d" % number, name)
	wave["groups"] = groups.map(func(g): return {"type": g[0], "count": g[1]})
	wave.merge(settings, true)
	return wave
