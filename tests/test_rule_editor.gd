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


func test_numbers_show_two_decimals() -> void:
	var rule := {"event": "game_start", "actions": [{"block": "add_multiplier", "params": {"value": 0.25}}]}
	var row := _row(rule)
	await _settle()
	var spin: SpinBox = row.find_children("*", "SpinBox", true, false)[0]
	check.call(spin.get_line_edit().text == "0.25", "0.25 shows as 0.25, not %s" % spin.get_line_edit().text)
	spin.get_line_edit().text = "1.75"
	spin.apply()
	check.call(is_equal_approx(rule["actions"][0]["params"]["value"], 1.75), "a typed 1.75 is kept")
	row.queue_free()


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
	var all_at := labels.find("All of (and) ...")
	check.call(all_at > 0 and labels.has("Not ...") and labels.has("Variable compare"), "groups and variables offered: %s" % [labels])
	top.item_selected.emit(all_at)
	await _settle()
	check.call(rule["condition"]["block"] == "all" and rule["condition"]["children"].size() == 1, "All of starts with one condition")
	_buttons(row, "+ And")[0].pressed.emit()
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
	check.call(_buttons(row, "+ And").size() == 1, "only All of can take more conditions")
	check.call(_compiles([rule]), "nested rule compiles")
	# Back to Always.
	_picks(row)[1].item_selected.emit(0)
	await _settle()
	check.call(not rule.has("condition"), "Always removes the condition")
	row.queue_free()


func test_and_or_not_keep_what_is_there() -> void:
	var chance := {"block": "chance", "params": {"percent": 20}}
	var rule := {"event": "enemy_destroyed", "condition": chance.duplicate(true), "actions": [{"block": "win_game"}]}
	var row := _row(rule)
	_buttons(row, "+ And")[0].pressed.emit()
	await _settle()
	check.call(rule["condition"]["block"] == "all" and rule["condition"]["children"][0] == chance and rule["condition"]["children"].size() == 2, "+ And joins a second condition to the first")
	_buttons(row, "+ Or")[0].pressed.emit()
	await _settle()
	var top: Dictionary = rule["condition"]
	check.call(top["block"] == "any" and top["children"][0]["block"] == "all" and top["children"][0]["children"][0] == chance, "+ Or joins another one to both")
	check.call(row.find_children("*", "Label", true, false).any(func(l): return l.text == "or") and row.find_children("*", "Label", true, false).any(func(l): return l.text == "and"), "and the words stand between them")
	check.call(_compiles([rule]), "(a and b) or c compiles")
	var pick := func(p: OptionButton, text: String):
		for i in p.item_count:
			if p.get_item_text(i) == text:
				p.item_selected.emit(i)
	pick.call(_picks(row)[1], "All of (and) ...")
	await _settle()
	check.call(rule["condition"]["block"] == "all" and rule["condition"]["children"].size() == 2, "or can be changed to and")
	rule["condition"] = chance.duplicate(true)
	row._rebuild()
	await _settle()
	pick.call(_picks(row)[1], "Not ...")
	await _settle()
	check.call(rule["condition"] == {"block": "not", "children": [chance]}, "Not takes the condition inside")
	var deep := chance.duplicate(true)
	for i in BlockCompiler.MAX_DEPTH:
		deep = {"block": "not", "children": [deep]}
	rule["condition"] = deep
	row._rebuild()
	await _settle()
	check.call(_compiles([rule]) and _buttons(row, "+ And").is_empty(), "the deepest rule still works and can't get deeper")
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


## An editor whose rules are the given ones.
func _editor(rules: Array) -> Control:
	var editor: Control = load("res://studios/arcade/editor/arcade_editor.gd").new()
	editor.size = Vector2(1280, 720)
	root.add_child(editor)
	editor.document["definition"]["rules"] = rules
	editor._rebuild_rules()
	await _settle()
	await _settle()
	return editor


func _rows(editor: Control) -> Array:
	return editor._rules_box.get_children().filter(func(r): return not r.is_queued_for_deletion())


