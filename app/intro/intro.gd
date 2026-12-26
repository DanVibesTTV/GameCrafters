extends Control

const EDITOR_SCENE := "res://app/main.tscn"
const CODE := """extends Game

func _ready():
	load_studio("GameCrafters: %s")
	open_menu()"""

@onready var code_label: Label = $Code
var _leaving := false

func _ready() -> void:
	if Edition.pinball:
		$Title/PixilLayerLayer2.texture = preload("res://app/intro/title-pinball.png")
	code_label.text = (CODE % Edition.builder()).replace("\t", "    ")
	code_label.visible_characters = 0
	var tween := create_tween()
	tween.tween_property(code_label, "visible_characters", code_label.text.length(), 3.0)
	tween.tween_interval(0.8)
	tween.tween_callback(_open_editor)

func _input(event: InputEvent) -> void:
	if (event is InputEventKey or event is InputEventMouseButton) and event.is_pressed():
		_open_editor()

func _open_editor() -> void:
	if _leaving:
		return
	_leaving = true
	get_tree().change_scene_to_file.call_deferred(EDITOR_SCENE)
