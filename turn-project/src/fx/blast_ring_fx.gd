extends Node2D
## 弓爆裂圆环（v7.9，程序化，无素材依赖）
## 半径 = 真实溅射半径：先画到最大再收尾，避免"看起来炸得比判定大/小"。
## 暴露到 fx_blast 组，自动化测试可核对"一次命中 = 一个爆裂环"。

const DURATION := 0.28

var _color: Color = Color(1.0, 0.62, 0.30)
var _max_radius: float = 45.0
var _life: float = 0.0

func _ready() -> void:
	add_to_group("fx_blast")
	z_index = 20

func setup(color: Color, max_radius: float) -> void:
	_color = color
	_max_radius = maxf(1.0, max_radius)
	queue_redraw()

func _process(delta: float) -> void:
	_life += delta
	if _life >= DURATION:
		queue_free()
		return
	queue_redraw()

func _draw() -> void:
	var t := clampf(_life / DURATION, 0.0, 1.0)
	var r := lerpf(_max_radius * 0.35, _max_radius, t)
	var alpha := 1.0 - t
	# 外圈暖橙冲击环 + 内圈金色余烬，越到后面越细
	draw_arc(Vector2.ZERO, r, 0.0, TAU, 48,
		Color(_color.r, _color.g, _color.b, alpha * 0.9), lerpf(5.0, 1.0, t), true)
	draw_arc(Vector2.ZERO, r * 0.72, 0.0, TAU, 40,
		Color(1.0, 0.86, 0.34, alpha * 0.45), lerpf(3.0, 0.8, t), true)
	draw_circle(Vector2.ZERO, maxf(2.0, r * 0.10), Color(1.0, 0.72, 0.28, alpha * 0.18), true)
