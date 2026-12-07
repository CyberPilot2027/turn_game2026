class_name PixelArt
extends RefCounted
## ============================================================
## 程序化像素立绘（v6.0 占位素材方案）
## ------------------------------------------------------------
## - 画布 32×32（双炮机甲 48×48），Image.FORMAT_RGBA8，1px 深色外描边
## - 运行时生成 ImageTexture：不落盘、无 .import、天然适合 NEAREST 放大
## - 真素材到位后：把 PNG 丢进 res://assets/pixel_mod/{enemies,bosses,player}/
##   文件名 = 美术 id（如 blue_drop.png / blue_drop_attack.png），GameData 会
##   优先加载真图；本类只在"没找到贴图"时兜底，无需改一行代码
## - 同一 id+变体只生成一次（静态缓存），同屏 9 种怪共用 18 张贴图
## ============================================================

## 立绘 id → 画布边长。未登记的 id 一律 32
const CANVAS: Dictionary = {
	"blue_drop": 32,
	"egg_turtle": 32,
	"red_bat": 32,
	"purple_frog": 32,
	"yellow_crab": 32,
	"brain_monster": 32,
	"green_zombie": 32,
	"purple_spider": 32,
	"gray_gunner": 32,
	"blue_soldier": 32,
	"frostmourn": 32,
	"mecha_twin": 48,
	"hero": 32,
	# v7.4 四个新 Boss（画布越大，boss 的立绘细节越够用）
	"plague_skull": 40,
	"eye_palm": 40,
	"filth_golem": 48,
	"raging_brain": 36,
}

static var _cache: Dictionary = {}

# ============================================================
# 公共 API
# ============================================================
static func has(id: String) -> bool:
	return CANVAS.has(id)

static func ids() -> Array:
	return CANVAS.keys()

static func canvas_size(id: String) -> int:
	return int(CANVAS.get(id, 32))

## 取立绘贴图；variant = "idle" / "attack"。未知 id 返回 null（调用方回落几何体）
static func texture(id: String, variant: String = "idle") -> Texture2D:
	if not has(id):
		return null
	var key := "%s|%s" % [id, variant]
	if _cache.has(key):
		return _cache[key]
	var img := _build(id, variant)
	if img == null:
		return null
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex

## Mod 挂载 / 换素材后清空，避免拿到旧贴图
static func clear_cache() -> void:
	_cache.clear()

static func _build(id: String, variant: String) -> Image:
	var img := _canvas(canvas_size(id))
	match id:
		"blue_drop":
			_art_blue_drop(img, variant)
		"egg_turtle":
			_art_egg_turtle(img, variant)
		"red_bat":
			_art_red_bat(img, variant)
		"purple_frog":
			_art_purple_frog(img, variant)
		"yellow_crab":
			_art_yellow_crab(img, variant)
		"brain_monster":
			_art_brain_monster(img, variant)
		"green_zombie":
			_art_green_zombie(img, variant)
		"purple_spider":
			_art_purple_spider(img, variant)
		"gray_gunner":
			_art_soldier(img, variant, _GUNNER_PALETTE)
		"blue_soldier":
			_art_soldier(img, variant, _SOLDIER_PALETTE)
		"hero":
			_art_hero(img, variant)
		"frostmourn":
			_art_frostmourn(img, variant)
		"mecha_twin":
			_art_mecha_twin(img, variant)
		"plague_skull":
			_art_plague_skull(img, variant)
		"eye_palm":
			_art_eye_palm(img, variant)
		"filth_golem":
			_art_filth_golem(img, variant)
		"raging_brain":
			_art_raging_brain(img, variant)
		_:
			return null
	return img

# ============================================================
# 绘制基元（全部静态：Image 是引用类型，改的就是原图）
# ============================================================
static func _canvas(size: int) -> Image:
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	return img

## 单像素写入：不透明直接覆盖，半透明做 alpha 混合（阴影 / 光晕要用）
## 注意：不能叫 _set —— 那是 Object 的虚函数，参数签名不符会直接编译失败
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
	var rgb := (Vector3(c.r, c.g, c.b) * c.a
		+ Vector3(dst.r, dst.g, dst.b) * dst.a * (1.0 - c.a)) / out_a
	img.set_pixel(x, y, Color(rgb.x, rgb.y, rgb.z, out_a))

## 以画布竖直中线镜像写入（左右对称的部件用它，避免手抄坐标出错）
static func _sym(img: Image, x: int, y: int, c: Color) -> void:
	_px(img, x, y, c)
	_px(img, img.get_width() - 1 - x, y, c)

static func _rect(img: Image, x0: int, y0: int, x1: int, y1: int, c: Color) -> void:
	for y in range(mini(y0, y1), maxi(y0, y1) + 1):
		for x in range(mini(x0, x1), maxi(x0, x1) + 1):
			_px(img, x, y, c)

## 实心椭圆（rx/ry 为半径）
static func _disc(img: Image, cx: int, cy: int, rx: int, ry: int, c: Color) -> void:
	_disc_grad(img, cx, cy, rx, ry, c, c)

## 纵向渐变实心椭圆：上亮下暗，比平涂更有体积感（像素画也一样）
static func _disc_grad(
	img: Image, cx: int, cy: int, rx: int, ry: int, top: Color, bottom: Color
) -> void:
	if rx <= 0 or ry <= 0:
		return
	var span := float(maxi(1, ry * 2))
	for y in range(cy - ry, cy + ry + 1):
		for x in range(cx - rx, cx + rx + 1):
			var dx := float(x - cx) / float(rx)
			var dy := float(y - cy) / float(ry)
			if dx * dx + dy * dy > 1.0:
				continue
			var t := clampf(float(y - (cy - ry)) / span, 0.0, 1.0)
			_px(img, x, y, top.lerp(bottom, t))

