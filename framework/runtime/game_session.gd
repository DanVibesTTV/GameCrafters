class_name GameSession
extends RefCounted
## One play of one game: who plays, in which mode, and the results once finished.
## The host (browser editor now, café simulator later) creates a session and
## reads its results; it never reaches into the runtime's internals.

enum PlayerMode { SOLO, TAKING_TURNS, SIMULTANEOUS }

var session_id: String
var game_id: String
var player_mode: PlayerMode = PlayerMode.SOLO
var players: PackedStringArray = PackedStringArray(["player_1"])
var is_playtest := false
## Filled when the game reaches FINISHED. Common keys: "score", "outcome" ("win"/"lose"), "ticks".
var results: Dictionary = {}


func _init(p_game_id: String = "", p_is_playtest: bool = false) -> void:
	game_id = p_game_id
	is_playtest = p_is_playtest
	session_id = "%s-%d" % [p_game_id, Time.get_ticks_usec()]
