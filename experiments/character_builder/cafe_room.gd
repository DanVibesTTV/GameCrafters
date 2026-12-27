class_name CharacterCafeRoom
extends Control
## The café from above, with the character walking a round and standing guests.
## Only a backdrop to judge the figures against.

const ROOM := Vector2i(320, 128)
const PITCH := 42.0
## Direction -> how far the figure is turned: 0 faces right, 90 the viewer.
const YAWS := {"right": 0.0, "down": 90.0, "left": 180.0, "up": 270.0}
const ROUND := [["right", Vector2(70, 100), Vector2(250, 100)], ["up", Vector2(250, 100), Vector2(250, 60)], ["left", Vector2(250, 60), Vector2(70, 60)], ["down", Vector2(70, 60), Vector2(70, 100)]]
const SPEED := 34.0

## direction -> [Texture2D] of the walk; "stand:<yaw>" -> [Texture2D]
var frames := {}
## Textures of other guests who stand around.
var others: Array[Texture2D] = []
var _time := 0.0


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	var zoom := size.x / ROOM.x
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * zoom)
	_room()
	var all := []  # [feet, texture]
	for i in others.size():
		all.append([[Vector2(118, 84), Vector2(203, 84), Vector2(292, 92)][i], others[i]])
	var way := 0.0
	for leg in ROUND:
		way += leg[1].distance_to(leg[2])
	var at := fmod(_time * SPEED, way)
	for leg in ROUND:
		var length: float = leg[1].distance_to(leg[2])
		if at <= length:
			var shown: Array = frames.get(leg[0], [])
			if not shown.is_empty():
				all.append([leg[1].move_toward(leg[2], at), shown[int(_time * 1.3 * shown.size()) % shown.size()]])
			break
		at -= length
	all.append([Vector2(160, 88), null])
	all.sort_custom(func(a, b): return a[0].y < b[0].y)
	for one in all:
		if one[1] == null:
			_table(one[0])
			continue
		var feet: Vector2 = one[0].floor()
		draw_circle(feet - Vector2(0, 1), 6.0, Color(0, 0, 0, 0.18))
		draw_texture(one[1], feet - Vector2(32, 48))


func _room() -> void:
	draw_rect(Rect2(0, 0, 320, 128), Color("8a5a3c"))
	for y in range(34, 128, 10):
		draw_rect(Rect2(0, y, 320, 1), Color("754a31"))
		for x in range((y * 7) % 46, 320, 46):
			draw_rect(Rect2(x, y, 1, 10), Color("754a31"))
	draw_rect(Rect2(0, 0, 320, 30), Color("4a3558"))
	draw_rect(Rect2(0, 28, 320, 5), Color("35243f"))
	draw_rect(Rect2(90, 72, 140, 38), Color("7a3448"))
	draw_rect(Rect2(93, 75, 134, 32), Color("934257"), false, 1.0)
	for i in 4:  # arcade machines
		var x := 14 + i * 27
		var c: Color = [Color("d1495b"), Color("2f9e8f"), Color("4f6fc0"), Color("e0a030")][i]
		draw_rect(Rect2(x, 4, 20, 42), Color("1b1428"))
		draw_rect(Rect2(x + 1, 5, 18, 7), c.lightened(0.3))
		draw_rect(Rect2(x + 1, 12, 18, 14), c.darkened(0.3))
		draw_rect(Rect2(x + 4, 13, 12, 11), Color("9fe8ff") if int(_time * 3.0 + i) % 5 > 0 else Color("d8f6ff"))
		draw_rect(Rect2(x + 1, 26, 18, 6), c)
		draw_rect(Rect2(x + 1, 32, 18, 13), c.darkened(0.2))
	draw_rect(Rect2(212, 14, 100, 22), Color("c98b4e"))  # the counter
	draw_rect(Rect2(212, 14, 100, 6), Color("e6b272"))
	draw_rect(Rect2(212, 36, 100, 2), Color("5a3724"))
	for x in [224, 246, 288]:
		draw_rect(Rect2(x, 8, 8, 9), Color("f2efe6"))


func _table(foot: Vector2) -> void:
	draw_rect(Rect2(foot + Vector2(-20, -16), Vector2(40, 20)), Color("5a3724"))
	draw_rect(Rect2(foot + Vector2(-20, -20), Vector2(40, 17)), Color("d9a066"))
	draw_rect(Rect2(foot + Vector2(-12, -17), Vector2(24, 11)), Color("3f7f5f"))
	for i in 4:
		draw_rect(Rect2(foot + Vector2(-9 + i * 6, -14 + i % 2 * 4), Vector2(2, 2)), [Color("ffd166"), Color("ff6b4a"), Color("ffffff"), Color("5ce0e6")][i])
