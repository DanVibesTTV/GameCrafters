class_name BlockLibrary
extends RefCounted
## The set of visual blocks one studio offers (its "node library").
##
## One graph system serves every studio: the compiler and interpreter are shared,
## and each studio (arcade, pinball, board games) registers its own events,
## conditions and actions here. Only blocks registered here can ever run.
##
## Parameter specs: { "type": "int" | "float" | "string" | "enum" | "bool",
##                    "min": n, "max": n, "values": [...], "default": v }

## Conditions and actions every studio gets for free. The interpreter implements them.
const BUILTIN_CONDITIONS := {
	"all": {"label": "All of (and)", "children": true},
	"any": {"label": "Any of (or)", "children": true},
	"not": {"label": "Not", "children": true},
	"var_compare": {"label": "Variable compare", "params": {
		"var": {"type": "string"},
		"op": {"type": "enum", "values": ["==", "!=", "<", "<=", ">", ">="]},
		"value": {"type": "float"},
	}},
}
const BUILTIN_ACTIONS := {
	"set_var": {"label": "Set variable", "params": {"var": {"type": "string"}, "value": {"type": "float"}}},
	"add_var": {"label": "Add to variable", "params": {"var": {"type": "string"}, "value": {"type": "float"}}},
}

var studio_id: String
var events: Dictionary = {}
var conditions: Dictionary = BUILTIN_CONDITIONS.duplicate(true)
var actions: Dictionary = BUILTIN_ACTIONS.duplicate(true)


func _init(p_studio_id: String) -> void:
	studio_id = p_studio_id


func add_event(id: String, label: String, provides: Array = []) -> BlockLibrary:
	events[id] = {"label": label, "provides": provides}
	return self


## [param needs] names a context value the condition reads (for example
## "enemy_type"). Editors only offer it under events that provide that value.
func add_condition(id: String, label: String, params: Dictionary = {}, needs: String = "") -> BlockLibrary:
	conditions[id] = {"label": label, "params": params, "needs": needs}
	return self


func add_action(id: String, label: String, params: Dictionary = {}) -> BlockLibrary:
	actions[id] = {"label": label, "params": params}
	return self


func is_builtin_condition(id: String) -> bool:
	return BUILTIN_CONDITIONS.has(id)


## True when condition [param id] can be used under event [param event_id].
func condition_fits(id: String, event_id: String) -> bool:
	var needs: String = conditions.get(id, {}).get("needs", "")
	return needs.is_empty() or needs in events.get(event_id, {}).get("provides", [])


func is_builtin_action(id: String) -> bool:
	return BUILTIN_ACTIONS.has(id)


## Checks one parameter value against its spec. Returns an error text or "".
static func check_param(name: String, spec: Dictionary, value) -> String:
	match spec.get("type", "string"):
		"int":
			if typeof(value) != TYPE_INT and not (typeof(value) == TYPE_FLOAT and is_equal_approx(value, roundf(value))):
				return "\"%s\" must be a whole number." % name
		"float":
			if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
				return "\"%s\" must be a number." % name
		"bool":
			if typeof(value) != TYPE_BOOL:
				return "\"%s\" must be on or off." % name
		"enum":
			if not value in spec.get("values", []):
				return "\"%s\" must be one of %s." % [name, ", ".join(PackedStringArray(spec.get("values", [])))]
		_:
			if typeof(value) != TYPE_STRING or String(value).is_empty():
				return "\"%s\" must be a name." % name
	if spec.has("min") and float(value) < float(spec["min"]):
		return "\"%s\" must be at least %s." % [name, spec["min"]]
	if spec.has("max") and float(value) > float(spec["max"]):
		return "\"%s\" must be at most %s." % [name, spec["max"]]
	return ""
