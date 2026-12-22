class_name MidiImport
extends RefCounted
## Turns one track of a [MidiFile] into one tracker channel.
##
## Tracker channels play one note at a time, so notes are placed on the
## nearest row (rows per beat follow the song's speed: 24 ticks per beat) and
## chords keep their highest or lowest note. A note-off goes where a note ends
## before the next one starts. On MIDI channel 10 (General MIDI drums), kicks,
## snares and hi-hats go to the song's drum instruments.

## General MIDI drum notes -> drum wave. Other drum sounds are left out.
const GM_DRUMS := {
	35: "kick", 36: "kick",
	37: "snare", 38: "snare", 39: "snare", 40: "snare",
	42: "hihat", 44: "hihat", 46: "hihat", 49: "hihat", 51: "hihat", 53: "hihat", 57: "hihat", 59: "hihat",
}
## Pitches the built-in drum sounds are written with (see BuiltinSongs.DRUMS).
const DRUM_NOTES := {"kick": 36, "snare": 60, "hihat": 84}


## Options: instrument (int), transpose (semitones), keep ("highest" or
## "lowest"), velocity (bool: write note volumes as Cxx effects).
## Returns {rows: Array of cells or null, one per row, dropped: notes left out}.
static func track_to_rows(midi: MidiFile, track_index: int, song: Dictionary, options: Dictionary) -> Dictionary:
	var notes: Array = midi.tracks[track_index]["notes"]
	var rows_per_beat := 24.0 / float(maxi(1, int(song.get("speed", 6))))
	var drums := midi.is_drum_track(track_index)
	var drum_inst := _drum_instruments(song)
	var inst := int(options.get("instrument", 0))
	var transpose := int(options.get("transpose", 0))
	var keep_high: bool = options.get("keep", "highest") == "highest"
	var velocity: bool = options.get("velocity", false)
	# Pick one note per row.
	var by_row := {}
	var dropped := 0
	for n in notes:
		var row := int(roundf(float(n["tick"]) / midi.ppq * rows_per_beat))
		var end_row := maxi(row + 1, int(roundf(float(n["tick"] + n["length"]) / midi.ppq * rows_per_beat)))
		var pitch: int
		var use_inst := inst
		if drums:
			var wave: String = GM_DRUMS.get(int(n["note"]), "")
			if wave == "":
				dropped += 1
				continue
			pitch = DRUM_NOTES[wave]
			use_inst = drum_inst.get(wave, inst)
		else:
			pitch = int(n["note"]) + transpose
		if pitch < 1 or pitch > 127:
			dropped += 1
			continue
		var cand := {"note": pitch, "end": end_row, "inst": use_inst, "vel": int(n["velocity"]), "src": int(n["note"])}
		if by_row.has(row):
			var cur: Dictionary = by_row[row]
			var better: bool = (cand["src"] > cur["src"]) == keep_high
			dropped += 1
			if better:
				by_row[row] = cand
		else:
			by_row[row] = cand
	var starts: Array = by_row.keys()
	starts.sort()
	var total := 0
	if not starts.is_empty():
		total = maxi(starts[-1] + 1, by_row[starts[-1]]["end"] + 1)
	var rows := []
	rows.resize(total)
	var last_vol := -1
	for i in starts.size():
		var r: int = starts[i]
		var n: Dictionary = by_row[r]
		var cell := [n["note"], n["inst"], "", 0]
		if velocity:
			var vol := clampi(int(roundf(n["vel"] * 64.0 / 127.0)), 1, 64)
			if vol != last_vol:
				cell[2] = "volume"
				cell[3] = vol
				last_vol = vol
		rows[r] = cell
		# Drums ring out on their own; melodic notes stop where they end.
		var next_start: int = starts[i + 1] if i + 1 < starts.size() else total
		if not drums and n["end"] < next_start:
			rows[n["end"]] = [-1, 0, "", 0]
	return {"rows": rows, "dropped": dropped}


## Writes [param rows] into channel [param channel], starting at row 0 of
## pattern [param start_pattern] and going on through the following patterns.
## New empty patterns, as long as the first one, are added when the music runs
## past the last one.
## Cells in that channel are replaced, so the import can be undone by restoring
## the song. Returns {first, last, created, cut: rows that did not fit}.
static func write(song: Dictionary, rows: Array, channel: int, start_pattern: int) -> Dictionary:
	var created := 0
	var last := start_pattern
	var cut := 0
	var pi := start_pattern
	var done := 0
	while pi == start_pattern or done < rows.size():
		if pi >= song["patterns"].size():
			if song["patterns"].size() >= SongFormat.MAX_PATTERNS:
				cut = rows.size() - done
				break
			song["patterns"].append(SongFormat.new_pattern(song, "MIDI %d" % (pi + 1), SongFormat.pattern_rows(song, start_pattern)))
			created += 1
		var cells: Array = song["patterns"][pi]["cells"]
		for r in cells.size():
			var src := done + r
			var cell = rows[src] if src < rows.size() else null
			cells[r][channel] = cell.duplicate() if cell != null else SongFormat.empty_cell()
		last = pi
		done += cells.size()
		pi += 1
	return {"first": start_pattern, "last": last, "created": created, "cut": cut}


## Song instruments for each drum sound, by wave.
static func _drum_instruments(song: Dictionary) -> Dictionary:
	var out := {}
	var insts: Array = song.get("instruments", [])
	for i in insts.size():
		var w: String = insts[i].get("wave", "")
		if w in DRUM_NOTES and not out.has(w):
			out[w] = i
	return out
