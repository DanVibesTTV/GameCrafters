class_name Edition
extends RefCounted
## Which GameCrafters release this build is. Arcade and Pinball are the same app
## with pages of their own on itch.io; the export preset's feature tag tells
## them apart. Run from Godot it is Arcade, with every studio open.

const ARCADE_PAGE := "https://danvibes.itch.io/gamecrafters-arcade"
const PINBALL_PAGE := "https://danvibes.itch.io/gamecrafters-pinball"
const DISCORD := "https://discord.gg/5gVrJQXy7C"

## True in GameCrafters: Pinball. Tests set it before the app starts.
static var pinball := OS.has_feature("pinball")


## The builder that songs, sounds and sprites are made for here.
static func builder() -> String:
	return "Pinball" if pinball else "Arcade"


static func version() -> String:
	return ProjectSettings.get_setting_with_override(&"application/config/version")


## Opens a page in a new tab, because many refuse to load inside itch.io's
## frame. Returns false if the browser blocked it.
static func open_page(url: String) -> bool:
	if not OS.has_feature("web"):
		return OS.shell_open(url) == OK
	return bool(JavaScriptBridge.eval("""(function () {
		var tab = window.open('%s', '_blank');
		if (tab) { tab.opener = null; }
		return Boolean(tab);
	})()""" % url, true))
