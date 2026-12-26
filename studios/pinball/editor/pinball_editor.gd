extends Control
## GameCrafters: Pinball editor. Build a table from parts, decide with rule
## blocks what a hit does, and play it right here. The editor only edits a
## definition; the playtest hosts the same [PinballRuntime] a cabinet will.

const MAX_UNDO := 100
## Changes closer together than this are one step to undo.
const UNDO_PAUSE_MS := 600
## Tool id -> [label, kind of part, settings].
const TOOLS := {
	"wall": ["Wall", "wall", {}],
	"ramp": ["Ramp", "ramp", {}],
	"post": ["Post", "post", {}],
	"one_way": ["One-way wall", "one_way", {}],
	"flipper_left": ["Flipper left", "flipper", {"side": "left"}],
	"flipper_right": ["Flipper right", "flipper", {"side": "right"}],
	"sling_left": ["Sling left", "sling", {"side": "left"}],
	"sling_right": ["Sling right", "sling", {"side": "right"}],
	"bumper": ["Bumper", "bumper", {}],
	"hole": ["Hole", "hole", {}],
	"spinner": ["Spinner", "spinner", {}],
	"magnet": ["Magnet", "magnet", {}],
	"target": ["Target", "target", {}],
	"drop": ["Drop target", "target", {"drop": true}],
	"rollover": ["Rollover", "rollover", {}],
	"light": ["Light", "light", {}],
	"text": ["Text", "text", {}],
	"picture": ["Picture", "picture", {}],
	"floor": ["Upper floor", "floor", {}],
	"layer_hole": ["Layer hole", "layer_hole", {}],
}
const HINT := "Click: place, select, drag\nShift+click or drag a box: select several\nRound grip: turn the selected part\nArrow keys: move by one pixel\nAlt while dragging: no grid\nRight click: erase\n1 and 2: work on layer 1 or 2\nCtrl+D: duplicate, Ctrl+Z: undo"
const MACHINE_TIP := "Drag the points of the shell, the plunger, or the round grip where its lane ends. Click the shell's line for a new point, right click removes one."
## The first thing a new player sees, see [WelcomeDialog].
const WELCOME := {
	"head": "Build your own pinball table",
	"about": "Place bumpers, ramps and flippers, set the rules with blocks and play your table right away. No coding needed.",
	"new": "Start a new table",
	"examples": [
		{"title": "Midnight Circuit", "path": "res://teasers/midnight_circuit/midnight_circuit.gwgame", "icon": "res://teasers/midnight_circuit/icon.png",
			"about": "Seven jobs, a rooftop level and a multiball finale"},
		{"title": "Storm Relay", "path": "res://teasers/storm_relay/storm_relay.gwgame", "icon": "res://teasers/storm_relay/icon.png",
			"about": "Break open the reactor and light three relay towers"},
	],
}
const PLAYER := preload("res://app/teaser/teaser_player.gd")
const DIM := StudioTheme.MUTED

var store := DesignStore.new("pinball", PinballFormat.prepare, _can_edit)

var _canvas: TableCanvas
var _runtime: PinballRuntime
var document_bar := StudioBar.new()
var _title_label: Label
var _status: Label
var _tool_buttons := {}
var _level_buttons: Array[Button] = []
var _part_panel: PartPanel
var _title_edit: LineEdit
var _theme_pick: OptionButton
var _spins := {}
## Sliders that share their value with one of [member _spins].
var _sliders := {}
var _shell_pick: OptionButton
var _shell_color_pick: OptionButton
var _plunger_pick: OptionButton
var _music_panel: MusicPanel
var _sound_panel: SoundPanel
var _rules_box: VBoxContainer
var _rules_scroll: ScrollContainer
var _problems: Label
var _right_panel: Control
var _playtest_area: Control
var _screen: TextureRect
var _info: Label
var _log_list: ItemList
var _playtest_button: Button
var _restart_button: Button
var _touch := PinballTouch.new()
## Whether the last press came from a finger, so hints name the right controls.
var _by_touch := false
## The game as it will be when exported, played by the exported game's own player.
var _final: Control
var _final_area: Control
var _final_button: Button
var _left_panel: Control
var _undo_button: Button
var _redo_button: Button
var _new_dialog: AcceptDialog
var _welcome: WelcomeDialog
var _guide: GuidedStart
var _save_button: Button
var _export_dialog: ExportDialog
var _new_pick := {}

## Steps back and forward: {"definition", "assets"}. _now is the table as it is.
var _undo: Array = []
var _redo: Array = []
var _now: Dictionary
var _changed_at := 0
## Variables the playtest shows.
var _watched: Array = []
## When to rebuild the rules after names changed, in ticks (0 = no need).
var _rules_due := 0


func _ready() -> void:
	store.examples = WELCOME["examples"]
	add_child(store)
	_build_ui()
	store.opened.connect(_show_document)
	store.status.connect(_set_status)
	store.title_changed.connect(_refresh_title)
	store.start_new(StarterTable.new_document("classic"))


## The app calls this when the studio is first seen.
func start_session() -> void:
	if not store.restore():
		_set_status("This is Starlight, a finished table. Press Playtest to play it, then change anything you like.")
		_welcome.popup_centered()


static func _can_edit(doc: Dictionary) -> bool:
	return typeof(doc.get("manifest")) == TYPE_DICTIONARY and GamePackage.validate_manifest(doc["manifest"]).is_empty() \
		and PinballFormat.check_shape(doc.get("definition")).is_empty() \
		and doc["definition"]["rules"].all(func(r): return typeof(r) == TYPE_DICTIONARY and typeof(r.get("actions")) == TYPE_ARRAY \
			and r["actions"].all(func(a): return typeof(a) == TYPE_DICTIONARY and typeof(a.get("params", {})) == TYPE_DICTIONARY))


