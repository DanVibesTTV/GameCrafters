extends Control
## GameCrafters: Arcade editor (scrolling shooters, Wave Survival, beat 'em ups).
##
## Place the player and enemies on the level map, set up scoring and game
## rules from blocks, playtest without exporting, and save, open, export and
## import designs. The editor only edits a definition; playtesting hosts the
## same [ShooterRuntime] a standalone export or a café cabinet uses.

const DESIGNS_DIR := "user://designs"
## Unsaved changes, written a moment after each edit, so a closed or reloaded
## page loses nothing. Empty once the design is saved or discarded.
const DRAFT_FILE := "user://drafts/arcade.gwgame"
const DRAFT_DELAY_MS := 1500
const TOOLS := ["select", "player", "grunt", "zigzag", "diver", "tank", "boss", "steel", "brick", "spikes", "crate", "barrel", "exit", "erase"]
const TOOL_TIPS := {
	"steel": "Stops the ship and shots. The ship is crushed if a block pins it to the edge of the screen behind it. Drag to paint.",
	"brick": "Like steel, but the player's weapons break it. Drag to paint.",
	"spikes": "Like steel, but touching it costs a life. Drag to paint.",
	"crate": "Breaks after two hits. It can hold an item.",
	"barrel": "Breaks after three hits. It can hold an item.",
	"exit": "A way to another level: a door, stairs or a manhole at the edge of the street, or a gate for a ship. Its settings are under Exits.",
}
const TOOL_LABELS := {"select": "Select / move", "player": "Player ship", "exit": "Exit", "erase": "Erase"}

var document: Dictionary
var dirty := false: set = _set_dirty

var document_bar := StudioBar.new()
var _title_label: Label
var _status: Label
## The map of the open game: the shooter's level, or the stage of a beat 'em up.
var _canvas: LevelCanvas
var _level_canvas: LevelCanvas
var _stage_canvas: StageCanvas
## Scrolls the level map. Beside it while the level runs up, under it in a side-scroller.
var _canvas_scroll: VScrollBar
var _canvas_scroll_sideways: HScrollBar
var _tool_buttons := {}
var _new_dialog: AcceptDialog
var _scroll_label: Label
var _center: Control
var _editor_area: BoxContainer
var _playtest_area: BoxContainer
var _playtest_side: BoxContainer
var _playtest_screen: TextureRect
var _playtest_info: Label
var _playtest_log: ItemList
var _playtest_button: Button
var _save_button: Button
var _rules_box: VBoxContainer
var _rules_scroll: ScrollContainer
var _problems: Label
var _settings := {}
var _title_edit: LineEdit
var _enemy_count: Label
var _selection_label: Label
var _waves_box: VBoxContainer
## Wave Survival's waves, in place of the ones made from placed enemies.
var _arena_waves: ArenaWavesPanel
## The segments and waves of a beat 'em up.
var _stage: StagePanel
var _fighter: FighterPanel
## Controls that only make sense in a scrolling shooter, in Wave Survival, in
## both of them, or in a beat 'em up.
var _scroll_only: Array[Control] = []
var _arena_only: Array[Control] = []
var _fly_only: Array[Control] = []
var _walk_only: Array[Control] = []
var _waves_title: Label
var _speed_label: Label
var _aim_pick: OptionButton
var _endless_check: CheckBox
var _right_panel: Control
var _controls_hint: Label
var _make_wave_button: Button
var _unwave_button: Button
var _sections_box: VBoxContainer
var _make_section_button: Button
var _unsection_button: Button
var _selection: Array = []
var _block_selection: Array = []
## Waves whose settings are unfolded in the waves panel (id -> true).
var _open_waves := {}
var _weapon_pick: OptionButton
var _inertia_pick: OptionButton
var _background_pick: OptionButton
var _open_dialog: AcceptDialog
var _open_list: ItemList
var _confirm: ConfirmationDialog
var _file_dialog: FileDialog
var _runtime: ShooterRuntime
var _music_panel: MusicPanel
var _sound_panel: SoundPanel
var _sprite_panel: SpritePanel
var _select_button: Button
var _hitpoints_grid: GridContainer
var _guide: GuidedStart
var _level_bar: LevelBar
var _first_add: Button
var _exits: ExitPanel
var _items: ItemPanel
var _story: StoryPanel
var _cutscenes: CutscenePanel
## Takes the place of the map and the panels while it is open.
var _cutscene_studio: CutsceneStudio
var _body: Control
var _npcs: NpcPanel
var _switches: SwitchPanel
var _story_dialog: StoryDialog
## How many of the shown rules are the whole game's.
var _shared_shown := 0
var _level_map: LevelMapDialog
var _delete_confirm: ConfirmationDialog
var _welcome: WelcomeDialog
var _starting := false  # the starter level must not clear the last draft
var _draft_due := 0  # when to write the draft, in ticks; 0 = nothing to write
var _js_import_callback  # JavaScriptObject, kept alive while the browser file picker is open


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(DESIGNS_DIR)
	_build_ui()
	_starting = true
	_new_document()
	_starting = false


## The app calls this once at the start: back to unsaved changes or the last
## saved design, or the welcome dialog for a new player.
func start_session() -> void:
	if _restore_draft():
		return
	var latest := _latest_design()
	if latest != "":
		_open_path(latest)
	else:
		_welcome.popup_centered()


# --- Document -------------------------------------------------------------------

## [param scroll] is the direction the new game flies in (ScrollFrame.SCROLLS).
func _new_document(scroll: String = ScrollFrame.UP) -> void:
	document = ArcadeFormat.new_document("Untitled brawler" if scroll == ScrollFrame.WALK else "Untitled shooter", scroll)
	var def: Dictionary = document["definition"]
	if scroll == ScrollFrame.NONE:
		StarterArena.fill(def)
	elif scroll == ScrollFrame.WALK:
		StarterStage.fill(def)
	else:
		_fill_starter_level(def)
	MusicPanel.apply_default(document)
	SoundPanel.apply_default(document)
	_load_into_ui("New design    ·    Scroll up on the map to see the first wave." if scroll == ScrollFrame.UP else "New design")
	dirty = false
	_refresh_title()


func _fill_starter_level(def: Dictionary) -> void:
	# A small starter level so a new design is playable at once.
	for i in 5:
		def["enemies"].append({"type": "grunt", "x": 40 + i * 40, "at": 420})
	def["enemies"].append({"type": "zigzag", "x": 120, "at": 640})
	def["enemies"].append({"type": "diver", "x": 60, "at": 820})
	def["enemies"].append({"type": "diver", "x": 180, "at": 820})
	# The grunt row is a wave: clearing it raises the multiplier, letting
	# anything escape resets it.
	def["waves"].append(ShooterBlocks.default_wave("wave-1", "Grunt row"))
	for i in 5:
		def["enemies"][i]["wave"] = "wave-1"
	def["rules"].append({"event": ShooterBlocks.EVENT_WAVE_DESTROYED, "actions": [{"block": "add_multiplier", "params": {"value": 0.5}}]})
	def["rules"].append({"event": ShooterBlocks.EVENT_ENEMY_ESCAPED, "actions": [{"block": "reset_multiplier"}]})
	# Clearing the grunt row drops a spread-shot power-up.
	def["rules"].append({"event": ShooterBlocks.EVENT_WAVE_DESTROYED,
		"condition": {"block": "wave_is", "params": {"wave": "wave-1"}},
		"actions": [{"block": "drop_powerup", "params": {"kind": "spread"}}]})
	# Swoopers come in one by one, curve off to one side and shoot straight ahead.
	var swoop := ShooterBlocks.default_wave("wave-2", "Swoopers")
	swoop.merge({"path": "swoop_right", "fire": "down", "gap": 0.4}, true)
	def["waves"].append(swoop)
	for i in 4:
		def["enemies"].append({"type": "grunt", "x": 50 + i * 20, "at": 960, "wave": "wave-2"})
	def["enemies"].append({"type": "tank", "x": 120, "at": 1100})
	# The tank fires a ring of shots when destroyed.
	def["rules"].append({"event": ShooterBlocks.EVENT_ENEMY_DESTROYED,
		"condition": {"block": "enemy_type_is", "params": {"type": "tank"}},
		"actions": [{"block": "fire_bullets", "params": {"pattern": "ring8", "speed": 90}}]})
	# A wall across the level: steel at the sides with spikes at its ends, and
	# bricks in the middle to shoot a way through. It is a named section, and
	# passing it scores.
	def["sections"].append({"id": "section-1", "name": "First wall"})
	def["rules"].append({"event": ShooterBlocks.EVENT_SECTION_PASSED,
		"condition": {"block": "section_is", "params": {"section": "section-1"}},
		"actions": [{"block": "add_score", "params": {"amount": 500}}, {"block": "show_message", "params": {"text": "WALL CLEARED"}}]})
	for col in 15:
		var type := "brick" if col >= 5 and col <= 9 else ("spikes" if col in [4, 10] else "steel")
		def["blocks"].append({"type": type, "x": col * ShooterBlocks.BLOCK_SIZE, "at": 1312, "section": "section-1"})


func _load_into_ui(status: String) -> void:
	_guide.stop()
	_stop_playtest()
	_close_cutscene()
	_show_levels()
	_apply_scroll_direction()
	_canvas.set_definition(document["definition"], document.get("assets", {}))
	_use_select_tool()
	_show_items()
	var def: Dictionary = document["definition"]
	_title_edit.text = document["manifest"]["title"]
	_settings["lives"].set_value_no_signal(def["player"]["lives"])
	_settings["speed"].set_value_no_signal(def["player"]["speed"])
	if _walking():
		_fighter.set_definition(def)
	else:
		_settings["fire_cooldown"].set_value_no_signal(def["player"]["fire_cooldown"])
	if _still():
		_settings["growth"].set_value_no_signal(def["arena"]["growth"])
		_endless_check.set_pressed_no_signal(def["arena"]["endless"])
		_aim_pick.select(ShooterBlocks.AIM_MODES.find(def["player"]["aim"]))
	elif not _walking():
		_settings["level_length"].set_value_no_signal(def["field"]["level_length"])
		_settings["scroll_speed"].set_value_no_signal(def["field"]["scroll_speed"])
	_weapon_pick.select(maxi(0, ShooterBlocks.WEAPONS.find(def["player"].get("weapon", "single"))))
	_inertia_pick.select(ShooterBlocks.INERTIA.keys().find(def["player"].get("inertia", "none")))
	_settings["brightness"].set_value_no_signal(GameBackground.settings_of(def)["brightness"])
	_show_background()
	_music_panel.set_document(document)
	_sprite_panel.set_document(document)
	_sound_panel.enemy_types = _canvas.art.enemy_types
	_sound_panel.moments = ShooterBlocks.sound_moments(def)
	_sound_panel.starter_set = ShooterBlocks.default_sounds(def)
	_sound_panel.set_document(document)
	_rebuild_hitpoints()
	_rebuild_rules()
	_on_selection([], [])
	_on_changed(false)
	_set_status(status)


## Shows the game's background in its picker. "My sprite" is only there while
## the game has a background tile of its own.
func _show_background() -> void:
	var background := GameBackground.settings_of(document["definition"])
	var styles := GameBackground.STYLES.keys()
	if _background_pick.item_count > styles.size():
		_background_pick.remove_item(styles.size())
	if background["sprite"] != "":
		_background_pick.add_item("My sprite")
		_background_pick.select(styles.size())
	else:
		_background_pick.select(styles.find(background["style"]))


