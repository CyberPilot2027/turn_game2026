class_name AbyssOverlordVisual
extends Node2D
## ============================================================
## 深渊督军外观（v5.3 美化）：纯程序化绘制 + 逐帧动画
## - 坐标系：本节点挂在 Visual 之下，原点即碰撞圆心；所有尺寸都以
##   _radius（= body_radius）的倍数给出，波次体型成长自动跟随。
## - 分层：地面投影 → 法阵刻度环 → 斗篷 → 兜帽/双眼 → 胸核 → 环绕法球 → 蓄力环
## - 受击白闪由 UnitBase 改 Visual 的 modulate；登场浮现与狂暴染色在本类内部完成，
##   不去碰 modulate，避免两套动画互相覆盖。
## ============================================================

const ORB_COUNT := 3
const RUNE_TICKS := 6

## 斗篷轮廓（单位 = r 的倍数，朝右）：肩窄下摆宽，下摆做波浪摆动
const CLOAK := [
	Vector2(-0.52, -0.60), Vector2(-0.26, -0.70), Vector2(0.0, -0.74),
	Vector2(0.26, -0.70), Vector2(0.52, -0.60),
	Vector2(0.74, 0.06), Vector2(0.82, 0.44), Vector2(0.54, 0.66),
	Vector2(0.28, 0.50), Vector2(0.0, 0.70), Vector2(-0.28, 0.50),
	Vector2(-0.54, 0.66), Vector2(-0.82, 0.44), Vector2(-0.74, 0.06),
]

## 立绘整体放大系数：碰撞圈只是"判定"，斗篷要撑到光环内圈才显压迫感。
## 参考章鱼喵（精灵内容约 2.2R 宽），督军立绘不能比它小一圈。
const ART := 1.50

## 斗篷配色（狂暴时由 _tint 统一偏红）
const CLOTH_DARK := Color(0.15, 0.07, 0.28)
const CLOTH := Color(0.33, 0.16, 0.56)
const CLOTH_LIGHT := Color(0.52, 0.32, 0.84)
const OUTLINE := Color(0.06, 0.02, 0.12, 0.95)
const TRIM := Color(0.80, 0.60, 1.0)
const EYE_GLOW := Color(0.74, 0.94, 1.0)
const CORE := Color(0.95, 0.55, 1.0)
const RAGE := Color(1.0, 0.24, 0.22)

var _unit: UnitBase = null
var _radius: float = 30.0
var _flip: float = 1.0
var _t: float = 0.0
## 0..1：齐射/追踪弹出膛瞬间的蓄力闪光
var _pulse: float = 0.0
## 0..1：登场浮现进度
var _intro: float = 0.0

func bind_unit(u: UnitBase) -> void:
	_unit = u
	if u != null:
		sync_scale(u.body_radius)

## 体型同步：绘制尺寸直接读 _radius，不需要缩放节点
func sync_scale(radius: float) -> void:
	_radius = maxf(8.0, radius)

## 朝向：斗篷只是剪影，水平镜像即可（兜帽开口与双眼随之翻转）
func sync_facing(dir: Vector2) -> void:
	if absf(dir.x) > 0.02:
		_flip = -1.0 if dir.x < 0.0 else 1.0

## 精灵内容相对原点向上的最大距离（px）：血条据此上移
## 最高点是兜帽弯角尖端 ≈ 1.12 × 立绘半径
func visual_top_offset() -> float:
	return _radius * ART * 1.12 + 6.0

## 攻击闪光：出膛瞬间由 abyss_overlord.gd 调用
func pulse(strength: float = 1.0) -> void:
	_pulse = clampf(maxf(_pulse, strength), 0.0, 1.0)

func _process(delta: float) -> void:
	_t += delta
	_pulse = maxf(0.0, _pulse - delta * 2.4)
	_intro = minf(1.0, _intro + delta * 2.6)
	queue_redraw()

func _draw() -> void:
	if _radius <= 0.0:
		return
	var r := _radius * ART
	var g := ease(_intro, 0.4)
	_draw_ground(r, g)
	# 本体：登场时从 0.82 倍"弹"到 1.0 倍，并做极缓的上下浮动（悬空感）
	var s := 0.82 + 0.18 * g
	draw_set_transform(Vector2(0.0, sin(_t * 1.8) * r * 0.035), 0.0,
		Vector2(_flip * s, s))
	_draw_ribbons(r)
	_draw_cloak(r)
	_draw_hood(r)
	_draw_core(r)
	_draw_orbs(r)
	_draw_pulse_ring(r)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# ============================================================