# --- The document --------------------------------------------------------------------------

func _definition() -> Dictionary:
	return store.document["definition"]


func _show_document() -> void:
	_guide.stop()
	_undo.clear()
	_redo.clear()
	_canvas.selection = []
	_canvas.level = 0
	_refresh_all()
	_now = _snapshot()
	_refresh_undo()


func _refresh_all() -> void:
	_stop_playtest()
	var def := _definition()
	_pick_tool("select")
	_canvas.show_table(def, store.document.get("assets", {}))
	_title_edit.text = store.title()
	_theme_pick.select(PinballArt.THEMES.keys().find(def["table"]["theme"]))
	_spins["balls"].set_value_no_signal(def["balls"])
	_spins["ball_save"].set_value_no_signal(def["ball_save"])
	_spins["nudge"].set_value_no_signal(def["nudge"]["strength"])
	_spins["warnings"].set_value_no_signal(def["nudge"]["warnings"])
	_spins["gravity"].set_value_no_signal(def["table"]["gravity"])
	_spins["ball_weight"].set_value_no_signal(def["ball_weight"])
	_spins["friction"].set_value_no_signal(def["table"]["friction"])
	for slider in _sliders.values():
		slider.queue_redraw()  # it isn't told without the signal
	_refresh_machine()
	_music_panel.set_document(store.document)
	_sound_panel.set_document(store.document)
	_rebuild_rules()
	_part_panel.show_parts(store.document, _canvas.selected_parts())
	_validate()
	_refresh_title()


## Call after every change to the table.
func _on_changed() -> void:
	PartPanel.prune_sprites(store.document)
	SoundPanel.sync_assets(store.document, PinballFormat.sound_uses(_definition()))
	if Time.get_ticks_msec() - _changed_at > UNDO_PAUSE_MS or _undo.is_empty():
		_undo.append(_now)
		if _undo.size() > MAX_UNDO:
			_undo.pop_front()
	_changed_at = Time.get_ticks_msec()
	_redo.clear()
	_now = _snapshot()
	_refresh_undo()
	store.dirty = true
	_canvas.show_table(_definition(), store.document.get("assets", {}))
	_validate()


func _snapshot() -> Dictionary:
	# Assets are replaced, never edited, so their contents can be shared.
	var assets := {}
	for kind in store.document.get("assets", {}):
		assets[kind] = store.document["assets"][kind].duplicate()
	return {"definition": _definition().duplicate(true), "assets": assets}


func _step(from: Array, to: Array) -> void:
	if from.is_empty() or _runtime or _final:
		return
	to.append(_now)
	var state: Dictionary = from.pop_back()
	store.document["definition"] = state["definition"]
	store.document["assets"] = state["assets"]
	_refresh_all()
	_now = _snapshot()
	_changed_at = 0
	_refresh_undo()
	store.dirty = true


func undo() -> void:
	_step(_undo, _redo)


func redo() -> void:
	_step(_redo, _undo)


func _refresh_undo() -> void:
	_undo_button.disabled = _undo.is_empty()
	_redo_button.disabled = _redo.is_empty()


func _validate() -> void:
	var result := PinballFormat.prepare(store.document)
	var hints := PinballFormat.hints(_definition()) if result.ok() else PackedStringArray()
	_problems.text = "\n".join(result.errors) if not result.ok() else \
		("No problems. Ready to playtest." if hints.is_empty() else "Ready to playtest. Note:\n" + "\n".join(hints))
	_problems.add_theme_color_override("font_color", Color("ff7b7b") if not result.ok() else (Color("7ae582") if hints.is_empty() else Color("ffd166")))


func _refresh_title() -> void:
	_title_label.text = "Pinball  ·  %s%s" % ["* " if store.dirty else "", store.title()]


func _set_status(text: String) -> void:
	_status.text = text


func has_unsaved() -> bool:
	return store.has_unsaved()


# --- Tools ---------------------------------------------------------------------------------

func _show_level() -> void:
	_level_buttons[_canvas.level].button_pressed = true
	if PinballParts.TYPES.has(_canvas.tool) and _canvas.level == 0 and _canvas.tool in ["floor", "layer_hole"]:
		_pick_tool.call_deferred("select")


func _pick_tool(id: String) -> void:
	if id in ["floor", "layer_hole"]:
		_canvas.level = 1
	elif id == "machine":
		_canvas.level = 0
	_tool_buttons[id].button_pressed = true
	_canvas.tool_settings = TOOLS[id][2] if TOOLS.has(id) else {}
	_canvas.tool = TOOLS[id][1] if TOOLS.has(id) else id
	if id == "machine":
		_canvas.select([])
		_set_status(MACHINE_TIP)
	if TOOLS.has(id):
		_set_status(PinballParts.TYPES[TOOLS[id][1]]["tip"] + ("" if PinballParts.is_line(TOOLS[id][1]) else " Esc goes back to Select."))


func _refresh_machine() -> void:
	var table: Dictionary = _definition()["table"]
	# The last item of both lists is "Custom".
	var shell := PinballCabinet.SHELLS.keys().find(PinballCabinet.preset_of(table["shell"], PinballCabinet.SHELLS))
	_shell_pick.select(shell if shell >= 0 else _shell_pick.item_count - 1)
	var plunger := PinballCabinet.PLUNGERS.keys().find(PinballCabinet.preset_of(table["plunger"], PinballCabinet.PLUNGERS))
	_plunger_pick.select(plunger if plunger >= 0 else _plunger_pick.item_count - 1)
	_shell_color_pick.select(PinballParts.COLORS.keys().find(table["shell"]["color"]) + 1)
	_spins["round"].set_value_no_signal(table["shell"]["round"])