## 椭圆环（1px）
static func _ring(img: Image, cx: int, cy: int, rx: int, ry: int, c: Color) -> void:
	var steps := maxi(24, (rx + ry) * 5)
	for i in steps:
		var a := TAU * float(i) / float(steps)
		_px(img, cx + int(round(cos(a) * float(rx))),
			cy + int(round(sin(a) * float(ry))), c)

## 椭圆环的一段（角度制，屏幕坐标 y 向下）：做嘴 / 反光边
static func _arc(
	img: Image, cx: int, cy: int, rx: int, ry: int,
	from_deg: float, to_deg: float, c: Color
) -> void:
	var steps := maxi(12, int(absf(to_deg - from_deg) * 0.6) + 8)
	for i in steps + 1:
		var t := float(i) / float(steps)
		var a := deg_to_rad(lerpf(from_deg, to_deg, t))
		_px(img, cx + int(round(cos(a) * float(rx))),
			cy + int(round(sin(a) * float(ry))), c)

## Bresenham 直线
static func _line(img: Image, a: Vector2i, b: Vector2i, c: Color) -> void:
	var dx := absi(b.x - a.x)
	var dy := -absi(b.y - a.y)
	var sx := 1 if a.x < b.x else -1
	var sy := 1 if a.y < b.y else -1
	var err := dx + dy
	var x := a.x
	var y := a.y
	while true:
		_px(img, x, y, c)
		if x == b.x and y == b.y:
			break
		var e2 := err * 2
		if e2 >= dy:
			err += dy
			x += sx
		if e2 <= dx:
			err += dx
			y += sy

## 粗线（按半径横向铺 _line，折角处会略方，像素画里正好是"块"）
static func _thick_line(img: Image, a: Vector2i, b: Vector2i, c: Color, w: int = 2) -> void:
	for i in w:
		var off := i - int(w / 2)
		_line(img, a + Vector2i(off, 0), b + Vector2i(off, 0), c)

## 实心三角形（重心坐标判定）
static func _tri(img: Image, a: Vector2, b: Vector2, c: Vector2, col: Color) -> void:
	var area := (b - a).cross(c - a)
	if absf(area) < 0.0001:
		return
	var min_x := maxi(0, int(floor(minf(a.x, minf(b.x, c.x)))))
	var max_x := mini(img.get_width() - 1, int(ceil(maxf(a.x, maxf(b.x, c.x)))))
	var min_y := maxi(0, int(floor(minf(a.y, minf(b.y, c.y)))))
	var max_y := mini(img.get_height() - 1, int(ceil(maxf(a.y, maxf(b.y, c.y)))))
	for y in range(min_y, max_y + 1):
		for x in range(min_x, max_x + 1):
			var p := Vector2(float(x) + 0.5, float(y) + 0.5)
			var w0 := (b - a).cross(p - a) / area
			var w1 := (c - b).cross(p - b) / area
			var w2 := (a - c).cross(p - c) / area
			if (w0 >= 0.0 and w1 >= 0.0 and w2 >= 0.0) \
					or (w0 <= 0.0 and w1 <= 0.0 and w2 <= 0.0):
				_px(img, x, y, col)

## 1px 外描边：只给"透明的邻接像素"上色，不会吃掉眼睛/牙齿等内部对比
static func _outline(img: Image, c: Color) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var edge: Array[Vector2i] = []
	for y in h:
		for x in w:
			if img.get_pixel(x, y).a > 0.5:
				continue
			var near := false
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx: int = x + (d as Vector2i).x
				var ny: int = y + (d as Vector2i).y
				if nx < 0 or ny < 0 or nx >= w or ny >= h:
					continue
				if img.get_pixel(nx, ny).a > 0.5:
					near = true
					break
			if near:
				edge.append(Vector2i(x, y))
	for p in edge:
		img.set_pixel(p.x, p.y, c)

## 蓝眼滴（啃噬者）：水滴身形 + 三只眼，最基础的杂兵
static func _art_blue_drop(img: Image, variant: String) -> void:
	var base := Color8(79, 140, 255)
	var light := Color8(157, 196, 255)
	var dark := Color8(42, 85, 200)
	var white := Color8(255, 255, 255)
	var pupil := Color8(18, 30, 60)
	# 水滴：下圆 + 上锥（三段椭圆收尖，剪影才不像"球"）
	_disc_grad(img, 16, 21, 9, 8, light, dark)
	_disc_grad(img, 16, 14, 6, 5, base.lerp(light, 0.25), base)
	_disc(img, 16, 10, 3, 3, base.lerp(light, 0.18))
	_px(img, 16, 6, light)
	_px(img, 16, 7, light)
	# 左上高光
	_disc(img, 11, 17, 2, 3, light)
	# 三只眼（额眼小）
	_disc(img, 11, 21, 3, 3, white)
	_disc(img, 21, 21, 3, 3, white)
	_disc(img, 16, 12, 2, 2, white)
	_rect(img, 12, 21, 13, 22, pupil)
	_rect(img, 22, 21, 23, 22, pupil)
	_px(img, 16, 12, pupil)
	_px(img, 11, 20, white)
	_px(img, 21, 20, white)
	# 嘴：attack 帧张口
	if variant == "attack":
		_disc(img, 16, 27, 3, 2, pupil)
		_rect(img, 14, 26, 18, 26, dark)
	else:
		_rect(img, 13, 26, 19, 26, dark)
		_px(img, 12, 27, dark)
		_px(img, 20, 27, dark)
	_outline(img, Color8(14, 24, 48))