# 地面层：投影 + 旋转双环法阵 + 外圈刻度（"它踩在一个仪式阵上"）
# ============================================================
func _draw_ground(r: float, g: float) -> void:
	draw_colored_polygon(_ellipse_at(Vector2(0.0, r * 0.92), Vector2(r * 0.86, r * 0.24), 24),
		Color(0.0, 0.0, 0.0, 0.26 * g))
	var acc := _accent()
	var a := 0.34 * g + _pulse * 0.22
	var ring := Color(acc.r, acc.g, acc.b, minf(1.0, a + 0.10))
	for i in 2:
		var rad := r * (0.98 + float(i) * 0.13)
		var spin := _t * (0.50 + float(i) * 0.34) * (1.0 if i == 0 else -1.0)
		var seg_w := TAU / 3.0 * 0.60
		for seg in 3:
			var start := spin + float(seg) * TAU / 3.0
			draw_arc(Vector2.ZERO, rad, start, start + seg_w, 18, ring,
				maxf(1.1, r * 0.035), true)
	for i in RUNE_TICKS:
		var ang := -_t * 0.40 + float(i) * TAU / float(RUNE_TICKS)
		var dir := Vector2(cos(ang), sin(ang))
		draw_line(dir * (r * 0.82), dir * (r * 0.94),
			Color(acc.r, acc.g, acc.b, a * 0.70), maxf(1.0, r * 0.026), true)

# ============================================================
# 主形：飘带 / 斗篷 / 兜帽 / 胸核 / 法球 / 蓄力环
# ============================================================
## 两侧败破飘带：给静态剪影加"风"，同时把体型往横向撑开
func _draw_ribbons(r: float) -> void:
	for sx in [-1.0, 1.0]:
		var phase := _t * 2.4 + (0.0 if sx < 0.0 else 1.9)
		var root := Vector2(0.58 * sx, 0.20) * r
		var pts := PackedVector2Array([root])
		for s in 4:
			var t := float(s + 1) * 0.25
			var wob := sin(phase + t * 2.6) * 0.16 * t
			pts.append(root + Vector2((0.30 + t * 0.48) * sx, 0.30 + t * 0.54 + wob) * r)
		for s in 3:
			var a := 0.50 - float(s) * 0.11
			var w := (0.070 - float(s) * 0.020) * r
			draw_line(pts[s], pts[s + 1], Color(CLOTH.r, CLOTH.g, CLOTH.b, a), w * 2.0, true)

