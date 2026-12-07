class_name WeaponArt
extends RefCounted
## ============================================================
## 程序化武器贴图（v6.9「品红魔焰刃」占位素材方案）
## ------------------------------------------------------------
## - 画布 32×32，斜置构图：刀柄左下、刀尖右上（与真实大图构图一致，
##   因此程序化图和 Mod 大图共用同一套 对齐角 / 支点 / 甩幅 参数）
## - 真素材：res://assets/weapons/weapon_knife.png
##   WeaponSprite 优先加载真图，本类只在“没有贴图”时兜底
## - 配色与 data/knife.tres 的 icon_color 同色（MAGENTA）：
##   挥砍弧光 / HUD 武器文本 / 挥刀拖尾 / 刀身荧光 四处同一个品红
## ============================================================

## 程序化兜底素材的 id（WeaponSprite 用字面量比对，避免 const 初始化顺序问题）
const ID := "magenta_flame_knife"
const CANVAS := 32
## 刀柄 / 刀尖在画布内的像素坐标：WeaponSprite 据此算旋转支点与朝向对齐
const HILT := Vector2(5.0, 27.0)
const TIP := Vector2(26.0, 5.0)

## 品红主色（与 knife.tres 的 icon_color 必须一致，测试会断言）
const MAGENTA := Color(1.0, 0.30, 0.85)
const MAGENTA_DARK := Color(0.46, 0.06, 0.38)
const MAGENTA_HOT := Color(1.0, 0.88, 0.97)
const GOLD := Color(0.98, 0.78, 0.30)

static var _cache: Dictionary = {}

# ============================================================
# 公共 API
# ============================================================
static func blade() -> Texture2D:
	if _cache.has(ID):
		return _cache[ID]
	var tex := ImageTexture.create_from_image(_paint_blade())
	_cache[ID] = tex
	return tex

static func hilt_uv() -> Vector2:
	return HILT / float(CANVAS)

static func tip_uv() -> Vector2:
	return TIP / float(CANVAS)

static func canvas_size() -> int:
	return CANVAS

## 换过素材 / 改过配色后清缓存（测试与热重载用）
static func clear_cache() -> void:
	_cache.clear()

# ============================================================
# 绘制
# ============================================================
static func _paint_blade() -> Image:
	var img := Image.create_empty(CANVAS, CANVAS, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	var dir := (TIP - HILT).normalized()
	var nrm := Vector2(-dir.y, dir.x)
	var span := (TIP - HILT).length()

	# 1) 刃身：逐像素算“到中轴的距离”，越靠中轴越白炽
	#    像素画用硬边（alpha 全 0/1），只有外辉那圈半透明
	for y in CANVAS:
		for x in CANVAS:
			var p := Vector2(float(x) + 0.5, float(y) + 0.5)
			var t := clampf((p - HILT).dot(dir) / span, 0.0, 1.0)
			var closest := HILT + dir * (t * span)
			var dist := p.distance_to(closest)
			var half := lerpf(1.9, 0.55, t)  # 半宽：柄端粗、刀尖细
			if dist <= half:
				var k := 1.0 - dist / maxf(half, 0.01)
				_px(img, x, y, MAGENTA_DARK.lerp(MAGENTA, k * 0.85).lerp(MAGENTA_HOT, k * k * 0.5))
			elif dist <= half + 1.3 and t > 0.05:
				_px(img, x, y, Color(MAGENTA.r, MAGENTA.g, MAGENTA.b, 0.34))

	# 2) 锯齿焰边：沿刃身两侧交替冒 1px 火苗，破掉“一根直线”的呆板
	for i in 7:
		var tt := 0.16 + 0.108 * float(i)
		var base := HILT + dir * (tt * span)
		var grow := 1.6 + 0.9 * float(i % 2)
		var side := 1.0 if i % 2 == 0 else -1.0
		var spike := base + nrm * grow * side
		_px(img, int(spike.x), int(spike.y), MAGENTA_HOT)
		var mid := base + nrm * grow * 0.45 * side
		_px(img, int(mid.x), int(mid.y), MAGENTA)

	# 3) 护手（金）：垂直于刀身的一小段
	var guard := HILT + dir * 1.5
	for s in range(-3, 4):
		var g := guard + nrm * float(s) * 0.95
		_px(img, int(g.x), int(g.y), GOLD)

	# 4) 手柄（深紫交替）：从刀柄末端往外延
	for i in 5:
		var h := HILT - dir * (float(i) * 0.9)
		_px(img, int(h.x), int(h.y), Color(0.24, 0.16, 0.30) if i % 2 == 0 else Color(0.15, 0.10, 0.20))

	# 5) 刀尖高光：甩刀“点到”的地方才看得见
	_px(img, int(TIP.x), int(TIP.y), MAGENTA_HOT)
	_px(img, int(TIP.x) - 1, int(TIP.y) + 1, MAGENTA_HOT)
	return img

## 单像素写入：不透明直接覆盖，半透明做 alpha 混合（外辉要用）
static func _px(img: Image, x: int, y: int, c: Color) -> void:
	if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
		return
	if c.a <= 0.0:
		return
	if c.a >= 0.999:
		img.set_pixel(x, y, c)
		return
	var dst := img.get_pixel(x, y)
	var out_a := c.a + dst.a * (1.0 - c.a)
	if out_a <= 0.0001:
		return
	var rgb := (Vector3(c.r, c.g, c.b) * c.a + Vector3(dst.r, dst.g, dst.b) * dst.a * (1.0 - c.a)) / out_a
	img.set_pixel(x, y, Color(rgb.x, rgb.y, rgb.z, out_a))