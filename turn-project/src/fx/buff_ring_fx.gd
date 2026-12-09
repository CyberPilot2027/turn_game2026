extends Node2D
## 拾取强化时的扩散圆环（v7.7，程序化，无素材依赖）

const DURATION := 0.5

var _color: Color = Color.WHITE
var _max_radius: float = 90.0
var _life: float = 0.0

func setup(color: Color, max_radius: float = 90.0) -> void:
	_color = color
	_max_radius = max_radius
	queue_redraw()

func _process(delta: float) -> void:
	_life += delta
	if _life >= DURATION:
		queue_free()
		return
	queue_redraw()

func _draw() -> void:
	var t := clampf(_life / DURATION, 0.0, 1.0)
	var r := lerpf(8.0, _max_radius, t)
	draw_arc(Vector2.ZERO, r, 0.0, TAU, 40,
		Color(_color.r, _color.g, _color.b, (1.0 - t) * 0.85),
		lerpf(4.0, 1.0, t), true)
	draw_arc(Vector2.ZERO, r * 0.72, 0.0, TAU, 40,
		Color(_color.r, _color.g, _color.b, (1.0 - t) * 0.35), 1.5, true)
