class_name DesignStore
extends Node
## Keeps one studio's designs: save and open, drafts of unsaved changes, and
## files to share (export and import), with the dialogs they need. The editor
## shows [member document] and edits it in place.
##
## Used by the pinball studio. The arcade editor still has its own copy of this.

## A design was opened, imported or brought back. The editor shows it now.
signal opened
## Something the player should read.
signal status(text: String)
## The title or the unsaved mark may have changed.
signal title_changed

const DRAFT_DELAY_MS := 1500

var document: Dictionary
## Finished designs that come with the studio: [{"title", "path"}]. "Open" lists
## them after the saved ones.
var examples: Array = []
var dirty := false: set = _set_dirty

var _dir: String
var _draft: String
## Upgrades and validates a document: FormatMigrator.Result.
var _prepare: Callable
## (document) -> bool: the editor can show it, even with problems left to fix.
var _can_edit: Callable
## Only a problem while it is due: when to write the draft, in ticks (0 = not).
var _draft_due := 0
var _open_dialog: AcceptDialog
var _open_list: ItemList
var _confirm: ConfirmationDialog
var _files: FileDialog
var _js_import  # JavaScriptObject, kept while the browser's file picker is open


## [param studio] names the folder and the draft of this studio.
func _init(studio: String, prepare: Callable, can_edit: Callable) -> void:
	_dir = "user://designs_%s" % studio
	_draft = "user://drafts/%s.%s" % [studio, GamePackage.EXTENSION]
	_prepare = prepare
	_can_edit = can_edit


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(_dir)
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
	_files = FileDialog.new()
	_files.access = FileDialog.ACCESS_FILESYSTEM
	_files.filters = PackedStringArray(["*.%s ; GameCrafters design" % GamePackage.EXTENSION])
	_files.file_selected.connect(_on_file)
	add_child(_files)


func _process(_delta: float) -> void:
	if _draft_due > 0 and Time.get_ticks_msec() >= _draft_due:
		write_draft()


## Shows a new design. It counts as saved until the player changes it.
func start_new(doc: Dictionary) -> void:
	document = doc
	opened.emit()
	dirty = false


func title() -> String:
	return document["manifest"]["title"]


# --- Save and drafts ---------------------------------------------------------------

func save() -> void:
	WebStorage.storing()
	var err := GamePackage.write_file(_path(document["manifest"]["game_id"]), document)
	if err != OK:
		status.emit("Could not save (error %d)." % err)
		return
	dirty = false
	var problem := WebStorage.problem()
	status.emit(problem if problem != "" else "Saved \"%s\"%s." % [title(), " in this browser" if OS.has_feature("web") else ""])


func _set_dirty(value: bool) -> void:
	dirty = value
	if value:
		_draft_due = Time.get_ticks_msec() + DRAFT_DELAY_MS
	else:
		_draft_due = 0
		if has_draft():
			# Emptied, not removed: a browser stores the folder in the background and
			# fails when a file vanishes meanwhile.
			FileAccess.open(_draft, FileAccess.WRITE)
	title_changed.emit()


func has_draft() -> bool:
	return FileAccess.file_exists(_draft) and FileAccess.get_size(_draft) > 0


func write_draft() -> void:
	_draft_due = 0
	WebStorage.storing()
	DirAccess.make_dir_recursive_absolute(_draft.get_base_dir())
	if GamePackage.write_file(_draft, document) != OK:
		status.emit("Could not keep a draft of your changes. Use Save or Export file.")


## Writes a draft that is still waiting. For a studio that is about to be hidden.
func flush() -> void:
	if _draft_due > 0:
		write_draft()


## True while closing the page would lose changes.
func has_unsaved() -> bool:
	return dirty and (_draft_due > 0 or WebStorage.problem() != "")


## Back to unsaved changes, or else to the design saved last. False if there is neither.
func restore() -> bool:
	var errors := PackedStringArray()
	if has_draft():
		var doc := GamePackage.read_file(_draft, errors)
		if open(doc, errors, "your unsaved changes"):
			dirty = true
			write_draft()
			status.emit("Brought back your unsaved changes to \"%s\"." % title())
			return true
	var latest := ""
	for path in _saved():
		if latest == "" or FileAccess.get_modified_time(path) > FileAccess.get_modified_time(latest):
			latest = path
	errors = PackedStringArray()
	return latest != "" and open(GamePackage.read_file(latest, errors), errors)


func _path(game_id: String) -> String:
	return _dir.path_join("%s.%s" % [game_id.validate_filename(), GamePackage.EXTENSION])


func _saved() -> Array:
	return Array(DirAccess.get_files_at(_dir)).filter(func(f): return f.get_extension() == GamePackage.EXTENSION).map(func(f): return _dir.path_join(f))


# --- Open --------------------------------------------------------------------------