func _pick_background(i: int) -> void:
	if i >= GameBackground.STYLES.size():
		return
	document["definition"].get_or_add("background", GameBackground.default_settings())["style"] = GameBackground.STYLES.keys()[i]
	_sprite_panel.clear_background()
	_on_types_changed()


func _sideways() -> bool:
	return ScrollFrame.is_sideways(document["definition"])


## True for a Wave Survival game.
func _still() -> bool:
	return ArcadeFormat.is_arena(document["definition"])


## True for a beat 'em up.
func _walking() -> bool:
	return ScrollFrame.is_walking(document["definition"])


## Lays the editor out for the game's kind: a scroll direction, Wave Survival
## or a beat 'em up.
func _apply_scroll_direction() -> void:
	var still := _still()
	var walking := _walking()
	# Both have a wide screen and a map that runs to the right.
	var sideways := _sideways() or walking
	_canvas = _stage_canvas if walking else _level_canvas
	_level_canvas.visible = not walking
	_stage_canvas.visible = walking
	for c in _scroll_only:
		c.visible = not still and not walking
	for c in _arena_only:
		c.visible = still
	for c in _fly_only:
		c.visible = not walking
	for c in _walk_only:
		c.visible = walking
	_waves_title.text = "Stage" if walking else "Waves"
	_speed_label.text = "Walking speed" if walking else "Ship speed"
	_tool_buttons["player"].text = "Player start" if walking else TOOL_LABELS["player"]
	_controls_hint.text = ("Left click: select, drag\nDrag with a block tool: paint blocks\nDrag on empty space: box select\nCtrl+A: select all\nRight click: erase\nDelete: remove selected" if still
		else "Left click: place, select, drag\nShift+click: add to selection\nDrag with a block tool: paint blocks\nDrag on empty space: box select\nCtrl+A: select all\nRight click: erase\nMouse wheel: scroll level\nDelete: remove selected")
	if walking:
		_controls_hint.text = "Left click: place, select, drag\nDrag a yellow line: segment length\nClick a segment: open its settings\nRight click: erase\nMouse wheel: scroll stage\nDelete: remove selected"
	_playtest_screen.mouse_default_cursor_shape = Control.CURSOR_CROSS if still else Control.CURSOR_ARROW
	_editor_area.vertical = sideways
	_canvas_scroll.visible = not sideways and not still
	_canvas_scroll_sideways.visible = sideways
	# A wide game screen gets the full width, with the playtest log under it.
	_playtest_area.vertical = sideways
	_playtest_side.vertical = not sideways
	_playtest_info.add_theme_font_size_override("font_size", 12 if sideways else 16)
	_scroll_label.text = "Sideways" if sideways else "Up"
	for t in _tool_buttons:
		if PixelSprites.SPRITES.has(t):
			_tool_buttons[t].icon = PixelSprites.make_texture(t, 3, sideways) if not walking else FighterArt.icon("player")


## Moves the scroll bars to the part of the level that is showing.
func _sync_scroll() -> void:
	var length := _canvas.max_view_bottom()
	var view := _canvas.view_bottom
	# A new maximum can move the bars, and they would move the level.
	_canvas_scroll.max_value = length
	_canvas_scroll_sideways.max_value = length
	_canvas.view_bottom = view
	_canvas_scroll.set_value_no_signal(length - view)
	_canvas_scroll_sideways.set_value_no_signal(view)


# --- Levels ---------------------------------------------------------------------

## Opens another level of the game in the editor.
func _open_level(id: String) -> void:
	GameLevels.open_level(document["definition"], id)
	_show_open_level("Editing %s.")


## Shows the level that is open now. [param status] names it with %s.
func _show_open_level(status: String, mark_dirty := false) -> void:
	var def: Dictionary = document["definition"]
	_open_waves.clear()
	_load_into_ui(status % GameLevels.label(def, GameLevels.index_of(def, GameLevels.open_id(def))))
	if mark_dirty:
		dirty = true
		_refresh_title()


## The bar over the map is for games with several levels, so that the map of any
## other game has all the room. Those have "+ Level" beside the tools.
func _show_levels() -> void:
	var several := GameLevels.has_levels(document["definition"])
	_level_bar.visible = several and not _runtime
	_first_add.visible = not several
	# An exit needs another level to lead to.
	_tool_buttons["exit"].visible = several
	_exits.visible = several
	if several:
		_level_bar.show_levels(document["definition"])
	_exits.show_exits(document["definition"])


func _show_items() -> void:
	_stage.art = _canvas.art
	_items.show_items(document["definition"], _canvas.art)
	_story.show_texts(document["definition"])
	_cutscenes.show_scenes(document["definition"])
	_npcs.show_npcs(document["definition"], _canvas.art)
	_switches.show_switches(document["definition"])


func _add_level() -> void:
	if GameLevels.add(document["definition"]) != "":
		_show_open_level("Added %s. Rules that name no wave, section or segment run in every level. The Exit tool makes shortcuts.", true)


func _copy_level(id: String) -> void:
	GameLevels.open_level(document["definition"], id)
	if GameLevels.copy(document["definition"]) != "":
		_show_open_level("Added %s as a copy.", true)
	_level_map.refresh(document)


func _ask_remove_level(id: String) -> void:
	var def: Dictionary = document["definition"]
	for c in _delete_confirm.confirmed.get_connections():
		_delete_confirm.confirmed.disconnect(c["callable"])
	_delete_confirm.dialog_text = "Delete %s with everything in it?" % GameLevels.label(def, GameLevels.index_of(def, id))
	_delete_confirm.confirmed.connect(_remove_level.bind(id), CONNECT_ONE_SHOT)
	_delete_confirm.popup_centered()


func _remove_level(id: String) -> void:
	GameLevels.remove(document["definition"], id)
	MusicPanel.drop_unused(document)
	_sprite_panel.drop_unused()
	_show_open_level("Deleted the level. This is %s.", true)
	if GameLevels.has_levels(document["definition"]):
		_level_map.refresh(document)
	else:
		_level_map.hide()


func _on_changed(mark_dirty: bool = true) -> void:
	if mark_dirty:
		dirty = true
	SoundPanel.sync_assets(document)
	_refresh_title()
	_enemy_count.text = "%d enemies, %d blocks placed" % [document["definition"]["enemies"].size(), document["definition"]["blocks"].size()]
	if _still():
		_enemy_count.text = "%d enemies in waves, %d blocks placed" % [ArenaWavesPanel.count_enemies(document["definition"]["waves"]), document["definition"]["blocks"].size()]
	if _walking():
		_enemy_count.text = "%d enemies, %d crates, barrels" % [ArenaWavesPanel.count_enemies(document["definition"]["waves"]), document["definition"]["props"].size()]
	_rebuild_waves()
	_rebuild_sections()
	# Rules can name exits, so they follow when one comes or goes.
	if _exits.show_exits(document["definition"]):
		_rebuild_rules()
	_sync_scroll()
	_canvas.queue_redraw()
	_validate()


func _validate() -> PackedStringArray:
	var result := ArcadeFormat.prepare(document)
	_cutscene_studio.show_problems(result.errors)
	if result.ok():
		var hints := ArcadeFormat.hints(result.document["definition"])
		if hints.is_empty():
			_problems.text = "No problems. Ready to playtest."
			_problems.add_theme_color_override("font_color", Color("7ae582"))
		else:
			_problems.text = "Ready to playtest. Note:\n" + "\n".join(hints)
			_problems.add_theme_color_override("font_color", Color("ffd166"))
	else:
		_problems.text = "\n".join(result.errors)
		_problems.add_theme_color_override("font_color", Color("ff7b7b"))
	return result.errors


func _refresh_title() -> void:
	_title_label.text = "Arcade  ·  %s%s" % ["* " if dirty else "", document["manifest"]["title"]]


func _set_status(text: String) -> void:
	_status.text = text


# --- Save, open, export, import ---------------------------------------------------

func _design_path(game_id: String) -> String:
	return DESIGNS_DIR.path_join("%s.%s" % [game_id, GamePackage.EXTENSION])


func _save() -> void:
	WebStorage.storing()
	var path := _design_path(document["manifest"]["game_id"])
	var err := GamePackage.write_file(path, GameLevels.saved(document))
	if err != OK:
		_set_status("Could not save (error %d)." % err)
		return
	dirty = false
	_refresh_title()
	var problem := WebStorage.problem()
	_set_status("Saved \"%s\"%s." % [document["manifest"]["title"], " in this browser" if OS.has_feature("web") else ""] if problem == "" else problem)


# --- Drafts of unsaved changes ------------------------------------------------------

func _set_dirty(value: bool) -> void:
	dirty = value
	if value:
		_draft_due = Time.get_ticks_msec() + DRAFT_DELAY_MS
		return
	_draft_due = 0
	if not _starting and has_draft():
		# Emptied, not removed: a browser stores the folder in the background and
		# fails when a file vanishes meanwhile.
		FileAccess.open(DRAFT_FILE, FileAccess.WRITE)


static func has_draft() -> bool:
	return FileAccess.file_exists(DRAFT_FILE) and FileAccess.get_size(DRAFT_FILE) > 0


func _write_draft() -> void:
	_draft_due = 0
	WebStorage.storing()
	DirAccess.make_dir_recursive_absolute(DRAFT_FILE.get_base_dir())
	if GamePackage.write_file(DRAFT_FILE, GameLevels.saved(document)) != OK:
		_set_status("Could not keep a draft of your changes. Use Save or Export file.")


func _restore_draft() -> bool:
	if not has_draft():
		return false
	var errors := PackedStringArray()
	var doc := GamePackage.read_file(DRAFT_FILE, errors)
	if not _open_document(doc, errors, "your unsaved changes"):
		return false
	dirty = true
	_write_draft()
	_refresh_title()
	_set_status("Brought back your unsaved changes to \"%s\"." % document["manifest"]["title"])
	return true


## True while closing the page would lose changes.
func has_unsaved() -> bool:
	return dirty and (_draft_due > 0 or WebStorage.problem() != "")


## The design saved last, or "".
func _latest_design() -> String:
	var latest := ""
	for f in DirAccess.get_files_at(DESIGNS_DIR):
		var path := DESIGNS_DIR.path_join(f)
		if f.get_extension() == GamePackage.EXTENSION and (latest == "" or FileAccess.get_modified_time(path) > FileAccess.get_modified_time(latest)):
			latest = path
	return latest


func _show_open_dialog() -> void:
	_open_list.clear()
	var files := DirAccess.get_files_at(DESIGNS_DIR)
	for f in files:
		if not f.ends_with("." + GamePackage.EXTENSION):
			continue
		var path := DESIGNS_DIR.path_join(f)
		var errors := PackedStringArray()
		var doc := GamePackage.read_file(path, errors)
		var title: String = doc.get("manifest", {}).get("title", f) if errors.is_empty() else "%s (unreadable)" % f
		var modified := Time.get_datetime_string_from_unix_time(FileAccess.get_modified_time(path), true)
		_open_list.add_item("%s   —   %s" % [title, modified])
		_open_list.set_item_metadata(_open_list.item_count - 1, path)
	if _open_list.item_count == 0:
		_open_list.add_item("No saved designs yet.")
		_open_list.set_item_disabled(0, true)
	for example: Dictionary in WelcomeDialog.EXAMPLES:
		_open_list.add_item("%s   (example, opens a copy)" % example["title"])
		_open_list.set_item_metadata(_open_list.item_count - 1, example)
	_open_dialog.popup_centered(Vector2i(520, 360))