## 蛋壳龟（重甲兽）：大龟壳 + 前伸小头，慢但硬
static func _art_egg_turtle(img: Image, variant: String) -> void:
	var shell_hi := Color8(150, 226, 128)
	var shell_lo := Color8(63, 143, 74)
	var rim := Color8(190, 240, 168)
	var spot := Color8(44, 110, 56)
	var skin := Color8(198, 240, 168)
	var skin_lo := Color8(111, 191, 106)
	var dark := Color8(20, 42, 25)
	# 龟壳
	_disc_grad(img, 16, 19, 11, 10, shell_hi, shell_lo)
	# 前缘亮边（下半圈）——读成"壳的厚度"
	_arc(img, 16, 19, 10, 9, 25.0, 155.0, rim)
	# 壳斑
	_disc(img, 11, 15, 2, 2, spot)
	_disc(img, 20, 14, 2, 2, spot)
	_disc(img, 13, 22, 3, 2, spot)
	_disc(img, 21, 21, 2, 2, spot)
	# 头（attack 帧前伸得更远）
	var hx := 25 if variant != "attack" else 26
	_disc_grad(img, hx, 23, 4, 4, skin, skin_lo)
	_px(img, hx + 1, 22, dark)
	_px(img, hx + 2, 22, Color8(255, 255, 255))
	if variant == "attack":
		_rect(img, hx + 3, 25, hx + 4, 25, dark)
	# 四条腿 + 尾巴
	_rect(img, 8, 27, 11, 29, Color8(79, 154, 74))
	_rect(img, 20, 27, 23, 29, Color8(79, 154, 74))
	_px(img, 5, 25, skin_lo)
	_px(img, 4, 24, skin_lo)
	_outline(img, Color8(20, 49, 27))

## 红蝠：翼展剪影 + 中央独眼 + 吐舌，跑得最快的小怪
static func _art_red_bat(img: Image, variant: String) -> void:
	var wing := Color8(200, 50, 58)
	var wing_lo := Color8(150, 32, 42)
	var bone := Color8(120, 22, 30)
	var body_hi := Color8(240, 88, 72)
	var body_lo := Color8(180, 40, 44)
	var white := Color8(255, 255, 255)
	var dark := Color8(42, 10, 13)
	var pink := Color8(255, 127, 149)
	# 翅膀：attack 帧上扬，剪影差别一眼能看出
	if variant == "attack":
		_tri(img, Vector2(3, 4), Vector2(14, 12), Vector2(7, 19), wing)
		_tri(img, Vector2(28, 4), Vector2(17, 12), Vector2(24, 19), wing)
	else:
		_tri(img, Vector2(2, 10), Vector2(14, 13), Vector2(9, 24), wing)
		_tri(img, Vector2(29, 10), Vector2(17, 13), Vector2(22, 24), wing)
	# 翼膜分节：让"这是一层膜"读得出来
	_line(img, Vector2i(6, 13), Vector2i(12, 18), bone)
	_line(img, Vector2i(25, 13), Vector2i(19, 18), bone)
	_thick_line(img, Vector2i(4, 11), Vector2i(11, 15), wing_lo, 2)
	_thick_line(img, Vector2i(27, 11), Vector2i(20, 15), wing_lo, 2)
	# 耳朵
	_tri(img, Vector2(11, 5), Vector2(15, 11), Vector2(13, 12), body_hi)
	_tri(img, Vector2(20, 5), Vector2(16, 11), Vector2(18, 12), body_hi)
	# 身体
	_disc_grad(img, 16, 18, 6, 7, body_hi, body_lo)
	# 独眼
	_disc(img, 16, 16, 4, 4, white)
	_disc(img, 16, 16, 2, 2, dark)
	_px(img, 15, 15, white)
	# 獠牙 + 舌头
	_px(img, 14, 22, white)
	_px(img, 18, 22, white)
	var tongue_len := 5 if variant == "attack" else 3
	_rect(img, 15, 23, 17, 22 + tongue_len, pink)
## 紫蛙：大眼 + 弹舌，中速血厚
static func _art_purple_frog(img: Image, variant: String) -> void:
	var hi := Color8(180, 124, 255)
	var lo := Color8(111, 50, 200)
	var belly := Color8(217, 188, 255)
	var white := Color8(255, 255, 255)
	var dark := Color8(36, 16, 64)
	var pink := Color8(255, 127, 176)
	# 身体
	_disc_grad(img, 16, 21, 12, 9, hi, lo)
	# 后腿（撑地，画在身体后）
	_disc(img, 5, 28, 4, 3, lo)
	_disc(img, 26, 28, 4, 3, lo)
	# 肚皮
	_disc(img, 16, 25, 8, 4, belly)
	# 眼睛（凸起）
	_disc(img, 10, 12, 4, 4, lo)
	_disc(img, 22, 12, 4, 4, lo)
	_disc(img, 10, 12, 3, 3, white)
	_disc(img, 22, 12, 3, 3, white)
	_disc(img, 11, 12, 1, 1, dark)
	_disc(img, 23, 12, 1, 1, dark)
	# 鼻孔
	_px(img, 14, 18, dark)
	_px(img, 18, 18, dark)
	# 嘴 + 舌头（attack 帧弹出）
	_line(img, Vector2i(6, 23), Vector2i(11, 25), dark)
	_line(img, Vector2i(11, 25), Vector2i(21, 25), dark)
	_line(img, Vector2i(21, 25), Vector2i(26, 23), dark)
	if variant == "attack":
		_rect(img, 15, 26, 17, 29, pink)
		_px(img, 14, 30, pink)
		_px(img, 18, 30, pink)
	_outline(img, Color8(36, 16, 64))

