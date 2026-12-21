class_name LiveTrackerPlayer
extends AudioStreamPlayer
## Live synthesis for TrackerStudio: renders the song as it plays, so edits are
## heard at once. Games use [MusicPlayer] with pre-rendered sections instead.
##
## The browser build needs two things, found in the TrackerStudio web test:
## - playback_type STREAM (web builds default to "sample" playback, which
##   generators cannot use);
## - a short pre-roll of silence, because the generator starts with an empty
##   buffer and skips for the first moments otherwise.

const SAMPLE_HZ := 22050.0
const BUFFER_SECONDS := 0.15
const PRE_ROLL_SECONDS := 0.08

var synth: TrackerSynth
var _playback: AudioStreamGeneratorPlayback


## Starts streaming [param song]. The synth stays idle (silent) until a
## transport call such as synth.play_section() or synth.preview_note().
func open(song: Dictionary) -> void:
	synth = TrackerSynth.new(song, SAMPLE_HZ)
	if _playback == null:
		var gen := AudioStreamGenerator.new()
		gen.mix_rate = SAMPLE_HZ
		gen.buffer_length = BUFFER_SECONDS
		stream = gen
		playback_type = AudioServer.PLAYBACK_TYPE_STREAM
		play()
		_playback = get_stream_playback()
		if _playback:
			var silence := PackedVector2Array()
			silence.resize(mini(int(PRE_ROLL_SECONDS * SAMPLE_HZ), _playback.get_frames_available()))
			_playback.push_buffer(silence)


func _process(_delta: float) -> void:
	if _playback == null or synth == null:
		return
	var available := _playback.get_frames_available()
	if available > 0:
		_playback.push_buffer(synth.render_stereo(available))


func _exit_tree() -> void:
	stop()
	_playback = null
	stream = null