func _open_selected() -> void:
	var sel := _open_list.get_selected_items()
	if sel.is_empty() or _open_list.get_item_metadata(sel[0]) == null:
		return
	_open_dialog.hide()
	var picked = _open_list.get_item_metadata(sel[0])
	if typeof(picked) == TYPE_DICTIONARY:
		_ask_discard(_open_example.bind(picked))
	else:
		_ask_discard(_open_path.bind(picked))


func _open_path(path: String) -> void:
	var errors := PackedStringArray()
	var doc := GamePackage.read_file(path, errors)
	_open_document(doc, errors)


func _open_bytes(bytes: PackedByteArray, name: String) -> void:
	var errors := PackedStringArray()
	_open_imported(GamePackage.from_bytes(bytes, errors), errors, name)


## Opens a file from outside. If this design is saved here already, the file
## opens as a copy, so saving it never replaces the player's own version.
func _open_imported(doc: Dictionary, errors: PackedStringArray, name: String) -> void:
	if not _open_document(doc, errors, name):
		return
	var manifest: Dictionary = document["manifest"]
	if FileAccess.file_exists(_design_path(manifest["game_id"])):
		document = GamePackage.make_copy(document, String(manifest["title"]).left(29) + " (imported)")
		_load_into_ui("You already have this design, so the file opened as a copy: \"%s\"." % document["manifest"]["title"])
	# Nothing of an imported file is stored here yet.
	dirty = true
	_refresh_title()


## Example games open as the player's own copy.
func _open_example(example: Dictionary) -> void:
	var errors := PackedStringArray()
	var doc := GamePackage.read_file(example["path"], errors)
	if errors.is_empty():
		doc = GamePackage.make_copy(doc, "My " + example["title"])
	if _open_document(doc, errors, example["title"]):
		_set_status("This is your own copy of %s. Press Playtest to play it, then change anything you like." % example["title"])


## Returns true if the design is open now.
func _open_document(doc: Dictionary, errors: PackedStringArray, name: String = "") -> bool:
	if not errors.is_empty():
		_set_status("Could not open %s: %s" % [name, " ".join(errors)])
		return false
	var result := ArcadeFormat.prepare(doc)
	# A design that upgraded fine but has rule problems still opens, so the
	# player can fix it; the problems panel lists them. Anything else is refused.
	if not result.ok() and not _is_editable(result.document):
		_set_status("Could not open: %s" % " ".join(result.errors))
		return false
	document = result.document
	var status := "Opened \"%s\"." % document["manifest"]["title"]
	if result.was_migrated():
		status += " Upgraded from format %d to %d; save to keep the upgrade." % [result.from_version, result.to_version]
	_load_into_ui(status)
	dirty = result.was_migrated()
	_refresh_title()
	return true


static func _is_editable(doc: Dictionary) -> bool:
	if doc.is_empty() or typeof(doc.get("manifest")) != TYPE_DICTIONARY:
		return false
	if not doc["manifest"].get("genre", "") in ArcadeFormat.GENRES or typeof(doc["manifest"].get("title")) != TYPE_STRING:
		return false
	var def = doc.get("definition")
	if typeof(def) != TYPE_DICTIONARY:
		return false
	if not GameCutscenes.check_shape(def).is_empty():
		return false
	if def.has("levels"):
		return GameLevels.check_shape(def).is_empty() and GameLevels.all(def).all(func(level):
			return _is_editable({"manifest": doc["manifest"], "definition": level}))
	if typeof(def.get("field")) == TYPE_DICTIONARY \
			and ArcadeFormat.genre_for(str(def["field"].get("scroll"))) != doc["manifest"]["genre"]:
		return false
	if typeof(def.get("field")) == TYPE_DICTIONARY and ScrollFrame.is_walking(def) and not BrawlerFormat.can_show(def):
		return false
	if typeof(def.get("field")) == TYPE_DICTIONARY and ArcadeFormat.is_arena(def) and not ArenaWavesPanel.can_show(def):
		return false
	return typeof(def.get("field")) == TYPE_DICTIONARY and typeof(def.get("player")) == TYPE_DICTIONARY \
		and typeof(def.get("enemies")) == TYPE_ARRAY and typeof(def.get("rules")) == TYPE_ARRAY \
		and ArcadeFormat.check_own_types(def).is_empty() \
		and ArcadeFormat.check_sound_settings(def.get("sounds"), ShooterBlocks.enemy_catalog(def), ShooterBlocks.sound_moments(def)).is_empty() \
		and typeof(def.get("blocks")) == TYPE_ARRAY and def["blocks"].all(_is_block.bind(ShooterBlocks.block_catalog(def))) \
		and typeof(def.get("sections")) == TYPE_ARRAY and def["sections"].all(_is_section)


## The level map can only show blocks it knows.
static func _is_block(b, types: Dictionary) -> bool:
	return typeof(b) == TYPE_DICTIONARY and types.has(b.get("type", "")) \
		and typeof(b.get("x")) in [TYPE_INT, TYPE_FLOAT] and typeof(b.get("at")) in [TYPE_INT, TYPE_FLOAT]


static func _is_section(s) -> bool:
	return typeof(s) == TYPE_DICTIONARY and typeof(s.get("id")) == TYPE_STRING and typeof(s.get("name")) == TYPE_STRING


func _export() -> void:
	var bytes := GamePackage.to_bytes(GameLevels.saved(document))
	var file_name := "%s.%s" % [_safe_name(document["manifest"]["title"]), GamePackage.EXTENSION]
	if OS.has_feature("web"):
		JavaScriptBridge.download_buffer(bytes, file_name, "application/zip")
		_set_status("Exported %s to your downloads." % file_name)
		return
	_file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_file_dialog.current_file = file_name
	_file_dialog.set_meta("bytes", bytes)
	_file_dialog.popup_centered_ratio(0.6)


func _import() -> void:
	if OS.has_feature("web"):
		_web_pick_file()
		return
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_file_dialog.popup_centered_ratio(0.6)


func _on_file_dialog_file(path: String) -> void:
	if _file_dialog.file_mode == FileDialog.FILE_MODE_SAVE_FILE:
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f == null:
			_set_status("Could not write %s." % path)
			return
		f.store_buffer(_file_dialog.get_meta("bytes"))
		f.close()
		_set_status("Exported to %s." % path)
	else:
		_ask_discard(func():
			var errors := PackedStringArray()
			_open_imported(GamePackage.read_file(path, errors), errors, path.get_file()))


## Browser file picker: itch.io cannot host player files, so designs travel as
## exported .gwgame files.
func _web_pick_file() -> void:
	_js_import_callback = JavaScriptBridge.create_callback(_on_web_file)
	JavaScriptBridge.get_interface("window").gcImportCallback = _js_import_callback
	JavaScriptBridge.eval("""
		(function () {
			var input = document.createElement('input');
			input.type = 'file';
			input.accept = '.gwgame';
			input.onchange = function () {
				var file = input.files[0];
				if (!file) { return; }
				var reader = new FileReader();
				reader.onload = function () {
					var bytes = new Uint8Array(reader.result);
					var bin = '';
					for (var i = 0; i < bytes.length; i++) { bin += String.fromCharCode(bytes[i]); }
					window.gcImportCallback(btoa(bin), file.name);
				};
				reader.readAsArrayBuffer(file);
			};
			input.click();
		})();
	""", true)


func _on_web_file(args: Array) -> void:
	var bytes := Marshalls.base64_to_raw(String(args[0]))
	var name := String(args[1]) if args.size() > 1 else "file"
	_ask_discard(func(): _open_bytes(bytes, name))


func _ask_discard(then: Callable) -> void:
	if not dirty:
		then.call()
		return
	for c in _confirm.confirmed.get_connections():
		_confirm.confirmed.disconnect(c["callable"])
	_confirm.confirmed.connect(then, CONNECT_ONE_SHOT)
	_confirm.popup_centered()


static func _safe_name(title: String) -> String:
	var out := ""
	for ch in title.to_lower():
		out += ch if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") else "-"
	return out.strip_edges().trim_prefix("-").trim_suffix("-") if not out.is_empty() else "design"


# --- Playtest -------------------------------------------------------------------

func _toggle_playtest() -> void:
	if _runtime:
		_stop_playtest()
	else:
		_start_playtest()


func _start_playtest() -> void:
	_close_cutscene()
	var result := ArcadeFormat.prepare(document)
	if not result.ok():
		_set_status("Fix the problems on the right before playtesting.")
		return
	_runtime = ShooterRuntime.new()
	_runtime.start_level = GameLevels.open_id(document["definition"])
	_runtime.start_with = {"switches": _switches.test_on.duplicate()}
	add_child(_runtime)
	_runtime.game_event.connect(_on_playtest_event)
	_runtime.rule_fired.connect(func(e, i): _log("Rule %d fired (%s)" % [i + 1, e]))
	_runtime.rule_error.connect(func(m): _log("RULE ERROR: " + m))
	_runtime.finished.connect(_on_playtest_finished)
	_runtime.assets = result.document.get("assets", {})
	_runtime.pointer_provider = ArcadeControls.pointer_on.bind(_playtest_screen)
	_music_panel.stop_preview()
	_sound_panel.stop_preview()
	var errors := _runtime.load_game(result.document["definition"].duplicate(true), GameSession.new(document["manifest"]["game_id"], true))
	if not errors.is_empty():
		_set_status("Could not start: %s" % " ".join(errors))
		_runtime.queue_free()
		_runtime = null
		return
	_playtest_screen.texture = _runtime.get_screen_texture()
	_fit_playtest_screen()
	_playtest_log.clear()
	_editor_area.visible = false
	_playtest_area.visible = true
	_show_levels()
	_right_panel.visible = not _still()  # a bigger screen is easier to aim on
	_playtest_button.text = "Stop playtest"
	_playtest_button.theme_type_variation = "StudioStop"
	get_viewport().gui_release_focus()
	_runtime.start()
	var bag := " I opens the inventory." if GameItems.has_inventory(document["definition"]) else ""
	if _walking():
		_set_status("Playtesting. Arrows/WASD walk, Space or J hits, X or K jumps, C or L is the special attack. Walk into an enemy to grab it. Esc pauses." + bag)
		return
	_set_status("Playtesting. Arrows/WASD move, %s, Esc pauses." % ("Space fires" if not _still() else {
		"free": "the mouse aims and fires", "move": "Space fires where you fly", "auto": "the ship fires by itself"}[document["definition"]["player"]["aim"]]) + bag)


func _restart_playtest() -> void:
	if not _runtime:
		return
	# Restart picks up the latest edits: unload and load the current definition again.
	_stop_playtest()
	_start_playtest()