## 黄蟹：横向剪影 + 双钳，最难缠的坦克杂兵
static func _art_yellow_crab(img: Image, variant: String) -> void:
	var hi := Color8(255, 233, 138)
	var lo := Color8(217, 154, 18)
	var claw := Color8(242, 184, 30)
	var claw_hi := Color8(255, 212, 92)
	var dark := Color8(74, 52, 6)
	var white := Color8(255, 255, 255)
	# 腿（壳后面，先画）
	for i in 3:
		var y := 22 + i * 3
		_line(img, Vector2i(7, y + 2), Vector2i(2, y + 5), lo)
		_line(img, Vector2i(24, y + 2), Vector2i(29, y + 5), lo)
	# 壳
	_disc_grad(img, 16, 19, 12, 8, hi, lo)
	_disc(img, 16, 14, 8, 3, Color8(255, 245, 180))
	# 蟹钳：idle 闭合，attack 张开（两条臂上下分开，中间露空）
	var cy := 15 if variant != "attack" else 14
	if variant == "attack":
		_disc(img, 4, cy - 3, 4, 2, claw_hi)
		_disc(img, 4, cy + 3, 4, 2, claw_hi)
		_disc(img, 27, cy - 3, 4, 2, claw_hi)
		_disc(img, 27, cy + 3, 4, 2, claw_hi)
	else:
		_disc(img, 4, cy, 4, 4, claw)
		_disc(img, 27, cy, 4, 4, claw)
		_line(img, Vector2i(1, cy), Vector2i(7, cy), dark)
		_line(img, Vector2i(24, cy), Vector2i(30, cy), dark)
	# 眼柄 + 眼
	_rect(img, 11, 8, 11, 12, lo)
	_rect(img, 20, 8, 20, 12, lo)
	_disc(img, 11, 7, 2, 2, white)
	_disc(img, 20, 7, 2, 2, white)
	_px(img, 11, 7, dark)
	_px(img, 20, 7, dark)
	# 嘴：上翘的弧度 + attack 帧张开
	if variant == "attack":
		_rect(img, 13, 23, 19, 25, dark)
		_rect(img, 14, 23, 18, 23, Color8(255, 127, 149))
	else:
		_arc(img, 16, 21, 6, 4, 25.0, 155.0, dark)
	_outline(img, Color8(74, 52, 6))

## 脑怪：皱褶脑体 + 触手，远程压制型
static func _art_brain_monster(img: Image, variant: String) -> void:
	var hi := Color8(255, 154, 194)
	var lo := Color8(201, 65, 126)
	var fold := Color8(176, 47, 104)
	var stem := Color8(209, 87, 142)
	var white := Color8(255, 255, 255)
	var dark := Color8(74, 16, 48)
	# 触手（先画，根部随后被脑体压住）
	var spread := 4 if variant == "attack" else 0
	_line(img, Vector2i(10, 22), Vector2i(8 - spread, 30), stem)
	_line(img, Vector2i(14, 23), Vector2i(12 - spread, 31), stem)
	_line(img, Vector2i(18, 23), Vector2i(20 + spread, 31), stem)
	_line(img, Vector2i(22, 22), Vector2i(24 + spread, 30), stem)
	# 脑体
	_disc_grad(img, 16, 13, 10, 8, hi, lo)
	# 脑沟（中缝 + 两侧绕圈，才读成"脑子"而不是"粉色球"）
	_line(img, Vector2i(16, 6), Vector2i(16, 20), fold)
	_arc(img, 11, 13, 4, 6, 250.0, 110.0, fold)
	_arc(img, 22, 13, 4, 6, -70.0, 110.0, fold)
	_arc(img, 16, 8, 5, 3, 200.0, 340.0, fold)
	# 脑干
	_rect(img, 14, 20, 18, 24, stem)
	# 眼睛
	_disc(img, 12, 16, 2, 2, white)
	_disc(img, 20, 16, 2, 2, white)
	_px(img, 12, 16, dark)
	_px(img, 20, 16, dark)
	_outline(img, Color8(74, 16, 48))

