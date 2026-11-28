extends Node2D
## 激光射线特效：0.08s 内变细并淡出，避免射线糊屏
## 由 LaserWeapon 用脚本 .new() 创建后 add_child，再调用 setup()

const MAX_LIFE := 0.08

var _from: Vector2 = Vector2.ZERO
var _to: Vector2 = Vector2.ZERO
var _color: Color = Color.WHITE
var _life: float = 0.0

func setup(from: Vector2, to: Vector2, color: Color) -> void:
	_from = from
	_to = to
	_color = color.lightened(0.25)
	z_index = 21
	queue_redraw()

func _process(delta: float) -> void:
	_life += delta
	if _life >= MAX_LIFE:
		queue_free()
		return
	queue_redraw()

func _draw() -> void:
	var k: float = clampf(_life / MAX_LIFE, 0.0, 1.0)
	var alpha := 1.0 - k
	draw_line(_from, _to, Color(_color.r, _color.g, _color.b, alpha * 0.65), 4.0 * alpha + 1.0)
	draw_line(_from, _to, Color(1.0, 1.0, 1.0, alpha * 0.9), maxf(1.0, 1.5 * alpha))
	draw_circle(_to, 6.0 * alpha + 1.0, Color(_color.r, _color.g, _color.b, alpha * 0.55))
