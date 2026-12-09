extends Node2D
## 感电传导的电弧折线（v7.8）
## 公开 a / b（局部坐标）= 本次链跳的真实起止点，自动化测试用
## host.to_global(fx.a) 与目标位置对比，确保"特效 = 判定的回放"。

const MAX_LIFE := 0.15
const SEGMENTS := 2
const JITTER := 10.0

var a: Vector2 = Vector2.ZERO
var b: Vector2 = Vector2.ZERO

var _color: Color = Color(1.0, 0.86, 0.25)
var _life: float = 0.0
var _points := PackedVector2Array()

func _ready() -> void:
	add_to_group("fx_zap")
	add_to_group("fx_zap_chain")
	z_index = 23

func setup(from: Vector2, to: Vector2, color: Color) -> void:
	a = from
	b = to
	_color = color.lightened(0.15)
	_life = 0.0
	_rebuild()
	queue_redraw()

func _rebuild() -> void:
	_points = PackedVector2Array()
	_points.append(a)
	var dir := b - a
	var normal := Vector2.ZERO
	if dir.length() > 0.001:
		normal = dir.normalized().orthogonal()
	for i in range(1, SEGMENTS):
		var t := float(i) / float(SEGMENTS)
		_points.append(a.lerp(b, t) + normal * randf_range(-JITTER, JITTER))
	_points.append(b)

func _process(delta: float) -> void:
	_life += delta
	if _life >= MAX_LIFE:
		queue_free()
		return
	queue_redraw()

func _draw() -> void:
	var alpha: float = 1.0 - clampf(_life / MAX_LIFE, 0.0, 1.0)
	var glow := Color(_color.r, _color.g, _color.b, alpha * 0.32)
	var core := Color(_color.r, _color.g, _color.b, alpha)
	# 外发光 + 内芯，叠出"电弧"而不是一根普通黄线
	draw_polyline(_points, glow, 6.0, true)
	draw_polyline(_points, core, 3.0, true)
	draw_circle(a, 2.5 * alpha + 0.5, Color(1.0, 1.0, 0.9, alpha))
	draw_circle(b, 2.5 * alpha + 0.5, Color(1.0, 1.0, 0.9, alpha))
