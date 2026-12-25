class_name BuiltinSounds
extends RefCounted
## The pre-made sound effects every creator can pick or start from. Each lists
## only what differs from a new sound (see [constant SoundFormat.PARAMS]).

## id -> [title, wave, values]
const SHOTS := {
	"pulse-shot": ["Pulse shot", "square", {"volume": 0.22, "pitch": 84, "pitch_end": 60, "slide": 0.09, "hold": 0.02, "fade": 0.09, "vary": 0.4}],
	"twin-shot": ["Twin shot", "pulse25", {"volume": 0.24, "pitch": 88, "pitch_end": 62, "slide": 0.1, "hold": 0.03, "fade": 0.1, "noise": 0.1, "vary": 0.4}],
	"spread-shot": ["Spread shot", "saw", {"volume": 0.28, "pitch": 79, "pitch_end": 48, "slide": 0.14, "hold": 0.03, "fade": 0.14, "noise": 0.3, "bright": 0.95, "bright_end": 0.6, "vary": 0.4}],
	"rapid-shot": ["Rapid shot", "pulse12", {"volume": 0.18, "pitch": 91, "pitch_end": 74, "slide": 0.05, "hold": 0.01, "fade": 0.05, "vary": 0.8}],
	"laser": ["Laser", "saw", {"volume": 0.3, "pitch": 98, "pitch_end": 45, "slide": 0.28, "hold": 0.08, "fade": 0.22, "vary": 0.3}],
	"heavy-laser": ["Heavy laser", "square", {"volume": 0.38, "pitch": 64, "pitch_end": 33, "slide": 0.5, "wobble": 1.5, "wobble_speed": 24, "hold": 0.25, "fade": 0.35, "noise": 0.15, "bright": 0.9, "bright_end": 0.5}],
	"gunfire": ["Gunfire", "square", {"volume": 0.4, "noise": 0.95, "pitch": 76, "pitch_end": 45, "slide": 0.1, "hold": 0.01, "fade": 0.13, "bright": 0.95, "bright_end": 0.45, "vary": 1.0}],
	"enemy-shot": ["Enemy shot", "triangle", {"volume": 0.22, "pitch": 66, "pitch_end": 52, "slide": 0.12, "hold": 0.02, "fade": 0.11, "vary": 0.6}],
}
const IMPACTS := {
	"hit": ["Hit", "square", {"volume": 0.22, "noise": 0.6, "pitch": 70, "pitch_end": 55, "slide": 0.04, "hold": 0.0, "fade": 0.07, "bright": 0.85, "bright_end": 0.6, "vary": 1.0}],
	"clank": ["Clank", "pulse12", {"volume": 0.16, "pitch": 93, "pitch_end": 92, "slide": 0.05, "jump": 7, "jump_at": 0.02, "hold": 0.0, "fade": 0.09, "vary": 1.0}],
	"brick-break": ["Brick break", "square", {"volume": 0.35, "noise": 0.9, "pitch": 58, "pitch_end": 34, "slide": 0.15, "hold": 0.02, "fade": 0.2, "bright": 0.8, "bright_end": 0.4, "vary": 1.0}],
	"ship-hit": ["Ship hit", "saw", {"volume": 0.5, "noise": 0.5, "pitch": 62, "pitch_end": 26, "slide": 0.45, "wobble": 2.0, "wobble_speed": 18, "hold": 0.08, "fade": 0.5, "bright": 0.9, "bright_end": 0.4}],
	"shield-down": ["Shield down", "triangle", {"volume": 0.4, "pitch": 84, "pitch_end": 55, "slide": 0.35, "wobble": 1.0, "wobble_speed": 20, "hold": 0.08, "fade": 0.35}],
	"explosion": ["Explosion", "square", {"volume": 0.45, "noise": 1.0, "pitch": 54, "pitch_end": 28, "slide": 0.35, "hold": 0.03, "fade": 0.42, "bright": 0.85, "bright_end": 0.25, "vary": 1.5}],
	"big-explosion": ["Big explosion", "square", {"volume": 0.7, "noise": 1.0, "pitch": 46, "pitch_end": 18, "slide": 1.0, "swell": 0.35, "swell_speed": 9, "hold": 0.2, "fade": 1.4, "bright": 0.8, "bright_end": 0.1}],
	"bomb": ["Bomb", "sine", {"volume": 0.7, "noise": 0.55, "pitch": 58, "pitch_end": 22, "slide": 0.5, "hold": 0.15, "fade": 0.9, "bright": 0.75, "bright_end": 0.15}],
}
const REWARDS := {
	"power-up": ["Power-up", "pulse25", {"volume": 0.3, "pitch": 67, "pitch_end": 79, "slide": 0.2, "jump": 7, "jump_at": 0.12, "hold": 0.16, "fade": 0.2}],
	"coin": ["Coin", "square", {"volume": 0.22, "pitch": 83, "pitch_end": 83, "jump": 5, "jump_at": 0.06, "hold": 0.08, "fade": 0.3}],
	"heal": ["Heal", "sine", {"volume": 0.25, "pitch": 72, "pitch_end": 84, "slide": 0.3, "wobble": 0.5, "wobble_speed": 10, "attack": 0.04, "hold": 0.1, "fade": 0.25}],
	"level-won": ["Level won", "pulse25", {"volume": 0.35, "pitch": 60, "pitch_end": 72, "slide": 0.4, "jump": 12, "jump_at": 0.4, "wobble": 0.3, "wobble_speed": 7, "hold": 0.6, "fade": 0.6}],
	"game-over": ["Game over", "triangle", {"volume": 0.5, "pitch": 64, "pitch_end": 40, "slide": 0.9, "wobble": 0.7, "wobble_speed": 6, "hold": 0.5, "fade": 0.7}],
	"alarm": ["Alarm", "square", {"volume": 0.3, "pitch": 76, "pitch_end": 76, "wobble": 3.0, "wobble_speed": 3.5, "hold": 0.8, "fade": 0.1, "bright": 0.8, "bright_end": 0.8}],
}
const PINBALL := {
	"flipper": ["Flipper", "square", {"volume": 0.2, "noise": 0.75, "pitch": 52, "pitch_end": 40, "slide": 0.03, "hold": 0.01, "fade": 0.05, "bright": 0.75, "bright_end": 0.4, "vary": 0.6}],
	"pop-bumper": ["Pop bumper", "pulse25", {"volume": 0.3, "noise": 0.25, "pitch": 57, "pitch_end": 76, "slide": 0.07, "hold": 0.03, "fade": 0.12, "bright": 0.95, "bright_end": 0.7, "vary": 1.0}],
	"slingshot": ["Slingshot", "saw", {"volume": 0.26, "noise": 0.4, "pitch": 70, "pitch_end": 50, "slide": 0.05, "hold": 0.01, "fade": 0.09, "bright": 0.9, "bright_end": 0.6, "vary": 1.0}],
	"chime": ["Chime", "triangle", {"volume": 0.4, "pitch": 84, "pitch_end": 84, "hold": 0.03, "fade": 0.5, "vary": 0.0}],
	"plunger": ["Plunger", "square", {"volume": 0.35, "noise": 0.8, "pitch": 40, "pitch_end": 70, "slide": 0.16, "hold": 0.05, "fade": 0.2, "bright": 0.7, "bright_end": 0.5}],
	"ball-lost": ["Ball lost", "triangle", {"volume": 0.45, "pitch": 67, "pitch_end": 43, "slide": 0.7, "wobble": 0.5, "wobble_speed": 8, "hold": 0.3, "fade": 0.5}],
}
const FIGHTING := {
	"whoosh": ["Whoosh", "sine", {"volume": 0.16, "noise": 1.0, "pitch": 66, "pitch_end": 86, "slide": 0.08, "attack": 0.02, "hold": 0.02, "fade": 0.08, "bright": 0.6, "bright_end": 0.85, "vary": 1.0}],
	"low-whoosh": ["Low whoosh", "sine", {"volume": 0.18, "noise": 1.0, "pitch": 52, "pitch_end": 68, "slide": 0.12, "attack": 0.03, "hold": 0.03, "fade": 0.12, "bright": 0.45, "bright_end": 0.65, "vary": 1.0}],
	"punch": ["Punch", "square", {"volume": 0.36, "noise": 0.85, "pitch": 62, "pitch_end": 40, "slide": 0.05, "hold": 0.02, "fade": 0.08, "bright": 0.85, "bright_end": 0.4, "vary": 1.2}],
	"heavy-punch": ["Heavy punch", "square", {"volume": 0.55, "noise": 0.75, "pitch": 52, "pitch_end": 28, "slide": 0.12, "hold": 0.04, "fade": 0.18, "bright": 0.85, "bright_end": 0.3, "vary": 1.0}],
	"grab": ["Grab", "triangle", {"volume": 0.36, "noise": 0.9, "pitch": 58, "pitch_end": 66, "slide": 0.05, "attack": 0.01, "hold": 0.02, "fade": 0.09, "bright": 0.7, "bright_end": 0.35, "vary": 1.0}],
	"knock-out": ["Knock-out", "saw", {"volume": 0.4, "noise": 0.45, "pitch": 67, "pitch_end": 36, "slide": 0.32, "wobble": 1.0, "wobble_speed": 14, "hold": 0.06, "fade": 0.3, "bright": 0.85, "bright_end": 0.35, "vary": 2.0}],
	"body-fall": ["Body fall", "triangle", {"volume": 0.5, "noise": 0.6, "pitch": 42, "pitch_end": 26, "slide": 0.08, "hold": 0.02, "fade": 0.14, "bright": 0.6, "bright_end": 0.25, "vary": 1.0}],
	"ouch": ["Ouch", "saw", {"volume": 0.42, "noise": 0.35, "pitch": 64, "pitch_end": 46, "slide": 0.14, "hold": 0.04, "fade": 0.16, "bright": 0.85, "bright_end": 0.5, "vary": 1.0}],
	"hop": ["Hop", "triangle", {"volume": 0.3, "pitch": 58, "pitch_end": 74, "slide": 0.12, "hold": 0.03, "fade": 0.1, "vary": 0.6}],
	"spin-attack": ["Spin attack", "saw", {"volume": 0.32, "noise": 0.5, "pitch": 54, "pitch_end": 82, "slide": 0.4, "wobble": 3.0, "wobble_speed": 12, "hold": 0.2, "fade": 0.25, "bright": 0.8, "bright_end": 0.9}],
	"wood-knock": ["Wood knock", "triangle", {"volume": 0.45, "noise": 0.3, "pitch": 62, "pitch_end": 50, "slide": 0.04, "hold": 0.01, "fade": 0.07, "bright": 0.8, "bright_end": 0.5, "vary": 1.0}],
	"crate-break": ["Crate breaks", "square", {"volume": 0.42, "noise": 0.95, "pitch": 66, "pitch_end": 40, "slide": 0.2, "swell": 0.4, "swell_speed": 26, "hold": 0.05, "fade": 0.24, "bright": 0.85, "bright_end": 0.45, "vary": 1.0}],
	"go": ["Go!", "pulse25", {"volume": 0.3, "pitch": 72, "pitch_end": 72, "jump": 7, "jump_at": 0.1, "hold": 0.22, "fade": 0.18}],
}
const LOOPS := {
	"space-wind": ["Space wind", "sine", {"volume": 0.22, "noise": 1.0, "pitch": 72, "pitch_end": 72, "swell": 0.65, "swell_speed": 0.25, "bright": 0.38, "bright_end": 0.38, "attack": 1.5, "hold": 8.0, "fade": 1.5}],
	"deep-rumble": ["Deep rumble", "triangle", {"volume": 0.3, "noise": 0.7, "pitch": 40, "pitch_end": 40, "swell": 0.3, "swell_speed": 0.5, "bright": 0.34, "bright_end": 0.34, "attack": 1.0, "hold": 4.0, "fade": 1.0}],
	"machine-room": ["Machine room", "saw", {"volume": 0.18, "noise": 0.15, "pitch": 43, "pitch_end": 43, "swell": 0.4, "swell_speed": 4.0, "bright": 0.52, "bright_end": 0.52, "attack": 1.0, "hold": 2.0, "fade": 1.0}],
	"rain": ["Rain", "sine", {"volume": 0.14, "noise": 1.0, "pitch": 96, "pitch_end": 96, "swell": 0.15, "swell_speed": 0.5, "bright": 0.85, "bright_end": 0.85, "attack": 1.0, "hold": 6.0, "fade": 1.5}],
	"ship-engine": ["Ship engine", "saw", {"volume": 0.14, "noise": 0.3, "pitch": 40, "pitch_end": 40, "swell": 0.4, "swell_speed": 22, "bright": 0.58, "bright_end": 0.58, "attack": 0.06, "hold": 1.0, "fade": 0.15}],
	"thruster": ["Thruster", "sine", {"volume": 0.16, "noise": 1.0, "pitch": 52, "pitch_end": 52, "swell": 0.2, "swell_speed": 14, "bright": 0.5, "bright_end": 0.5, "attack": 0.08, "hold": 2.0, "fade": 0.2}],
	"bug-buzz": ["Bug buzz", "pulse12", {"volume": 0.1, "pitch": 50, "pitch_end": 50, "wobble": 0.8, "wobble_speed": 9, "swell": 0.5, "swell_speed": 26, "bright": 0.7, "bright_end": 0.7, "attack": 0.15, "hold": 1.0, "fade": 0.3}],
	"saucer": ["Flying saucer", "sine", {"volume": 0.16, "pitch": 74, "pitch_end": 74, "wobble": 3.0, "wobble_speed": 5, "attack": 0.2, "hold": 1.0, "fade": 0.3}],
}
const GROUPS := {"Shots": SHOTS, "Hits and explosions": IMPACTS, "Rewards and signals": REWARDS, "Pinball": PINBALL, "Fighting": FIGHTING, "Loops": LOOPS}
const ID_PREFIX := "builtin-"


static func all() -> Array:
	var out := []
	for group in GROUPS:
		out.append_array(in_group(group))
	return out


static func in_group(group: String) -> Array:
	return GROUPS[group].keys().map(func(name): return _build(name, GROUPS[group][name], group == "Loops"))


static func by_id(sound_id: String) -> Dictionary:
	var name := sound_id.trim_prefix(ID_PREFIX)
	for group in GROUPS:
		if sound_id.begins_with(ID_PREFIX) and GROUPS[group].has(name):
			return _build(name, GROUPS[group][name], group == "Loops")
	return {}


static func _build(name: String, entry: Array, loop: bool) -> Dictionary:
	var sound := SoundFormat.new_sound(entry[0])
	sound.merge({"sound_id": ID_PREFIX + name, "author": "GameCrafters", "loop": loop, "wave": entry[1]}, true)
	sound.merge(entry[2], true)
	return sound