func _use_shell(id: String) -> void:
	_definition()["table"]["shell"].merge(PinballCabinet.preset(PinballCabinet.SHELLS, id), true)
	PinballCabinet.fit_lane(_definition()["table"])
	_on_changed()
	_refresh_machine()


## Moves the plunger to a side. The table between the shell and the lane moves
## over by as much, so everything on it still fits.
func _use_plunger(id: String) -> void:
	var def := _definition()
	var before := PinballCabinet.new(def["table"]).center_x
	def["table"]["plunger"] = PinballCabinet.preset(PinballCabinet.PLUNGERS, id)
	PinballCabinet.fit_lane(def["table"])
	var by := PinballCabinet.new(def["table"]).center_x - before
	for part in def["parts"]:
		PinballParts.move(part, Vector2(by, 0))
	_on_changed()
	_refresh_machine()
	if by != 0.0:
		_set_status("The plunger moved, and the parts moved over with the table.")


func _on_part_changed(reshape: bool) -> void:
	_on_changed()
	if reshape:
		_rules_due = Time.get_ticks_msec() + 300


# --- Rules -----------------------------------------------------------------------------------

func _rebuild_rules() -> void:
	_rules_due = 0
	for c in _rules_box.get_children():
		c.queue_free()
	var def := _definition()
	var named := func(p): return {"id": p["id"], "label": p["name"]}
	var choices := {
		"part": def["parts"].filter(func(p): return p["type"] in ["bumper", "sling", "target", "one_way", "rollover", "hole", "layer_hole", "ramp", "spinner", "magnet"]).map(named),
		"lamp": def["parts"].filter(func(p): return PinballParts.has_lamp(p["type"])).map(named),
		"hole": def["parts"].filter(func(p): return p["type"] == "hole").map(named),
		"magnet": def["parts"].filter(func(p): return p["type"] == "magnet").map(named),
		"colored": def["parts"].filter(func(p): return p["type"] in PinballParts.WITH_COLOR).map(named),
		"group": def["groups"].map(named),
	}
	var suggestions := _suggestions()
	_part_panel.values = suggestions["table_text"]
	var sounds := SoundPanel.choices(store.document)
	var rules: Array = def["rules"]
	for i in rules.size():
		var row := RuleRow.new()
		row.music_sections = MusicPanel.section_names(store.document)
		row.sounds = sounds
		row.choices = choices
		row.suggestions = suggestions
		row.value_label = PinballBlocks.value_label
		row.setup(rules[i], PinballBlocks.library(), i)
		row.set_place(i, rules.size())
		row.changed.connect(_on_changed)
		row.move_requested.connect(func(by): _move_rule(row, by))
		row.remove_requested.connect(func():
			rules.remove_at(row.index)
			_rebuild_rules.call_deferred()
			_on_changed())
		_rules_box.add_child(row)


## Names to pick for variables and timers: the ones rules use, and the parts' own.
func _suggestions() -> Dictionary:
	var def := _definition()
	var own := PinballFormat.rule_names(def["rules"], "var").filter(func(v): return v != "" and not PinballParts.is_live(v))
	for p in def["parts"]:
		if p["type"] == "hole" and p["aim"] == "variable" and not p["variable"] in own:
			own.append(p["variable"])
	var live := []
	for p in def["parts"]:
		live.append_array(PinballParts.variables(p).keys())
	live.sort()
	var timers := PinballFormat.rule_names(def["rules"], "timer")
	var shown := PinballText.GAME + timers.map(func(t): return PinballText.TIME + t) + own + live
	var braced := func(name): return "{%s}" % name
	return {"var": own + live, "timer": timers, "text": (PinballText.FROM_RULE + shown).map(braced), "table_text": shown.map(braced)}


## Swaps a rule with the one above (-1) or below (1).
func _move_rule(row: RuleRow, by: int) -> void:
	var rules: Array = _definition()["rules"]
	var to := row.index + by
	if to < 0 or to >= rules.size():
		return
	var other: RuleRow = _rules_box.get_child(row.get_index() + by)
	var shift := other.position.y - row.position.y if by < 0 else other.size.y + _rules_box.get_theme_constant("separation")
	rules[row.index] = other.rule
	rules[to] = row.rule
	_rules_box.move_child(row, other.get_index())
	other.set_place(row.index, rules.size())
	row.set_place(to, rules.size())
	row.flash()
	_rules_scroll.scroll_vertical += roundi(shift)
	_on_changed()


func _add_rule() -> void:
	_definition()["rules"].append({"event": PinballBlocks.EVENT_BUMPER, "actions": [{"block": "add_score", "params": {"amount": 100}}]})
	_rebuild_rules()
	_on_changed()
	await get_tree().process_frame
	_rules_scroll.scroll_vertical = int(_rules_scroll.get_v_scroll_bar().max_value)


# --- Guided start -----------------------------------------------------------------------------

