class_name PickupArt
extends RefCounted
## ============================================================
## 限时道具程序化图标（v7.7）
## ------------------------------------------------------------
## 32×32、无外部素材依赖。优先级与敌人立绘一致：
##   res://assets/pixel_mod/items/<id>.png（真素材）
##   → 本类的 ImageTexture（占位）
## 真素材到位后无需改代码：GameData.load_sprite() 会先命中 PNG。
## ============================================================

const SIZE := 32

const OUTLINE := Color(0.07, 0.07, 0.10, 1.0)
const GOLD := Color(0.95, 0.78, 0.30, 1.0)
const GOLD_LIGHT := Color(1.0, 0.95, 0.62, 1.0)
const LEATHER := Color(0.38, 0.26, 0.16, 1.0)
const CYAN := Color(0.42, 0.88, 1.0, 1.0)
const CYAN_LIGHT := Color(0.80, 0.98, 1.0, 1.0)
const STEEL := Color(0.86, 0.89, 0.96, 1.0)
const RED := Color(0.90, 0.22, 0.28, 1.0)
const PINK := Color(1.0, 0.72, 0.78, 1.0)

static var _cache: Dictionary = {}

static func ids() -> Array:
	return ["boots", "bolt", "swords", "heart", "big_heart"]

static func texture(id: String) -> Texture2D:
	if _cache.has(id):
		return _cache[id]
	var img := image(id)
	if img == null:
		return null
	var tex := ImageTexture.create_from_image(img)
	_cache[id] = tex
	return tex

static func image(id: String) -> Image:
	var img := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	match id:
		"boots":
			_art_boots(img)
		"bolt":
			_art_bolt(img)
		"swords":
			_art_swords(img)
		"heart":
			_heart(img, false)
		"big_heart":
			_heart(img, true)
		_:
			return null
	return img

static func clear_cache() -> void:
	_cache.clear()

# ------------------------------------------------------------
# 绘制工具
# ------------------------------------------------------------
static func _rect(img: Image, x: int, y: int, w: int, h: int, c: Color) -> void:
	img.fill_rect(Rect2i(x, y, w, h), c)

static func _square(img: Image, cx: int, cy: int, size: int, c: Color) -> void:
	var half := int(size / 2)
	_rect(img, cx - half, cy - half, size, size, c)

static func _line(img: Image, a: Vector2i, b: Vector2i, c: Color, thickness: int) -> void:
	var steps := maxi(absi(b.x - a.x), absi(b.y - a.y))
	for i in steps + 1:
		var t := float(i) / float(maxi(1, steps))
		var p := Vector2(a).lerp(Vector2(b), t)
		_square(img, int(round(p.x)), int(round(p.y)), thickness, c)

# ------------------------------------------------------------
# 图标
# ------------------------------------------------------------
static func _art_boots(img: Image) -> void:
	# 靴筒 + 鞋头 + 鞋底
	_rect(img, 9, 5, 9, 17, OUTLINE)
	_rect(img, 9, 21, 16, 6, OUTLINE)
	_rect(img, 10, 6, 7, 15, GOLD)
	_rect(img, 10, 21, 14, 5, GOLD)
	_rect(img, 10, 25, 14, 2, LEATHER)
	_rect(img, 11, 7, 2, 9, GOLD_LIGHT)
	# 侧翼（速度感）
	_rect(img, 5, 11, 4, 2, CYAN_LIGHT)
	_rect(img, 3, 14, 5, 2, CYAN_LIGHT)
	_rect(img, 6, 17, 3, 2, CYAN)

static func _art_bolt(img: Image) -> void:
	var pts: Array[Vector2i] = [
		Vector2i(19, 3), Vector2i(11, 16), Vector2i(16, 16),
		Vector2i(12, 29), Vector2i(23, 14), Vector2i(18, 14),
		Vector2i(21, 3),
	]
	for i in pts.size() - 1:
		_line(img, pts[i], pts[i + 1], OUTLINE, 5)
	for i in pts.size() - 1:
		_line(img, pts[i], pts[i + 1], CYAN, 3)
	# 高光：左上段
	_line(img, Vector2i(18, 6), Vector2i(13, 14), CYAN_LIGHT, 1)

static func _art_swords(img: Image) -> void:
	# 交叉双剑：外描边 → 剑身 → 护手
	_line(img, Vector2i(7, 26), Vector2i(24, 5), OUTLINE, 5)
	_line(img, Vector2i(25, 26), Vector2i(8, 5), OUTLINE, 5)
	_line(img, Vector2i(7, 26), Vector2i(24, 5), STEEL, 2)
	_line(img, Vector2i(25, 26), Vector2i(8, 5), STEEL, 2)
	# 护手 / 柄
	_line(img, Vector2i(4, 25), Vector2i(11, 25), GOLD, 3)
	_line(img, Vector2i(21, 25), Vector2i(28, 25), GOLD, 3)
	_line(img, Vector2i(6, 29), Vector2i(9, 25), LEATHER, 3)
	_line(img, Vector2i(26, 29), Vector2i(23, 25), LEATHER, 3)
	# 剑尖高光
	_square(img, 24, 5, 2, Color(1, 1, 1, 0.95))

static func _heart(img: Image, big: bool) -> void:
	var r := 7.0 if big else 6.0
	var body := Color(1.0, 0.34, 0.42, 1.0) if big else RED
	var light := Color(1.0, 0.88, 0.90, 1.0) if big else PINK
	# 外描边（半径 +1.4）再填内色，保证 1px 深色边
	_heart_fill(img, r + 1.4, 0.62, OUTLINE)
	_heart_fill(img, r, 0.52, body)
	if big:
		_rect(img, 9, 9, 3, 3, light)
		_rect(img, 10, 8, 1, 1, Color.WHITE)
		_square(img, 24, 7, 2, Color(1, 0.9, 0.65, 0.9))
		_square(img, 26, 11, 1, Color(1, 0.9, 0.65, 0.7))
	else:
		_rect(img, 9, 9, 3, 2, light)

## 心形：两个圆 + 向下收窄的三角
static func _heart_fill(img: Image, r: float, tri_k: float, c: Color) -> void:
	for y in SIZE:
		for x in SIZE:
			var p := Vector2(float(x) + 0.5, float(y) + 0.5)
			var inside := p.distance_to(Vector2(11.5, 13.0)) <= r \
				or p.distance_to(Vector2(20.5, 13.0)) <= r
			if not inside and y >= 17 and y <= 27:
				var half := (27.5 - float(y)) * tri_k * 2.0
				inside = absf(p.x - 16.0) <= half
			if inside:
				img.set_pixel(x, y, c)
