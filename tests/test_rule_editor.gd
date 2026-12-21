extends RefCounted
## Rule editor tests: every rule shape the blocks allow shows as editable
## blocks. run_tests.gd runs every test_* method here with its own check() and
## the scene tree root.

var check: Callable
var root: Node


func run(p_check: Callable, p_root: Node, set_current: Callable) -> void:
	check = p_check
	root = p_root
	for m in get_method_list():
		var name: String = m["name"]
		if name.begins_with("test_"):
			set_current.call(name)
			await call(name)


func _row(rule: Dictionary, waves: Array = []) -> RuleRow:
	var row := RuleRow.new()
	row.setup(rule, ShooterBlocks.library(), 0, waves)
	root.add_child(row)
	return row


func _compiles(rules: Array) -> bool:
	return BlockCompiler.new(ShooterBlocks.library()).compile(rules).ok()


func _settle() -> void:
	await root.get_tree().process_frame


func _buttons(node: Node, text: String) -> Array:
	var out := []
	for c in node.find_children("*", "Button", true, false):
		if c.text == text and not c.is_queued_for_deletion():
			out.append(c)
	return out


func _picks(node: Node) -> Array:
	return node.find_children("*", "OptionButton", true, false).filter(func(c): return not c.is_queued_for_deletion())


func test_comet_crown_rules_all_editable() -> void:
	var errors := PackedStringArray()
	var doc := ArcadeFormat.prepare(GamePackage.read_file("res://teasers/comet_crown/comet_crown.gwgame", errors)).document
	var lib := ShooterBlocks.library()
	var rules: Array = doc["definition"]["rules"]
	var hidden := 0
	for r in rules:
		if not RuleRow.can_show(r, lib):
			hidden += 1
	check.call(hidden == 0, "every Comet Crown rule shows as blocks (%d hidden)" % hidden)
	# Building every row must not change any rule.
	var before := JSON.stringify(rules)
	for r in rules:
		var row := _row(r, doc["definition"]["waves"])
		row.queue_free()
	await _settle()
	check.call(JSON.stringify(rules) == before, "showing rules leaves them unchanged")


func test_unknown_blocks_stay_read_only() -> void:
	var lib := ShooterBlocks.library()
	check.call(not RuleRow.can_show({"event": "game_start", "actions": [{"block": "launch_rocket"}]}, lib), "unknown action")
	check.call(not RuleRow.can_show({"event": "game_start", "condition": {"block": "all", "children": [{"block": "moon"}]},
		"actions": [{"block": "win_game"}]}, lib), "unknown nested condition")
	check.call(RuleRow.can_show({"event": "game_start", "condition": {"block": "not", "children": [{"block": "boss_on_screen"}]},
		"actions": [{"block": "win_game"}, {"block": "set_var", "params": {"var": "x", "value": 1.0}}]}, lib), "groups, several actions, variables")


func test_add_and_remove_actions() -> void:
	var rule := {"event": "game_start", "actions": [{"block": "win_game"}]}
	var row := _row(rule)
	check.call(_buttons(row, "x").is_empty(), "a single action can't be removed")
	_buttons(row, "+ Action")[0].pressed.emit()
	await _settle()
	check.call(rule["actions"].size() == 2, "action added")
	check.call(_compiles([rule]), "still compiles")
	check.call(_buttons(row, "x").size() == 2, "each of two actions can be removed")
	_buttons(row, "x")[0].pressed.emit()
	await _settle()
	check.call(rule["actions"].size() == 1 and rule["actions"][0]["block"] != "win_game", "first action removed")
	row.queue_free()


func test_build_nested_conditions() -> void:
	var rule := {"event": "enemy_destroyed", "actions": [{"block": "add_score", "params": {"amount": 10}}]}
	var row := _row(rule)
	var top: OptionButton = _picks(row)[1]
	var labels := []
	for i in top.item_count:
		labels.append(top.get_item_text(i))
	var all_at := labels.find("All of ...")
	check.call(all_at > 0 and labels.has("Not ...") and labels.has("Variable compare"), "groups and variables offered: %s" % [labels])
	top.item_selected.emit(all_at)
	await _settle()
	check.call(rule["condition"]["block"] == "all" and rule["condition"]["children"].size() == 1, "All of starts with one condition")
	_buttons(row, "+ Condition")[0].pressed.emit()
	await _settle()
	check.call(rule["condition"]["children"].size() == 2, "second condition added")
	# Turn the second one into a Not, which holds one condition and can't grow.
	var cond_picks := _picks(row).filter(func(p): return range(p.item_count).any(func(i): return p.get_item_text(i) == "Not ..."))
	check.call(cond_picks.size() == 3, "a picker for the group and each condition in it")
	var second: OptionButton = cond_picks[2]
	for i in second.item_count:
		if second.get_item_text(i) == "Not ...":
			second.item_selected.emit(i)
	await _settle()
	var not_node: Dictionary = rule["condition"]["children"][1]
	check.call(not_node["block"] == "not" and not_node["children"].size() == 1, "Not holds one condition")
	check.call(_buttons(row, "+ Condition").size() == 1, "only All of can take more conditions")
	check.call(_compiles([rule]), "nested rule compiles")
	# Back to Always.
	_picks(row)[1].item_selected.emit(0)
	await _settle()
	check.call(not rule.has("condition"), "Always removes the condition")
	row.queue_free()


func test_event_change_drops_conditions_that_no_longer_fit() -> void:
	var rule := {"event": "enemy_destroyed",
		"condition": {"block": "all", "children": [
			{"block": "enemy_type_is", "params": {"type": "tank"}},
			{"block": "chance", "params": {"percent": 20}}]},
		"actions": [{"block": "win_game"}]}
	var row := _row(rule)
	var event_pick: OptionButton = _picks(row)[0]
	event_pick.item_selected.emit(ShooterBlocks.library().events.keys().find("every_second"))
	await _settle()
	var kids: Array = rule["condition"]["children"]
	check.call(kids.size() == 1 and kids[0]["block"] == "chance", "enemy type dropped, chance kept")
	check.call(_compiles([rule]), "compiles after the event change")
	row.queue_free()
