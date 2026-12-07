class_name WeaponArt
extends RefCounted
## ============================================================
## 程序化武器贴图（v6.9 刀 → v7.6 补齐弓 / 激光）
## ------------------------------------------------------------
## - 每把武器一张**单帧**贴图：甩动 / 后坐 / 枪口闪光全部由 WeaponSprite 用 tween 做，
##   不需要帧序列（真素材也只要一张图就能接管）
## - 三张图统一「朝右、握把在左」：贴图 +X 轴就是武器指向，切枪时整张图按 facing 旋转，
##   所以刀 / 弓 / 激光共用同一套 支点 / 对齐角 / 甩幅 参数
## - 真素材优先：res://assets/pixel_mod/weapons/weapon_<type>.png
##   丢图即接管，支点用 WeaponSprite.CFG 里的 pivot_uv / muzzle_uv 覆盖
## - 配色与 src/weapons/data/*.tres 的 icon_color 一致（刀=品红 / 弓=金木 / 激光=青）：
##   挥砍弧光、HUD 武器文本、飘字、手持模型四处同一个颜色，换色只改 tres
## ============================================================

## 三个程序化 art id（WeaponSprite.CFG["art"] 用同一串字面量比对）
const ID := "magenta_flame_knife"
const ART_KNIFE := "magenta_flame_knife"
const ART_BOW := "yew_longbow"
const ART_LASER := "arc_laser"

## 刀：32×32，斜置构图（刀柄左下、刀尖右上）
const CANVAS := 32
const HILT := Vector2(5.0, 27.0)
const TIP := Vector2(26.0, 5.0)

## 弓：24×36，弓臂竖直（弓背朝右）、弦在左、握把居中；+X 就是箭飞出的方向
const BOW_CANVAS := Vector2i(24, 36)
const BOW_GRIP := Vector2(15.0, 18.0)
const BOW_MUZZLE := Vector2(17.0, 18.0)

## 激光：32×20，枪身横置、枪管朝右、握把在下；+X 就是光束射出的方向
const LASER_CANVAS := Vector2i(32, 20)
const LASER_GRIP := Vector2(10.0, 16.0)
const LASER_MUZZLE := Vector2(30.0, 10.0)

## 刀配色（品红 · 与 knife.tres 的 icon_color 一致，测试会断言）
const MAGENTA := Color(1.0, 0.30, 0.85)
const MAGENTA_DARK := Color(0.46, 0.06, 0.38)
const MAGENTA_HOT := Color(1.0, 0.88, 0.97)
const GOLD := Color(0.98, 0.78, 0.30)

## 弓配色（金木 · 与 bow.tres 的 icon_color 同色系）
const BOW_WOOD := Color(0.62, 0.44, 0.22)
const BOW_WOOD_DARK := Color(0.34, 0.22, 0.11)
const BOW_WOOD_LIGHT := Color(0.82, 0.62, 0.34)
const BOW_STRING := Color(0.90, 0.88, 0.78)
const BOW_ACCENT := Color(0.95, 0.72, 0.32)   # = bow.tres icon_color

## 激光配色（青 · 与 laser.tres 的 icon_color 一致）
const LASER_CYAN := Color(0.35, 0.90, 1.0)    # = laser.tres icon_color
const LASER_HOT := Color(0.88, 0.99, 1.0)
const LASER_BODY := Color(0.30, 0.36, 0.44)
const LASER_DARK := Color(0.16, 0.19, 0.25)

## 枪口闪光用的软圆点（16×16，WeaponSprite 用 Sprite2D 叠在枪口上）
const FLASH_CANVAS := 16

static var _cache: Dictionary = {}

# ============================================================
# 公共 API
# ============================================================
static func ids() -> Array[String]:
	return [ART_KNIFE, ART_BOW, ART_LASER]

static func has(id: String) -> bool:
	return id == ART_KNIFE or id == ART_BOW or id == ART_LASER