func _draw_cloak(r: float) -> void:
	var pts := PackedVector2Array()
	for i in CLOAK.size():
		var p: Vector2 = CLOAK[i]
		# 只有下摆跟着时间摆动：整件都动会像果冻
		var wob := sin(_t * 2.3 + float(i) * 0.8) * 0.045 if p.y > 0.30 else 0.0
		pts.append(Vector2(p.x, p.y + wob) * r)
	draw_colored_polygon(pts, CLOTH_DARK)
	# 内层面料：向中心收一点并上移，形成"外深内浅"的布料层次
	var inner := PackedVector2Array()
	for p in pts:
		inner.append(p * 0.88 + Vector2(-0.03, -0.06) * r)
	draw_colored_polygon(inner, _tint(CLOTH))
	# 胸口受光：只做一小块很淡的提亮，画大了会变成一条"荧光带"
	draw_colored_polygon(PackedVector2Array([
		Vector2(-0.40, -0.52) * r, Vector2(-0.14, -0.56) * r,
		Vector2(-0.10, 0.14) * r, Vector2(-0.36, 0.24) * r,
	]), Color(CLOTH_LIGHT.r, CLOTH_LIGHT.g, CLOTH_LIGHT.b, 0.16))
	# 下摆滚边
	draw_polyline(PackedVector2Array([
		Vector2(-0.82, 0.44) * r, Vector2(-0.54, 0.66) * r, Vector2(-0.28, 0.50) * r,
		Vector2(0.0, 0.70) * r, Vector2(0.28, 0.50) * r, Vector2(0.54, 0.66) * r,
		Vector2(0.82, 0.44) * r,
	]), Color(TRIM.r, TRIM.g, TRIM.b, 0.80), maxf(1.4, r * 0.045), true)
	# 布褶：两道从肩部斜下到底摆的暗线，把大色块切成有体积的布料
	for fx in [-0.30, 0.16]:
		draw_line(Vector2(fx, -0.48) * r, Vector2(fx * 1.95, 0.56) * r,
			Color(0.05, 0.02, 0.10, 0.45), maxf(1.2, r * 0.035), true)
	# 肩甲：两块板甲压过肩线（内缘会被随后的兜帽盖住）
	for sx in [-1.0, 1.0]:
		var o := Vector2(0.44 * sx, -0.50) * r
		var plate := PackedVector2Array([
			o + Vector2(-0.16 * sx, 0.14) * r,
			o + Vector2(0.32 * sx, 0.10) * r,
			o + Vector2(0.26 * sx, -0.12) * r,
			o + Vector2(-0.04 * sx, -0.14) * r,
		])
		draw_colored_polygon(plate, OUTLINE)
		var plate_in := PackedVector2Array()
		for p in plate:
			plate_in.append(o + (p - o) * 0.74)
		# 板甲比斗篷更暗：靠"深色甲片 + 一道亮边"和布料区分开
		draw_colored_polygon(plate_in, _tint(CLOTH_DARK.lerp(CLOTH, 0.25)))
		draw_line(plate[1], plate[2], Color(TRIM.r, TRIM.g, TRIM.b, 0.55),
			maxf(1.0, r * 0.035), true)
	# 剪影外发光：深色背景里把整只 Boss"托"出来（宽线先画，轮廓线随后压上）
	var outer := pts.duplicate()
	outer.append(pts[0])
	draw_polyline(outer, Color(0.58, 0.38, 0.98, 0.30), maxf(3.0, r * 0.13), true)
	# 轮廓最后画，压住所有内层杂边
	var outline := pts.duplicate()
	outline.append(pts[0])
	draw_polyline(outline, OUTLINE, maxf(1.6, r * 0.065), true)

func _draw_hood(r: float) -> void:
	var c := Vector2(0.0, -0.66) * r
	# 尖顶：先画三角，再让椭圆压住底边 —— 否则整颗头读成"黑球"
	draw_colored_polygon(PackedVector2Array([
		c + Vector2(-0.30, -0.10) * r, c + Vector2(0.30, -0.10) * r,
		c + Vector2(0.02, -0.66) * r,
	]), OUTLINE)
	draw_colored_polygon(PackedVector2Array([
		c + Vector2(-0.22, -0.10) * r, c + Vector2(0.22, -0.10) * r,
		c + Vector2(0.02, -0.56) * r,
	]), _tint(CLOTH_DARK.lerp(CLOTH, 0.40)))
	# 帽壳
	draw_colored_polygon(_ellipse_at(c, Vector2(0.42, 0.37) * r, 30), OUTLINE)
	draw_colored_polygon(_ellipse_at(c, Vector2(0.37, 0.32) * r, 30),
		_tint(CLOTH_DARK.lerp(CLOTH, 0.30)))
	# 帽檐高光：有体积感才不会糊成一个黑圆
	draw_arc(c + Vector2(0.0, -0.02) * r, r * 0.36, PI * 1.05, PI * 1.72, 16,
		Color(CLOTH_LIGHT.r, CLOTH_LIGHT.g, CLOTH_LIGHT.b, 0.55),
		maxf(1.0, r * 0.055), true)
	# 帽口内部近黑：眼睛才有"从洞里透出来"的发光感
	var inner := c + Vector2(0.02, 0.06) * r
	draw_colored_polygon(_ellipse_at(inner, Vector2(0.26, 0.22) * r, 24), Color(0.02, 0.01, 0.05))
	# 两侧弯角
	for sx in [-1.0, 1.0]:
		var base: Vector2 = c + Vector2(0.30 * sx, -0.14) * r
		var tip: Vector2 = c + Vector2(0.52 * sx, -0.46) * r
		draw_colored_polygon(PackedVector2Array([
			base + Vector2(-0.07 * sx, 0.08) * r,
			base + Vector2(0.03 * sx, 0.04) * r,
			tip,
		]), _tint(CLOTH_LIGHT))
	# 双眼：外发光 + 亮芯；出膛瞬间更亮
	var glow := clampf(0.20 + 0.10 * sin(_t * 4.0) + _pulse * 0.30, 0.06, 0.95)
	for sx in [-1.0, 1.0]:
		var ec: Vector2 = inner + Vector2(0.115 * sx, -0.01) * r
		draw_colored_polygon(_ellipse_at(ec, Vector2(0.165, 0.130) * r, 16),
			Color(EYE_GLOW.r, EYE_GLOW.g, EYE_GLOW.b, glow * 0.20))
		draw_colored_polygon(_ellipse_at(ec, Vector2(0.120, 0.094) * r, 14),
			Color(EYE_GLOW.r, EYE_GLOW.g, EYE_GLOW.b, glow * 0.60))
		draw_colored_polygon(_ellipse_at(ec, Vector2(0.062, 0.044) * r, 12), EYE_GLOW)
	# 肩颈阴影：把"头"和"身体"分层，否则尖帽下沿会和斗篷糊在一起
	draw_arc(Vector2(0.0, -0.26) * r, r * 0.36, PI * 1.10, PI * 1.90, 16,
		Color(0.04, 0.01, 0.09, 0.75), maxf(1.6, r * 0.060), true)

