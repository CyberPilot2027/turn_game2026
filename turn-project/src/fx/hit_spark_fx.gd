extends Node2D
## 命中火花：0.15s 的十字爆点
##
## v7.1：只在"真的打到了"的时候由 `CombatFx.hit_spark()` 生成，
## 位置必须是受害者被结算伤害时的真实坐标（不是"预计落点"）。
## 用 `fx_spark` 组暴露给自动化测试：火花数 == 真实受伤数。

const MAX_LIFE := 0.15

## 公开字段：自动化测试核对"火花色 = 武器色"
var spark_color: Color = Color.WHITE
## v7.6：暴击火花放大倍率（1.0 = 普通命中）
var spark_scale: float = 1.0

var _life: float = 0.0

func _ready() -> void:
	add_to_group("fx_spark")
	z_index = 22

func setup(color: Color, scale_mult: float = 1.0) -> void:
	spark_color = color.lightened(0.45)
	spark_scale = maxf(0.1, scale_mult)
	scale = Vector2.ONE * spark_scale
	queue_redraw()

func _process(delta: float) -> void:
	_life += delta
	if _life >= MAX_LIFE:
		queue_free()
		return
	queue_redraw()

func _draw() -> void:
	var k: float = clampf(_life / MAX_LIFE, 0.0, 1.0)
	var a: float = 1.0 - k
	var reach: float = 3.0 + 6.0 * k
	var c := Color(spark_color.r, spark_color.g, spark_color.b, a)
	# 四芒星：两条交叉线 + 一个迅速收小的白心
	draw_line(Vector2(-reach, 0.0), Vector2(reach, 0.0), c, 2.0, true)
	draw_line(Vector2(0.0, -reach), Vector2(0.0, reach), c, 2.0, true)
	draw_circle(Vector2.ZERO, 1.0 + 2.5 * a, Color(1.0, 1.0, 1.0, a * 0.9), true)
