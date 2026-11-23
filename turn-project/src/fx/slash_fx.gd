extends Node2D
## 斩击弧表现：绘制一段扇形弧，短暂扩张并淡出

var _angle: float = 0.0
var _radius: float = 40.0
var _color: Color = Color.WHITE
var _life: float = 0.0
const MAX_LIFE := 0.22
const ARC := deg_to_rad(110.0)

func setup(angle: float, radius: float, color: Color) -> void:
	_angle = angle
	_radius = radius
	_color = color.lightened(0.5)
	z_index = 20

func _process(delta: float) -> void:
	_life += delta
	if _life >= MAX_LIFE:
		queue_free()
		return
	queue_redraw()

func _draw() -> void:
	var k: float = _life / MAX_LIFE
	var r: float = _radius * (0.75 + 0.35 * k)
	var alpha: float = 1.0 - k
	var c := Color(_color.r, _color.g, _color.b, alpha * 0.9)
	draw_arc(Vector2.ZERO, r, _angle - ARC * 0.5, _angle + ARC * 0.5, 16, c, 4.0 * (1.0 - k) + 1.0, true)
	draw_arc(Vector2.ZERO, r * 0.86, _angle - ARC * 0.42, _angle + ARC * 0.42, 12,
		Color(_color.r, _color.g, _color.b, alpha * 0.45), 2.0, true)