func _draw_core(r: float) -> void:
	var beat := 1.0 + 0.10 * sin(_t * 3.2) + _pulse * 0.35
	draw_colored_polygon(_ellipse_at(Vector2.ZERO, Vector2(0.34, 0.30) * r * beat, 20),
		Color(CORE.r, CORE.g, CORE.b, 0.16 + _pulse * 0.22))
	var d := r * 0.14 * beat
	draw_colored_polygon(PackedVector2Array([
		Vector2(0.0, -d), Vector2(d * 0.72, 0.0), Vector2(0.0, d), Vector2(-d * 0.72, 0.0),
	]), _tint(CORE))
	draw_circle(Vector2.ZERO, r * 0.035, Color(1.0, 1.0, 1.0, 0.85))

func _draw_orbs(r: float) -> void:
	var spin := _t * 0.85 + _pulse * 2.2
	var orbit := r * (1.16 + _pulse * 0.14)
	var col := _tint(CORE)
	for i in ORB_COUNT:
		var ang := spin + float(i) * TAU / float(ORB_COUNT)
		var p := Vector2(cos(ang), sin(ang)) * orbit + Vector2(0.0, -0.08 * r)
		var rr := r * (0.075 + 0.020 * _pulse)
		draw_circle(p, rr * 2.4, Color(col.r, col.g, col.b, 0.12))
		draw_circle(p, rr, col)
		draw_circle(p + Vector2(-0.22, -0.28) * rr, rr * 0.40, Color(1.0, 1.0, 1.0, 0.80))

func _draw_pulse_ring(r: float) -> void:
	if _pulse <= 0.02:
		return
	var col := _tint(CORE)
	var rad := r * (1.02 + (1.0 - _pulse) * 0.55)
	draw_arc(Vector2.ZERO, rad, 0.0, TAU, 36,
		Color(col.r, col.g, col.b, _pulse * 0.50), maxf(1.5, r * 0.055), true)

# ============================================================
# 工具
# ============================================================
func _ellipse_at(center: Vector2, radii: Vector2, segs: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in segs:
		var a := TAU * float(i) / float(segs)
		pts.append(center + Vector2(cos(a) * radii.x, sin(a) * radii.y))
	return pts

## 狂暴后整体偏红：UnitBase 只改 body_color（几何体不再绘制），这里自己染色
func _tint(col: Color) -> Color:
	if _unit != null and _unit.enraged:
		return col.lerp(RAGE, 0.45)
	return col

## 法阵 / 光效主色：优先用 main.gd 按波次写入的 aura_color（狂暴时会转红），
## 这样法阵颜色和大 Boss 的波次强度、狂暴状态都对得上
func _accent() -> Color:
	if _unit != null and _unit.aura_color.a > 0.05:
		return _unit.aura_color
	return TRIM
