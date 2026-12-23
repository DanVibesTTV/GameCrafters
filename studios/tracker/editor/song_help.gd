class_name SongHelp
extends HelpWindow
## Help for TrackerStudio's Songs page: how to read the pattern, what each
## effect does with its numbers (with an [EffectDemo] to try), and the keys.

## An example is about to sound, so the song should stop.
signal about_to_play

## The topic that explains each effect.
const EFFECT_TOPICS := {"arp": 1, "slide_up": 2, "slide_down": 2, "vibrato": 3, "volume": 4}

var _demos := {}


## [param get_song]: returns the open song. The examples use its tempo.
func _init(get_song: Callable) -> void:
	super("TrackerStudio help")
	var fx := "[color=#%s]%%s[/color]" % PatternGrid.C_FX.to_html(false)
	add_topic("Reading a pattern", [
		"Every channel plays one note at a time. Each cell in the pattern has three parts:",
		table([
			["C-4", "The [b]note[/b]: C in octave 4. [b]===[/b] is a note off, which stops the sound."],
			["00", "The [b]instrument[/b] that plays it, from the list on the left"],
			["437", "The [b]effect[/b]: the first digit says which one, the other two say how much"],
		]),
		"[b]Rows and ticks[/b]\nThe pattern plays from top to bottom. Every row is cut into [b]ticks[/b] (\"Ticks per row\" at the top, usually 6). Effects do their work on these ticks, so more ticks per row makes the music slower and gives an effect more time in each row. Four rows are one beat, and with 6 ticks per row the tempo is the real beats per minute.",
		"[b]Numbers go up to F[/b]\nAfter 9 the digits go on with letters, so one digit can hold 0 to 15:",
		table([["0 to 9", "as usual"], ["A  B  C  D  E  F", "10  11  12  13  14  15"]]),
		"Some effects use both digits as [b]one number[/b]: the first counts sixteens. 08 is 8, 10 is 16, 20 is 32 and 40 is 64. Arpeggio and vibrato use them as [b]two separate settings[/b].",
		"[b]Typing an effect[/b]\nClick the last column of a cell and type all three digits, for example 4, 3, 7. New digits push in from the right. Delete clears the effect. The effects are %s, %s, %s, %s and %s; any other first digit turns into an arpeggio." % [fx % "0", fx % "1", fx % "2", fx % "4", fx % "C"],
	])
	_add_effect("Arpeggio  0xy", get_song, ["arp"], 0x47,
		[["x: second note", 16, 15], ["y: third note", 1, 15]],
		[["Major", 0x47], ["Minor", 0x37], ["Sad", 0x36], ["Octave", 0x0C]],
		"Jumps between three notes so fast that it sounds like a chord on a single channel. It is the classic 8-bit sound.",
		[table([
			["x", "how many semitones the second note is above the first"],
			["y", "how many semitones the third note is above the first"],
		]),
		"A semitone is one key on a piano, black keys included. Twelve of them (C) are an octave.\n\nIt lasts for its own row. To hold a chord, put the effect on every row; the note itself is only needed on the first one."])
	_add_effect("Slide  1xx, 2xx", get_song, ["slide_up", "slide_down"], 0x08,
		[["xx: how fast", 1, 255]],
		[["Slow", 0x02], ["Medium", 0x08], ["Fast", 0x20], ["Laser", 0x60]],
		"Bends the pitch up (1xx) or down (2xx).",
		[table([
			["xx", "how far the pitch moves on each tick, in sixteenths of a semitone. 10 is one whole semitone per tick."],
		]),
		"The first tick of a row does not slide, so with 6 ticks per row a slide moves 5 times.\n\nIt goes on for as many rows as have the effect. The pitch then [b]stays where it ended[/b] until the next note. A slide has no target note: to land on one, write that note where the slide should end."])
	_add_effect("Vibrato  4xy", get_song, ["vibrato"], 0x44,
		[["x: speed", 16, 15], ["y: depth", 1, 15]],
		[["Gentle", 0x42], ["Strong", 0x46], ["Slow", 0x24], ["Siren", 0x2F]],
		"Makes the pitch swing up and down around the note, like a singer holding a long note.",
		[table([
			["x", "how fast it swings. 4 is one swing every 8 ticks, 8 is twice as fast. Above 8 it turns rough."],
			["y", "how far it swings to each side, in quarter semitones. 4 is one whole semitone."],
		]),
		"It lasts for its own row, so put it on every row that should swing. The swing carries on smoothly from row to row. A common trick is to start a long note without it and add it after a few rows."])
	_add_effect("Volume  Cxx", get_song, ["volume"], 0x20,
		[["xx: how loud", 1, 64]],
		[["Full", 0x40], ["Half", 0x20], ["Quiet", 0x10], ["Silent", 0x00]],
		"Makes a note quieter than its instrument.",
		[table([
			["xx", "how loud, from 00 (silent) to 40 (as loud as the instrument is set). 20 is half."],
		]),
		"It [b]stays[/b] until the next note, which starts at full volume again unless it has its own Cxx. Lower values on the rows after a note make it fade out by hand, and the same melody on a second channel, a few rows later and quieter, makes an echo.\n\nWith an instrument that fades, Cxx starts the fade again from the new volume."])
	add_topic("Instruments, sections", [
		"[b]Instruments[/b] (left side)\n" + table([
			["Square, pulse", "Clear and bright, good for melodies. Pulse 25% and 12% are thinner."],
			["Triangle, sine", "Soft and round, good for bass"],
			["Sawtooth", "Buzzy and full"],
			["Noise and drums", "The note changes how deep or bright a drum sounds"],
			["Fade", "0 holds the note until the next one or a note off. Higher values die away faster: about 3 for a bell, 10 or more for drums."],
		]),
		"[b]Sections[/b] (right side)\nA section is a list of patterns that play in order, for example 00 01 00 02. \"Then\" says what comes next: loop it, go on to another section, or stop. Games switch between sections by name, so a song can have a calm \"loop\" and a wild \"boss\".",
	])
	add_topic("Piano roll", [
		"\"Tracker\" and \"Piano roll\" above the pattern are two views of [b]the same song[/b]. Nothing is converted, so you can switch whenever you like, even while it plays. In the piano roll, time runs from left to right and higher notes are further up.",
		table([
			["Click", "draw a note on the chosen channel; keep holding and drag to make it longer"],
			["Drag a note", "move it in time or to another pitch, with its effects"],
			["Drag its right end", "change how long it plays"],
			["Right click", "delete it; drag to delete several"],
			["Shift+click", "select several notes, on any channel"],
			["Shift+drag", "select with a rectangle, on the chosen channel; with Ctrl+Shift on all channels"],
			["Ctrl+C, Ctrl+X, Ctrl+V", "copy, cut and paste. Pasting starts at the blue column: click the numbers above the notes to put it somewhere else."],
			["Ctrl+A", "select the whole channel; with Shift all channels"],
			["Channel names", "choose the channel to draw on. Each has its own colour, and M mutes it. Clicks only change the chosen channel's notes, so you can draw over others; Ctrl+click a note to go to its channel."],
			["Wheel, Shift+wheel", "scroll up and down, or left and right in long patterns"],
			["Left, Right, Up, Down", "move the cursor, or change the pitch of its note (Shift: a whole octave)"],
		]),
		"[b]Several notes[/b]\nDrag one of the selected notes, or use the arrow keys, to move or transpose them all. The instrument and effect below also go to all of them. Notes copied from one channel are pasted into the chosen channel, notes from several channels into their own. You can paste into another pattern, and pasting again adds the next copy right behind. Esc or a click beside the notes lets go of them.",
		"[b]One note per channel[/b]\nA new note ends the one that is still playing on its channel. For a chord, draw on several channels or use an arpeggio.",
		"[b]Where notes end[/b]\nA note ends at the next note on its channel or at a note off ([b]===[/b] in the tracker), which the piano roll sets for you. A small arrow at the end of the pattern means the note rings on into the next one until something there ends it; an outlined bar at the start is such a note coming in. Drums and other instruments that fade quickly get no note off, and their bars show how they fade.",
		"[b]Effects[/b]\nThe strip at the bottom shows the chosen channel's effects, with the same codes as the tracker. Click a note, or click or drag in the strip to pick rows, and choose an effect below. A red square in the strip is a note off that ends no note in this pattern.",
	])
	add_topic("Keys", [
		"Click the pattern first, so it hears the keys. The letters are places on an English keyboard, so on a German one Z and Y are swapped.",
		table([
			["Z S X D C V G B H N J M", "notes from C to B in the current octave"],
			["Q 2 W 3 E R 5 T 6 Y 7 U", "the same, one octave higher"],
			["1", "note off"],
			["0 to 9, A to F", "instrument and effect digits, in their columns"],
			["Delete, Backspace", "clear"],
			["Arrows, Tab", "move, or go to the next channel"],
			["Page Up, Page Down", "8 rows up or down"],
			["Home, End", "first or last row"],
			["Ctrl+Up, Ctrl+Down", "octave up or down"],
			["Space", "play or stop the pattern"],
			["Esc", "stop"],
			["Ctrl+Z, Ctrl+Y, Ctrl+S", "undo, redo, save"],
			["Click a channel's name", "mute it (in the piano roll: M)"],
		]),
		"\"Step\" at the top is how many rows the cursor moves down after a note.",
	])


## Opens the topic of an effect and shows this value in its example.
func open_effect(effect: String, param: int) -> void:
	_demos[effect].show_value(effect, param)
	open(EFFECT_TOPICS[effect])


func _add_effect(name: String, get_song: Callable, effects: Array, start: int, numbers: Array, presets: Array, intro: String, rest: Array) -> void:
	var demo := EffectDemo.new(effects, start, numbers, presets, get_song)
	demo.about_to_play.connect(about_to_play.emit)
	for e in effects:
		_demos[e] = demo
	add_topic(name, [intro, demo] + rest)