## 绿僵（分裂体）：烂眼 + 大嘴，死亡后分裂成小僵尸
static func _art_green_zombie(img: Image, variant: String) -> void:
	var hi := Color8(143, 212, 122)
	var lo := Color8(79, 154, 70)
	var jaw := Color8(111, 187, 90)
	var hair := Color8(47, 90, 40)
	var white := Color8(255, 255, 255)
	var dark := Color8(34, 51, 28)
	var pink := Color8(209, 87, 126)
	# 头发（乱翘几撮，剪影才不是"圆头"）
	_line(img, Vector2i(10, 8), Vector2i(13, 4), hair)
	_line(img, Vector2i(14, 6), Vector2i(16, 3), hair)
	_line(img, Vector2i(19, 5), Vector2i(22, 8), hair)
	_line(img, Vector2i(8, 12), Vector2i(6, 9), hair)
	# 头
	_disc_grad(img, 16, 15, 9, 10, hi, lo)
	# 下颚（attack 帧"脱臼"下垂）
	var drop := 2 if variant == "attack" else 0
	_disc_grad(img, 16, 22 + drop, 7, 5, hi.lerp(jaw, 0.55), jaw)
	# 左眼（有眼白）
	_disc(img, 12, 12, 3, 3, white)
	_disc(img, 13, 12, 1, 1, dark)
	# 右眼（烂掉的 X）
	_line(img, Vector2i(19, 10), Vector2i(22, 13), dark)
	_line(img, Vector2i(22, 10), Vector2i(19, 13), dark)
	# 嘴 + 牙 + 舌
	_rect(img, 10, 19 + drop, 22, 21 + drop, dark)
	for tx in [11, 14, 17, 20]:
		_px(img, tx, 19 + drop, white)
	if variant == "attack":
		_rect(img, 13, 22 + drop, 19, 23 + drop, pink)
	_outline(img, Color8(29, 51, 24))

## 紫蛛：8 条细腿的横向剪影，attack 帧抬起前两对
static func _art_purple_spider(img: Image, variant: String) -> void:
	var hi := Color8(168, 107, 240)
	var lo := Color8(106, 47, 176)
	var leg := Color8(74, 32, 128)
	var white := Color8(255, 255, 255)
	var dark := Color8(42, 20, 64)
	var lift := 3 if variant == "attack" else 0
	_line(img, Vector2i(10, 17), Vector2i(4, 12 - lift), leg)
	_line(img, Vector2i(9, 19), Vector2i(2, 18 - lift), leg)
	_line(img, Vector2i(9, 22), Vector2i(3, 26), leg)
	_line(img, Vector2i(11, 25), Vector2i(7, 30), leg)
	_line(img, Vector2i(21, 17), Vector2i(27, 12 - lift), leg)
	_line(img, Vector2i(22, 19), Vector2i(29, 18 - lift), leg)
	_line(img, Vector2i(22, 22), Vector2i(28, 26), leg)
	_line(img, Vector2i(20, 25), Vector2i(24, 30), leg)
	# 腹部 + 头胸部
	_disc_grad(img, 16, 21, 7, 7, hi, lo)
	_disc_grad(img, 16, 11, 5, 4, hi.lerp(white, 0.15), lo)
	# 5 只眼
	_disc(img, 13, 10, 1, 1, white)
	_disc(img, 19, 10, 1, 1, white)
	_px(img, 16, 8, white)
	_px(img, 15, 12, white)
	_px(img, 17, 12, white)
	# 螯牙
	_px(img, 15, 15, dark)
	_px(img, 17, 15, dark)
	_outline(img, Color8(42, 20, 64))

## 灰枪手 / 蓝战士共用骨架：头盔 → 面罩 → 胸甲 → 枪（attack 帧后坐 + 枪口火光）
const _GUNNER_PALETTE: Dictionary = {
	"helm_hi": Color(0.42, 0.44, 0.50),
	"helm_lo": Color(0.25, 0.27, 0.32),
	"skin": Color(0.85, 0.69, 0.55),
	"visor": Color(0.13, 0.19, 0.24),
	"armor": Color(0.48, 0.51, 0.56),
	"armor_hi": Color(0.60, 0.63, 0.69),
	"belt": Color(0.23, 0.25, 0.30),
	"pants": Color(0.29, 0.31, 0.36),
	"boot": Color(0.18, 0.20, 0.23),
	"gun": Color(0.17, 0.19, 0.22),
	"gun_hi": Color(0.35, 0.38, 0.42),
	"outline": Color(0.06, 0.07, 0.09),
}
const _SOLDIER_PALETTE: Dictionary = {
	"helm_hi": Color(0.25, 0.47, 0.85),
	"helm_lo": Color(0.14, 0.31, 0.66),
	"skin": Color(0.81, 0.90, 1.00),
	"visor": Color(0.44, 0.91, 1.00),
	"armor": Color(0.18, 0.42, 0.82),
	"armor_hi": Color(0.32, 0.56, 0.94),
	"belt": Color(0.11, 0.25, 0.50),
	"pants": Color(0.15, 0.28, 0.55),
	"boot": Color(0.09, 0.16, 0.31),
	"gun": Color(0.17, 0.23, 0.32),
	"gun_hi": Color(0.44, 0.60, 0.82),
	"outline": Color(0.04, 0.09, 0.19),
}
## 玩家：白金甲 + 金盔 + 红羽饰。必须和蓝甲兵（blue_soldier）拉开距离，
## 否则玩家混进杂兵堆里根本找不到自己
const _HERO_PALETTE: Dictionary = {
	"helm_hi": Color(1.00, 0.85, 0.45),
	"helm_lo": Color(0.74, 0.55, 0.16),
	"skin": Color(0.96, 0.90, 0.84),
	"visor": Color(0.55, 1.00, 1.00),
	"armor": Color(0.86, 0.90, 0.98),
	"armor_hi": Color(1.00, 1.00, 1.00),
	"belt": Color(0.62, 0.46, 0.16),
	"pants": Color(0.60, 0.65, 0.75),
	"boot": Color(0.33, 0.36, 0.44),
	"gun": Color(0.52, 0.56, 0.64),
	"gun_hi": Color(0.78, 0.83, 0.92),
	"outline": Color(0.10, 0.12, 0.18),
}

