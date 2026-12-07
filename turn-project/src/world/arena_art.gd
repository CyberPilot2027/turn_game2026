class_name ArenaArt
extends RefCounted
## ============================================================
## 程序化竞技场地砖（v7.6）
## ------------------------------------------------------------
## 为什么要有它：v7.5 只做了 world/background.png 的**钩子**，仓库里没有图，
## 于是游戏里看到的还是 main.gd 里那块纯色矩形 + 网格线。现在改为：
##   真素材 res://assets/pixel_mod/world/background.png（有就用，美术丢图即接管）
##     → 否则用本类生成的 64×64 无缝地砖（预览/替换基准也是这张）
##
## 无缝怎么保证：所有落笔都经过 _plot()，坐标对 64 取模 —— 图形跨边界时
## 会从对边续上，平铺后肉眼找不到接缝（不是把边缘"拉平"那种假无缝）。
##
## 32×16 的错缝砖 + 石纹噪点 + 裂缝 + 少量青苔：比纯色地面更能读出"这是地面"，
## 又不至于抢角色（亮度都压在 0.1~0.16，和 v6 的深蓝底色同一色系）。
## ============================================================

const TILE := 64
const BRICK_W := 32
const BRICK_H := 16
## 固定种子：每次生成一模一样（不然每次启动地砖都变，像素测试也没法断言）
const SEED := 20260708

const BASE := Color(0.075, 0.085, 0.115)
const MORTAR := Color(0.055, 0.062, 0.086)
const BRICK_A := Color(0.118, 0.132, 0.172)
const BRICK_B := Color(0.104, 0.117, 0.156)
const HILIGHT := Color(0.160, 0.178, 0.225)
const CRACK := Color(0.050, 0.057, 0.080)
const MOSS := Color(0.120, 0.215, 0.180)

static var _cache: Texture2D = null

# ============================================================
# 公共 API
# ============================================================
static func tile() -> Texture2D:
	if _cache != null:
		return _cache
	var img := _paint_tile()
	_cache = ImageTexture.create_from_image(img)
	return _cache

static func tile_size() -> int:
	return TILE

## 换色 / 改种子后清缓存（测试与热重载用）
static func clear_cache() -> void:
	_cache = null

# ============================================================
# 绘制
# ============================================================
static func _paint_tile() -> Image:
	var img := Image.create_empty(TILE, TILE, false, Image.FORMAT_RGBA8)
	img.fill(BASE)
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED

	# 1) 错缝砖：每行 16px 高，行内 32px 一块，奇偶行错开 16px
	var rows := TILE / BRICK_H
	var cols := TILE / BRICK_W
	for row in rows:
		var y0 := row * BRICK_H
		var offset := (BRICK_W / 2) if row % 2 == 1 else 0
		for col in cols + 1:
			var x0 := col * BRICK_W + offset
			var shade := rng.randf_range(-0.012, 0.012)
			var fill := (BRICK_A if (row + col) % 2 == 0 else BRICK_B)
			fill = Color(fill.r + shade, fill.g + shade, fill.b + shade, 1.0)
			# 砖面留 1px 灰缝（右边 + 下边），跨边界也会在对边补上
			for dy in BRICK_H - 1:
				for dx in BRICK_W - 1:
					_plot(img, x0 + dx, y0 + dy, fill)
			# 顶端 1px 高光：光从上方来，砖块才有厚度
			for dx in BRICK_W - 1:
				_plot(img, x0 + dx, y0, fill.lerp(HILIGHT, 0.45))
			# 灰缝
			for dy in BRICK_H:
				_plot(img, x0 + BRICK_W - 1, y0 + dy, MORTAR)

	# 2) 石纹噪点：只打亮/压暗 1 级，分布随机但不改像素密度
	for i in 150:
		var x := rng.randi_range(0, TILE - 1)
		var y := rng.randi_range(0, TILE - 1)
		var base := _pixel_at(img, x, y)
		var delta := 0.016 if rng.randf() < 0.5 else -0.016
		_plot(img, x, y, Color(base.r + delta, base.g + delta, base.b + delta, 1.0))

	# 3) 裂缝：每块砖随机一条 3~6px 折线，破掉"全是一样方砖"的呆板
	for i in 6:
		var x := rng.randi_range(0, TILE - 1)
		var y := rng.randi_range(0, TILE - 1)
		var seg := rng.randi_range(3, 6)
		for s in seg:
			_plot(img, x + s, y + (s / 2) % 2, CRACK)
	# 4) 青苔：3~5 个角上的小团（只在缝隙附近，像积在砖缝里）
	for i in 4:
		var cx := rng.randi_range(0, TILE - 1)
		var cy := rng.randi_range(0, TILE - 1)
		if _pixel_at(img, cx, cy) != MORTAR and rng.randf() < 0.6:
			continue
		for _n in rng.randi_range(3, 6):
			_plot(img, cx + rng.randi_range(-2, 2), cy + rng.randi_range(-1, 1), MOSS)
	return img

## 带环绕的写点：坐标超过 64 就从对边续上，平铺才无缝
static func _plot(img: Image, x: int, y: int, c: Color) -> void:
	var px := ((x % TILE) + TILE) % TILE
	var py := ((y % TILE) + TILE) % TILE
	img.set_pixel(px, py, c)

static func _pixel_at(img: Image, x: int, y: int) -> Color:
	var px := ((x % TILE) + TILE) % TILE
	var py := ((y % TILE) + TILE) % TILE
	return img.get_pixel(px, py)