func _stop_playtest() -> void:
	if not _runtime:
		return
	_runtime.unload()
	_runtime.queue_free()
	_runtime = null
	_playtest_screen.texture = null
	_editor_area.visible = true
	_playtest_area.visible = false
	_show_levels()
	_right_panel.visible = true
	_playtest_button.text = "Playtest (F5)"
	_playtest_button.theme_type_variation = "StudioPlay"
	_set_status("Back in the editor.")


func _process(_delta: float) -> void:
	if _draft_due > 0 and Time.get_ticks_msec() >= _draft_due:
		_write_draft()
	if _runtime and _runtime.sim:
		var sim := _runtime.sim
		var progress := "Level: %d / %d" % [int(sim.distance), int(sim.level_length)]
		if sim is ArenaSim:
			progress = "Wave: %d" % sim.wave_number if sim.endless else "Wave: %d / %d" % [sim.wave_number, sim.wave_total]
		elif sim is BrawlerSim:
			progress = "Segment: %d / %d\nHealth: %d / %d" % [sim.segment + 1, _runtime.level["segments"].size(), sim.player_health, sim.player_max_health]
		var def: Dictionary = document["definition"]
		if GameLevels.has_levels(def):
			progress = GameLevels.label(def, GameLevels.index_of(def, _runtime.level_id)) + "\n" + progress
		_playtest_info.text = "State: %s\nScore: %d\nLives: %d\nMultiplier: x%s\n%s\nEnemies on screen: %d\nTime: %ds" % [
			GameLifecycle.state_name(_runtime.lifecycle.state), sim.score, sim.player_lives, str(sim.multiplier),
			progress, sim.enemies.size(), sim.tick / ShooterSim.TICK_RATE]
		var names := GameSwitches.names(def)
		if not names.is_empty():
			var on := names.keys().filter(func(id): return sim.switches.has(id)).map(func(id): return names[id])
			_playtest_info.text += "\nSwitches on: %s" % ("none" if on.is_empty() else ", ".join(on))


func _on_playtest_event(event: GameEvent) -> void:
	match event.type:
		&"player_fired", &"enemy_damaged", &"explosion", &"score_changed", &"every_second", &"enemy_second", &"enemy_fired", &"block_hit", \
				&"player_swings", &"player_jumps", &"player_lands", &"enemy_hurt", &"enemy_attacks", &"enemy_lands", &"slam", &"bottle_breaks", &"prop_hit", &"move_hits", &"npc_hurt":
			return
	var data := event.data.duplicate()
	if data.has("enemy_type"):
		data["enemy_type"] = _canvas.art.enemy_types[data["enemy_type"]]["label"]
	_log("%s %s" % [event.type, _short(data)])


func _on_playtest_finished(results: Dictionary) -> void:
	_log("FINISHED: %s with %d points" % [results.get("outcome", "?"), results.get("score", 0)])
	_set_status("Playtest finished: %s, score %d. Restart or stop." % [results.get("outcome", "?"), results.get("score", 0)])


func _log(text: String) -> void:
	_playtest_log.add_item("%5.1fs  %s" % [(_runtime.sim.tick if _runtime and _runtime.sim else 0) / 60.0, text])
	if _playtest_log.item_count > 200:
		_playtest_log.remove_item(0)
	_playtest_log.ensure_current_is_visible()
	_playtest_log.select(_playtest_log.item_count - 1)


static func _short(data: Dictionary) -> String:
	var parts := PackedStringArray()
	for k in data:
		if k in ["pos", "enemy_id", "z", "dir", "radius"]:
			continue
		parts.append("%s=%s" % [k, data[k]])
	return " ".join(parts)


# --- Selection, waves and sections ------------------------------------------------------------

func _on_selection(indices: Array, block_indices: Array) -> void:
	_selection = indices
	_block_selection = block_indices
	var n := indices.size()
	var b := block_indices.size()
	var parts := PackedStringArray()
	if n > 0:
		parts.append("%d enem%s" % [n, "y" if n == 1 else "ies"])
	if b > 0:
		parts.append("%d block%s" % [b, "" if b == 1 else "s"])
	_selection_label.text = "Nothing selected. Shift+click or drag a box to pick enemies and blocks." if parts.is_empty() else "%s selected." % " and ".join(parts)
	_make_wave_button.disabled = n == 0
	_make_section_button.disabled = b == 0
	_unsection_button.disabled = not block_indices.any(func(i): return document["definition"]["blocks"][i].has("section"))
	var any_in_wave := false
	for i in indices:
		if document["definition"]["enemies"][i].has("wave"):
			any_in_wave = true
	_unwave_button.disabled = not any_in_wave


func _make_wave() -> void:
	var def: Dictionary = document["definition"]
	if _selection.is_empty() or def["waves"].size() >= ArcadeFormat.MAX_WAVES:
		return
	var used := {}
	for w in def["waves"]:
		used[w["id"]] = true
	var n: int = def["waves"].size() + 1
	while used.has("wave-%d" % n):
		n += 1
	var id := "wave-%d" % n
	def["waves"].append(ShooterBlocks.default_wave(id, "Wave %d" % n))
	for i in _selection:
		def["enemies"][i]["wave"] = id
	_after_group_change()
	_set_status("Made \"Wave %d\" from %d enemies. Use it in rules with \"Wave destroyed\" or \"Wave escapes\"." % [n, _selection.size()])


func _remove_from_wave() -> void:
	for i in _selection:
		document["definition"]["enemies"][i].erase("wave")
	_after_group_change()


func _delete_wave(id: String) -> void:
	var def: Dictionary = document["definition"]
	for w in def["waves"].size():
		if def["waves"][w]["id"] == id:
			def["waves"].remove_at(w)
			break
	for e in def["enemies"]:
		if e.get("wave", "") == id:
			e.erase("wave")
	_after_group_change()


## Turns the selected blocks into a new named section. Blocks that were in
## another section move to the new one.
func _make_section() -> void:
	var def: Dictionary = document["definition"]
	if _block_selection.is_empty() or def["sections"].size() >= ArcadeFormat.MAX_SECTIONS:
		return
	var used := {}
	for s in def["sections"]:
		used[s["id"]] = true
	var n: int = def["sections"].size() + 1
	while used.has("section-%d" % n):
		n += 1
	var id := "section-%d" % n
	def["sections"].append({"id": id, "name": "Section %d" % n})
	for i in _block_selection:
		def["blocks"][i]["section"] = id
	_after_group_change()
	_set_status("Made \"Section %d\" from %d blocks. Use it in rules with \"Section passed\"." % [n, _block_selection.size()])


func _remove_from_section() -> void:
	for i in _block_selection:
		document["definition"]["blocks"][i].erase("section")
	_after_group_change()


func _delete_section(id: String) -> void:
	var def: Dictionary = document["definition"]
	def["sections"].assign(def["sections"].filter(func(s): return s["id"] != id))
	for b in def["blocks"]:
		if b.get("section", "") == id:
			b.erase("section")
	for w in def["waves"]:
		if w.get("wait_section", "") == id:
			w["wait_section"] = ""
	_after_group_change()


func _after_group_change() -> void:
	_rebuild_rules()
	_on_selection(_selection, _block_selection)
	_on_changed()


func _rebuild_sections() -> void:
	for c in _sections_box.get_children():
		c.queue_free()
	var def: Dictionary = document["definition"]
	var members := {}  # section id -> block indices
	for i in def["blocks"].size():
		if def["blocks"][i].has("section"):
			members.get_or_add(def["blocks"][i]["section"], []).append(i)
	for i in def["sections"].size():
		var section: Dictionary = def["sections"][i]
		var own: Array = members.get(section["id"], [])
		var row := _group_row(section, LevelCanvas.section_color(i), "Section", own.size(),
			func(): _canvas.select_blocks(own), "Select this section's blocks")
		row.add_child(_button("x", func(): _delete_section(section["id"]), "Delete this section (its blocks stay)"))
		_sections_box.add_child(row)