static func _art_soldier(img: Image, variant: String, p: Dictionary) -> void:
	# 腿 + 靴
	_rect(img, 12, 27, 15, 29, p["pants"])
	_rect(img, 17, 27, 20, 29, p["pants"])
	_rect(img, 12, 30, 16, 31, p["boot"])
	_rect(img, 17, 30, 21, 31, p["boot"])
	# 躯干 + 胸甲 + 腰带
	_rect(img, 11, 18, 21, 26, p["armor"])
	_rect(img, 13, 19, 19, 24, p["armor_hi"])
	_rect(img, 11, 25, 21, 26, p["belt"])
	# 后臂
	_rect(img, 9, 19, 11, 24, p["armor"])
	# 头 + 头盔 + 帽檐
	_rect(img, 12, 13, 20, 17, p["skin"])
	_disc_grad(img, 15, 9, 6, 6, p["helm_hi"], p["helm_lo"])
	_rect(img, 9, 12, 22, 12, p["helm_lo"])
	# 面罩 / 眼缝
	_rect(img, 14, 14, 20, 15, p["visor"])
	# 前臂 + 枪（attack 帧后坐 1px）
	var recoil := -1 if variant == "attack" else 0
	_rect(img, 19, 19 + recoil, 23, 21 + recoil, p["armor"])
	_rect(img, 22, 19 + recoil, 28, 21 + recoil, p["gun"])
	_rect(img, 23, 18 + recoil, 27, 18 + recoil, p["gun_hi"])
	_rect(img, 28, 20 + recoil, 30, 20 + recoil, p["gun_hi"])
	if variant == "attack":
		_disc(img, 30, 20, 2, 2, Color8(255, 224, 102))
		_px(img, 31, 20, Color8(255, 246, 179))
	_outline(img, p["outline"])

## 玩家（守夜人）：套用士兵骨架 + 白金配色，再补红羽饰与胸口能量核
static func _art_hero(img: Image, variant: String) -> void:
	_art_soldier(img, variant, _HERO_PALETTE)
	var feather := Color8(232, 72, 92)
	var feather_hi := Color8(255, 150, 162)
	var feather_lo := Color8(168, 36, 52)
	# 红羽饰：attack 帧被后坐的气浪吹得更散（多一撮毛，读者能看出"出手了"）
	_rect(img, 14, 3, 15, 4, feather)
	_px(img, 13, 4, feather_hi)
	_rect(img, 14, 5, 15, 6, feather_lo)
	if variant == "attack":
		_px(img, 16, 2, feather_hi)
		_px(img, 13, 2, feather)
	# 肩甲金边 + 胸口能量核（青蓝，和面罩同色系）
	_rect(img, 11, 18, 21, 18, Color8(240, 200, 96))
	_disc(img, 16, 22, 2, 2, Color8(120, 240, 255))
	_px(img, 16, 22, Color8(255, 255, 255))

## 冰霜骑士（精英）：重甲 + 巨型冰剑，attack 帧斜劈
static func _art_frostmourn(img: Image, variant: String) -> void:
	var cape := Color8(29, 53, 87)
	var steel := Color8(79, 127, 184)
	var steel_hi := Color8(207, 232, 255)
	var glow := Color8(111, 240, 255)
	var gold := Color8(216, 178, 90)
	var dark := Color8(14, 27, 44)
	var white := Color8(240, 252, 255)
	# 披风（背后，下端更宽）
	_rect(img, 8, 13, 10, 24, cape)
	_rect(img, 7, 25, 11, 30, cape)
	# 腿 + 靴
	_rect(img, 12, 27, 15, 30, Color8(51, 81, 122))
	_rect(img, 18, 27, 21, 30, Color8(51, 81, 122))
	_rect(img, 12, 30, 16, 31, dark)
	_rect(img, 18, 30, 22, 31, dark)
	# 躯干 + 胸甲 + 腰带
	_rect(img, 12, 17, 21, 26, steel)
	_rect(img, 14, 18, 19, 23, steel_hi)
	_rect(img, 12, 24, 21, 25, Color8(47, 79, 122))
	# 肩甲
	_disc(img, 11, 17, 3, 3, Color8(127, 182, 232))
	_disc(img, 22, 17, 3, 3, Color8(127, 182, 232))
	# 头盔 + 发光面甲缝
	_disc_grad(img, 16, 11, 6, 6, steel_hi, Color8(127, 182, 232))
	_rect(img, 13, 11, 20, 12, glow)
	_rect(img, 15, 13, 18, 14, Color8(47, 79, 122))
	# 剑：idle 竖握；attack 帧斜劈（刃线压过身体，方向一眼可读）
	if variant == "attack":
		_thick_line(img, Vector2i(20, 26), Vector2i(30, 3), white, 2)
		_thick_line(img, Vector2i(21, 26), Vector2i(31, 4), glow, 1)
		_rect(img, 18, 24, 22, 25, gold)
	else:
		_rect(img, 25, 3, 26, 19, white)
		_rect(img, 25, 3, 25, 19, glow)
		_rect(img, 22, 20, 29, 20, gold)
		_rect(img, 24, 21, 27, 23, Color8(122, 90, 36))
		_px(img, 25, 24, gold)
	_outline(img, dark)