## The guided start works on Starlight: play it, add bumpers, change a rule, see
## it in 3D, save.
func start_guide() -> void:
	store.start_new(StarterTable.new_document("classic"))
	var before := {}
	_guide.start([
		{"text": "This is Starlight, a finished table. Press \"Playtest\" to play it.",
			"target": func(): return _playtest_button,
			"done": func(): return _runtime != null},
		{"text": "Hold Space and let go to launch the ball. The left and right arrows (or A and D) move the flippers. Seen enough? Press \"Stop playtest\".",
			"target": func(): return _playtest_button,
			"done": func(): return _runtime == null},
		{"text": "Now make it yours. Pick the Bumper on the left.",
			"enter": _pick_tool.bind("select"),
			"target": func(): return _tool_buttons["bumper"],
			"done": func(): return _canvas.tool == "bumper"},
		{"text": "Click on free spots of the table to place two more bumpers. A right click takes a part away again.",
			"enter": func(): before["bumpers"] = _count_bumpers(),
			"target": func(): return _canvas,
			"done": func(): return _count_bumpers() >= before["bumpers"] + 2},
		{"text": "Rules make your table work. Rule 1 gives points for every bumper hit. Change how many!",
			"enter": func():
				_pick_tool("select")
				_rules_scroll.scroll_vertical = 0
				before["rule"] = JSON.stringify(_definition()["rules"][0])
				before["rules"] = _rule_texts(),
			"target": func(): return _rule_row_of(before["rule"]),
			# Moving a rule is not enough.
			"done": func(): return _rule_texts() != before["rules"]},
		{"text": "Now press \"Final\". It plays the table as the finished game, tilted in 3D. Press \"Stop\" when you're done.",
			"enter": func(): before["played"] = false,
			"target": func(): return _final_button,
			"done": func():
				before["played"] = before["played"] or _final != null
				return before["played"] and _final == null},
		{"text": "Name your table under \"Table\" on the left if you like, then press \"Save\" to keep it.",
			"target": func(): return _save_button,
			"done": func(): return not store.dirty},
	])


func _count_bumpers() -> int:
	return _definition()["parts"].filter(func(p): return p["type"] == "bumper").size()


## Every rule as text, in an order that moving them does not change.
func _rule_texts() -> Array:
	var out: Array = _definition()["rules"].map(func(r): return JSON.stringify(r))
	out.sort()
	return out


func _rule_row_of(text: String) -> Control:
	for row in _rules_box.get_children():
		if not row.is_queued_for_deletion() and JSON.stringify(row.rule) == text:
			return row
	return null


func _ask_export() -> void:
	if not PinballFormat.prepare(store.document).ok():
		_set_status("Fix the problems on the right before exporting the game.")
		return
	_export_dialog.ask()


# --- Playtest -----------------------------------------------------------------------------------

func _toggle_playtest() -> void:
	if _final:
		_stop_playtest()
	if _runtime:
		_stop_playtest()
	else:
		_start_playtest()


## Plays the table exactly as "Export game" would put it online.
func _toggle_final() -> void:
	if _final:
		_stop_playtest()
		return
	_stop_playtest()
	if not PinballFormat.prepare(store.document).ok():
		_set_status("Fix the problems on the right before playing.")
		return
	_music_panel.stop_preview()
	_sound_panel.stop_preview()
	_final = PLAYER.new()
	_final.document = store.document.duplicate(true)
	_final.teaser = false
	_show_final(true)
	_final_area.add_child(_final)
	get_viewport().gui_release_focus()
	_set_status("This is how the exported game looks and plays. %s to go back to the editor." % ("Tap Stop" if _by_touch else "Press F6"))


func _show_final(on: bool) -> void:
	for panel in [_canvas, _left_panel, _right_panel]:
		panel.visible = not on
	_final_area.visible = on
	_final_button.text = "Stop" if on else "Final (F6)"
	_final_button.theme_type_variation = "StudioStop" if on else ""
	_final_button.flat = not on


func _stop_final() -> void:
	# Its mute buttons are for that game only.
	for bus in [&"Music", &"Sounds"]:
		AudioServer.set_bus_mute(AudioServer.get_bus_index(bus), false)
	if _final.runtime:
		_final.runtime.unload()
	_final.queue_free()
	_final = null
	_show_final(false)
	_set_status("Back in the editor.")


func _start_playtest() -> void:
	var result := PinballFormat.prepare(store.document)
	if not result.ok():
		_set_status("Fix the problems on the right before playtesting.")
		return
	_music_panel.stop_preview()
	_sound_panel.stop_preview()
	_watched = PinballFormat.rule_names(result.document["definition"]["rules"], "var")
	_runtime = PinballRuntime.new()
	add_child(_runtime)
	_runtime.assets = result.document.get("assets", {})
	_runtime.game_event.connect(_on_game_event)
	_runtime.rule_fired.connect(func(e, i): _log("Rule %d ran (%s)" % [i + 1, PinballBlocks.library().events[e]["label"]]))
	_runtime.controls_provider = func(): return _touch.add_to(PinballRuntime.read_controls())
	_runtime.lifecycle_changed.connect(_on_lifecycle)
	_runtime.rule_error.connect(func(m): _log("RULE ERROR: " + m))
	var errors := _runtime.load_game(result.document["definition"].duplicate(true), GameSession.new(store.document["manifest"]["game_id"], true))
	if not errors.is_empty():
		_set_status("Could not start: %s" % " ".join(errors))
		_runtime.queue_free()
		_runtime = null
		return
	_screen.texture = _runtime.get_screen_texture()
	_log_list.clear()
	_canvas.visible = false
	_playtest_area.visible = true
	_right_panel.visible = false
	# Or the left thumb would land on the tools.
	_left_panel.visible = not _by_touch
	_fit_screen()
	_playtest_button.text = "Stop playtest"
	_playtest_button.theme_type_variation = "StudioStop"
	get_viewport().gui_release_focus()
	_touch.clear()
	_runtime.start()
	_set_status(_play_hint())


