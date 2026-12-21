extends Node
## Autoload: registers the shared arcade controls before any scene runs.


func _enter_tree() -> void:
	ArcadeControls.register_actions()