## 通用入口：按 id 取贴图（静态缓存，切枪不会每次重画）
static func texture(id: String) -> Texture2D:
	if _cache.has(id):
		return _cache[id]
	var img: Image = null
	match id:
		ART_KNIFE:
			img = _paint_blade()
		ART_BOW:
			img = _paint_bow()
		ART_LASER:
			img = _paint_laser()
		_:
			return null
	var tex := ImageTexture.create_from_image(img)
	_cache[id] = tex
	return tex

static func blade() -> Texture2D:
	return texture(ART_KNIFE)

static func bow() -> Texture2D:
	return texture(ART_BOW)

static func laser() -> Texture2D:
	return texture(ART_LASER)

## 枪口闪光点（软圆点，白 → 透明径向衰减）
static func flash_dot() -> Texture2D:
	if _cache.has("__flash"):
		return _cache["__flash"]
	var img := Image.create_empty(FLASH_CANVAS, FLASH_CANVAS, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	var c := float(FLASH_CANVAS) * 0.5
	for y in FLASH_CANVAS:
		for x in FLASH_CANVAS:
			var d := Vector2(float(x) + 0.5 - c, float(y) + 0.5 - c).length() / c
			if d >= 1.0:
				continue
			var a := pow(1.0 - d, 1.6)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	var tex := ImageTexture.create_from_image(img)
	_cache["__flash"] = tex
	return tex

## 画布尺寸（弓 / 激光是矩形，刀是正方形）
static func canvas_for(id: String) -> Vector2i:
	match id:
		ART_BOW:
			return BOW_CANVAS
		ART_LASER:
			return LASER_CANVAS
	return Vector2i(CANVAS, CANVAS)

## 支点（握把）UV：WeaponSprite 靠它把纹理原点挪到手上，旋转才是"握在手里"
static func pivot_uv_for(id: String) -> Vector2:
	match id:
		ART_BOW:
			return BOW_GRIP / Vector2(BOW_CANVAS)
		ART_LASER:
			return LASER_GRIP / Vector2(LASER_CANVAS)
	return HILT / float(CANVAS)

## 枪口 / 箭台 UV：出手瞬间的闪光落在这里（刀 = 刀尖）
static func muzzle_uv_for(id: String) -> Vector2:
	match id:
		ART_BOW:
			return BOW_MUZZLE / Vector2(BOW_CANVAS)
		ART_LASER:
			return LASER_MUZZLE / Vector2(LASER_CANVAS)
	return TIP / float(CANVAS)

## 兼容旧调用（刀专用）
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

## 弓：木弓（弓臂 = 二次贝塞尔采样，弦在左、握把居中、金饰收尾）
## 构图朝右 —— 箭从握把右前方（BOW_MUZZLE）飞出去
static func _paint_bow() -> Image:
	var img := Image.create_empty(BOW_CANVAS.x, BOW_CANVAS.y, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	# 1) 弓臂：下弦枕 (6,32) → 控制点 (24,18) → 上弦枕 (6,4)，中点落在 (15,18) = 握把
	var p0 := Vector2(6.0, 32.0)
	var p1 := Vector2(24.0, 18.0)
	var p2 := Vector2(6.0, 4.0)
	var steps := 60
	for i in steps + 1:
		var t := float(i) / float(steps)
		var q := p0 * (1.0 - t) * (1.0 - t) + p1 * 2.0 * (1.0 - t) * t + p2 * t * t
		# 外描边 1px（暗木）→ 内侧交替上木色 / 高光，读作一根有厚度的木弓
		_px(img, int(round(q.x)), int(round(q.y)), BOW_WOOD_DARK)
		if i % 2 == 0:
			_px(img, int(round(q.x)) - 1, int(round(q.y)), BOW_WOOD)
		if i % 6 == 0:
			_px(img, int(round(q.x)) - 2, int(round(q.y)), BOW_WOOD_LIGHT)
	# 2) 弦：两点之间略微往弓腹弯（x 6 → 9 → 6），比直线更像"张着的弦"
	for y in range(4, 33):
		var k := 1.0 - absf(float(y) - 18.0) / 14.0   # 中段弯得最多
		_px(img, 6 + int(round(2.6 * k)), y, BOW_STRING)
	# 3) 握把：深色皮革 + 两道金线（支点 BOW_GRIP 必须落在这里）
	for y in range(15, 22):
		for x in range(13, 17):
			_px(img, x, y, Color(0.26, 0.17, 0.12))
	_px(img, 13, 16, BOW_ACCENT)
	_px(img, 15, 16, BOW_ACCENT)
	_px(img, 13, 20, BOW_ACCENT)
	_px(img, 15, 20, BOW_ACCENT)
	# 4) 弦枕金饰（上下各 2×2）：告诉玩家"这是弓梢"
	for n in [Vector2i(5, 3), Vector2i(5, 31)]:
		_px(img, n.x, n.y, BOW_ACCENT)
		_px(img, n.x + 1, n.y, BOW_ACCENT)
		_px(img, n.x, n.y + 1, BOW_ACCENT.darkened(0.25))
		_px(img, n.x + 1, n.y + 1, BOW_ACCENT.darkened(0.25))
	# 5) 箭台：枪口位置必须不透明（闪光就画在这），顺便当瞄准器
	_px(img, int(BOW_MUZZLE.x), int(BOW_MUZZLE.y), BOW_ACCENT)
	_px(img, int(BOW_MUZZLE.x) + 1, int(BOW_MUZZLE.y), BOW_WOOD_LIGHT)
	return img

## 激光：能量枪（枪身 + 散热鳍 + 青色能量管 + 握把 + 枪口环）
## 构图朝右 —— 光束从 LASER_MUZZLE 射出
static func _paint_laser() -> Image:
	var img := Image.create_empty(LASER_CANVAS.x, LASER_CANVAS.y, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	# 1) 枪身（x 4..20 / y 7..13）：顶面提亮、底面压暗，2px 厚度感
	for y in range(7, 14):
		for x in range(4, 21):
			var c := LASER_BODY
			if y == 7:
				c = LASER_BODY.lightened(0.28)
			elif y == 13:
				c = LASER_DARK
			_px(img, x, y, c)
	# 2) 枪管（x 20..28 / y 9..11）+ 青色能量管（y 10）
	for y in range(9, 12):
		for x in range(20, 28):
			_px(img, x, y, LASER_DARK)
	_px(img, 20, 9, LASER_BODY.lightened(0.2))
	for x in range(21, 28):
		_px(img, x, 10, LASER_CYAN if x < 25 else LASER_HOT)
	# 3) 枪口环：外圈青、中心白热（LASER_MUZZLE 必须不透明）
	for y in range(8, 12):
		_px(img, 28, y, LASER_CYAN)
	_px(img, 29, 9, LASER_CYAN)
	_px(img, 29, 10, LASER_HOT)
	_px(img, int(LASER_MUZZLE.x), int(LASER_MUZZLE.y), LASER_HOT)
	# 4) 散热鳍：枪身上方三片（1px 竖条 + 青尖）
	for x in [12, 15, 18]:
		_px(img, x, 4, LASER_DARK)
		_px(img, x, 5, LASER_DARK)
		_px(img, x, 6, LASER_BODY)
		_px(img, x, 3, LASER_CYAN)
	# 5) 能量仓：下挂青色方块，外框深色
	for y in range(13, 18):
		for x in range(5, 10):
			_px(img, x, y, LASER_DARK)
	for y in range(14, 17):
		for x in range(6, 9):
			_px(img, x, y, LASER_CYAN if y < 16 else LASER_HOT)
	# 6) 握把（x 9..12 / y 13..19）+ 扳机护圈
	for y in range(13, 20):
		for x in range(9, 13):
			_px(img, x, y, LASER_DARK if x > 9 else LASER_BODY)
	_px(img, 10, 16, LASER_BODY.lightened(0.15))  # 支点像素必须不透明
	for x in range(14, 18):
		_px(img, x, 14, LASER_DARK)
	_px(img, 17, 15, LASER_DARK)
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