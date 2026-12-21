class_name BlockCompiler
extends RefCounted
## Validates a visual rule graph and compiles it to the intermediate instruction
## format (IR) that [BlockInterpreter] runs.
##
## Rule graph (as saved in a game definition):
##   [ { "event": "enemy_destroyed",
##       "condition": { "block": "all", "children": [ { "block": "enemy_type_is", "params": {"type": "grunt"} } ] },
##       "actions": [ { "block": "add_score", "params": { "amount": 100 } } ] }, ... ]
##
## "condition" is optional. Conditions nest with all / any / not.
##
## IR program: { "ir_version": 1, "handlers": { event_id: [instruction, ...] } }
## Instructions are plain arrays, so a program can be saved, inspected in a
## debugger or sent over the network:
##   ["PUSH", bool]                      push a constant
##   ["QUERY", name, params]             push the result of a studio condition
##   ["VAR_CMP", var, op, value]         push a variable comparison
##   ["NOT"] ["AND"] ["OR"]              boolean ops on the stack
##   ["JUMP_IF_FALSE", target]           pop; jump to absolute index if false
##   ["ACTION", name, params]            run a studio action
##   ["SET_VAR", var, value] ["ADD_VAR", var, value]
##   ["RULE", index]                     start of a rule (clears the stack)
##   ["FIRED", index]                    the rule's condition passed (for the debugger)

const IR_VERSION := 1
const MAX_RULES := 256
const MAX_DEPTH := 8
const MAX_ACTIONS_PER_RULE := 32


class Result:
	var program: Dictionary = {}
	var errors: PackedStringArray = PackedStringArray()

	func ok() -> bool:
		return errors.is_empty()


var library: BlockLibrary


func _init(p_library: BlockLibrary) -> void:
	library = p_library


func compile(rules: Array) -> Result:
	var result := Result.new()
	if rules.size() > MAX_RULES:
		result.errors.append("Too many rules (%d). The limit is %d." % [rules.size(), MAX_RULES])
		return result
	var handlers := {}
	for i in rules.size():
		var rule = rules[i]
		var where := "Rule %d" % (i + 1)
		if typeof(rule) != TYPE_DICTIONARY:
			result.errors.append("%s is not a rule." % where)
			continue
		var event_id := String(rule.get("event", ""))
		if not library.events.has(event_id):
			result.errors.append("%s: \"%s\" is not an event this studio knows." % [where, event_id])
			continue
		where = "Rule %d (When %s)" % [i + 1, library.events[event_id]["label"]]
		var code: Array = handlers.get(event_id, [])
		code.append(["RULE", i])
		var condition = rule.get("condition", null)
		var jump_index := -1
		if condition != null:
			if not _compile_condition(condition, code, where, 0, result.errors):
				continue
			jump_index = code.size()
			code.append(["JUMP_IF_FALSE", -1])
		code.append(["FIRED", i])
		var actions = rule.get("actions", [])
		if typeof(actions) != TYPE_ARRAY or actions.is_empty():
			result.errors.append("%s has no actions." % where)
			continue
		if actions.size() > MAX_ACTIONS_PER_RULE:
			result.errors.append("%s has too many actions (limit %d)." % [where, MAX_ACTIONS_PER_RULE])
			continue
		for a in actions.size():
			_compile_action(actions[a], code, "%s, action %d" % [where, a + 1], result.errors)
		if jump_index >= 0:
			code[jump_index][1] = code.size()
		handlers[event_id] = code
	if result.ok():
		result.program = {"ir_version": IR_VERSION, "studio": library.studio_id, "handlers": handlers}
	return result


func _compile_condition(node, code: Array, where: String, depth: int, errors: PackedStringArray) -> bool:
	if depth > MAX_DEPTH:
		errors.append("%s: conditions are nested too deeply (limit %d)." % [where, MAX_DEPTH])
		return false
	if typeof(node) != TYPE_DICTIONARY:
		errors.append("%s: a condition block is broken." % where)
		return false
	var id := String(node.get("block", ""))
	if not library.conditions.has(id):
		errors.append("%s: \"%s\" is not a condition this studio knows." % [where, id])
		return false
	var spec: Dictionary = library.conditions[id]
	match id:
		"all", "any":
			var children = node.get("children", [])
			if typeof(children) != TYPE_ARRAY:
				errors.append("%s: \"%s\" needs a list of conditions." % [where, spec["label"]])
				return false
			if children.is_empty():
				code.append(["PUSH", id == "all"])
				return true
			for c in children.size():
				if not _compile_condition(children[c], code, where, depth + 1, errors):
					return false
				if c > 0:
					code.append(["AND"] if id == "all" else ["OR"])
			return true
		"not":
			var children = node.get("children", [])
			if typeof(children) != TYPE_ARRAY or children.size() != 1:
				errors.append("%s: \"Not\" needs exactly one condition inside it." % where)
				return false
			if not _compile_condition(children[0], code, where, depth + 1, errors):
				return false
			code.append(["NOT"])
			return true
	var params = _checked_params(node, spec, "%s, condition \"%s\"" % [where, spec["label"]], errors)
	if params == null:
		return false
	if id == "var_compare":
		code.append(["VAR_CMP", params["var"], params["op"], float(params["value"])])
	else:
		code.append(["QUERY", id, params])
	return true


func _compile_action(node, code: Array, where: String, errors: PackedStringArray) -> void:
	if typeof(node) != TYPE_DICTIONARY:
		errors.append("%s is broken." % where)
		return
	var id := String(node.get("block", ""))
	if not library.actions.has(id):
		errors.append("%s: \"%s\" is not an action this studio knows." % [where, id])
		return
	var spec: Dictionary = library.actions[id]
	var params = _checked_params(node, spec, "%s \"%s\"" % [where, spec["label"]], errors)
	if params == null:
		return
	match id:
		"set_var":
			code.append(["SET_VAR", params["var"], float(params["value"])])
		"add_var":
			code.append(["ADD_VAR", params["var"], float(params["value"])])
		_:
			code.append(["ACTION", id, params])


## Returns the cleaned params, or null after appending errors.
func _checked_params(node: Dictionary, spec: Dictionary, where: String, errors: PackedStringArray):
	var given = node.get("params", {})
	if typeof(given) != TYPE_DICTIONARY:
		errors.append("%s: its settings are broken." % where)
		return null
	var out := {}
	var ok := true
	var param_specs: Dictionary = spec.get("params", {})
	for name in param_specs:
		var pspec: Dictionary = param_specs[name]
		var value = given.get(name, pspec.get("default", null))
		if value == null:
			errors.append("%s: \"%s\" is not set." % [where, name])
			ok = false
			continue
		var problem := BlockLibrary.check_param(name, pspec, value)
		if not problem.is_empty():
			errors.append("%s: %s" % [where, problem])
			ok = false
			continue
		out[name] = int(value) if pspec.get("type") == "int" else value
	for name in given:
		if not param_specs.has(name):
			errors.append("%s: unknown setting \"%s\"." % [where, name])
			ok = false
	return out if ok else null
