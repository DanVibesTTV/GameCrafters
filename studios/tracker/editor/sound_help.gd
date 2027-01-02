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
	add_topic("Recordings", [
		"\"Import audio\" opens a WAV, MP3 or OGG file: a real punch, a voice, an alert. After that it is a sound like any other. Save it, and the Sounds panel and the rule block \"Play sound\" list it.",
		"[b]Trim it[/b]\nThe yellow handles on the waveform choose the part that plays. Silence at both ends is already left out. A sound can be up to %d seconds long, and from a longer file you choose the part you need. When you save, the rest of a long file is dropped." % SoundClip.MAX_SECONDS,
		"[b]Change it[/b]\nVolume, pitch, fades and \"Vary each time\" work on recordings. A little variation keeps ten punches in a row from sounding the same; leave it at 0 for voices and tunes.",
		"[b]Voices with a speech bubble[/b]\nPut \"Play sound\" in the same rule as \"Show story text\".",
		"[b]Size[/b]\nRecordings are saved inside the game file, in mono, at about 18 KB a second. One game can hold %d minutes of them." % (SoundClip.MAX_GAME_SECONDS / 60.0),
		"[b]Whose sound is it?[/b]\nUse only recordings you are allowed to use: your own, ones you have permission for, or ones with a license that allows it.",
	])
	var parts := ["Pitches are notes: C-4 is the middle of a piano, and 12 steps are an octave."]
	var groups := {}
	for key in SoundFormat.PARAMS:
		var spec: Dictionary = SoundFormat.PARAMS[key]
		groups.get_or_add(spec["group"], []).append([spec["label"], spec["tip"]])
	for group in groups:
		parts.append("[b]%s[/b]\n%s" % [group, table(groups[group])])
	add_topic("What the sliders do", parts)
