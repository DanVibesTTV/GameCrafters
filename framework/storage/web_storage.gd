class_name WebStorage
extends RefCounted
## What the browser build has to know about saving. Outside the browser,
## saving always works and nothing here does anything.
##
## The "Web" export preset's head include is the other half. It gives the editor
## its own IndexedDB database, because every Godot game on itch.io shares one
## origin and the default database, and each game deletes the files it does not
## know when it saves. It also lets only one tab save, for the same reason, and
## asks before the page closes while [method set_unsaved] is on or a saved file
## is still on its way into the database.

static var _unsaved := false


## Why nothing can be kept in this browser, in a sentence for the player, or "".
static func problem() -> String:
	if not OS.has_feature("web") or OS.is_userfs_persistent():
		return ""
	if JavaScriptBridge.eval("Boolean(window.gcOtherTab)", true):
		return "GameCrafters is already open in another tab, so this tab can't save. Close the other tab, then reload this page."
	return "This browser doesn't let the page save anything. Use \"Export file\" to keep your work, or allow site data for itch.io and reload."


## Call when saving a file. The browser stores it a moment later, and until then
## it asks before the page closes.
static func storing() -> void:
	if OS.has_feature("web") and OS.is_userfs_persistent():
		JavaScriptBridge.eval("window.gcStoring = Date.now()", true)


## Turns the browser's "Leave site?" question on or off.
static func set_unsaved(on: bool) -> void:
	if on == _unsaved or not OS.has_feature("web"):
		return
	_unsaved = on
	JavaScriptBridge.eval("window.gcUnsaved = %s" % ("true" if on else "false"), true)