func _play_hint() -> String:
	if _by_touch:
		return "Hold a finger down and lift it to launch. Tap left or right for the flippers. Swipe to nudge. Tap the score to pause."
	return "Hold Space and let go to launch. Left and right arrows (or A and D) move the flippers. Q, E and Up nudge. Esc pauses, R restarts."


func _on_lifecycle(_from: GameLifecycle.State, to: GameLifecycle.State) -> void:
	if to == GameLifecycle.State.PAUSED:
		_touch.clear()
		_set_status("Paused. Tap the table to go on." if _by_touch else "Paused. Press Esc to go on.")
	elif to == GameLifecycle.State.RUNNING and _from == GameLifecycle.State.PAUSED:
		_set_status(_play_hint())


## Touch in the flat playtest, see [PinballTouch]. While the table runs, the
## event list counts too, because that is where a right thumb lands. The final
## playtest has touch controls of its own.
func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_by_touch = true
	elif event is InputEventKey or (event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION):
		_by_touch = false
	if not _runtime:
		return
	if event is InputEventScreenDrag:
		_touch.drag(event.index, event.position, _screen.get_global_rect())
	elif event is InputEventScreenTouch and not event.pressed:
		_touch.lift(event.index)
	elif event is InputEventScreenTouch and _playtest_area.get_global_rect().has_point(event.position):
		if _runtime.lifecycle.is_in(GameLifecycle.State.PAUSED) and _screen.get_parent().get_global_rect().has_point(event.position):
			_runtime.resume()
		elif _runtime.lifecycle.is_in(GameLifecycle.State.RUNNING) and not _restart_button.get_global_rect().has_point(event.position):
			_touch.press(event.index, event.position, _screen.get_global_rect(), _runtime)


## Shows the game as big as there is room. When a whole number of screen pixels
## per game pixel is nearly as big, it takes that, so the pixel art stays even.
func _fit_screen() -> void:
	var room: Vector2 = _screen.get_parent().size
	var pixels := get_viewport().get_final_transform().get_scale().x if is_inside_tree() else 1.0
	var fit := minf(room.x / PinballRuntime.SCREEN.x, room.y / PinballRuntime.SCREEN.y) * pixels
	if fit > 1.0 and floorf(fit) / fit > 0.85:
		fit = floorf(fit)
	_screen.size = Vector2(PinballRuntime.SCREEN) * fit / pixels
	_screen.position = ((room - _screen.size) / 2.0).floor()


func _stop_playtest() -> void:
	if _final:
		_stop_final()
	if not _runtime:
		return
	_runtime.unload()
	_runtime.queue_free()
	_runtime = null
	_screen.texture = null
	_canvas.visible = true
	_playtest_area.visible = false
	_right_panel.visible = true
	_left_panel.visible = true
	_playtest_button.text = "Playtest (F5)"
	_playtest_button.theme_type_variation = "StudioPlay"
	_set_status("Back in the editor.")


func _restart_playtest() -> void:
	if _runtime:
		_stop_playtest()
		_start_playtest()


func _on_game_event(event: GameEvent) -> void:
	match event.type:
		&"flipper", &"nudged", &"ramp_entered", &"hole_left", &"spinner_turned", &"sound", &"music":
			return
		&"game_over":
			_log("GAME OVER with %s points" % PinballView.commas(event.data["score"]))
			_set_status("Game over with %s points. %s to play again." % [PinballView.commas(event.data["score"]), "Tap Restart" if _by_touch else "Press R"])
			return
	var what := ""
	if event.data.has("part"):
		what = _runtime.sim.parts[event.data["part"]]["name"]
	elif event.data.has("group"):
		for g in _definition()["groups"]:
			if g["id"] == event.data["group"]:
				what = g["name"]
	elif event.data.has("text"):
		what = PinballText.fill(event.data["text"], _runtime.sim)
	_log("%s %s" % [String(event.type).capitalize(), what])


func _log(text: String) -> void:
	var tick := _runtime.sim.tick if _runtime and _runtime.sim else 0
	_log_list.add_item("%5.1fs  %s" % [tick / float(PinballSim.TICK_RATE), text])
	if _log_list.item_count > 200:
		_log_list.remove_item(0)
	_log_list.select(_log_list.item_count - 1)
	_log_list.ensure_current_is_visible()


func _process(_delta: float) -> void:
	if _rules_due > 0 and Time.get_ticks_msec() >= _rules_due:
		_rebuild_rules()
	if _runtime and _runtime.sim:
		var sim := _runtime.sim
		_info.text = "%s\nScore: %s\nBalls left: %d\nIn play: %d\nMultiplier: x%s\nBall save: %ds\nTime: %ds" % [
			GameLifecycle.state_name(_runtime.lifecycle.state).capitalize(), PinballView.commas(sim.score), sim.balls_left,
			sim.balls.size(), str(sim.multiplier), sim.save_seconds(), sim.tick / PinballSim.TICK_RATE] + _rule_state(sim)


## The running timers, and the variables that rules use, for the playtest.
func _rule_state(sim: PinballSim) -> String:
	var lines := []
	var timers := sim.timers()
	for name in timers:
		lines.append("Timer %s: %.1fs" % [name, timers[name]])
	if sim.warnings > 0 or sim.tilted:
		lines.append("TILT" if sim.tilted else "Tilt warnings: %d of %d" % [sim.warnings, _definition()["nudge"]["warnings"]])
	for name in _watched:
		lines.append("%s: %s" % [name, str(snappedf(sim.interpreter.variables.get(name, 0.0), 0.01))])
	if lines.size() > 10:
		lines = lines.slice(0, 9) + ["…"]
	return "" if lines.is_empty() else "\n" + "\n".join(lines)