## A row for a wave or a section: colour, name, and a button with the number of
## members that selects them.
func _group_row(group: Dictionary, color: Color, kind: String, count: int, on_select: Callable, select_tip: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	var swatch := ColorRect.new()
	swatch.color = color
	swatch.custom_minimum_size = Vector2(6, 0)
	row.add_child(swatch)
	var name_edit := LineEdit.new()
	name_edit.text = group["name"]
	name_edit.max_length = 24
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.tooltip_text = "%s name" % kind
	name_edit.text_changed.connect(func(t):
		group["name"] = t if not t.strip_edges().is_empty() else kind
		_canvas.queue_redraw()
		dirty = true
		_refresh_title())
	name_edit.focus_exited.connect(_rebuild_rules)
	row.add_child(name_edit)
	var pick := _button("%d" % count, on_select, select_tip)
	pick.custom_minimum_size.x = 32
	row.add_child(pick)
	return row


func _rebuild_waves() -> void:
	if _walking():
		_stage.stages = _sprite_panel.stages()
		_stage.show_waves(document["definition"], _canvas.art.enemy_types)
		return
	if _still():
		_arena_waves.show_waves(document["definition"], _canvas.art.enemy_types)
		return
	for c in _waves_box.get_children():
		c.queue_free()
	var def: Dictionary = document["definition"]
	for w in def["waves"].size():
		var wave: Dictionary = def["waves"][w]
		var members := []
		for i in def["enemies"].size():
			if def["enemies"][i].get("wave", "") == wave["id"]:
				members.append(i)
		var row := _group_row(wave, LevelCanvas.WAVE_COLORS[w % LevelCanvas.WAVE_COLORS.size()], "Wave", members.size(),
			func(): _canvas.select_enemies(members), "Select this wave's enemies")
		var is_open: bool = _open_waves.has(wave["id"])
		row.add_child(_button("-" if is_open else "...", func():
			if _open_waves.has(wave["id"]):
				_open_waves.erase(wave["id"])
			else:
				_open_waves[wave["id"]] = true
			_rebuild_waves.call_deferred(), "Show or hide how this wave moves and shoots"))
		row.add_child(_button("x", func(): _delete_wave(wave["id"]), "Delete this wave (its enemies stay)"))
		_waves_box.add_child(row)
		if is_open:
			_waves_box.add_child(_wave_settings(wave))


## Path, shots, speed, gap and cue for one wave.
func _wave_settings(wave: Dictionary) -> Control:
	var box := VBoxContainer.new()
	var grid := GridContainer.new()
	grid.columns = 2
	box.add_child(grid)
	var pick_row := func(label: String, key: String, values: Array, tip: String):
		var l := Label.new()
		l.text = label
		grid.add_child(l)
		var pick := OptionButton.new()
		pick.tooltip_text = tip
		pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for v in values:
			pick.add_item(ShooterBlocks.value_label(v, _sideways()))
		pick.select(maxi(0, values.find(wave.get(key, values[0]))))
		pick.item_selected.connect(func(i):
			wave[key] = values[i]
			_on_changed())
		grid.add_child(pick)
	pick_row.call("Path", "path", ShooterBlocks.PATHS, "How this wave's enemies move")
	pick_row.call("Shots", "fire", ShooterBlocks.FIRE_PATTERNS, "How this wave's enemies shoot")
	pick_row.call("Blocks", "terrain", ShooterBlocks.TERRAIN_MODES, "Whether steel, brick and spike blocks stop this wave's enemies. Bosses always fly through.")
	var spin_row := func(label: String, key: String, lo: float, hi: float, step: float, tip: String):
		var l := Label.new()
		l.text = label
		grid.add_child(l)
		var spin := SpinBox.new()
		spin.min_value = lo
		spin.max_value = hi
		spin.step = step
		spin.tooltip_text = tip
		spin.value = float(wave.get(key, lo))
		spin.value_changed.connect(func(v):
			wave[key] = int(v) if step >= 1.0 else v
			_on_changed())
		grid.add_child(spin)
	spin_row.call("Speed %", "speed", 25, 300, 5, "Movement speed compared with the enemy type's normal speed")
	spin_row.call("Shot speed %", "shot_speed", 50, 250, 5, "How fast this wave's shots fly, compared with normal")
	spin_row.call("Gap (s)", "gap", 0, 10, 0.1, "Seconds between enemies entering one by one (0 = all as placed)")
	var wait_label := Label.new()
	wait_label.text = "Wait for"
	grid.add_child(wait_label)
	var wait_pick := OptionButton.new()
	wait_pick.tooltip_text = "The enemies hold their place on the map until the ship passes this section. Not used by waves that wait for \"Send wave\"."
	wait_pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wait_pick.add_item("A distance")
	var section_ids := [""]
	for s in document["definition"]["sections"]:
		section_ids.append(s["id"])
		wait_pick.add_item(s["name"])
	wait_pick.select(maxi(0, section_ids.find(wave.get("wait_section", ""))))
	wait_pick.item_selected.connect(func(i):
		wave["wait_section"] = section_ids[i]
		_on_changed())
	grid.add_child(wait_pick)
	if wave.get("wait_section", "") == "":
		spin_row.call("Wait until", "wait_at", 0, document["definition"]["field"]["level_length"], 16,
		"The enemies hold their place on the map until the ship passes this distance (0 = do not wait). Not used by waves that wait for \"Send wave\".")
	var cue := CheckBox.new()
	cue.text = "Wait for \"Send wave\""
	cue.tooltip_text = "This wave stays off screen until a rule uses the \"Send wave\" block on it"
	cue.button_pressed = wave.get("on_cue", false)
	cue.toggled.connect(func(on):
		wave["on_cue"] = on
		_on_changed())
	box.add_child(cue)
	return box


## Segments or waves were added, moved or removed.
func _on_stage_changed() -> void:
	_stage_canvas.segment = mini(_stage_canvas.segment, document["definition"]["segments"].size() - 1)
	_stage_canvas.select_prop(-1)
	_sprite_panel.drop_unused()
	_rebuild_rules()
	_on_changed()


# --- Rules ------------------------------------------------------------------------

func _rebuild_rules() -> void:
	for c in _rules_box.get_children():
		c.queue_free()
	var def: Dictionary = document["definition"]
	GameLevels.sort_rules(def)
	_shared_shown = GameLevels.shared_rule_count(def) if GameLevels.has_levels(def) else def["rules"].size()
	var rules: Array = def["rules"]
	var sounds := SoundPanel.choices(document)
	for i in rules.size():
		var row := RuleRow.new()
		row.block_sections = document["definition"]["sections"]
		row.music_sections = MusicPanel.section_names(document)
		row.sounds = sounds
		row.enemy_types = _canvas.art.enemy_types
		row.sideways = _sideways()
		if _walking():
			row.value_label = BrawlerBlocks.value_label
			row.choices["segment"] = document["definition"]["segments"].map(func(s): return {"id": s["id"], "label": s["name"]})
		row.choices["exit"] = def.get("exits", []).map(func(e): return {"id": e["id"], "label": e["name"]})
		row.choices["item"] = GameItems.of(def).map(func(i): return {"id": i["id"], "label": i["name"]})
		row.choices["npc"] = GameNpcs.of(def).map(func(n): return {"id": n["id"], "label": n["name"]})
		row.choices["switch"] = GameSwitches.of(def).map(func(s): return {"id": s["id"], "label": s["name"]})
		row.choices["story"] = GameStory.of(def).map(func(s): return {"id": s["id"], "label": s["name"]})
		row.choices["cutscene"] = GameCutscenes.of(def).map(func(s): return {"id": s["id"], "label": s["name"]})
		row.setup(rules[i], ShooterBlocks.library_for(document["definition"]), i, document["definition"]["waves"])
		_place_rule(row, i)
		row.changed.connect(_on_rule_changed.bind(row))
		row.level_only_toggled.connect(_set_level_only.bind(row))
		if GameLevels.has_levels(def):
			var lib := ShooterBlocks.library_for(def)
			row.show_level(GameLevels.number(def, GameLevels.index_of(def, GameLevels.open_id(def))),
				GameLevels.is_own_rule(rules[i], lib), GameLevels.names_level_part(rules[i], lib))
		row.move_requested.connect(func(by): _move_rule(row, by))
		row.remove_requested.connect(func():
			rules.remove_at(row.index)
			_rebuild_rules.call_deferred()
			_on_changed())
		_rules_box.add_child(row)


## Tells a row its place. With several levels, the rules of the whole game stay
## above those of the open level.
func _place_rule(row: RuleRow, index: int) -> void:
	var count: int = document["definition"]["rules"].size()
	if index < _shared_shown:
		row.set_place(index, _shared_shown)
	else:
		row.set_place(index, count, _shared_shown)


## A rule that now names a wave, section or segment is only this level's, and
## moves to its other rules. One that no longer does is the whole game's again.
func _on_rule_changed(row: RuleRow) -> void:
	var def: Dictionary = document["definition"]
	if GameLevels.has_levels(def):
		var lib := ShooterBlocks.library_for(def)
		if (row.index >= _shared_shown) != GameLevels.is_own_rule(row.rule, lib) or row.level_fixed != GameLevels.names_level_part(row.rule, lib):
			_rebuild_rules.call_deferred()
	_on_changed()


func _set_level_only(on: bool, row: RuleRow) -> void:
	if on:
		row.rule["level_only"] = true
	else:
		row.rule.erase("level_only")
	_rebuild_rules.call_deferred()
	_on_changed()
	_set_status("The rule now runs in this level only." if on else "The rule now runs in every level, before each level's own rules.")


## Swaps a rule with the one above (-1) or below (1). Only rules with the same
## event run one after the other, so the status says whether the game can change.
func _move_rule(row: RuleRow, by: int) -> void:
	var rules: Array = document["definition"]["rules"]
	var from := row.index
	var to := from + by
	if to < 0 or to >= rules.size():
		return
	var other: RuleRow = _rules_box.get_child(row.get_index() + by)
	rules[from] = other.rule
	rules[to] = row.rule
	# The list scrolls along, so the arrow stays under the mouse for the next click.
	var shift := other.position.y - row.position.y
	if by > 0:
		shift = other.size.y + _rules_box.get_theme_constant("separation")
	_rules_box.move_child(row, other.get_index())
	_place_rule(row, to)
	_place_rule(other, from)
	row.flash()
	_rules_scroll.scroll_vertical += roundi(shift)
	_on_changed()
	if row.rule.get("event") == other.rule.get("event"):
		var event: String = row.library.events.get(row.rule.get("event"), {}).get("label", "the same event")
		_set_status("Rule %d now runs %s rule %d. Both start with \"%s\", so this can change the game." % [
			to + 1, "before" if by < 0 else "after", from + 1, event])
	else:
		_set_status("Moved to rule %d. The game plays the same." % (to + 1))


func _add_rule() -> void:
	document["definition"]["rules"].append({
		"event": ShooterBlocks.EVENT_ENEMY_DESTROYED,
		"actions": [{"block": "add_score", "params": {"amount": 100}}],
	})
	_rebuild_rules()
	_on_changed()


## The game's own types or a sprite changed: the map, rules and problems follow.
func _on_types_changed() -> void:
	_canvas.art = GameArt.new(document["definition"], document.get("assets", {}))
	_show_background()
	_show_items()
	_sound_panel.enemy_types = _canvas.art.enemy_types
	_sound_panel.refresh()
	_rebuild_hitpoints()
	_rebuild_rules()
	_on_changed()


func _on_story_changed() -> void:
	_sprite_panel.drop_unused()
	_on_types_changed()


func _open_cutscene(id: String) -> void:
	_guide.stop()
	_stop_playtest()
	_music_panel.stop_preview()
	_sound_panel.stop_preview()
	_body.visible = false
	_cutscene_studio.visible = true
	_cutscene_studio.open(document, id)
	_set_status("Drag the cast to their places in each keyframe. Between two keyframes, everyone walks from one place to the next.")


func _close_cutscene() -> void:
	if not _cutscene_studio.visible:
		return
	_cutscene_studio.close()
	_cutscene_studio.visible = false
	_body.visible = true
	_set_status("Back in the editor.")


func _play_cutscene_at_start(id: String) -> void:
	var def: Dictionary = document["definition"]
	var rule := {"event": ShooterBlocks.EVENT_LEVEL_START, "actions": [{"block": "play_cutscene", "params": {"cutscene": id}}]}
	if GameLevels.has_levels(def):
		rule["level_only"] = true
	def["rules"].append(rule)
	_rebuild_rules()
	_on_changed()
	_set_status("Added the rule \"Level begins: Play cutscene\".")


func _use_select_tool() -> void:
	_canvas.tool = "select"
	_select_button.button_pressed = true


## One number per enemy type, built-in and own.
func _rebuild_hitpoints() -> void:
	for c in _hitpoints_grid.get_children():
		_hitpoints_grid.remove_child(c)
		c.queue_free()
	var types := _canvas.art.enemy_types
	for id: String in types:
		var label := Label.new()
		label.text = types[id]["label"]
		label.clip_text = true
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_hitpoints_grid.add_child(label)
		var spin := SpinBox.new()
		spin.min_value = 1
		spin.max_value = ShooterBlocks.MAX_HITPOINTS
		spin.value = int(types[id]["hp"])
		spin.custom_minimum_size.x = 90
		spin.tooltip_text = "How much damage it takes. A jab does %d, an uppercut %d." % [BrawlerBlocks.MOVES["jab"]["damage"], BrawlerBlocks.MOVES["uppercut"]["damage"]] if _walking() \
			else "How many shots destroy it. A bomb counts as three."
		spin.value_changed.connect(func(v): _set_hitpoints(id, int(v)))
		_hitpoints_grid.add_child(spin)


## Only numbers that differ from the type's normal hitpoints are stored.
func _set_hitpoints(type: String, hp: int) -> void:
	var base: String = _canvas.art.enemy_types[type].get("base", type)
	if hp == int(ShooterBlocks.builtin_enemies(document["definition"])[base]["hp"]):
		document["definition"]["enemy_hp"].erase(type)
	else:
		document["definition"]["enemy_hp"][type] = hp
	_canvas.art.enemy_types = ShooterBlocks.enemy_catalog(document["definition"])
	_on_changed()


## A healer to start from: the game's newest own enemy type heals the enemies
## near it. Without own types, bosses heal themselves.
func _add_healing_rule() -> void:
	var own: Array = document["definition"]["enemy_types"]
	document["definition"]["rules"].append({
		"event": ShooterBlocks.EVENT_ENEMY_SECOND,
		"condition": {"block": "all", "children": [
			{"block": "enemy_type_is", "params": {"type": "boss" if own.is_empty() else own.back()["id"]}},
			{"block": "cooldown", "params": {"seconds": 5}},
		]},
		"actions": [{"block": "add_hitpoints", "params": {"to": "this" if own.is_empty() else "near", "amount": 5 if own.is_empty() else 1}}],
	})
	_rebuild_rules()
	_on_changed()
	_set_status("Added a healing rule at the end of the list. Pick who heals, how often and how much.")


# --- UI construction ----------------------------------------------------------------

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
	_body = body
	_cutscene_studio = CutsceneStudio.new()
	_cutscene_studio.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_cutscene_studio.visible = false
	root.add_child(_cutscene_studio)
	var left_scroll := ScrollContainer.new()
	left_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_scroll.add_child(_margin(_build_left_panel(), 8))
	body.add_child(left_scroll)
	_center = MarginContainer.new()
	_center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var middle := VBoxContainer.new()
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.add_theme_constant_override("separation", 0)
	body.add_child(middle)
	_guide = GuidedStart.new()
	_guide.finished.connect(func(): _set_status("That's all you need to build games. Open Comet Crown, Static Hive or OFF AIR (Open…) to see how a bigger one is made."))
	middle.add_child(_guide)
	_level_bar = LevelBar.new()
	_level_bar.level_picked.connect(_open_level)
	_level_bar.add_requested.connect(_add_level)
	_level_bar.map_requested.connect(func(): _level_map.open(document))
	middle.add_child(_level_bar)
	middle.add_child(_center)
	_editor_area = BoxContainer.new()
	_center.add_child(_editor_area)
	_level_canvas = LevelCanvas.new()
	_stage_canvas = StageCanvas.new()
	for canvas: LevelCanvas in [_level_canvas, _stage_canvas]:
		canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
		canvas.changed.connect(_on_changed)
		canvas.resized.connect(func():
			if canvas == _canvas:
				_on_changed(false))
		canvas.gui_input.connect(func(_e): _sync_scroll())
		canvas.changed_view.connect(_sync_scroll)
		canvas.spot_selected.connect(func(i): _story.show_spot(document["definition"]["story_spots"][i] if i >= 0 else {}))
		canvas.piece_selected.connect(func(piece): _switches.show_piece(piece))
		canvas.exit_selected.connect(func(i):
			if canvas == _canvas:
				_exits.select(i))
		_editor_area.add_child(canvas)
	_level_canvas.selection_changed.connect(_on_selection)
	_stage_canvas.prop_selected.connect(_stage.show_prop)
	_stage_canvas.decor_selected.connect(_stage.show_decor)
	_stage.decor_moved.connect(_stage_canvas.select_decor)
	_stage_canvas.segment_picked.connect(_stage.open_segment)
	_canvas = _level_canvas
	_canvas_scroll = VScrollBar.new()
	_canvas_scroll.step = 4
	_canvas_scroll.value_changed.connect(func(v):
		_canvas.view_bottom = _canvas.max_view_bottom() - v
		_canvas.queue_redraw())
	_editor_area.add_child(_canvas_scroll)
	_canvas_scroll_sideways = HScrollBar.new()
	_canvas_scroll_sideways.step = 4
	_canvas_scroll_sideways.value_changed.connect(func(v):
		_canvas.view_bottom = v
		_canvas.queue_redraw())
	_editor_area.add_child(_canvas_scroll_sideways)
	_center.add_child(_build_playtest_area())
	_right_panel = _margin(_build_right_panel(), 8)
	body.add_child(_right_panel)
	var status_bar := PanelContainer.new()
	_status = Label.new()
	_status.text = ""
	status_bar.add_child(_margin(_status, 4))
	root.add_child(status_bar)
	add_child(_guide.marker)
	# In the host the document buttons sit above the editor.
	item_rect_changed.connect(func():
		_guide.marker.offset_top = minf(0, document_bar.global_position.y - global_position.y))
	_build_dialogs()


func _build_top_bar() -> Control:
	var row := document_bar.actions
	_title_label = document_bar.title
	row.add_child(_button("New", func(): _ask_discard(_show_new_dialog), "Start a new design: a scrolling shooter, Wave Survival or a beat 'em up"))
	row.add_child(_button("Open…", _show_open_dialog, "Open a saved design"))
	_save_button = _button("Save", _save, "Save this design (Ctrl+S)")
	row.add_child(_save_button)
	row.add_child(VSeparator.new())
	row.add_child(_button("Export file", _export, "Download this design as a .gwgame file to share"))
	row.add_child(_button("Import file", _import, "Open a .gwgame file someone shared"))
	row.add_child(VSeparator.new())
	_playtest_button = _button("Playtest (F5)", _toggle_playtest, "Play the game right here (F5)")
	_playtest_button.theme_type_variation = "StudioPlay"
	_playtest_button.custom_minimum_size.x = 140
	row.add_child(_playtest_button)
	row.add_child(VSeparator.new())
	row.add_child(_button("Help", func(): _welcome.popup_centered(), "Guided start and example games"))
	return document_bar.finish()


func _build_left_panel() -> Control:
	var panel := VBoxContainer.new()
	panel.custom_minimum_size.x = 210
	var top := HBoxContainer.new()
	top.add_child(_heading("Tools"))
	top.get_child(0).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_first_add = _button("+ Level", _add_level, "Give the game a second level. A map then shows the way from one to the next.")
	top.add_child(_first_add)
	panel.add_child(top)
	var group := ButtonGroup.new()
	for t in TOOLS:
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = group
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text = TOOL_LABELS.get(t, ShooterBlocks.ENEMY_TYPES.get(t, {}).get("label", t))
		if PixelSprites.SPRITES.has(t):
			b.icon = PixelSprites.make_texture(t, 3)
		elif ShooterBlocks.BLOCK_TYPES.has(t):
			b.text = ShooterBlocks.BLOCK_TYPES[t]["label"]
			var icon := BlockTiles.image(t)
			icon.resize(24, 24, Image.INTERPOLATE_NEAREST)
			b.icon = ImageTexture.create_from_image(icon)
			_fly_only.append(b)
		elif BrawlerBlocks.PROPS.has(t):
			b.text = BrawlerBlocks.PROPS[t]["label"]
			b.icon = SpriteSet.icon(ItemArt.make_image(t))
			_walk_only.append(b)
		elif t == "exit":
			b.icon = ExitArt.icon()
		b.tooltip_text = TOOL_TIPS.get(t, "")
		b.button_pressed = t == "select"
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func():
			_canvas.tool = t
			_sprite_panel.clear_tool())
		_tool_buttons[t] = b
		if t == "select":
			_select_button = b
		if ShooterBlocks.ENEMY_TYPES.has(t):
			_scroll_only.append(b)
		panel.add_child(b)
	_exits = ExitPanel.new()
	_exits.changed.connect(_on_changed)
	_exits.name_changed.connect(func():
		_rebuild_rules()
		_on_changed())
	_exits.picked.connect(func(i): _canvas.select_exit(i, true))
	_exits.remove_requested.connect(func(i): _canvas.remove_exit(i))
	panel.add_child(_exits)
	_items = ItemPanel.new()
	_items.tool_group = group
	_items.changed.connect(_on_changed)
	_items.items_changed.connect(func():
		_sprite_panel.drop_unused()
		_on_types_changed())
	_items.picked.connect(func(id):
		_canvas.tool = "item"
		_canvas.item = id
		_sprite_panel.clear_tool()
		_set_status("Click on the map to place it, and drag to move it. Delete or right click takes it away."))
	_items.removed.connect(func(id):
		_canvas.select_placed(-1)
		if _canvas.tool == "item" and _canvas.item == id:
			_use_select_tool())
	panel.add_child(_items)
	_story = StoryPanel.new()
	_story.tool_group = group
	_story.changed.connect(_on_changed)
	_story.texts_changed.connect(_on_story_changed)
	_story.edit_requested.connect(func(id): _story_dialog.open(document, id))
	_story.picked.connect(func(id):
		_canvas.tool = "story"
		_canvas.story = id
		_sprite_panel.clear_tool()
		_set_status("Click on the map: the text starts when the player %s. Drag it to move it, right click takes it away." % ("comes close to that point" if _still() else "gets that far")))
	_story.removed.connect(func(id):
		_canvas.select_spot(-1)
		if _canvas.tool == "story" and _canvas.story == id:
			_use_select_tool())
	panel.add_child(_story)
	_cutscenes = CutscenePanel.new()
	_cutscenes.scenes_changed.connect(_on_story_changed)
	_cutscenes.edit_requested.connect(_open_cutscene)
	_walk_only.append(_cutscenes)
	panel.add_child(_cutscenes)
	_npcs = NpcPanel.new()
	_npcs.tool_group = group
	_npcs.changed.connect(_on_changed)
	_npcs.npcs_changed.connect(func():
		_sprite_panel.drop_unused()
		_on_types_changed())
	_npcs.texts_changed.connect(_on_story_changed)
	_npcs.edit_requested.connect(func(id): _story_dialog.open(document, id))
	_npcs.rule_added.connect(func():
		_rebuild_rules()
		_on_changed()
		_set_status("Added the rule \"NPC is lost: Lose the game\"."))
	_npcs.picked.connect(func(id):
		_canvas.tool = "npc"
		_canvas.npc = id
		_sprite_panel.clear_tool()
		_set_status("Click on the map to place them, and drag to move them. Delete or right click takes them away. Under Story switches you choose when they are here."))
	_npcs.removed.connect(func(id):
		_canvas.select_npc(-1)
		if _canvas.tool == "npc" and _canvas.npc == id:
			_use_select_tool())
	panel.add_child(_npcs)
	_switches = SwitchPanel.new()
	_switches.changed.connect(_on_changed)
	_switches.switches_changed.connect(func():
		_switches.show_switches(document["definition"])
		_rebuild_rules()
		_on_changed())
	_switches.rule_added.connect(func(text): _set_status(text))
	_switches.texts_changed.connect(_on_story_changed)
	_switches.edit_requested.connect(func(id): _story_dialog.open(document, id))
	panel.add_child(_switches)
	_sprite_panel = SpritePanel.new()
	_npcs.sprites_provider = _sprite_panel.small_sprites
	_npcs.store_sprite = _sprite_panel.store
	_items.sprites_provider = _sprite_panel.small_sprites
	_items.store_sprite = _sprite_panel.store
	_cutscene_studio.sprites_provider = _sprite_panel.small_sprites
	_cutscene_studio.stages_provider = _sprite_panel.stages
	_cutscene_studio.store_sprite = _sprite_panel.store
	_cutscene_studio.switches_provider = func(): return _switches.test_on
	_cutscene_studio.play_at_start = _play_cutscene_at_start
	_cutscene_studio.changed.connect(_on_changed)
	_cutscene_studio.parts_changed.connect(_on_story_changed)
	_cutscene_studio.close_requested.connect(_close_cutscene)
	_cutscene_studio.status.connect(_set_status)
	_sprite_panel.tool_group = group
	_sprite_panel.changed.connect(_on_types_changed)
	_sprite_panel.tool_picked.connect(_on_own_tool)
	_sprite_panel.tool_removed.connect(func(id):
		_stage_canvas.select_decor(-1)
		if _canvas.tool == id:
			_use_select_tool())
	panel.add_child(_sprite_panel)
	panel.add_child(_heading("Enemy hitpoints"))
	_hitpoints_grid = GridContainer.new()
	_hitpoints_grid.columns = 2
	panel.add_child(_hitpoints_grid)
	_enemy_count = Label.new()
	_enemy_count.add_theme_color_override("font_color", StudioTheme.MUTED)
	panel.add_child(_enemy_count)
	panel.add_child(HSeparator.new())
	_waves_title = _heading("Waves")
	panel.add_child(_waves_title)
	_stage = StagePanel.new()
	_stage.changed.connect(_on_changed)
	_stage.waves_changed.connect(_on_stage_changed)
	_stage.segments_changed.connect(_on_stage_changed)
	_stage.stage_picked.connect(func(segment, stage): _sprite_panel.use_stage(segment, stage))
	_stage.wave_renamed.connect(_rebuild_rules)
	_stage.segment_opened.connect(func(i): _stage_canvas.show_segment(i))
	panel.add_child(_stage)
	_walk_only.append(_stage)
	_arena_waves = ArenaWavesPanel.new()
	_arena_waves.changed.connect(_on_changed)
	_arena_waves.waves_changed.connect(func():
		_rebuild_rules()
		_on_changed())
	_arena_waves.wave_renamed.connect(_rebuild_rules)
	panel.add_child(_arena_waves)
	_arena_only.append(_arena_waves)
	var placed_from := panel.get_child_count()
	_selection_label = Label.new()
	_selection_label.add_theme_color_override("font_color", StudioTheme.MUTED)
	_selection_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	panel.add_child(_selection_label)
	_make_wave_button = _button("Make wave from selection", _make_wave, "Group the selected enemies into a new wave")
	panel.add_child(_make_wave_button)
	_unwave_button = _button("Take out of wave", _remove_from_wave, "The selected enemies no longer belong to a wave")
	panel.add_child(_unwave_button)
	_waves_box = VBoxContainer.new()
	panel.add_child(_waves_box)
	panel.add_child(HSeparator.new())
	panel.add_child(_heading("Sections"))
	_make_section_button = _button("Make section from selection", _make_section, "Group the selected blocks into a named section for rules")
	panel.add_child(_make_section_button)
	_unsection_button = _button("Take out of section", _remove_from_section, "The selected blocks no longer belong to a section")
	panel.add_child(_unsection_button)
	_sections_box = VBoxContainer.new()
	panel.add_child(_sections_box)
	for i in range(placed_from, panel.get_child_count()):
		_scroll_only.append(panel.get_child(i))
	panel.add_child(HSeparator.new())
	panel.add_child(_heading("Game"))
	_title_edit = LineEdit.new()
	_title_edit.placeholder_text = "Title"
	_title_edit.max_length = 40
	_title_edit.text_changed.connect(func(t):
		document["manifest"]["title"] = t if not t.strip_edges().is_empty() else "Untitled"
		_on_changed())
	panel.add_child(_title_edit)
	_settings["lives"] = _spin_setting(panel, "Lives", 1, 9, 1, func(v): document["definition"]["player"]["lives"] = int(v))
	_settings["speed"] = _spin_setting(panel, "Ship speed", 40, 220, 5, func(v): document["definition"]["player"]["speed"] = int(v))
	_speed_label = _settings["speed"].get_parent().get_child(0)
	_fighter = FighterPanel.new()
	_fighter.changed.connect(_on_changed)
	panel.add_child(_fighter)
	_walk_only.append(_fighter)
	_settings["fire_cooldown"] = _spin_setting(panel, "Fire delay (ticks)", 2, 30, 1, func(v): document["definition"]["player"]["fire_cooldown"] = int(v))
	_settings["level_length"] = _spin_setting(panel, "Level length", 320, 20000, 80, func(v): document["definition"]["field"]["level_length"] = int(v))
	_settings["scroll_speed"] = _spin_setting(panel, "Scroll speed", 5, 200, 5, func(v): document["definition"]["field"]["scroll_speed"] = int(v))
	_fly_only.append(_settings["fire_cooldown"].get_parent())
	_scroll_only.append(_settings["level_length"].get_parent())
	_scroll_only.append(_settings["scroll_speed"].get_parent())
	_build_arena_settings(panel)
	var scroll_row := HBoxContainer.new()
	_scroll_only.append(scroll_row)
	scroll_row.tooltip_text = "Which way the game flies. You pick it when you start a new design."
	var scroll_name := Label.new()
	scroll_name.text = "Scrolls"
	scroll_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll_row.add_child(scroll_name)
	_scroll_label = Label.new()
	scroll_row.add_child(_scroll_label)
	panel.add_child(scroll_row)
	var weapon_row := HBoxContainer.new()
	var weapon_label := Label.new()
	weapon_label.text = "Start weapon"
	weapon_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	weapon_row.add_child(weapon_label)
	_weapon_pick = OptionButton.new()
	_weapon_pick.tooltip_text = "The ship's gun at the start. Getting hit returns to it."
	for w in ShooterBlocks.WEAPONS:
		_weapon_pick.add_item(ShooterBlocks.value_label(w))
	_weapon_pick.item_selected.connect(func(i):
		document["definition"]["player"]["weapon"] = ShooterBlocks.WEAPONS[i]
		_on_changed())
	weapon_row.add_child(_weapon_pick)
	panel.add_child(weapon_row)
	_inertia_pick = _pick_setting(panel, "Inertia", ShooterBlocks.INERTIA_LABELS.values(),
		"How long the ship keeps drifting when the player lets go. Off: it stops at once.", func(i):
			document["definition"]["player"]["inertia"] = ShooterBlocks.INERTIA.keys()[i]
			_on_changed())
	_background_pick = _pick_setting(panel, "Background", GameBackground.STYLES.values(),
		"Only a picture: it does not change how the game plays.\nParallax: layers move at different speeds.\nFor a tile of your own, use a sprite as \"Background tile\" under My sprites.", _pick_background)
	_settings["brightness"] = _spin_setting(panel, "Brightness (%)", GameBackground.MIN_BRIGHTNESS, GameBackground.MAX_BRIGHTNESS, 5, func(v):
		document["definition"].get_or_add("background", GameBackground.default_settings())["brightness"] = int(v)
		_canvas.art = GameArt.new(document["definition"], document.get("assets", {})))
	_fly_only.append_array([weapon_row, _inertia_pick.get_parent(), _background_pick.get_parent(), _settings["brightness"].get_parent()])
	panel.add_child(HSeparator.new())
	_music_panel = MusicPanel.new()
	_music_panel.changed.connect(func():
		_rebuild_rules()
		_on_changed())
	panel.add_child(_music_panel)
	panel.add_child(HSeparator.new())
	_sound_panel = SoundPanel.new()
	_sound_panel.changed.connect(_on_changed)
	panel.add_child(_sound_panel)
	var hint := Label.new()
	_controls_hint = hint
	hint.add_theme_color_override("font_color", StudioTheme.MUTED)
	hint.add_theme_font_size_override("font_size", 12)
	panel.add_child(hint)
	return panel


