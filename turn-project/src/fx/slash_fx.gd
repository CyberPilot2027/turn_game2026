extends Node2D
## 斩击弧表现：绘制一段扇形弧，短暂淡出
##
## v7.1：弧的 **中心角 / 半角 / 半径 / 透明度** 全部可由调用方给出。
## 特效是判定的"回放"——判定扇到哪，弧就只能画到哪，不许自己拍一个固定 110°。
## `setup()` 保留旧签名（敌人近战、章鱼喵等只想画个挥砍感的场景），
## `setup_arc()` 是给 `MeleeWeapon._sync_fx()` 用的精确版本。

const MAX_LIFE := 0.22
const ARC := deg_to_rad(110.0)

## 公开字段：自动化测试直接读这几项核对"弧 = 判定扇区"
var arc_center: float = 0.0
var arc_half: float = ARC * 0.5
var arc_radius: float = 40.0
var arc_alpha: float = 1.0
var arc_color: Color = Color.WHITE

var _life: float = 0.0

func _ready() -> void:
	add_to_group("fx_slash")

## 旧接口：默认 110° 扇形（给"只想有个挥砍声光"的单位近战用）
func setup(angle: float, radius: float, color: Color, alpha: float = 1.0) -> void:
	setup_arc(angle, ARC * 0.5, radius, color, alpha)

## 判定回放入口：中心角 + 半角 + 半径 + 透明度，一个像素都不多画
func setup_arc(center_angle: float, half_arc: float, radius: float, color: Color,
		alpha: float = 1.0) -> void:
	arc_center = center_angle
	arc_half = maxf(0.02, half_arc)
	arc_radius = maxf(1.0, radius)
	arc_color = color.lightened(0.5)
	arc_alpha = clampf(alpha, 0.0, 1.0)
	z_index = 20
	queue_redraw()

func _process(delta: float) -> void:
	_life += delta
	if _life >= MAX_LIFE:
		queue_free()
		return
	queue_redraw()

func _draw() -> void:
	var k: float = clampf(_life / MAX_LIFE, 0.0, 1.0)
	# 只轻微外扩：起点就贴着判定半径，玩家看到的弧长 ≈ 真实够得到的距离
	var r: float = arc_radius * (0.94 + 0.10 * k)
	var fade: float = 1.0 - k
	var a: float = arc_alpha * fade
	var c := Color(arc_color.r, arc_color.g, arc_color.b, a * 0.9)
	draw_arc(Vector2.ZERO, r, arc_center - arc_half, arc_center + arc_half, 24, c,
		4.0 * fade + 1.0, true)
	draw_arc(Vector2.ZERO, r * 0.9, arc_center - arc_half * 0.85, arc_center + arc_half * 0.85,
		18, Color(arc_color.r, arc_color.g, arc_color.b, a * 0.45), 2.0, true)
