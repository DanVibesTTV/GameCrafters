class_name ExportDialog
extends ConfirmationDialog
## "Export game": asks for what a game of its own shows around the table (who made
## it and how to play), then builds the zip and downloads it. Both texts are kept
## in the design's manifest, so they are there for the next export.

const WIDTH := 440
const MAX_AUTHOR := 30
const MAX_GUIDE := 400
const ABOUT := "Makes a zip with your table as a game of its own, with a title screen, best score and touch controls."
const UPLOAD := "On itch.io: create a project of the kind HTML, upload the zip and tick \"This file will be played in the browser\". 960 × 720 with the fullscreen button is a good size."
const UNAVAILABLE := "This only works in the browser version of GameCrafters: Pinball."

var _store: DesignStore
var _author := LineEdit.new()
var _guide := TextEdit.new()
var _look := OptionButton.new()
var _busy := false


func _init(store: DesignStore) -> void:
	_store = store
	title = "Export game"
	ok_button_text = "Export"
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = WIDTH
	box.add_child(_text(ABOUT))
	box.add_child(_text("Made by"))
	_author.placeholder_text = "Your name, shown under the title"
	_author.max_length = MAX_AUTHOR
	box.add_child(_author)
	box.add_child(_text("How the table looks"))
	_look.add_item("Tilted, in 3D")
	_look.add_item("Flat, like in the editor")
	_look.tooltip_text = "Press \"Final (F6)\" in the editor to see it"
	box.add_child(_look)
	box.add_child(_text("Guide beside the table (up to %d characters)" % MAX_GUIDE))
	_guide.placeholder_text = "What to aim for, and how to score big"
	_guide.custom_minimum_size.y = 130
	_guide.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	box.add_child(_guide)
	box.add_child(_text(UPLOAD if GameExport.available() else UNAVAILABLE))
	add_child(box)
	get_ok_button().disabled = not GameExport.available()
	confirmed.connect(_export)


func ask() -> void:
	if _busy:
		return
	var manifest: Dictionary = _store.document["manifest"]
	_author.text = str(manifest.get("author", ""))
	_guide.text = str(manifest.get("guide", ""))
	_look.select(0 if GamePackage.is_tilted(manifest) else 1)
	popup_centered()


## Keeps the two texts and the look in the design.
func apply() -> void:
	var manifest: Dictionary = _store.document["manifest"]
	var texts := {"author": _author.text.strip_edges(), "guide": _guide.text.strip_edges().left(MAX_GUIDE)}
	if (_look.selected == 0) != GamePackage.is_tilted(manifest):
		texts["view"] = "flat" if _look.selected == 1 else "tilted"
	for key in texts:
		if texts[key] == str(manifest.get(key, "")):
			continue
		manifest[key] = texts[key]
		_store.dirty = true


func _export() -> void:
	apply()
	_busy = true
	_store.status.emit("Putting your game together…")
	# The table as it is now, whatever happens in the editor meanwhile.
	var document := _store.document.duplicate(true)
	GameExport.load_build(func(error: String, config: Dictionary, build: Dictionary):
		if error == "":
			# One frame to show the status: packing keeps the browser busy for a moment.
			await get_tree().process_frame
			await get_tree().process_frame
			var bytes := GameExport.to_zip(document, config, build)
			if bytes.is_empty():
				error = "the zip could not be written"
			else:
				var file_name := "%s-web.zip" % DesignStore.file_name(document["manifest"]["title"])
				JavaScriptBridge.download_buffer(bytes, file_name, "application/zip")
				_store.status.emit("Exported %s to your downloads. Upload it to itch.io as an HTML game." % file_name)
		if error != "":
			_store.status.emit("Could not export the game: %s." % error)
		_busy = false)


static func _text(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.custom_minimum_size.x = WIDTH  # or the dialog gets too tall for its wrapped lines
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label