func _pick_setting(panel: Control, text: String, choices: Array, tip: String, apply: Callable) -> OptionButton:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var pick := OptionButton.new()
	pick.tooltip_text = tip
	for c in choices:
		pick.add_item(c)
	pick.item_selected.connect(apply)
	row.add_child(pick)
	panel.add_child(row)
	return pick


## How the ship aims, and whether the waves repeat.
func _build_arena_settings(panel: Control) -> void:
	var aim_row := HBoxContainer.new()
	var aim_label := Label.new()
	aim_label.text = "Aim"
	aim_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	aim_row.add_child(aim_label)
	_aim_pick = OptionButton.new()
	_aim_pick.tooltip_text = "Mouse, right stick: aim apart from flying.\nWhere it flies: the ship shoots the way it moves.\nBy itself: it aims and fires at the nearest enemy."
	for mode in ShooterBlocks.AIM_MODES:
		_aim_pick.add_item(ShooterBlocks.value_label(mode))
	_aim_pick.item_selected.connect(func(i):
		document["definition"]["player"]["aim"] = ShooterBlocks.AIM_MODES[i]
		_on_changed())
	aim_row.add_child(_aim_pick)
	panel.add_child(aim_row)
	_endless_check = CheckBox.new()
	_endless_check.text = "Endless: waves repeat"
	_endless_check.tooltip_text = "After the last wave the first one comes again, with more enemies. Play for the highest score."
	_endless_check.toggled.connect(func(on):
		document["definition"]["arena"]["endless"] = on
		_on_changed())
	panel.add_child(_endless_check)
	_settings["growth"] = _spin_setting(panel, "More each time (%)", 0, 200, 5, func(v): document["definition"]["arena"]["growth"] = int(v))
	_arena_only.append_array([aim_row, _endless_check, _settings["growth"].get_parent()])


