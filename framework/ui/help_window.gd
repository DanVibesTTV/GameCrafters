class_name HelpWindow
extends AcceptDialog
## A help window for any studio: topics on the left, the picked one on the right.
##
## A topic is a list of parts: text (BBCode) or a Control, such as a picture or
## something to try out. It keeps the topic that was read last.

const SIZE := Vector2i(940, 600)
const TEXT_COLOR := Color(1, 1, 1, 0.85)

var _topics: ItemList
var _area: Control
var _pages: Array[Control] = []


func _init(p_title: String = "Help") -> void:
	title = p_title
	ok_button_text = "Close"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	add_child(row)
	_topics = ItemList.new()
	_topics.custom_minimum_size.x = 190
	_topics.item_selected.connect(show_topic)
	row.add_child(_topics)
	_area = PanelContainer.new()
	_area.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_area)


func add_topic(name: String, parts: Array) -> void:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_right", 14)
	scroll.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	margin.add_child(box)
	var head := Label.new()
	head.text = name
	head.add_theme_font_size_override("font_size", 22)
	head.add_theme_color_override("font_color", Color("ffd166"))
	box.add_child(head)
	for part in parts:
		box.add_child(part if part is Control else _text(part))
	scroll.visible = _pages.is_empty()
	_area.add_child(scroll)
	_pages.append(scroll)
	_topics.add_item(name)
	if _pages.size() == 1:
		_topics.select(0)


func show_topic(index: int) -> void:
	for i in _pages.size():
		_pages[i].visible = i == index
	_topics.select(index)


func topic_count() -> int:
	return _pages.size()


## Opens the window, at topic [param index] or at the one read last.
func open(index: int = -1) -> void:
	if index >= 0:
		show_topic(index)
	popup_centered(SIZE)


## Two columns, for keys and settings: [[left, right], ...].
static func table(rows: Array) -> String:
	var out := "[table=2]"
	for r in rows:
		out += "[cell padding=0,2,24,2][color=#f5c26b]%s[/color][/cell][cell expand=1 padding=0,2,0,2]%s[/cell]" % [r[0], r[1]]
	return out + "[/table]"


static func _text(bbcode: String) -> RichTextLabel:
	var t := RichTextLabel.new()
	t.bbcode_enabled = true
	t.fit_content = true
	t.scroll_active = false
	t.mouse_filter = Control.MOUSE_FILTER_PASS
	t.add_theme_color_override("default_color", TEXT_COLOR)
	t.add_theme_constant_override("line_separation", 3)
	# The default font has no real bold, and the imitation looks smudged.
	t.text = bbcode.replace("[b]", "[color=#5fd3f3]").replace("[/b]", "[/color]")
	return t
