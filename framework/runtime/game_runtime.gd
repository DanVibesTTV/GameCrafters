class_name GameRuntime
extends Node
## The runtime interface every genre implements (arcade now, pinball later).
##
## A host loads a validated game definition, starts it, pauses or resumes it and
## reads results through this interface only. Runtimes never depend on the
## editor, so a saved game plays without the editor loaded.
##
## Subclasses override the _on_* hooks; the public methods drive the lifecycle.

signal lifecycle_changed(from_state: GameLifecycle.State, to_state: GameLifecycle.State)
## Authoritative simulation events, for presentation, the debugger and the host.
signal game_event(event: GameEvent)
signal finished(results: Dictionary)

var lifecycle := GameLifecycle.new()
var session: GameSession
var definition: Dictionary = {}
## The package's shared assets ({"songs": {id: song}}), set by the host before
## [method load_game]. Runtimes read the assets their definition names.
var assets: Dictionary = {}


func _init() -> void:
	lifecycle.state_changed.connect(func(a, b): lifecycle_changed.emit(a, b))


## Genre id this runtime plays, matching the manifest's "genre".
func get_genre() -> String:
	return ""


## Loads and initializes a game. [param game_definition] must already be
## validated and migrated by [DefinitionFormat]. Returns an error list (empty on success).
func load_game(game_definition: Dictionary, p_session: GameSession) -> PackedStringArray:
	if not lifecycle.transition(GameLifecycle.State.LOADING):
		return PackedStringArray(["Runtime is not unloaded."])
	session = p_session
	definition = game_definition
	var errors := _on_load(game_definition)
	if not errors.is_empty():
		_abort_load()
		return errors
	lifecycle.transition(GameLifecycle.State.INITIALIZING)
	errors = _on_initialize()
	if not errors.is_empty():
		_abort_load()
		return errors
	lifecycle.transition(GameLifecycle.State.READY)
	return PackedStringArray()


func start() -> bool:
	if not lifecycle.transition(GameLifecycle.State.RUNNING):
		return false
	_on_start()
	return true


func pause() -> bool:
	if not lifecycle.transition(GameLifecycle.State.PAUSED):
		return false
	_on_pause(true)
	return true


func resume() -> bool:
	if not lifecycle.transition(GameLifecycle.State.RUNNING):
		return false
	_on_pause(false)
	return true


## Puts a game back to READY so it can be played (again).
func restart() -> bool:
	if lifecycle.is_in(GameLifecycle.State.RUNNING) or lifecycle.is_in(GameLifecycle.State.PAUSED):
		lifecycle.transition(GameLifecycle.State.FINISHED)
	if not lifecycle.is_in(GameLifecycle.State.READY) and not lifecycle.transition(GameLifecycle.State.READY):
		return false
	_on_initialize()
	return true


func unload() -> void:
	if lifecycle.is_in(GameLifecycle.State.UNLOADED):
		return
	lifecycle.transition(GameLifecycle.State.UNLOADING)
	_on_unload()
	definition = {}
	lifecycle.transition(GameLifecycle.State.UNLOADED)


## Called by subclasses when the game ends.
func _finish(results: Dictionary) -> void:
	if not lifecycle.transition(GameLifecycle.State.FINISHED):
		return
	if session:
		session.results = results
	finished.emit(results)


func _emit_event(event: GameEvent) -> void:
	game_event.emit(event)


func _abort_load() -> void:
	lifecycle.transition(GameLifecycle.State.UNLOADING)
	_on_unload()
	lifecycle.transition(GameLifecycle.State.UNLOADED)


# --- Hooks for subclasses -------------------------------------------------

func _on_load(_game_definition: Dictionary) -> PackedStringArray:
	return PackedStringArray()


func _on_initialize() -> PackedStringArray:
	return PackedStringArray()


func _on_start() -> void:
	pass


func _on_pause(_paused: bool) -> void:
	pass


func _on_unload() -> void:
	pass
