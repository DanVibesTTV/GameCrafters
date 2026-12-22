class_name SoundFormat
extends RefCounted
## Versioned sound effect asset, made on TrackerStudio's Sounds page.
##
## A sound is a handful of numbers, not a recording: [SoundRenderer] turns them
## into audio. It travels inside .gwgame packages (assets/sounds/<sound_id>.json)
## and carries its own format version, like songs and sprites.
##
## Version history:
##   1  First version.
##
## Document:
##   { "format": "gamecrafters.sound", "format_version": 1,
##     "sound_id", "title", "author",
##     "loop": bool,   # false: plays once. true: background and movement sounds
##     "wave": one of WAVES,
##     and one number for every entry in PARAMS }
##
## A one-shot lasts attack + hold + fade. A loop lasts "hold" seconds and
## repeats without a seam; its attack and fade are how it comes in and goes out
## when a game starts and stops it.

const FORMAT_ID := "gamecrafters.sound"
const CURRENT_VERSION := 1
const EXTENSION := "gwsound"

const WAVES := ["square", "pulse25", "pulse12", "triangle", "saw", "sine"]
## The shortest loop, so its pitch can be tuned to repeat exactly.
const MIN_LOOP_SECONDS := 0.25

## Every number of a sound: its limits, its value in a new sound, and what the
## editor shows. Pitches are MIDI notes.
const PARAMS := {
	"volume": {"label": "Volume", "group": "Sound", "min": 0.0, "max": 1.0, "step": 0.01, "default": 0.4,
		"tip": "How loud the loudest moment is"},
	"noise": {"label": "Noise", "group": "Sound", "min": 0.0, "max": 1.0, "step": 0.01, "default": 0.0,
		"tip": "0 is a clean tone, 1 is only noise. Explosions, gunfire and wind are mostly noise."},
	"pitch": {"label": "Start pitch", "group": "Pitch", "min": 12.0, "max": 120.0, "step": 1.0, "default": 72.0,
		"tip": "The note the sound starts on. For noise, low is a rumble and high is a hiss."},
	"pitch_end": {"label": "End pitch", "group": "Pitch", "min": 12.0, "max": 120.0, "step": 1.0, "default": 72.0,
		"tip": "The note the sound slides to. A fast slide down makes a laser."},
	"slide": {"label": "Slide time", "group": "Pitch", "min": 0.01, "max": 3.0, "step": 0.01, "default": 0.2,
		"unit": "s", "tip": "How long the slide from the start pitch to the end pitch takes"},
	"jump": {"label": "Jump", "group": "Pitch", "min": -24.0, "max": 24.0, "step": 1.0, "default": 0.0,
		"tip": "Semitones the pitch jumps by, partway through. Pickups often jump up."},
	"jump_at": {"label": "Jump after", "group": "Pitch", "min": 0.0, "max": 1.0, "step": 0.01, "default": 0.08,
		"unit": "s", "tip": "When the jump happens"},
	"wobble": {"label": "Wobble", "group": "Movement", "min": 0.0, "max": 12.0, "step": 0.1, "default": 0.0,
		"tip": "How far the pitch wobbles up and down, in semitones"},
	"wobble_speed": {"label": "Wobble speed", "group": "Movement", "min": 0.1, "max": 30.0, "step": 0.1, "default": 6.0,
		"unit": "Hz", "tip": "Wobbles per second"},
	"swell": {"label": "Swell", "group": "Movement", "min": 0.0, "max": 1.0, "step": 0.01, "default": 0.0,
		"tip": "How much the volume rises and falls. Slow for wind, fast for engines."},
	"swell_speed": {"label": "Swell speed", "group": "Movement", "min": 0.1, "max": 30.0, "step": 0.1, "default": 2.0,
		"unit": "Hz", "tip": "Swells per second"},
	"bright": {"label": "Start brightness", "group": "Tone", "min": 0.0, "max": 1.0, "step": 0.01, "default": 1.0,
		"tip": "Lower values muffle the sound, as if it came through a wall"},
	"bright_end": {"label": "End brightness", "group": "Tone", "min": 0.0, "max": 1.0, "step": 0.01, "default": 1.0,
		"tip": "Brightness at the end. Explosions start bright and end dark."},
	"attack": {"label": "Fade in", "group": "Length", "min": 0.0, "max": 2.0, "step": 0.01, "default": 0.0,
		"unit": "s", "tip": "Time to reach full volume"},
	"hold": {"label": "Hold", "group": "Length", "min": 0.0, "max": 8.0, "step": 0.01, "default": 0.05,
		"unit": "s", "tip": "Time at full volume. For a loop, how long it runs before it repeats (at least 0.25 s)."},
	"fade": {"label": "Fade out", "group": "Length", "min": 0.0, "max": 3.0, "step": 0.01, "default": 0.15,
		"unit": "s", "tip": "Time to fade to silence"},
	"vary": {"label": "Vary each time", "group": "Length", "min": 0.0, "max": 3.0, "step": 0.1, "default": 0.0,
		"tip": "In a game, every play is up to this many semitones higher or lower, so repeated sounds feel less mechanical"},
}


