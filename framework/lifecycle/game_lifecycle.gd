class_name GameLifecycle
extends RefCounted
## The common game lifecycle shared by every genre (arcade, pinball, later board games).
##
## Every game moves through the same states, so the simulator (or the browser
## editor) can manage cabinets, sessions and cleanup the same way for all of them.
## Illegal transitions are refused and reported, never silently applied.

signal state_changed(from_state: State, to_state: State)

enum State {
	UNLOADED,      ## The package is available but not loaded.
	LOADING,       ## Assets, definitions and runtime dependencies load.
	INITIALIZING,  ## The game state and components are created.
	READY,         ## The game can start.
	RUNNING,       ## Gameplay.
	PAUSED,        ## Gameplay is suspended and can resume.
	FINISHED,      ## Results are available (score for leaderboards, win/lose).
	UNLOADING,     ## Resources are released and control returns to the host.
}

const _ALLOWED := {
	State.UNLOADED: [State.LOADING],
	State.LOADING: [State.INITIALIZING, State.UNLOADING],
	State.INITIALIZING: [State.READY, State.UNLOADING],
	State.READY: [State.RUNNING, State.UNLOADING],
	State.RUNNING: [State.PAUSED, State.FINISHED, State.UNLOADING],
	State.PAUSED: [State.RUNNING, State.FINISHED, State.UNLOADING],
	State.FINISHED: [State.READY, State.UNLOADING],
	State.UNLOADING: [State.UNLOADED],
}

var state: State = State.UNLOADED


func can_transition(to_state: State) -> bool:
	return to_state in _ALLOWED.get(state, [])


## Moves to [param to_state]. Returns false (and changes nothing) if the move is not allowed.
func transition(to_state: State) -> bool:
	if not can_transition(to_state):
		push_warning("GameLifecycle: illegal transition %s -> %s" % [state_name(state), state_name(to_state)])
		return false
	var from_state := state
	state = to_state
	state_changed.emit(from_state, to_state)
	return true


func is_in(s: State) -> bool:
	return state == s


static func state_name(s: State) -> String:
	return State.keys()[s]
