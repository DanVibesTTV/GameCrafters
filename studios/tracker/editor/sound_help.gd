class_name SoundHelp
extends HelpWindow
## Help for TrackerStudio's Sounds page. The sliders' texts are the ones their
## tooltips show, so there is one place to keep them right.


func _init() -> void:
	super("TrackerStudio help: Sounds")
	add_topic("Making a sound", [
		"Pick a sound on the left that is close to what you want, then move the sliders. You hear every change. \"Change it a bit\" moves some sliders for you, which is a quick way to a second gunshot or explosion.",
		"[b]Where to start[/b]",
		table([
			["Laser", "Start pitch high, end pitch low, a short slide time"],
			["Gunshot", "Noise almost full, a very short hold and a short fade out"],
			["Explosion", "Noise full, low pitch, bright at the start and dark at the end, a long fade out"],
			["Pickup", "A clean tone that jumps up after a moment"],
			["Alarm", "A slow, deep wobble"],
			["Wind", "A loop of noise with low brightness and a slow swell"],
			["Engine", "A loop with a low pitch and a fast swell"],
		]),
		"[b]Loops[/b]\nWith \"Repeats without a gap\" on, a sound plays until the game stops it. \"Hold\" is then the time before it repeats. Fade in and fade out are used when a game starts and stops it.",
		"[b]Keys[/b]\n" + table([["Space", "play or stop"], ["Ctrl+Z, Ctrl+Y, Ctrl+S", "undo, redo, save"]]),
	])
	var parts := ["Pitches are notes: C-4 is the middle of a piano, and 12 steps are an octave."]
	var groups := {}
	for key in SoundFormat.PARAMS:
		var spec: Dictionary = SoundFormat.PARAMS[key]
		groups.get_or_add(spec["group"], []).append([spec["label"], spec["tip"]])
	for group in groups:
		parts.append("[b]%s[/b]\n%s" % [group, table(groups[group])])
	add_topic("What the sliders do", parts)
