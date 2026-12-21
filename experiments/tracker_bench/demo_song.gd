class_name TrackerDemoSong
extends RefCounted
## A 16-row, 4-channel demo pattern for the benchmark.
## Cell: [midi_note, instrument, effect, effect_param]
##   midi_note: 0 = nothing new, -1 = note cut, else MIDI note (60 = C4)
##   effect: "" none, "arp" (param = two semitone offsets, 0x37 = +3/+7), "slide" (param = semitones per row, signed)
## Instruments: 0 square lead, 1 pulse25 harmony, 2 triangle bass, 3 noise kick, 4 noise snare, 5 noise hat

const CHANNEL_INSTRUMENT := [0, 1, 2, 4]
const INSTRUMENTS := [
	{"wave": "square", "vol": 0.25, "decay": 0.0},
	{"wave": "pulse25", "vol": 0.18, "decay": 0.0},
	{"wave": "triangle", "vol": 0.35, "decay": 0.0},
	{"wave": "noise", "vol": 0.35, "decay": 18.0},   # kick: low noise, fast fade
	{"wave": "noise", "vol": 0.25, "decay": 12.0},   # snare
	{"wave": "noise", "vol": 0.12, "decay": 30.0},   # hi-hat
]


static func pattern(channels: int = 4) -> Array:
	var lead := [72, 0, 76, 0, 79, 0, 76, 0, 74, 0, 77, 0, 81, 0, 79, -1]
	var harm := [64, 0, 0, 0, 67, 0, 0, 0, 65, 0, 0, 0, 69, 0, 0, 0]
	var bass := [48, 0, 48, 0, 43, 0, 43, 0, 45, 0, 45, 0, 41, 0, 43, 0]
	var drum_note := [36, 0, 90, 0, 60, 0, 90, 0, 36, 36, 90, 0, 60, 0, 90, 90]
	var drum_inst := [3, 0, 5, 0, 4, 0, 5, 0, 3, 3, 5, 0, 4, 0, 5, 5]
	var rows := []
	for r in 16:
		var row := [
			[lead[r], 0, "arp" if r == 12 else "", 0x37],
			[harm[r], 1, "", 0],
			[bass[r], 2, "slide" if r == 14 else "", -2],
			[drum_note[r], drum_inst[r], "", 0],
		]
		# Extra channels for the stress test: copies of the first four, an octave apart.
		for c in range(4, channels):
			var src: Array = row[c % 4].duplicate()
			if src[0] > 0:
				src[0] = clampi(src[0] + (12 if c % 2 == 0 else -12), 24, 108)
			row.append(src)
		rows.append(row)
	return rows