# --- Switching studios and keys ------------------------------------------------------------------------

func studio_shown() -> void:
	_music_panel.refresh()
	var updated := PartPanel.update_sprites(store.document)
	updated.append_array(_sound_panel.update_from_library())
	_sound_panel.refresh()
	_part_panel.show_parts(store.document, _canvas.selected_parts())
	_rebuild_rules()
	if not updated.is_empty():
		_on_changed()
		_set_status("Updated to your latest version: %s." % ", ".join(updated))


func studio_hidden() -> void:
	_stop_playtest()
	_music_panel.stop_preview()
	_sound_panel.stop_preview()
	store.flush()


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed):
		return
	if event.keycode == KEY_F5 and not event.echo:
		_toggle_playtest()
	elif event.keycode == KEY_F6 and not event.echo:
		_toggle_final()
	elif event.keycode == KEY_S and event.ctrl_pressed:
		store.save()
	elif event.keycode == KEY_R and _runtime:
		_restart_playtest()
	elif _runtime or _final:
		return
	elif event.keycode == KEY_Z and event.ctrl_pressed and not event.shift_pressed:
		undo()
	elif event.ctrl_pressed and (event.keycode == KEY_Y or event.keycode == KEY_Z):
		redo()
	elif not _canvas.handle_key(event):
		return
	get_viewport().set_input_as_handled()


# --- UI ----------------------------------------------------------------------------------------------------

func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color("101225")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 0)
	add_child(root)
	root.add_child(_build_top_bar())
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)
	_canvas = TableCanvas.new()
	_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas.custom_minimum_size.x = 320
	_canvas.changed.connect(_on_table_changed)
	_canvas.selection_changed.connect(func(): _part_panel.show_parts(store.document, _canvas.selected_parts()))
	_canvas.level_changed.connect(_show_level)
	_canvas.tool_finished.connect(_pick_tool.bind("select"))
	var left := ScrollContainer.new()
	left.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(_margin(_build_left_panel(), 8))
	_left_panel = left
	body.add_child(left)
	# The guide's band sits above the table, whichever way it is shown.
	var middle := VBoxContainer.new()
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.add_theme_constant_override("separation", 0)
	body.add_child(middle)
	_guide = GuidedStart.new()
	_guide.finished.connect(func(): _set_status("That's all you need to build tables. Open Midnight Circuit or Storm Relay (Open…) to see how a bigger one is made."))
	middle.add_child(_guide)
	middle.add_child(_canvas)
	_playtest_area = _build_playtest_area()
	middle.add_child(_playtest_area)
	_final_area = Control.new()
	_final_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_final_area.clip_contents = true
	_final_area.visible = false
	# The player leaves clicks and taps to whatever is behind it. That is this area.
	_final_area.gui_input.connect(func(event): if _final: _final._unhandled_input(event))
	middle.add_child(_final_area)
	_right_panel = _margin(_build_right_panel(), 8)
	body.add_child(_right_panel)
	_status = Label.new()
	var bar := PanelContainer.new()
	bar.add_child(_margin(_status, 4))
	root.add_child(bar)
	_build_new_dialog()
	_export_dialog = ExportDialog.new(store)
	add_child(_export_dialog)
	_build_welcome()


func _build_welcome() -> void:
	add_child(_guide.marker)
	_welcome = WelcomeDialog.new(WELCOME)
	_welcome.guide_picked.connect(func(): store.ask_discard(start_guide))
	_welcome.example_picked.connect(func(example): store.ask_discard(store.open_example.bind(example)))
	_welcome.new_picked.connect(func(): store.ask_discard(_new_dialog.popup_centered))
	add_child(_welcome)
	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color("03071c99")
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.hide()
	add_child(shade)
	_welcome.visibility_changed.connect(func(): shade.visible = _welcome.visible)
	# In the host the document buttons sit above the editor.
	item_rect_changed.connect(func():
		_guide.marker.offset_top = minf(0, document_bar.global_position.y - global_position.y)
		shade.offset_top = _guide.marker.offset_top)


func _on_table_changed(done: bool) -> void:
	if done:
		_on_changed()
		_rebuild_rules()
		_part_panel.show_parts(store.document, _canvas.selected_parts())
		_refresh_machine()
	else:
		_canvas.queue_redraw()


func _build_top_bar() -> Control:
	var row := document_bar.actions
	_title_label = document_bar.title
	_undo_button = _button("Undo", undo, "Take back the last change (Ctrl+Z)")
	row.add_child(_undo_button)
	_redo_button = _button("Redo", redo, "Bring it back (Ctrl+Y)")
	row.add_child(_redo_button)
	row.add_child(VSeparator.new())
	row.add_child(_button("New", func(): store.ask_discard(_new_dialog.popup_centered), "Start a new table"))
	row.add_child(_button("Open…", func(): store.show_open_dialog(), "Open a saved table"))
	_save_button = _button("Save", func(): store.save(), "Save this table (Ctrl+S)")
	row.add_child(_save_button)
	row.add_child(VSeparator.new())
	row.add_child(_button("Export file", func(): store.export_file(), "Download this table as a .gwgame file that others can open in the editor"))
	row.add_child(_button("Import file", func(): store.import_file(), "Open a .gwgame file someone shared"))
	row.add_child(_button("Export game", _ask_export, "Make a zip that plays this table on its own, for itch.io"))
	row.add_child(VSeparator.new())
	_playtest_button = _button("Playtest (F5)", _toggle_playtest, "Play the table right here (F5)")
	_playtest_button.theme_type_variation = "StudioPlay"
	_playtest_button.custom_minimum_size.x = 106
	row.add_child(_playtest_button)
	_final_button = _button("Final (F6)", _toggle_final, "Play the table the way the exported game will look (F6)")
	row.add_child(_final_button)
	row.add_child(_button(" ? ", func(): _welcome.popup_centered(), "Help: guided start and example tables"))
	return document_bar.finish()


