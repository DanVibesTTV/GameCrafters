class_name WelcomeDialog
extends AcceptDialog
## The first thing a new player sees, and later the "Help" button: a guided
## start, the example games, or a new design. Arcade and Pinball have one each,
## with words of their own.

signal guide_picked
signal example_picked(example: Dictionary)
signal new_picked

const EXAMPLES := [
	{"title": "Comet Crown", "path": "res://teasers/comet_crown/comet_crown.gwgame", "icon": "res://teasers/comet_crown/icon.png",
		"about": "26 waves, power-ups and a boss with three phases"},
	{"title": "Static Hive", "path": "res://teasers/static_hive/static_hive.gwgame", "icon": "res://teasers/static_hive/icon.png",
		"about": "Own sprites, walls, healing enemies and a queen"},
	{"title": "OFF AIR", "path": "res://teasers/off_air/off-air.gwgame", "icon": "res://teasers/off_air/icon.png",
		"about": "A beat 'em up with 21 levels, NPCs and quests"},
]

const ARCADE := {
	"head": "Build your own arcade game",
	"about": "Place enemies, set the rules with blocks and play your game right away. No coding needed.",
	"new": "Start a new game",
	"examples": EXAMPLES,
}

var _discord: Button


## [param words]: "head", "about", "new" and "examples", like [constant ARCADE].
func _init(words: Dictionary = ARCADE) -> void:
	title = "Welcome"
	var border := StudioTheme.box("141b30", "45597d", 7)
	border.expand_margin_top = 32
	add_theme_stylebox_override("embedded_border", border)
	var panel := StudioTheme.box("141b30")
	panel.set_content_margin_all(12)
	add_theme_stylebox_override("panel", panel)
	ok_button_text = "Close"
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	add_child(box)
	box.add_child(_text(words["head"], 24, Color("ffd166")))
	box.add_child(_text(words["about"], 16, Color.WHITE))
	var guide := _choice("Show me how", "Build your first changes in seven small steps", load("res://app/branding/icon.png"))
	guide.add_theme_stylebox_override("normal", StudioTheme.box("154052", "5ae3e8", 7))
	guide.pressed.connect(_pick.bind(guide_picked.emit))
	box.add_child(guide)
	box.add_child(_text("Or open a finished game, play it and change anything", 14, Color("5fd3f3")))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	for example: Dictionary in words["examples"]:
		var b := _choice(example["title"], example["about"], load(example["icon"]))
		b.pressed.connect(_pick.bind(example_picked.emit.bind(example)))
		row.add_child(b)
	var fresh := Button.new()
	fresh.text = words["new"]
	fresh.pressed.connect(_pick.bind(new_picked.emit))
	box.add_child(fresh)
	_discord = Button.new()
	_discord.text = "Join the Discord: share your games, get help, suggest ideas"
	_discord.flat = true
	_discord.tooltip_text = Edition.DISCORD
	_discord.add_theme_color_override("font_color", Color("a5b4ff"))
	_discord.pressed.connect(_open_discord)
	box.add_child(_discord)
	box.add_child(_text("\"Save\" keeps your designs in this browser. Use \"Export file\" for a backup or to share a game.\nVersion %s" % Edition.version(), 12, StudioTheme.MUTED))


func _pick(then: Callable) -> void:
	hide()
	then.call()


## If the browser blocks the new tab, the button shows the address instead.
func _open_discord() -> void:
	if not Edition.open_page(Edition.DISCORD):
		_discord.text = "Your browser blocked the new tab. Visit %s" % Edition.DISCORD.trim_prefix("https://")


static func _choice(head: String, about: String, icon: Texture2D) -> Button:
	var b := Button.new()
	b.text = "%s\n%s" % [head, about]
	b.icon = icon
	b.add_theme_stylebox_override("normal", StudioTheme.box("232f4b", "435474", 6))
	b.expand_icon = true
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	b.add_theme_constant_override("icon_max_width", 64)
	b.add_theme_constant_override("h_separation", 12)
	b.custom_minimum_size = Vector2(320, 84)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return b


static func _text(text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l
