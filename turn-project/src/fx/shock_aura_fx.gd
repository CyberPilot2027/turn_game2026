extends Node2D
## 感电光环：挂在被感电单位身上的黄色外圈 + 小电弧（v7.8）
## 由 UnitBase.apply_shock() 通过 CombatFx.shock_aura() 创建，
## 持续时间和单位身上的 shock_left 同步；重复感电时 refresh() 续时。

var _duration: float = 0.8
var _life: float = 0.0
var _color: Color = Color(1.0, 0.86, 0.25)
var _radius: float = 20.0
var _seed: float = 0.0

func _ready() -> void:
	add_to_group("fx_shock")
	z_index = 9
	_seed = randf() * TAU

func setup(duration: float, color: Color, radius: float = 20.0) -> void:
	_duration = maxf(0.05, duration)
	_life = 0.0
	_color = color
	_radius = maxf(6.0, radius)
	queue_redraw()

## 续时：调用方传入的是"刷新后的剩余时长"（已经取过 max）
func refresh(duration: float, radius: float = -1.0) -> void:
	_duration = maxf(0.05, duration)
	_life = 0.0
	if radius > 0.0:
		_radius = maxf(6.0, radius)
	queue_redraw()

func _process(delta: float) -> void:
	_life += delta
	if _life >= _duration:
		queue_free()
		return
	queue_redraw()

func _draw() -> void:
	var k: float = clampf(_life / _duration, 0.0, 1.0)
	var alpha: float = (1.0 - k) * 0.85
	var ring := Color(_color.r, _color.g, _color.b, alpha)
	draw_arc(Vector2.ZERO, _radius + 3.0, 0.0, TAU, 28, ring, 2.0, true)
	draw_arc(Vector2.ZERO, _radius + 7.0, 0.0, TAU, 28,
		Color(_color.r, _color.g, _color.b, alpha * 0.35), 1.0, true)
	# 三条短电弧围绕单位，位置随生命周期轻微旋转
	for i in 3:
		var a: float = _seed + TAU * float(i) / 3.0 + k * 1.8
		var p0 := Vector2.RIGHT.rotated(a) * (_radius - 2.0)
		var p1 := Vector2.RIGHT.rotated(a + 0.35) * (_radius + 9.0)
		var mid := (p0 + p1) * 0.5 + Vector2.RIGHT.rotated(a + 1.57) * 3.0
		draw_polyline(PackedVector2Array([p0, mid, p1]),
			Color(_color.r, _color.g, _color.b, alpha * 0.75), 1.5, true)