func _build_left_panel() -> Control:
	var panel := VBoxContainer.new()
	panel.custom_minimum_size.x = 250
	panel.add_child(_heading("Layer"))
	var levels := HBoxContainer.new()
	var level_group := ButtonGroup.new()
	for i in 2:
		var b := _button(["1: Table", "2: Upper"][i], func(): _canvas.level = i, ["Work on the table (key 1)", "Work on the upper floor (key 2)"][i])
		b.toggle_mode = true
		b.button_group = level_group
		b.button_pressed = i == 0
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_level_buttons.append(b)
		levels.add_child(b)
	panel.add_child(levels)
	panel.add_child(_heading("Tools"))
	var grid := GridContainer.new()
	grid.columns = 2
	panel.add_child(grid)
	var group := ButtonGroup.new()
	for id: String in ["select", "erase", "machine"] + TOOLS.keys():
		var b := _button(TOOLS[id][0] if TOOLS.has(id) else {"select": "Select / move", "erase": "Erase", "machine": "Shell, plunger"}[id], _pick_tool.bind(id),
			PinballParts.TYPES[TOOLS[id][1]]["tip"] if TOOLS.has(id) else (MACHINE_TIP if id == "machine" else ""))
		b.toggle_mode = true
		b.button_group = group
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_tool_buttons[id] = b
		grid.add_child(b)
	panel.add_child(HSeparator.new())
	panel.add_child(_heading("Selected part"))
	_part_panel = PartPanel.new()
	_part_panel.changed.connect(_on_part_changed)
	panel.add_child(_part_panel)
	panel.add_child(HSeparator.new())
	panel.add_child(_heading("Table"))
	_title_edit = LineEdit.new()
	_title_edit.placeholder_text = "Title"
	_title_edit.max_length = 40
	_title_edit.text_changed.connect(func(t):
		store.document["manifest"]["title"] = t if t.strip_edges() != "" else "Untitled"
		store.dirty = true)
	panel.add_child(_title_edit)
	_theme_pick = OptionButton.new()
	_theme_pick.focus_mode = Control.FOCUS_NONE
	for t in PinballArt.THEMES.values():
		_theme_pick.add_item(t["label"])
	_theme_pick.item_selected.connect(func(i):
		_definition()["table"]["theme"] = PinballArt.THEMES.keys()[i]
		_on_changed())
	_labelled(panel, "Colors", _theme_pick)
	_shell_pick = _presets(panel, "Shell", PinballCabinet.SHELLS, _use_shell, "The outline of the machine. To make your own, use the tool \"Shell, plunger\".")
	_spin(panel, "round", "Shell corners", 0, PinballCabinet.MAX_ROUND, 4, "How round the shell's corners are. 0 makes them sharp.", func(v):
		_definition()["table"]["shell"]["round"] = v
		_refresh_machine.call_deferred())
	_shell_color_pick = OptionButton.new()
	_shell_color_pick.focus_mode = Control.FOCUS_NONE
	for label in ["Like the table"] + PinballParts.COLORS.keys().map(func(k): return String(k).capitalize()):
		_shell_color_pick.add_item(label)
	_shell_color_pick.item_selected.connect(func(i):
		_definition()["table"]["shell"]["color"] = (["theme"] + PinballParts.COLORS.keys())[i]
		_on_changed())
	_labelled(panel, "Shell color", _shell_color_pick)
	_plunger_pick = _presets(panel, "Plunger", PinballCabinet.PLUNGERS, _use_plunger, "Where the ball is launched. To put it anywhere else, use the tool \"Shell, plunger\".")
	_spin(panel, "balls", "Balls per game", 1, 9, 1, "", func(v): _definition()["balls"] = v)
	_spin(panel, "ball_weight", "Ball weight (%)", PinballFormat.MIN_WEIGHT, PinballFormat.MAX_WEIGHT, 10, "A heavier ball leaves flippers, bumpers and slingshots more slowly and bounces less. A lighter one is quick and lively. How it rolls down is set by the slope.", func(v): _definition()["ball_weight"] = v)
	_add_slider(panel, "ball_weight")
	_spin(panel, "ball_save", "Ball save (s)", 0, 60, 1, "A ball lost this soon after a launch comes back. 0 turns it off.", func(v): _definition()["ball_save"] = v)
	_spin(panel, "nudge", "Nudge (%)", 0, 200, 10, "How hard the player can push the table with Q, E and Up. 0 turns it off.", func(v): _definition()["nudge"]["strength"] = v)
	_spin(panel, "warnings", "Tilt warnings", 0, 5, 1, "Warnings per ball for nudging too much. After the last one the table tilts: flippers and scoring are off until the ball is lost.", func(v): _definition()["nudge"]["warnings"] = v)
	_spin(panel, "gravity", "Slope (%)", 50, 200, 5, "How steep the table is. A steeper table plays faster. The exported game tilts with it, up to 100%.", func(v): _definition()["table"]["gravity"] = v)
	_spin(panel, "friction", "Table friction (%)", 0, PinballFormat.MAX_FRICTION, 10, "At 100% the ball slides after a hit until it rolls, and loses speed on the way, like on a real table. At 0 the table is perfectly smooth. Set how heavy hits feel with the ball weight.", func(v): _definition()["table"]["friction"] = v)
	_add_slider(panel, "friction")
	panel.add_child(HSeparator.new())
	_music_panel = MusicPanel.new()
	_music_panel.changed.connect(func():
		_rebuild_rules()
		_on_changed())
	panel.add_child(_music_panel)
	panel.add_child(HSeparator.new())
	_sound_panel = SoundPanel.new()
	_sound_panel.moments = PinballBlocks.SOUND_MOMENTS
	_sound_panel.starter_set = PinballBlocks.DEFAULT_SOUNDS
	_sound_panel.changed.connect(_on_changed)
	panel.add_child(_sound_panel)
	var hint := Label.new()
	hint.text = HINT
	hint.add_theme_color_override("font_color", DIM)
	hint.add_theme_font_size_override("font_size", 12)
	panel.add_child(hint)
	return panel