## The player picked one of the game's own types.
func _on_own_tool(id: String) -> void:
	if (_still() or _walking()) and _canvas.art.enemy_types.has(id):
		_use_select_tool()
		_set_status("\"%s\" is in the game. Add it to a wave under %s." % [_canvas.art.enemy_types[id]["label"], _waves_title.text])
		return
	_canvas.tool = id
	if id.begins_with(StageCanvas.DECOR):
		_set_status("Click on the stage to place it, and drag to move it. Delete or right click takes it away.")


func _build_right_panel() -> Control:
	var panel := VBoxContainer.new()
	panel.custom_minimum_size.x = 380
	panel.add_child(_heading("Rules"))
	var hint := Label.new()
	hint.text = "Rules with the same \"When\" run from top to bottom. Otherwise the order changes nothing."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_color_override("font_color", StudioTheme.MUTED)
	panel.add_child(hint)
	var scroll := ScrollContainer.new()
	_rules_scroll = scroll
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_rules_box = VBoxContainer.new()
	_rules_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_rules_box)
	panel.add_child(scroll)
	var add_row := HBoxContainer.new()
	for b: Button in [_button("+ Add rule", _add_rule, "Add a new rule"),
			_button("+ Healing rule", _add_healing_rule, "Add a rule that heals enemies on a cooldown, ready to change")]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_color_override("font_color", StudioTheme.CYAN)
		add_row.add_child(b)
	panel.add_child(add_row)
	panel.add_child(HSeparator.new())
	panel.add_child(_heading("Problems"))
	_problems = Label.new()
	_problems.autowrap_mode = TextServer.AUTOWRAP_WORD
	_problems.custom_minimum_size.y = 60
	panel.add_child(_problems)
	return panel


## Frame the actual image, including letterboxing and integer arena scaling.
func _draw_playtest_frame() -> void:
	if not _playtest_screen.texture:
		return
	var room := _playtest_screen.size
	var pixels := _playtest_screen.texture.get_size()
	if pixels.x <= 0 or pixels.y <= 0:
		return
	var fit := (pixels * minf(room.x / pixels.x, room.y / pixels.y)).round()
	var origin := ((room - fit) * 0.5).floor()
	_playtest_screen.draw_rect(Rect2(origin, fit).grow(0.5), Color("5c8cb8"), false, 1)


