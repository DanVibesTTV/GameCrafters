extends Control
## Where the pinball build starts. An exported game is the same build with a
## design beside it (see [GameExport]): then only the player opens. Otherwise
## this is the editor.

const PLAYER := preload("res://app/teaser/teaser_player.gd")

## What the build was started with. Tests set it before the scene starts.
var arguments := OS.get_cmdline_user_args()


func _ready() -> void:
	# Or clicks and taps would end here, and never reach the player.
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var path := GameExport.game_path(arguments)
	if path == "":
		get_tree().change_scene_to_file.call_deferred("res://app/intro/intro.tscn")
		return
	# The player lays itself out in real pixels, like the teasers do.
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var player := PLAYER.new()
	player.design_path = path
	player.teaser = false
	player.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(player)