func _build_right_panel() -> Control:
	var panel := VBoxContainer.new()
	panel.custom_minimum_size.x = 380
	panel.add_child(_heading("Rules"))
	_rules_scroll = ScrollContainer.new()
	_rules_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_rules_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_rules_box = VBoxContainer.new()
	_rules_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rules_scroll.add_child(_rules_box)
	panel.add_child(_rules_scroll)
	panel.add_child(_button("+ Add rule", _add_rule, "Add a new rule"))
	panel.add_child(HSeparator.new())
	panel.add_child(_heading("Problems"))
	_problems = Label.new()
	_problems.autowrap_mode = TextServer.AUTOWRAP_WORD
	_problems.custom_minimum_size.y = 50
	panel.add_child(_problems)
	return panel


func _build_playtest_area() -> Control:
	var area := HBoxContainer.new()
	area.visible = false
	area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var room := Control.new()
	room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	room.resized.connect(_fit_screen)
	area.add_child(room)
	_screen = TextureRect.new()
	_screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_screen.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_screen.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	room.add_child(_screen)
	var side := VBoxContainer.new()
	side.custom_minimum_size.x = 300
	side.add_child(_heading("Playtest"))
	_info = Label.new()
	side.add_child(_info)
	_restart_button = _button("Restart (R)", _restart_playtest, "Play again from the start")
	side.add_child(_restart_button)
	side.add_child(_heading("Events and rules"))
	_log_list = ItemList.new()
	_log_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log_list.focus_mode = Control.FOCUS_NONE
	_log_list.add_theme_font_size_override("font_size", 12)
	side.add_child(_log_list)
	area.add_child(_margin(side, 8))
	return area


func _build_new_dialog() -> void:
	_new_dialog = AcceptDialog.new()
	_new_dialog.title = "New table"
	_new_dialog.ok_button_text = "Create"
	var box := VBoxContainer.new()
	var group := ButtonGroup.new()
	for kind in StarterTable.KINDS:
		var pick := CheckBox.new()
		pick.text = StarterTable.KINDS[kind][0]
		pick.button_group = group
		pick.button_pressed = kind == "empty"
		_new_pick[kind] = pick
		box.add_child(pick)
		var about := Label.new()
		about.text = StarterTable.KINDS[kind][1]
		about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		about.custom_minimum_size.x = 380
		about.add_theme_color_override("font_color", DIM)
		box.add_child(about)
	_new_dialog.add_child(box)
	_new_dialog.confirmed.connect(func():
		for kind in _new_pick:
			if _new_pick[kind].button_pressed:
				store.start_new(StarterTable.new_document(kind))
				_set_status("New table. Pick a tool on the left and click on the table."))
	add_child(_new_dialog)


func _button(text: String, on_press: Callable, tip: String = "") -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_press)
	return b


func _heading(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 15)
	l.add_theme_color_override("font_color", Color("5fd3f3"))
	return l


func _margin(child: Control, m: int) -> MarginContainer:
	var c := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		c.add_theme_constant_override("margin_" + side, m)
	c.add_child(child)
	return c


func _labelled(panel: Control, text: String, control: Control) -> void:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = text
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	row.add_child(control)
	panel.add_child(row)


## A list of presets, with "Custom" at its end for settings made by hand.
func _presets(panel: Control, text: String, presets: Dictionary, apply: Callable, tip: String) -> OptionButton:
	var pick := OptionButton.new()
	pick.focus_mode = Control.FOCUS_NONE
	pick.tooltip_text = tip
	for p in presets.values():
		pick.add_item(p["label"])
	pick.add_item("Custom")
	pick.set_item_disabled(presets.size(), true)
	pick.item_selected.connect(func(i): apply.call(presets.keys()[i]))
	_labelled(panel, text, pick)
	return pick


## A slider below a number from [method _spin], for the same value.
func _add_slider(panel: Control, key: String) -> void:
	var slider := HSlider.new()
	_spins[key].share(slider)
	slider.scrollable = false
	slider.focus_mode = Control.FOCUS_NONE
	slider.tooltip_text = _spins[key].tooltip_text
	panel.add_child(slider)
	_sliders[key] = slider


func _spin(panel: Control, key: String, text: String, lo: float, hi: float, step: float, tip: String, apply: Callable) -> void:
	var spin := SpinBox.new()
	spin.min_value = lo
	spin.max_value = hi
	spin.step = step
	spin.tooltip_text = tip
	spin.custom_minimum_size.x = 90
	spin.value_changed.connect(func(v):
		apply.call(int(v))
		_on_changed())
	_spins[key] = spin
	_labelled(panel, text, spin)