func _build_playtest_area() -> Control:
	_playtest_area = BoxContainer.new()
	_playtest_area.visible = false
	var space := Control.new()
	space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	space.resized.connect(_fit_playtest_screen)
	_playtest_area.add_child(space)
	_playtest_screen = TextureRect.new()
	_playtest_screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_playtest_screen.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_playtest_screen.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	space.add_child(_playtest_screen)
	_playtest_screen.draw.connect(_draw_playtest_frame)
	_playtest_side = BoxContainer.new()
	_playtest_side.vertical = true
	_playtest_area.add_child(_playtest_side)
	var side := VBoxContainer.new()
	side.custom_minimum_size.x = 230
	_playtest_side.add_child(side)
	side.add_child(_heading("Playtest"))
	_playtest_info = Label.new()
	side.add_child(_playtest_info)
	var restart := _button("Restart with latest edits", _restart_playtest, "Reload the design and play again (R)")
	restart.focus_mode = Control.FOCUS_NONE
	side.add_child(restart)
	var log_box := VBoxContainer.new()
	log_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	log_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_playtest_side.add_child(log_box)
	log_box.add_child(_heading("Events and rules"))
	_playtest_log = ItemList.new()
	_playtest_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_playtest_log.focus_mode = Control.FOCUS_NONE
	_playtest_log.add_theme_font_size_override("font_size", 12)
	log_box.add_child(_playtest_log)
	return _playtest_area


## Shows the game as big as there is room. A Wave Survival screen grows in
## whole steps, so its small text and sprites stay sharp.
func _fit_playtest_screen() -> void:
	var room: Vector2 = _playtest_screen.get_parent().size
	var fit := room
	if _runtime and _still():
		var screen := _runtime.frame.screen_size()
		var steps := floorf(minf(room.x / screen.x, room.y / screen.y))
		if steps >= 1.0:
			fit = screen * steps
	_playtest_screen.position = ((room - fit) / 2.0).floor()
	_playtest_screen.size = fit


## Asks for the kind of game, then starts the new design.
func _show_new_dialog() -> void:
	_new_dialog.popup_centered()


func _build_new_dialog() -> void:
	_new_dialog = AcceptDialog.new()
	_new_dialog.title = "New design"
	_new_dialog.ok_button_text = "Cancel"
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	_new_dialog.add_child(box)
	var ask := Label.new()
	ask.text = "What kind of game do you want to make?"
	ask.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(ask)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	for choice in [[ScrollFrame.UP, "Scrolls up", "The ship flies up the screen, and enemies come from the top."],
			[ScrollFrame.RIGHT, "Scrolls sideways", "The ship flies to the right, and enemies come from the right."],
			[ScrollFrame.NONE, "Wave Survival", "One square map. Waves of enemies come from all around the ship."],
			[ScrollFrame.WALK, "Beat 'em up", "Walk along a stage and fight your way through with punches, kicks and combos."]]:
		var b := _button(choice[1], func():
			_new_dialog.hide()
			_new_document(choice[0]), choice[2])
		b.icon = _direction_picture(choice[0])
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.custom_minimum_size = Vector2(200, 210)
		row.add_child(b)
	add_child(_new_dialog)


## A tiny picture of a game screen: the player at its start and some enemies ahead.
static func _direction_picture(scroll: String) -> ImageTexture:
	const SCALE := 2
	if scroll == ScrollFrame.WALK:
		return _stage_picture()
	var frame := ScrollFrame.new({"field": {"scroll": scroll}})
	var img := Image.create(160, 160, false, Image.FORMAT_RGBA8)
	var size := Vector2i(frame.screen_size() / 2)
	var corner := (img.get_size() - size) / 2
	img.fill_rect(Rect2i(corner, size), Color("0b0d1f"))
	var items := [["player", Vector2(120, 270)], ["grunt", Vector2(50, 90)], ["zigzag", Vector2(120, 50)], ["grunt", Vector2(190, 90)]]
	if frame.still:
		items = [["player", Vector2(144, 152)], ["grunt", Vector2(50, 60)], ["zigzag", Vector2(238, 80)], ["diver", Vector2(40, 210)], ["grunt", Vector2(150, 258)], ["zigzag", Vector2(246, 220)]]
	for item in items:
		var sprite := PixelSprites.make_image(item[0], SCALE, frame.sideways)
		img.blit_rect(sprite, Rect2i(Vector2i.ZERO, sprite.get_size()), corner + Vector2i(frame.to_screen(item[1]) / 2) - sprite.get_size() / 2)
	return ImageTexture.create_from_image(img)


static func _stage_picture() -> ImageTexture:
	var img := Image.create(160, 160, false, Image.FORMAT_RGBA8)
	var wall := StageArt.make_image("street", "near", 0)
	img.blit_rect(wall, Rect2i(80, 66, 160, 120), Vector2i(0, 20))
	for f in [["player", "uppercut", 1, 58, false], ["thug", "hurt", 1, 92, true], ["slasher", "idle", 0, 136, true]]:
		var figure := FighterArt.make_image(f[0], f[1], f[2])
		if f[4]:
			figure.flip_x()
		img.blend_rect(figure, Rect2i(Vector2i.ZERO, figure.get_size()), Vector2i(f[3], 130) - Vector2i(FighterArt.FEET))
	return ImageTexture.create_from_image(img)


## The guided start works on the starter level: play it, add an enemy, change a
## rule, play again, save.
func start_guide() -> void:
	_new_document()
	var def: Dictionary = document["definition"]
	var before := {}
	_guide.start([
		{"text": "This is a small finished level. Press \"Playtest\" to play it.",
			"target": func(): return _playtest_button,
			"done": func(): return _runtime != null},
		{"text": "Fly with the arrow keys or WASD and hold Space to fire. Seen enough? Press \"Stop playtest\".",
			"target": func(): return _playtest_button,
			"done": func(): return _runtime == null},
		{"text": "Now make it yours. Pick an enemy on the left, for example the Diver.",
			"target": func(): return _tool_buttons["diver"],
			"done": func(): return _canvas.art.enemy_types.has(_canvas.tool)},
		{"text": "Click on the map, above the blue line, to place it. Enemies higher up arrive later. Place a few!",
			"enter": func():
				before["enemies"] = def["enemies"].size()
				_canvas.view_bottom = minf(160.0, _canvas.max_view_bottom())
				_canvas.queue_redraw()
				_sync_scroll(),
			"target": func(): return _canvas,
			"done": func(): return def["enemies"].size() >= before["enemies"] + 3},
		{"text": "Rules make your game work. Rule 1 gives points for a Grunt. Change how many!",
			"enter": func():
				_use_select_tool()
				before["rules"] = def["rules"].size()
				before["row"] = _first_rule_row().rule
				before["rule"] = JSON.stringify(before["row"]),
			"target": func(): return _rule_row_of(before["row"]),
			# Moving the rule is not enough, removing it is.
			"done": func(): return JSON.stringify(before["row"]) != before["rule"] or def["rules"].size() < before["rules"]},
		{"text": "Playtest again to meet your enemies and see the new score. Press \"Stop playtest\" when you're done.",
			"enter": func(): before["played"] = false,
			"target": func(): return _playtest_button,
			"done": func():
				before["played"] = before["played"] or _runtime != null
				return before["played"] and _runtime == null},
		{"text": "Name your game under \"Game\" on the left if you like, then press \"Save\" to keep it.",
			"target": func(): return _save_button,
			"done": func(): return not dirty},
	])


func _first_rule_row() -> Control:
	for row in _rules_box.get_children():
		if not row.is_queued_for_deletion():
			return row
	return null


## The row showing exactly this rule, wherever it was moved to.
func _rule_row_of(rule: Dictionary) -> Control:
	for row in _rules_box.get_children():
		if not row.is_queued_for_deletion() and is_same(row.rule, rule):
			return row
	return null


func _build_dialogs() -> void:
	_build_new_dialog()
	_welcome = WelcomeDialog.new()
	_welcome.guide_picked.connect(func(): _ask_discard(start_guide))
	_welcome.example_picked.connect(func(example): _ask_discard(_open_example.bind(example)))
	_welcome.new_picked.connect(func(): _ask_discard(_show_new_dialog))
	add_child(_welcome)
	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color("03071c99")
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item_rect_changed.connect(func(): shade.offset_top = _guide.marker.offset_top)
	shade.hide()
	add_child(shade)
	_welcome.visibility_changed.connect(func(): shade.visible = _welcome.visible)
	_open_dialog = AcceptDialog.new()
	_open_dialog.title = "Open design"
	_open_dialog.ok_button_text = "Open"
	_open_list = ItemList.new()
	_open_list.item_activated.connect(func(_i): _open_selected())
	_open_dialog.add_child(_open_list)
	_open_dialog.confirmed.connect(_open_selected)
	add_child(_open_dialog)
	_confirm = ConfirmationDialog.new()
	_confirm.title = "Unsaved changes"
	_confirm.dialog_text = "This design has unsaved changes. Discard them?"
	_confirm.ok_button_text = "Discard"
	add_child(_confirm)
	_story_dialog = StoryDialog.new()
	_story_dialog.sprites_provider = _sprite_panel.small_sprites
	_story_dialog.store_sprite = _sprite_panel.store
	_story_dialog.changed.connect(_on_changed)
	_story_dialog.parts_changed.connect(_on_story_changed)
	add_child(_story_dialog)
	_level_map = LevelMapDialog.new()
	_level_map.changed.connect(func():
		_show_levels()
		_rebuild_rules()
		_on_changed())
	_level_map.level_opened.connect(_open_level)
	_level_map.copy_requested.connect(_copy_level)
	_level_map.remove_requested.connect(_ask_remove_level)
	add_child(_level_map)
	_delete_confirm = ConfirmationDialog.new()
	_delete_confirm.title = "Delete level"
	_delete_confirm.ok_button_text = "Delete"
	_level_map.add_child(_delete_confirm)
	_file_dialog = FileDialog.new()
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.filters = PackedStringArray(["*.gwgame ; GameCrafters design"])
	_file_dialog.file_selected.connect(_on_file_dialog_file)
	add_child(_file_dialog)


## The app calls these when it switches between studios.
func studio_shown() -> void:
	_music_panel.refresh()  # songs saved in TrackerStudio show up at once
	_sprite_panel.refresh()  # and so do sprites saved in PixelStudio
	var updated := _sprite_panel.update_from_library()
	updated.append_array(_sound_panel.update_from_library())
	_sound_panel.refresh()
	_rebuild_rules()  # sound blocks list the saved sounds
	if _cutscene_studio.visible:
		_cutscene_studio.refresh()
	if not updated.is_empty():
		_set_status("Updated to your latest version: %s." % ", ".join(updated))


func studio_hidden() -> void:
	_stop_playtest()
	_music_panel.stop_preview()
	_sound_panel.stop_preview()
	if _draft_due > 0:  # a hidden studio does not process
		_write_draft()


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.keycode == KEY_F5:
		_toggle_playtest()
	elif event.keycode == KEY_S and event.ctrl_pressed:
		_save()
	elif event.keycode == KEY_R and _runtime:
		_restart_playtest()
	else:
		return
	get_viewport().set_input_as_handled()


# --- Small helpers --------------------------------------------------------------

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


func _spin_setting(panel: Control, label: String, lo: float, hi: float, step: float, apply: Callable) -> SpinBox:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var spin := SpinBox.new()
	spin.min_value = lo
	spin.max_value = hi
	spin.step = step
	spin.custom_minimum_size.x = 90
	spin.value_changed.connect(func(v):
		apply.call(v)
		_on_changed())
	row.add_child(spin)
	panel.add_child(row)
	return spin
