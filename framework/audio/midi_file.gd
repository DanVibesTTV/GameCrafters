class_name MidiFile
extends RefCounted
## Reads Standard MIDI Files (.mid, format 0 and 1) into notes per track.
## Only what a tracker import needs: notes, their channel, velocity and
## length, track names and the first tempo. Everything else is skipped.

const MAX_BYTES := 4 * 1024 * 1024
## Default tempo when the file sets none: 120 BPM.
const DEFAULT_US_PER_BEAT := 500000

## Ticks per quarter note.
var ppq := 480
var format := 1
var bpm := 120.0
## [{name: String, channels: Array[int], notes: [{tick, length, note, velocity, channel}]}]
## Only tracks with notes are listed.
var tracks: Array = []
var errors := PackedStringArray()


static func parse(bytes: PackedByteArray) -> MidiFile:
	var m := MidiFile.new()
	m._parse(bytes)
	return m


func ok() -> bool:
	return errors.is_empty()


## A one-line description of track [param i] for pickers.
func track_label(i: int) -> String:
	var t: Dictionary = tracks[i]
	var notes: Array = t["notes"]
	var lo := 127
	var hi := 0
	for n in notes:
		lo = mini(lo, n["note"])
		hi = maxi(hi, n["note"])
	var chans := ", ".join(t["channels"].map(func(c): return str(c + 1)))
	var name: String = t["name"] if t["name"] != "" else "Track %d" % (i + 1)
	return "%s  (%d notes, %s to %s, channel %s%s)" % [name, notes.size(), SongFormat.note_name(lo), SongFormat.note_name(hi),
		chans, ", drums" if is_drum_track(i) else ""]


## MIDI channel 10 is drums by General MIDI convention.
func is_drum_track(i: int) -> bool:
	return tracks[i]["channels"] == [9]


# --- Parsing ---------------------------------------------------------------------

var _b: PackedByteArray
var _p := 0


func _parse(bytes: PackedByteArray) -> void:
	_b = bytes
	if bytes.size() > MAX_BYTES:
		errors.append("The MIDI file is too big.")
		return
	if bytes.size() < 14 or _tag(0) != "MThd":
		errors.append("This is not a MIDI file.")
		return
	_p = 8
	var header_len := _u32(4)
	format = _u16()
	var count := _u16()
	var division := _u16()
	if division & 0x8000:
		errors.append("MIDI files timed in SMPTE frames are not supported.")
		return
	if format > 1:
		errors.append("MIDI format %d is not supported (use format 0 or 1)." % format)
		return
	ppq = maxi(1, division)
	_p = 8 + header_len
	var tempo_found := false
	for t in count:
		if _p + 8 > _b.size():
			break
		var tag := _tag(_p)
		var length := _u32(_p + 4)
		_p += 8
		var end := mini(_p + length, _b.size())
		if tag == "MTrk":
			var track := _read_track(end)
			if track.has("tempo") and not tempo_found:
				bpm = 60000000.0 / float(track["tempo"])
				tempo_found = true
			track.erase("tempo")
			tracks.append_array(_split_by_channel(track))
		_p = end
	if tracks.is_empty() and errors.is_empty():
		errors.append("The MIDI file has no notes.")


func _read_track(end: int) -> Dictionary:
	var track := {"name": "", "channels": [], "notes": []}
	var tick := 0
	var status := 0
	## (channel << 8 | note) -> [start tick, velocity] of notes still held.
	var held := {}
	while _p < end:
		tick += _varlen()
		if _p >= end:
			break
		var byte := _b[_p]
		if byte & 0x80:
			status = byte
			_p += 1
		elif status == 0:
			errors.append("A MIDI track is broken.")
			break
		match status:
			0xFF:
				var kind := _b[_p]
				_p += 1
				var len := _varlen()
				if kind == 0x03 and track["name"] == "":
					track["name"] = _b.slice(_p, _p + len).get_string_from_utf8().strip_edges().left(40)
				elif kind == 0x51 and len == 3 and not track.has("tempo"):
					track["tempo"] = (_b[_p] << 16) | (_b[_p + 1] << 8) | _b[_p + 2]
				_p += len
				status = 0  # meta and sysex events cancel running status
			0xF0, 0xF7:
				_p += _varlen()
				status = 0
			_:
				var kind := status & 0xF0
				var ch := status & 0x0F
				var d1 := _b[_p] if _p < end else 0
				if kind in [0xC0, 0xD0]:
					_p += 1
					continue
				var d2 := _b[_p + 1] if _p + 1 < end else 0
				_p += 2
				if kind == 0x90 and d2 > 0:
					var key := (ch << 8) | d1
					if held.has(key):
						_end_note(track, key, held, tick)
					held[key] = [tick, d2]
				elif kind == 0x80 or kind == 0x90:
					var key := (ch << 8) | d1
					if held.has(key):
						_end_note(track, key, held, tick)
	for key in held.keys():
		_end_note(track, key, held, tick)
	track["notes"].sort_custom(func(a, b): return a["tick"] < b["tick"] or (a["tick"] == b["tick"] and a["note"] > b["note"]))
	return track


## A track that plays on several MIDI channels (every format 0 file does) is
## listed once per channel, so each part can go to its own tracker channel.
static func _split_by_channel(track: Dictionary) -> Array:
	var chans: Array = track["channels"]
	if chans.size() <= 1:
		return [] if track["notes"].is_empty() else [track]
	var out := []
	for ch in chans:
		var name: String = track["name"]
		out.append({
			"name": ("%s, channel %d" % [name, ch + 1]) if name != "" else "Channel %d" % (ch + 1),
			"channels": [ch],
			"notes": track["notes"].filter(func(n): return n["channel"] == ch),
		})
	return out


func _end_note(track: Dictionary, key: int, held: Dictionary, tick: int) -> void:
	var start: Array = held[key]
	held.erase(key)
	var ch := key >> 8
	track["notes"].append({"tick": start[0], "length": maxi(1, tick - start[0]), "note": key & 0xFF, "velocity": start[1], "channel": ch})
	if not ch in track["channels"]:
		track["channels"].append(ch)
		track["channels"].sort()


func _varlen() -> int:
	var v := 0
	for i in 4:
		if _p >= _b.size():
			return v
		var byte := _b[_p]
		_p += 1
		v = (v << 7) | (byte & 0x7F)
		if not (byte & 0x80):
			break
	return v


func _tag(at: int) -> String:
	return _b.slice(at, at + 4).get_string_from_ascii()


func _u32(at: int) -> int:
	return (_b[at] << 24) | (_b[at + 1] << 16) | (_b[at + 2] << 8) | _b[at + 3]


func _u16() -> int:
	var v := (_b[_p] << 8) | _b[_p + 1]
	_p += 2
	return v
