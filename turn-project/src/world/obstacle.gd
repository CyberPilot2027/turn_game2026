extends StaticBody2D
## 地图障碍物（岩石）：阻挡单位与弹丸，并触发 ShapeCast 避障

@export var radius: float = 42.0

var _verts: PackedVector2Array = PackedVector2Array()

@onready var collision_shape: CollisionShape2D = get_node_or_null("CollisionShape2D")

func _ready() -> void:
	if collision_shape and collision_shape.shape is CircleShape2D:
		var cs: CircleShape2D = collision_shape.shape.duplicate()
		cs.radius = radius * 0.92
		collision_shape.shape = cs
	_build_verts()

func _build_verts() -> void:
	var count := 9
	var rng := RandomNumberGenerator.new()
	rng.seed = int(abs(global_position.x * 31.0 + global_position.y * 17.0))
	_verts.clear()
	for i in count:
		var a: float = float(i) * TAU / float(count)
		var r: float = radius * rng.randf_range(0.82, 1.12)
		_verts.append(Vector2(cos(a), sin(a)) * r)
	queue_redraw()

func _draw() -> void:
	if _verts.size() < 3:
		return
	draw_colored_polygon(_verts, Color(0.19, 0.21, 0.28))
	var outline := _verts.duplicate()
	outline.append(_verts[0])
	draw_polyline(outline, Color(0.34, 0.38, 0.48), 2.5, true)
	draw_circle(Vector2(-radius * 0.15, -radius * 0.18), radius * 0.34, Color(0.26, 0.29, 0.38))