static func migrations() -> Dictionary:
	return {}


static func new_sound(title: String = "Untitled sound") -> Dictionary:
	var sound := {
		"format": FORMAT_ID, "format_version": CURRENT_VERSION,
		"sound_id": new_id(), "title": title, "author": "",
		"loop": false, "wave": "square",
	}
	for key in PARAMS:
		sound[key] = PARAMS[key]["default"]
	return sound


static func new_id() -> String:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return "sound-%08x%08x" % [rng.randi(), Time.get_unix_time_from_system()]


## Seconds of audio a sound renders to.
static func seconds(sound: Dictionary) -> float:
	if sound["loop"]:
		return maxf(float(sound["hold"]), MIN_LOOP_SECONDS)
	return float(sound["attack"]) + float(sound["hold"]) + float(sound["fade"])


## Upgrades and validates a sound. On success, result.document is ready to render.
static func prepare(sound: Dictionary) -> FormatMigrator.Result:
	var result := FormatMigrator.upgrade(sound, CURRENT_VERSION, migrations())
	if result.ok():
		result.errors.append_array(validate(result.document))
	return result


## Readable problems with a sound, or an empty list.
static func validate(sound) -> PackedStringArray:
	var errors := PackedStringArray()
	if typeof(sound) != TYPE_DICTIONARY or typeof(sound.get("format")) != TYPE_STRING or sound["format"] != FORMAT_ID:
		errors.append("This is not a GameCrafters sound.")
		return errors
	if typeof(sound.get("sound_id")) != TYPE_STRING or not _is_safe_id(sound["sound_id"]):
		errors.append("The sound's id is broken.")
	if typeof(sound.get("title")) != TYPE_STRING or String(sound["title"]).strip_edges().is_empty() or String(sound["title"]).length() > 40:
		errors.append("The sound needs a name of up to 40 letters.")
	if typeof(sound.get("loop")) != TYPE_BOOL:
		errors.append("The sound does not say whether it loops.")
	if typeof(sound.get("wave")) != TYPE_STRING or not sound["wave"] in WAVES:
		errors.append("The sound has an unknown wave.")
	for key in PARAMS:
		var value = sound.get(key)
		var spec: Dictionary = PARAMS[key]
		# The range check also refuses NaN, which fails every comparison.
		if not typeof(value) in [TYPE_INT, TYPE_FLOAT] or not (value >= spec["min"] and value <= spec["max"]):
			errors.append("\"%s\" must be between %s and %s." % [spec["label"], spec["min"], spec["max"]])
	return errors


## Sound ids become file names, so only letters, digits, "-" and "_" are allowed.
static func _is_safe_id(id: String) -> bool:
	if id.is_empty() or id.length() > 64:
		return false
	for ch in id:
		if not ((ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9") or ch in ["-", "_"]):
			return false
	return true