## Shows a loaded document. Returns false, and says why, if that is not possible.
func open(doc: Dictionary, errors: PackedStringArray, name: String = "the design") -> bool:
	if not errors.is_empty():
		status.emit("Could not open %s: %s" % [name, " ".join(errors)])
		return false
	var result: FormatMigrator.Result = _prepare.call(doc)
	# A design with problems the editor can show still opens, so they can be fixed.
	if not result.ok() and not (not result.document.is_empty() and _can_edit.call(result.document)):
		status.emit("Could not open %s: %s" % [name, " ".join(result.errors)])
		return false
	document = result.document
	opened.emit()
	dirty = result.was_migrated()
	status.emit("Opened \"%s\"." % title())
	return true


func show_open_dialog() -> void:
	_open_list.clear()
	for path: String in _saved():
		var errors := PackedStringArray()
		var doc := GamePackage.read_file(path, errors)
		var name: String = doc["manifest"].get("title", "Untitled") if errors.is_empty() else "%s (unreadable)" % path.get_file()
		_open_list.add_item("%s   —   %s" % [name, Time.get_datetime_string_from_unix_time(FileAccess.get_modified_time(path), true)])
		_open_list.set_item_metadata(_open_list.item_count - 1, path)
	if _open_list.item_count == 0:
		_open_list.add_item("No saved designs yet.")
		_open_list.set_item_disabled(0, true)
	for example: Dictionary in examples:
		_open_list.add_item("%s   (example, opens a copy)" % example["title"])
		_open_list.set_item_metadata(_open_list.item_count - 1, example)
	_open_dialog.popup_centered(Vector2i(520, 360))


func _open_selected() -> void:
	var picked := _open_list.get_selected_items()
	if picked.is_empty() or _open_list.get_item_metadata(picked[0]) == null:
		return
	_open_dialog.hide()
	var what = _open_list.get_item_metadata(picked[0])
	if typeof(what) == TYPE_DICTIONARY:
		ask_discard(open_example.bind(what))
		return
	var path: String = what
	ask_discard(func():
		var errors := PackedStringArray()
		open(GamePackage.read_file(path, errors), errors))


## Examples open as the player's own copy.
func open_example(example: Dictionary) -> void:
	var errors := PackedStringArray()
	var doc := GamePackage.read_file(example["path"], errors)
	if errors.is_empty():
		doc = GamePackage.make_copy(doc, "My " + example["title"])
	if open(doc, errors, example["title"]):
		status.emit("This is your own copy of %s. Press Playtest to play it, then change anything you like." % example["title"])


## Calls [param then], after a question if there are unsaved changes.
func ask_discard(then: Callable) -> void:
	if not dirty:
		then.call()
		return
	for c in _confirm.confirmed.get_connections():
		_confirm.confirmed.disconnect(c["callable"])
	_confirm.confirmed.connect(then, CONNECT_ONE_SHOT)
	_confirm.popup_centered()


# --- Files to share -------------------------------------------------------------------

func export_file() -> void:
	var bytes := GamePackage.to_bytes(document)
	var export_name := "%s.%s" % [file_name(title()), GamePackage.EXTENSION]
	if OS.has_feature("web"):
		JavaScriptBridge.download_buffer(bytes, export_name, "application/zip")
		status.emit("Exported %s to your downloads." % export_name)
		return
	_files.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_files.current_file = export_name
	_files.set_meta("bytes", bytes)
	_files.popup_centered_ratio(0.6)


func import_file() -> void:
	if OS.has_feature("web"):
		_pick_in_browser()
		return
	_files.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_files.popup_centered_ratio(0.6)


## Opens a file from outside. If this design is saved here already, the file
## opens as a copy, so saving it never replaces the player's own version.
func open_imported(bytes: PackedByteArray, name: String) -> void:
	var errors := PackedStringArray()
	if not open(GamePackage.from_bytes(bytes, errors), errors, name):
		return
	if FileAccess.file_exists(_path(document["manifest"]["game_id"])):
		document = GamePackage.make_copy(document, title().left(29) + " (imported)")
		opened.emit()
		status.emit("You already have this design, so the file opened as a copy: \"%s\"." % title())
	dirty = true  # nothing of it is stored here yet


func _on_file(path: String) -> void:
	if _files.file_mode == FileDialog.FILE_MODE_OPEN_FILE:
		ask_discard(func(): open_imported(FileAccess.get_file_as_bytes(path), path.get_file()))
		return
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		status.emit("Could not write %s." % path)
		return
	f.store_buffer(_files.get_meta("bytes"))
	f.close()
	status.emit("Exported to %s." % path)


func _pick_in_browser() -> void:
	_js_import = JavaScriptBridge.create_callback(func(args: Array):
		var bytes := Marshalls.base64_to_raw(String(args[0]))
		ask_discard(func(): open_imported(bytes, String(args[1]))))
	JavaScriptBridge.get_interface("window").gcImportCallback = _js_import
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
					window.gcImportCallback(reader.result.split(',')[1] || '', file.name);
				};
				reader.readAsDataURL(file);
			};
			input.click();
		})();
	""", true)


static func file_name(text: String) -> String:
	var out := ""
	for ch in text.to_lower():
		out += ch if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") else "-"
	out = out.trim_prefix("-").trim_suffix("-")
	return out if out != "" else "design"
