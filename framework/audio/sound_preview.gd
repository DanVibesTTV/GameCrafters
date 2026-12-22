class_name SoundPreview
extends AudioStreamPlayer
## Lets editors play one sound to listen to it. Games use [SoundPlayer].

## The id of the loop playing now, or "".
var looping := ""


## Plays a one-shot from its start. A loop starts, or stops if it is playing.
func toggle(sound: Dictionary) -> void:
	if looping != "" and looping == sound["sound_id"]:
		stop_sound()
	else:
		play_sound(sound)


func play_sound(sound: Dictionary) -> void:
	stream = SoundRenderer.render(sound)
	looping = sound["sound_id"] if sound["loop"] else ""
	play()


func stop_sound() -> void:
	looping = ""
	stop()