func test_arrows_move_rules() -> void:
	var rules := [
		{"event": "game_start", "actions": [{"block": "show_message", "params": {"text": "A"}}]},
		{"event": "level_complete", "actions": [{"block": "win_game"}]},
		{"event": "game_start", "actions": [{"block": "show_message", "params": {"text": "C"}}]},
		{"event": "player_hit", "actions": [{"block": "reset_multiplier"}, {"block": "show_message", "params": {"text": "D"}}]},
		{"event": "every_second", "actions": [{"block": "add_score", "params": {"amount": 1}}]},
		{"event": "enemy_escaped", "actions": [{"block": "add_score", "params": {"amount": -1}}]}]
	var before := rules.duplicate(true)
	var editor: Control = await _editor(rules)
	editor.dirty = false
	var rows := _rows(editor)
	check.call(rows[0]._up.disabled and not rows[0]._down.disabled, "the first rule can only go down")
	check.call(rows[5]._down.disabled and not rows[5]._up.disabled, "the last rule can only go up")
	# Down past a rule with another event: a pure tidy-up.
	var row: RuleRow = rows[0]
	row._down.pressed.emit()
	check.call(rules == [before[1], before[0], before[2], before[3], before[4], before[5]], "the rule moved down one place")
	check.call(_rows(editor)[1] == row and row._title.text == "Rule 2" and rows[1]._title.text == "Rule 1", "the rows follow and are renumbered")
	check.call(rows[1]._up.disabled and not row._up.disabled, "the ends of the list follow too")
	check.call(editor._status.text.contains("plays the same"), "different events: %s" % editor._status.text)
	check.call(editor.dirty, "moving is a change to save")
	# Past one with the same event: the running order changes.
	row._down.pressed.emit()
	check.call(editor._status.text.contains("Rule 3 now runs after rule 2") and editor._status.text.contains("Game starts"), "same event: %s" % editor._status.text)
	row._up.pressed.emit()
	check.call(editor._status.text.contains("Rule 2 now runs before rule 3"), "and back: %s" % editor._status.text)
	# Edits and removal act on the rule that moved.
	rows[1].remove_requested.emit()
	await _settle()
	await _settle()
	check.call(rules == before.slice(0, 1) + before.slice(2), "Remove deletes the right rule after a move")
	check.call(_rows(editor).size() == 5 and _compiles(rules), "the rest still works")
	editor.queue_free()


func test_moved_rule_stays_under_the_mouse() -> void:
	var rules := []
	for i in 20:
		rules.append({"event": "game_start", "actions": [{"block": "win_game"}]})
		if i % 3 == 0:
			rules[i]["actions"].append({"block": "lose_game"})  # rows of different heights
	var editor: Control = await _editor(rules)
	var row: RuleRow = _rows(editor)[8]
	editor._rules_scroll.scroll_vertical = int(row.position.y) - 100
	await _settle()
	await _settle()
	var y := row._up.global_position.y
	for by in [-1, -1, 1, 1, 1]:
		(row._up if by < 0 else row._down).pressed.emit()
		await _settle()
		await _settle()
		check.call(absf(row._up.global_position.y - y) <= 1.0, "the arrow stays in place (moved %.1f)" % (row._up.global_position.y - y))
	check.call(row.index == 9 and is_same(rules[9], row.rule), "five clicks, one place down in the end")
	editor.queue_free()


## What the editor tells players: order counts among rules with the same event,
## and only there.
func test_rule_order_counts_only_within_an_event() -> void:
	var double := {"event": "game_start", "actions": [{"block": "set_multiplier", "params": {"value": 2.0}}]}
	var points := {"event": "game_start", "actions": [{"block": "add_score", "params": {"amount": 10}}]}
	check.call(_score([double, points]) == 20 and _score([points, double]) == 10, "same event: top to bottom")
	var errors := PackedStringArray()
	var def: Dictionary = ArcadeFormat.prepare(GamePackage.read_file("res://teasers/static_hive/static_hive.gwgame", errors)).document["definition"]
	var sorted: Dictionary = def.duplicate(true)
	# Grouped by event, last event first; within an event the order is kept.
	var events := []
	for r in def["rules"]:
		if not r["event"] in events:
			events.push_front(r["event"])
	sorted["rules"] = []
	for e in events:
		sorted["rules"].append_array(def["rules"].filter(func(r): return r["event"] == e))
	check.call(sorted["rules"] != def["rules"], "the list really is in another order")
	check.call(_play(def) == _play(sorted), "Static Hive plays exactly the same")


func _score(rules: Array) -> int:
	var def: Dictionary = ArcadeFormat.new_document("Order")["definition"]
	def["rules"] = rules
	var sim := ShooterSim.new()
	sim.setup(def, BlockCompiler.new(ShooterBlocks.library()).compile(rules).program)
	sim.step({})
	return sim.score


## Everything that happens in 40 seconds of a design, as text.
func _play(def: Dictionary) -> String:
	var sim := ShooterSim.new()
	sim.setup(def, BlockCompiler.new(ShooterBlocks.library()).compile(def["rules"]).program)
	sim.player_lives = 99
	var out := []
	for i in 2400:
		sim.events.clear()
		sim.step({"x": sin(i / 40.0), "fire": true})
		for e in sim.events:
			out.append([e.type, e.tick, e.data])
	return str(out)