## 双炮机甲（终盘 Boss，48×48）：左蓝炮 / 右橙炮，attack 帧双炮齐发
static func _art_mecha_twin(img: Image, variant: String) -> void:
	var plate := Color8(106, 114, 128)
	var plate_hi := Color8(152, 161, 176)
	var plate_lo := Color8(74, 80, 92)
	var dark := Color8(32, 36, 44)
	var tread := Color8(60, 65, 77)
	var red_hi := Color8(255, 107, 92)
	var red_lo := Color8(184, 40, 31)
	var orange := Color8(217, 122, 30)
	var orange_hi := Color8(255, 168, 67)
	var blue := Color8(47, 107, 208)
	var blue_hi := Color8(79, 139, 255)
	var white := Color8(240, 248, 255)
	# 履带 + 负重轮
	_rect(img, 8, 37, 40, 44, tread)
	for i in 6:
		var x := 10 + i * 5
		_rect(img, x, 39, x + 2, 42, dark)
	_disc(img, 14, 41, 3, 3, dark)
	_disc(img, 24, 41, 3, 3, dark)
	_disc(img, 34, 41, 3, 3, dark)
	# 腰
	_rect(img, 14, 32, 34, 36, plate_lo)
	# 躯干 + 胸甲 + 散热槽
	_rect(img, 13, 19, 35, 33, plate)
	_rect(img, 18, 22, 30, 30, plate_hi)
	for i in 3:
		_rect(img, 20, 23 + i * 2, 28, 23 + i * 2, plate_lo)
	# 头 + 面罩
	_disc_grad(img, 24, 13, 8, 7, red_hi, red_lo)
	_rect(img, 19, 12, 29, 15, dark)
	_rect(img, 20, 13, 28, 14, white if variant == "attack" else orange_hi)
	# 天线
	_line(img, Vector2i(24, 6), Vector2i(24, 2), plate_hi)
	_px(img, 24, 1, red_hi)
	# 左炮（蓝）+ 右炮（橙）；attack 帧炮管后退 2px（后坐）
	var kick := 2 if variant == "attack" else 0
	_disc(img, 13, 26, 3, 3, plate_hi)
	_rect(img, 2, 22, 13, 30, blue)
	_rect(img, 0, 24 - kick, 3, 28 - kick, blue_hi)
	_disc(img, 35, 26, 3, 3, plate_hi)
	_rect(img, 35, 22, 46, 30, orange)
	_rect(img, 45, 24 - kick, 47, 28 - kick, orange_hi)
	# attack：双炮口爆闪
	if variant == "attack":
		_disc(img, 1, 26 - kick, 3, 3, Color8(255, 246, 179))
		_disc(img, 46, 26 - kick, 3, 3, Color8(255, 220, 120))
	_outline(img, Color8(16, 20, 28))




## 瘟疫骷髅（v7.4 Boss）：骨白颅骨 + 病毒绿眼窝，attack 帧张口喷疫
static func _art_plague_skull(img: Image, variant: String) -> void:
	var bone := Color8(226, 224, 198)
	var bone_lo := Color8(166, 166, 138)
	var rot := Color8(126, 214, 92)
	var rot_lo := Color8(58, 92, 44)
	var glow := Color8(196, 255, 132)
	var dark := Color8(24, 30, 22)
	# 颅骨：上亮下暗的椭圆，下颌单独一块（骷髅要靠"分离的下巴"才认得出）
	_disc_grad(img, 20, 16, 12, 11, bone, bone_lo)
	_rect(img, 15, 25, 25, 25, bone_lo)
	_rect(img, 16, 26, 24, 31, bone)
	_rect(img, 16, 28, 24, 28, bone_lo)
	# 眼窝：attack 帧瞳孔放大成一团绿火
	_disc(img, 15, 16, 4, 4, dark)
	_disc(img, 25, 16, 4, 4, dark)
	if variant == "attack":
		_disc(img, 15, 16, 3, 3, glow)
		_disc(img, 25, 16, 3, 3, glow)
		_disc(img, 15, 16, 1, 1, Color8(255, 255, 255))
		_disc(img, 25, 16, 1, 1, Color8(255, 255, 255))
	else:
		_rect(img, 14, 15, 15, 17, rot)
		_rect(img, 25, 15, 26, 17, rot)
	# 鼻腔（倒三角）+ 牙缝
	_tri(img, Vector2(20, 19), Vector2(17.5, 24), Vector2(22.5, 24), dark)
	for x in [17, 19, 21, 23]:
		_px(img, x, 26, bone_lo)
	# 环绕的病毒孢子
	for p in [Vector2i(5, 12), Vector2i(34, 11), Vector2i(7, 27), Vector2i(33, 26)]:
		_disc(img, p.x, p.y, 2, 2, rot_lo)
		_px(img, p.x, p.y, rot)
	# attack：张口 + 疫雾
	if variant == "attack":
		_disc(img, 20, 29, 4, 3, Color8(72, 34, 40))
		_disc(img, 20, 29, 3, 2, glow)
		for p in [Vector2i(12, 35), Vector2i(20, 37), Vector2i(28, 35)]:
			_px(img, p.x, p.y, Color(0.48, 0.84, 0.36, 0.55))
	_outline(img, dark)


