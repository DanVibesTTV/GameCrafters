class_name GameExport
extends RefCounted
## Turns a design into a game of its own: a zip with a web page, ready for
## itch.io or any web server.
##
## A browser can't run Godot's exporter, so the game is this very build again:
## the editor's own engine and project files, the design beside them, and a page
## ([constant PAGE]) that starts the build with that design. app/start.gd then
## opens the player instead of the editor.

const PAGE := "res://framework/package/game_page.html"
const GAME_FILE := "game.gwgame"
## What the page passes to the build, followed by the path of the design.
const GAME_ARGUMENT := "--game="
## The files a build needs beside its page. "%s" is the build's name.
const ENGINE_FILES := ["%s.js", "%s.wasm", "%s.pck", "%s.audio.worklet.js", "%s.audio.position.worklet.js", "%s.icon.png"]

static var _js_done  # JavaScriptObject, kept while the browser loads the files


## Only a browser build that has the page can export games.
static func available() -> bool:
	return OS.has_feature("web") and FileAccess.file_exists(PAGE)


## The design this build was started with, or "" when it should open the editor.
static func game_path(arguments := OS.get_cmdline_user_args()) -> String:
	for argument in arguments:
		if argument.begins_with(GAME_ARGUMENT):
			return argument.trim_prefix(GAME_ARGUMENT)
	return ""


## Loads the files of the running build again, mostly from the browser's cache.
## Calls [param done] with (error, page settings, {file name: bytes}).
static func load_build(done: Callable) -> void:
	_js_done = JavaScriptBridge.create_callback(func(args: Array):
		if String(args[0]) != "":
			done.call(String(args[0]), {}, {})
			return
		var files := {}
		var names: Array = JSON.parse_string(String(args[2]))
		for i in names.size():
			files[names[i]] = JavaScriptBridge.js_buffer_to_packed_byte_array(args[3 + i])
		done.call("", JSON.parse_string(String(args[1])), files))
	JavaScriptBridge.get_interface("window").gcBuildLoaded = _js_done
	JavaScriptBridge.eval("""
		(function () {
			var names = %s.map(function (name) { return name.replace('%%s', GODOT_CONFIG.executable); });
			Promise.all(names.map(function (name) {
				return fetch(name).then(function (response) {
					if (!response.ok) { throw new Error(name + ': ' + response.status); }
					return response.arrayBuffer();
				});
			})).then(function (buffers) {
				window.gcBuildLoaded.apply(null, ['', JSON.stringify(GODOT_CONFIG), JSON.stringify(names)].concat(buffers));
			}, function (error) {
				window.gcBuildLoaded(String(error.message || error) || 'unknown error');
			});
		})();
	""" % JSON.stringify(ENGINE_FILES), true)


## The finished zip, with index.html at the top as itch.io wants it.
static func to_zip(document: Dictionary, config: Dictionary, build: Dictionary) -> PackedByteArray:
	var files := build.duplicate()
	files["index.html"] = page(document, config).to_utf8_buffer()
	files[GAME_FILE] = GamePackage.to_bytes(document)
	# Godot's license asks for its text in every copy of the engine.
	files["GODOT_LICENSE.txt"] = Engine.get_license_text().to_utf8_buffer()
	return GamePackage.zip_bytes(files)


## The web page of the game. Titles are the player's own text, so they are escaped.
static func page(document: Dictionary, config: Dictionary) -> String:
	var settings := config.duplicate()
	settings["args"] = ["--", GAME_ARGUMENT + "/" + GAME_FILE]
	var manifest: Dictionary = document["manifest"]
	var parts := {
		"$CONFIG": _script_json(settings),
		"$DATABASE": _script_json("gamecrafters-game-" + GamePackage.safe_id(manifest["game_id"])),
		"$GAME_FILE": _script_json(GAME_FILE),
		"$EXECUTABLE": String(settings["executable"]).uri_encode(),
		# Last, so nothing in a title is taken for one of the others.
		"$TITLE": String(manifest["title"]).xml_escape(true),
	}
	var html := FileAccess.get_file_as_string(PAGE)
	for key in parts:
		html = html.replace(key, parts[key])
	return html


## JSON that can stand inside a <script>.
static func _script_json(value: Variant) -> String:
	return JSON.stringify(value).replace("<", "\\u003c")
