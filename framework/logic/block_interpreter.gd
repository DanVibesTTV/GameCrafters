class_name BlockInterpreter
extends RefCounted
## Runs IR programs from [BlockCompiler]. Shared games never run user GDScript:
## this interpreter only knows the IR instructions and calls studio actions and
## conditions through an allowlist the host hands it. Every run has a step
## limit, so a broken or hostile program cannot hang the game.

const DEFAULT_STEP_LIMIT := 10000

## Emitted for the debugger: a rule's condition passed and its actions run.
signal rule_fired(event_id: String, rule_index: int)
## Emitted when a program is stopped, with an understandable message.
signal runtime_error(message: String)

var program: Dictionary = {}
var variables: Dictionary = {}
var step_limit := DEFAULT_STEP_LIMIT
## name -> Callable(params: Dictionary, context: Dictionary) -> bool
var _queries: Dictionary = {}
## name -> Callable(params: Dictionary, context: Dictionary) -> void
var _actions: Dictionary = {}


func _init(p_program: Dictionary, queries: Dictionary, actions: Dictionary) -> void:
	program = p_program
	_queries = queries
	_actions = actions


func has_handler(event_id: String) -> bool:
	return program.get("handlers", {}).has(event_id)


## Runs every rule listening to [param event_id]. [param context] carries the
## event's data (for example the enemy type). Returns false if the run was stopped.
func dispatch(event_id: String, context: Dictionary = {}) -> bool:
	var code: Array = program.get("handlers", {}).get(event_id, [])
	var stack: Array[bool] = []
	var pc := 0
	var steps := 0
	while pc < code.size():
		steps += 1
		if steps > step_limit:
			return _fail("Rules for \"%s\" ran too long and were stopped." % event_id)
		var ins: Array = code[pc]
		pc += 1
		match ins[0]:
			"RULE":
				stack.clear()
			"FIRED":
				rule_fired.emit(event_id, ins[1])
			"PUSH":
				stack.push_back(bool(ins[1]))
			"QUERY":
				var q: Callable = _queries.get(ins[1], Callable())
				if not q.is_valid():
					return _fail("Condition \"%s\" is not available in this runtime." % ins[1])
				stack.push_back(bool(q.call(ins[2], context)))
			"VAR_CMP":
				stack.push_back(_compare(float(variables.get(ins[1], 0.0)), ins[2], float(ins[3])))
			"NOT":
				if stack.is_empty():
					return _fail("Broken rule program (NOT on empty stack).")
				stack.push_back(not stack.pop_back())
			"AND", "OR":
				if stack.size() < 2:
					return _fail("Broken rule program (%s needs two values)." % ins[0])
				var b: bool = stack.pop_back()
				var a: bool = stack.pop_back()
				stack.push_back((a and b) if ins[0] == "AND" else (a or b))
			"JUMP_IF_FALSE":
				if stack.is_empty():
					return _fail("Broken rule program (jump without a condition).")
				if not stack.pop_back():
					pc = int(ins[1])
			"ACTION":
				var act: Callable = _actions.get(ins[1], Callable())
				if not act.is_valid():
					return _fail("Action \"%s\" is not available in this runtime." % ins[1])
				act.call(ins[2], context)
			"SET_VAR":
				variables[ins[1]] = float(ins[2])
			"ADD_VAR":
				variables[ins[1]] = float(variables.get(ins[1], 0.0)) + float(ins[2])
			_:
				return _fail("Unknown instruction \"%s\"." % str(ins[0]))
	return true


func _fail(message: String) -> bool:
	runtime_error.emit(message)
	return false


static func _compare(a: float, op: String, b: float) -> bool:
	match op:
		"==": return is_equal_approx(a, b)
		"!=": return not is_equal_approx(a, b)
		"<": return a < b
		"<=": return a <= b
		">": return a > b
		">=": return a >= b
	return false