## 百目魔掌（v7.4 Boss）：五根手指 + 掌心巨眼，attack 帧瞳孔收缩射出凝视光
static func _art_eye_palm(img: Image, variant: String) -> void:
	var skin := Color8(158, 74, 138)
	var skin_hi := Color8(206, 118, 182)
	var skin_lo := Color8(102, 40, 90)
	var white := Color8(244, 236, 226)
	var iris := Color8(255, 214, 92)
	var glow := Color8(255, 250, 200)
	var pupil := Color8(28, 10, 26)
	# 五根手指（比手掌高，剪影一眼是"手"）
	for i in 5:
		var x := 7 + i * 6
		_rect(img, x, 5, x + 3, 18, skin)
		_rect(img, x, 5, x + 3, 5, skin_hi)
		_px(img, x + 1, 3, skin_hi)
	# 手掌 + 两侧拇指
	_disc_grad(img, 20, 27, 14, 10, skin_hi, skin)
	_rect(img, 3, 20, 7, 27, skin)
	_rect(img, 33, 20, 37, 27, skin)
	# 掌心眼：attack 帧虹膜发光、瞳孔缩小（"盯上了"）
	_disc(img, 20, 27, 8, 7, white)
	if variant == "attack":
		_disc(img, 20, 27, 6, 6, glow)
		_disc(img, 20, 27, 2, 2, pupil)
	else:
		_disc(img, 20, 27, 5, 5, iris)
		_disc(img, 20, 27, 3, 3, pupil)
	_ring(img, 20, 27, 8, 7, skin_lo)
	# 掌缘的小眼睛（百目）
	for p in [Vector2i(11, 22), Vector2i(29, 22), Vector2i(14, 33), Vector2i(26, 33)]:
		_px(img, p.x, p.y, iris)
		if variant == "attack":
			_px(img, p.x - 1, p.y, pupil)
			_px(img, p.x + 1, p.y, pupil)
	_outline(img, Color8(40, 12, 36))


## 腐泥巨怪（v7.4 Boss）：泥块堆成的胖子，attack 帧举拳下砸（"啪"一下才有重量）
static func _art_filth_golem(img: Image, variant: String) -> void:
	var mud := Color8(108, 92, 64)
	var mud_hi := Color8(150, 132, 92)
	var mud_lo := Color8(66, 54, 36)
	var ooze := Color8(122, 196, 96)
	var eye := Color8(255, 226, 120)
	var dark := Color8(30, 24, 18)
	# 下砸：右拳与前半身整体下沉 3px
	var slam := 3 if variant == "attack" else 0
	# 躯干（上亮下暗）+ 左右不对称的泥块
	_disc_grad(img, 24, 30 + slam, 16, 15, mud_hi, mud)
	_rect(img, 12, 34, 20, 41, mud_lo)
	_rect(img, 29, 30, 37, 39, mud)
	_rect(img, 18, 20, 30, 24, mud_hi)
	# 头（融进躯干，无脖子）
	_disc(img, 24, 13 + slam, 10, 8, mud_hi)
	_rect(img, 19, 12 + slam, 22, 14 + slam, eye)
	_rect(img, 26, 12 + slam, 29, 14 + slam, eye)
	_px(img, 20, 13 + slam, dark)
	_px(img, 27, 13 + slam, dark)
	# 双臂 + 拳头：attack 时右拳砸到地面
	_disc(img, 8, 26, 6, 7, mud)
	_disc(img, 40, 26 + slam, 6, 7, mud)
	_disc(img, 6, 34, 5, 5, mud_lo)
	_disc(img, 42, 34 + slam, 5, 5, mud_lo)
	# 泥浆滴落（attack 帧砸出更多）
	_rect(img, 20, 43, 21, 46, ooze)
	_rect(img, 33, 42, 34, 45, ooze)
	if variant == "attack":
		_disc(img, 42, 41, 3, 2, Color(0.55, 0.82, 0.42, 0.65))
		_px(img, 37, 39, ooze)
		_px(img, 46, 38, ooze)
	_outline(img, dark)


## 暴走脑髓（v7.4 Boss）：裸露的双叶大脑 + 触须，attack 帧精神波向外扩散
static func _art_raging_brain(img: Image, variant: String) -> void:
	var brain := Color8(226, 132, 156)
	var brain_hi := Color8(255, 186, 200)
	var brain_lo := Color8(166, 76, 100)
	var vein := Color8(126, 34, 58)
	var eye := Color8(255, 250, 220)
	var pupil := Color8(120, 20, 40)
	var dark := Color8(46, 16, 26)
	# 双叶（左右半球分开画，中间的沟才是"大脑"而不是"粉色球"）
	_disc_grad(img, 13, 14, 9, 8, brain_hi, brain)
	_disc_grad(img, 23, 14, 9, 8, brain_hi, brain)
	_rect(img, 17, 8, 19, 20, brain_lo)
	# 沟回
	_arc(img, 13, 14, 6, 5, 200.0, 340.0, vein)
	_arc(img, 23, 14, 6, 5, 200.0, 340.0, vein)
	_arc(img, 13, 15, 4, 3, 20.0, 160.0, vein)
	# 脑干 + 单眼（凝视 = 攻击预警）
	_disc(img, 18, 22, 5, 5, brain)
	if variant == "attack":
		_disc(img, 18, 22, 4, 4, eye)
		_disc(img, 18, 22, 2, 2, pupil)
	else:
		_disc(img, 18, 22, 3, 3, eye)
		_px(img, 18, 22, pupil)
	# 触须
	_thick_line(img, Vector2i(9, 23), Vector2i(5, 32), brain_lo, 2)
	_thick_line(img, Vector2i(27, 23), Vector2i(31, 32), brain_lo, 2)
	_thick_line(img, Vector2i(18, 27), Vector2i(18, 34), brain_lo, 2)
	# attack：精神波（半透明，不参与描边）
	if variant == "attack":
		_ring(img, 18, 14, 16, 14, Color(1.0, 0.5, 0.62, 0.35))
		_ring(img, 18, 14, 12, 10, Color(1.0, 0.72, 0.78, 0.28))
	_outline(img, dark)

