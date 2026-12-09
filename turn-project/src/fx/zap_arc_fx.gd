extends Node2D
## 主目标感电瞬间的小电弧（v7.8）
## 只负责表现；位置由 CombatFx.zap_arc() 设为真实被感电目标的世界坐标。

const MAX_LIFE := 0.08

var _color: Color = Color(1.0, 0.86, 0.25)
var _life: float = 0.0
var _seed: float = 0.0

func _ready() -> void:
	add_to_group("fx_zap")
	add_to_group("fx_zap_arc")
	z_index = 24
	_seed = randf() * TAU

func setup(color: Color) -> void:
	_color = color.lightened(0.2)
	queue_redraw()

func _process(delta: float) -> void:
	_life += delta
	if _life >= MAX_LIFE:
		queue_free()
		return
	queue_redraw()

func _draw() -> void:
	var alpha: float = 1.0 - clampf(_life / MAX_LIFE, 0.0, 1.0)
	var c := Color(_color.r, _color.g, _color.b, alpha)
	for i in 3:
		var a: float = _seed + TAU * float(i) / 3.0
		var p0 := Vector2.RIGHT.rotated(a) * 2.0
		var p1 := Vector2.RIGHT.rotated(a + 0.25) * (10.0 + 4.0 * (1.0 - alpha))
		var mid := (p0 + p1) * 0.5 + Vector2.RIGHT.rotated(a + 1.57) * 2.5
		draw_polyline(PackedVector2Array([p0, mid, p1]), c, 2.0, true)
	draw_circle(Vector2.ZERO, 2.0 + 2.0 * alpha, Color(1.0, 1.0, 0.9, alpha * 0.9))
