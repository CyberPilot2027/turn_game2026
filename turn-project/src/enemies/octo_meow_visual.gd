class_name OctoMeowVisual
extends Node2D
## ============================================================
## 章鱼喵外观（v5.2）：idle 4 帧 + attack 5 帧，双动画通道
## - PNG 优先：res://assets/bosses/octo_meow/{frame_1..4,attack_1..5}.png
##   九个文件全部存在时使用美术帧（Piskel 补图后丢进去即可，无需改代码）
## - 兜底：素材缺失时运行时用 Image 生成 128×128 程序化帧。
##   工程约定"零外部素材"，headless 测试也必须能播动画，故必须双通道。
## - 伤害由帧事件驱动：attack 播到 DAMAGE_FRAME（attack_2）时回调一次。
##   不要用 timer：帧率/动画速度变化时会与画面脱节。
## ============================================================

const FRAME_PATHS: Array[String] = [
	"res://assets/bosses/octo_meow/frame_1.png",
	"res://assets/bosses/octo_meow/frame_2.png",
	"res://assets/bosses/octo_meow/frame_3.png",
	"res://assets/bosses/octo_meow/frame_4.png",
]
const ATTACK_FRAME_PATHS: Array[String] = [
	"res://assets/bosses/octo_meow/attack_1.png",
	"res://assets/bosses/octo_meow/attack_2.png",
	"res://assets/bosses/octo_meow/attack_3.png",
	"res://assets/bosses/octo_meow/attack_4.png",
	"res://assets/bosses/octo_meow/attack_5.png",
]

const IDLE_SPEED := 5.0
const ATTACK_SPEED := 12.0
## 伤害结算帧索引（0 起）：attack_2 = 触须伸展到位的第 2 帧
const DAMAGE_FRAME := 1

## 程序化帧尺寸：128×128 才装得下"前扑 + 触须全展"的帧（112 仍会切掉触须尖）
const FRAME_SIZE := 128
## 超采样倍数：几何体逐像素画在 2× 画布上，最后 LANCZOS 缩回 128。
## 不做超采样，Boss 放大到 2 倍以上时边缘全是台阶（v5.3 美化重点）。
const SUPERSAMPLE := 2
## 身体椭圆半径（像素）。sync_scale 用它把"身体"对齐到碰撞圈；
## 若按整帧缩放，身体只占帧的 42/128，Boss 的判定圈会比看上去大一圈。
const BODY_R_PX := 21.0
## 身体中心必须在帧正中（64,64）：AnimatedSprite2D 居中锚定，
## 且 flip_h 是绕节点原点镜像的 —— 身体偏一点，转身时整只 Boss 会横跳。
const BODY_CENTER := Vector2(64.0, 64.0)
## 内容距身体中心的最大半径（px），用于把血条顶到精灵上方（含猫耳尖）
const CONTENT_RADIUS_PX := 40.0
const TENTACLE_COUNT := 4
const TENTACLE_LEN := 24.0
## 外侧两条更长、内侧两条更短 —— 等长等角度会读成"蜘蛛腿"
const TENTACLE_LEN_SCALE := [1.12, 0.94, 0.94, 1.12]
## 触须根部/尖端宽度与描边厚度（描边是 4 条触须不糊成一团的关键）
const TENTACLE_W_ROOT := 7.0
const TENTACLE_W_TIP := 1.9
const TENTACLE_OUTLINE_PX := 1.8
## 4 条触须的基准角（弧度，+X 为 0）：整组偏向"前下方"，读成垂下来的腕足，
## 而不是绕身体一圈的放射刺（v5.3 美化：等分整圈会变成海星）
## 注：不能用 PackedFloat32Array 作 const（不是常量表达式，会编译失败）
const TENTACLE_ANGLES := [-0.10, 0.40, 0.90, 1.32]

const BODY_COLOR := Color(1.0, 0.42, 0.50)
const BODY_OUTLINE := Color(0.55, 0.12, 0.20)
const BODY_HIGHLIGHT := Color(1.0, 0.72, 0.78)
const EYE_COLOR := Color(0.14, 0.06, 0.12)
const EYE_WHITE := Color(1.0, 0.96, 0.95)

## 受光渐变的两端：亮面朝左上、暗面朝右下（比"纯色 + 一个高光斑"立体得多）
const BODY_SHADE_HI := Color(1.0, 0.60, 0.66)
const BODY_SHADE_LO := Color(0.83, 0.26, 0.36)
## 轮廓反光（上缘一道细亮边，和深色背景拉开层次）
const RIM := Color(1.0, 0.88, 0.92)
## 触须从根部到尖端做渐变：全平涂会糊成一整块色斑
const TENTACLE_ROOT := Color(0.90, 0.30, 0.40)
const TENTACLE_TIP := Color(1.0, 0.56, 0.62)
const WHISKER := Color(0.58, 0.18, 0.26, 0.90)
const BLUSH := Color(1.0, 0.38, 0.48, 0.30)

@onready var anim: AnimatedSprite2D = $Anim

## 结算回调：由攻击逻辑注入，每次攻击只触发一次
var on_damage_frame: Callable = Callable()

func _ready() -> void:
	anim.sprite_frames = _build_frames()
	# 程序化帧是"几何体 + LANCZOS 缩小"，放大绘制时用线性过滤才顺滑；
	# 一旦换成 Piskel 美术帧就保持工程默认过滤，别把像素画糊掉。
	if not _has_png_frames():
		anim.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	anim.play("idle")
	anim.frame_changed.connect(_on_frame_changed)
	anim.animation_finished.connect(_on_animation_finished)

## 九张 PNG 帧是否齐全（缺一张就会整组改用程序化帧）
func _has_png_frames() -> bool:
	for path in FRAME_PATHS:
		if not ResourceLoader.exists(path):
			return false
	for path in ATTACK_FRAME_PATHS:
		if not ResourceLoader.exists(path):
			return false
	return true

# ============================================================
# 动画控制（对外 API）
# ============================================================
## 播放攻击动画；speed_mult = 宿主 attack_rate_mult（狂暴后动画也跟着变快）
func play_attack(damage_callback: Callable, speed_mult: float = 1.0) -> void:
	on_damage_frame = damage_callback
	anim.speed_scale = clampf(speed_mult, 0.2, 4.0)
	anim.play("attack")
	anim.set_frame_and_progress(0, 0.0)

func is_attacking() -> bool:
	return anim != null and anim.animation == &"attack" and anim.is_playing()

## 体型同步：程序化帧固定 128px，按"身体半径"而非整帧缩放，
## 使画面上的身体直径 = 碰撞直径（否则判定圈看起来比 Boss 大一倍）
func sync_scale(radius: float) -> void:
	if anim == null:
		return
	anim.scale = Vector2.ONE * (radius / BODY_R_PX)

## 精灵内容相对节点原点的最大上探距离（px，已含缩放）：血条据此上移
func visual_top_offset() -> float:
	if anim == null:
		return 0.0
	return CONTENT_RADIUS_PX * anim.scale.y

## 朝向：素材统一朝右，向左时水平翻转
func sync_facing(dir: Vector2) -> void:
	if anim == null or absf(dir.x) < 0.001:
		return
	anim.flip_h = dir.x < 0.0

## 半血狂暴：整只 Boss 泛红。走子精灵的 modulate，
## 父节点 Visual 的 modulate 留给 UnitBase 的受击白闪，两套反馈互不覆盖。
func set_enraged(on: bool) -> void:
	if anim == null:
		return
	anim.modulate = Color(1.32, 0.58, 0.62) if on else Color.WHITE

# ============================================================
# 帧事件
# ============================================================
func _on_frame_changed() -> void:
	if anim.animation != &"attack" or anim.frame != DAMAGE_FRAME:
		return
	if not on_damage_frame.is_valid():
		return
	var cb := on_damage_frame
	on_damage_frame = Callable()
	cb.call()

func _on_animation_finished() -> void:
	if anim.animation != &"attack":
		return
	on_damage_frame = Callable()
	anim.speed_scale = 1.0
	anim.play("idle")

# ============================================================
# 帧资源构建：PNG 优先，缺失则整组程序化生成
# ============================================================
## 帧表缓存：程序化帧逐像素生成较贵，同一次运行里所有章鱼喵共用一份
static var _shared_frames: SpriteFrames = null

func _build_frames() -> SpriteFrames:
	if _shared_frames != null:
		return _shared_frames
	var frames := SpriteFrames.new()

	frames.add_animation("idle")
	frames.set_animation_speed("idle", IDLE_SPEED)
	frames.set_animation_loop("idle", true)
	for tex in _resolve_textures(FRAME_PATHS, false):
		frames.add_frame("idle", tex)

	frames.add_animation("attack")
	frames.set_animation_speed("attack", ATTACK_SPEED)
	frames.set_animation_loop("attack", false)
	for tex in _resolve_textures(ATTACK_FRAME_PATHS, true):
		frames.add_frame("attack", tex)

	if frames.has_animation("default"):
		frames.remove_animation("default")
	_shared_frames = frames
	return frames

## 整组判定：只要有一张缺图就整组程序化（混用会导致姿势/尺寸错位）
func _resolve_textures(paths: Array[String], is_attack: bool) -> Array:
	var loaded: Array = []
	for path in paths:
		if not ResourceLoader.exists(path):
			loaded.clear()
			break
		var tex := load(path) as Texture2D
		if tex == null:
			loaded.clear()
			break
		loaded.append(tex)
	if loaded.size() == paths.size():
		return loaded
	var generated: Array = []
	for i in paths.size():
		generated.append(_make_texture(is_attack, i))
	return generated


# ============================================================
# 程序化帧（128×128 / 朝右）：红粉椭圆身体 + 猫耳 + 双眼 + 4 条带描边触须
# idle   ：呼吸缩放 1.00→1.02→1.00→0.97，触须轻摆，末帧眨眼
# attack ：后缩 → 前扑（伤害帧）→ 触须最长（外侧分叉）→ 回收 → 归位
# 绘制顺序：触须描边 → 触须填色 → 猫耳 → 身体 → 脸 → 尖端细节
# ============================================================
## 单帧姿态：body=身体缩放 / lean=前冲位移 / reach=触须伸展倍率
## curl=触须卷曲(rad/段) / sway=整体摆动(rad) / lift=上下浮动
func _pose(is_attack: bool, index: int) -> Dictionary:
	if is_attack:
		match index:
			0:
				return {"body": Vector2(1.05, 0.94), "lean": -6.0, "reach": 0.75,
					"curl": 0.45, "sway": 0.0, "lift": 2.0}
			1:
				return {"body": Vector2(0.93, 1.09), "lean": 7.0, "reach": 1.26,
					"curl": 0.08, "sway": 0.0, "lift": 0.0}
			2:
				return {"body": Vector2(0.91, 1.11), "lean": 9.0, "reach": 1.36,
					"curl": -0.06, "sway": 0.0, "lift": -1.0}
			3:
				return {"body": Vector2(1.03, 0.97), "lean": 2.0, "reach": 1.04,
					"curl": 0.26, "sway": 0.0, "lift": 1.0}
		return {"body": Vector2.ONE, "lean": 0.0, "reach": 1.0,
			"curl": 0.04, "sway": 0.0, "lift": 0.0}
	match index:
		1:
			return {"body": Vector2(1.02, 1.02), "lean": 1.5, "reach": 1.06,
				"curl": 0.10, "sway": 0.14, "lift": -1.5}
		3:
			return {"body": Vector2(1.01, 0.97), "lean": -1.5, "reach": 0.94,
				"curl": -0.10, "sway": -0.14, "lift": 1.5}
	return {"body": Vector2.ONE, "lean": 0.0, "reach": 1.0,
		"curl": 0.02, "sway": 0.0, "lift": 0.0}

func _make_texture(is_attack: bool, index: int) -> ImageTexture:
	# 2× 超采样画布 → 最后缩回 128：程序化几何体放大 2 倍以上时，逐像素边缘全是台阶
	var px := FRAME_SIZE * SUPERSAMPLE
	var img := Image.create_empty(px, px, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))

	var pose := _pose(is_attack, index)
	var lean := float(pose["lean"])
	var reach := float(pose["reach"])
	var curl := float(pose["curl"])
	var sway := float(pose["sway"])
	var squash: Vector2 = pose["body"]
	var center := BODY_CENTER + Vector2(lean, float(pose["lift"]))
	# 头略高略窄（章鱼头），才留得出猫耳的空间
	var body_r := Vector2(BODY_R_PX * 0.94, BODY_R_PX * 1.04) * squash

	# ---- 落地阴影：左右对称，flip_h 后不会跑到另一边 ----
	_draw_ellipse(img, center + Vector2(0.0, BODY_R_PX * 0.94),
		Vector2(BODY_R_PX * 0.96, BODY_R_PX * 0.26), Color(0.06, 0.0, 0.03, 0.20))

	# ---- 触须：4 条描边全部画完，再统一填色 ----
	# 逐条"描边+填色"交替画，后画的会把前一条的描边盖掉；四条根部又挨得近，
	# 最终糊成一个实心三角（旧版 Boss 看着像"鱼鳍"就是这个原因）。
	var arms: Array[Dictionary] = []
	for i in TENTACLE_COUNT:
		var a: float = float(TENTACLE_ANGLES[i]) + sway
		# 根部落在身体右侧略偏下的弧线上（"裙摆"），不要压到脸上
		var root := center + Vector2(cos(a) * BODY_R_PX * 0.82,
			sin(a) * BODY_R_PX * 0.74 + 2.0)
		var arm_len := TENTACLE_LEN * reach * float(TENTACLE_LEN_SCALE[i])
		var arm_curl := curl * (1.0 if i % 2 == 0 else 0.72)
		arms.append(_draw_tentacle(img, root, a, arm_len, arm_curl))

	# ---- 猫耳（先画：身体随后盖住耳根，避免接缝）----
	# 耳根压在头顶轮廓线上、只往上方长，露出的三角才够宽；
	# 若把耳根埋进身体里，只剩一条细尖，会读成"天线"。
	# 猫耳：底边 16px、高 15px（底宽≈耳高才像猫耳，13×15 会读成"犄角"）；
	# 耳尖做平头处理，见 _draw_ear
	_draw_ear(img, center + Vector2(-18.0, -21.0), center + Vector2(-2.0, -21.0),
		center + Vector2(-11.5, -36.0))
	_draw_ear(img, center + Vector2(0.0, -21.0), center + Vector2(16.0, -21.0),
		center + Vector2(6.5, -37.0))

	# ---- 身体：描边 → 受光渐变 → 顶部高光 → 上缘反光 ----
	# 描边厚度要和触须的 TENTACLE_OUTLINE_PX 接近，否则身体像"没勾边"
	_draw_ellipse(img, center, body_r * 1.10, BODY_OUTLINE)
	_draw_ellipse_shaded(img, center, body_r, BODY_SHADE_HI, BODY_SHADE_LO,
		Vector2(-0.50, -0.85))
	# 高光画在"头顶正中"：素材会被 flip_h 镜像，偏左的斑点转身时会跳到右边
	_draw_ellipse(img, center + Vector2(0.0, -BODY_R_PX * 0.54) * squash,
		body_r * Vector2(0.34, 0.18),
		Color(BODY_HIGHLIGHT.r, BODY_HIGHLIGHT.g, BODY_HIGHLIGHT.b, 0.34))
	_draw_ellipse_ring(img, center, body_r * 0.99, 1.8, 186.0, 268.0,
		Color(RIM.r, RIM.g, RIM.b, 0.55))

	# ---- 脸：腮红 → 眼睛 → ω 形嘴 → 猫须 ----
	var face := center + Vector2(lean * 0.30, 0.0)
	var blink := 0.55 if (not is_attack and index == 3) else 1.0
	_draw_ellipse(img, face + Vector2(-4.0, 3.2), Vector2(4.2, 2.4), BLUSH)
	_draw_ellipse(img, face + Vector2(15.6, 0.4), Vector2(3.4, 2.0), BLUSH)
	_draw_eye(img, face + Vector2(4.8, -8.0), 1.05, blink)
	_draw_eye(img, face + Vector2(12.2, -3.5), 0.94, blink)
	_draw_cat_mouth(img, face + Vector2(7.2, 5.0))
	_draw_whiskers(img, face, is_attack)

	# ---- 触须尖端吸盘 + attack_3 外侧分叉（强化"张开"剪影）----
	for i in arms.size():
		var arm: Dictionary = arms[i]
		_draw_suckers(img, arm)
		var tip: Vector2 = arm["tip"]
		_draw_ellipse(img, tip, Vector2(1.5, 1.5), BODY_HIGHLIGHT)
		if is_attack and index == 2 and (i == 0 or i == TENTACLE_COUNT - 1):
			# 分叉要"往外张"（上触须更上、下触须更下），往内会戳到头顶；
			# 起点取靠近尖端的那一节，从"半边"岔出去才不会挤在猫耳旁。
			# 必须同时收窄（width_scale 0.58）：只用 10px 长却用根部 6.4px 宽，
			# 画出来是根"香肠"，比没有分叉更难看。
			var pre_tip: Vector2 = arm["pre_tip"]
			var base_angle := float(arm["angle"])
			var fork_angle := clampf(base_angle - 0.40 if i == 0 else base_angle + 0.40,
				-0.95, 0.95)
			_draw_tentacle(img, pre_tip, fork_angle, TENTACLE_LEN * 0.52, curl * 0.5, 0.58)

	# ---- 前扑帧的速度线：让"冲出去"读得出来 ----
	if is_attack and (index == 1 or index == 2):
		for i in 3:
			var y := center.y + float(i - 1) * 7.5
			_draw_tapered(img, Vector2(center.x - 34.0 - float(i) * 3.0, y),
				Vector2(center.x - 17.0, y), 0.4, 1.8,
				Color(1.0, 0.72, 0.78, 0.30))

	img.resize(FRAME_SIZE, FRAME_SIZE, Image.INTERPOLATE_LANCZOS)
	return ImageTexture.create_from_image(img)

# ============================================================
# 绘制基元
# ============================================================
## 触须：4 段折线（带卷曲），先描边后填色。
## 返回 tip / mid / angle，供尖端吸盘和 attack_3 分叉复用。
func _draw_tentacle(
	img: Image, root: Vector2, angle: float, length: float, curl: float,
	width_scale: float = 1.0
) -> Dictionary:
	var segs := 4
	var w_root := TENTACLE_W_ROOT * width_scale
	var w_tip := TENTACLE_W_TIP * width_scale
	var outline := maxf(TENTACLE_OUTLINE_PX * width_scale, 1.2)
	var pts: Array[Vector2] = [root]
	var ws: Array[float] = [w_root]
	var a := angle
	var p := root
	for s in segs:
		a += curl * (1.0 + float(s) * 0.45) / float(segs)
		p += Vector2(length / float(segs), 0.0).rotated(a)
		pts.append(p)
		ws.append(lerpf(w_root, w_tip, float(s + 1) / float(segs)))
	for s in segs:
		_draw_tapered(img, pts[s], pts[s + 1], ws[s] + outline, ws[s + 1] + outline,
			BODY_OUTLINE)
	# 填色按"根深 → 尖浅"逐段渐变，整条平涂会像一根塑料棒
	for s in segs:
		var k := float(s + 1) / float(segs)
		_draw_tapered(img, pts[s], pts[s + 1], ws[s], ws[s + 1],
			TENTACLE_ROOT.lerp(TENTACLE_TIP, k))
	return {
		"tip": pts[segs], "pre_tip": pts[segs - 1], "mid": pts[1], "angle": a,
		"pts": pts,
	}

## 猫耳：平头四边形（耳尖留 3.6px 宽）+ 描边 + 内耳；耳根随后被身体盖住
func _draw_ear(img: Image, a: Vector2, b: Vector2, c: Vector2) -> void:
	var apex_r := c + Vector2(1.8, 0.6)     # 尖头三角形会读成"天线"，故做平
	var apex_l := c + Vector2(-1.8, 0.6)
	var g := (a + b + apex_r + apex_l) / 4.0
	var k := 1.16
	var oa := g + (a - g) * k
	var ob := g + (b - g) * k
	var oc := g + (apex_r - g) * k
	var od := g + (apex_l - g) * k
	_draw_triangle(img, oa, ob, oc, BODY_OUTLINE)
	_draw_triangle(img, oa, oc, od, BODY_OUTLINE)
	_draw_triangle(img, a, b, apex_r, BODY_COLOR)
	_draw_triangle(img, a, apex_r, apex_l, BODY_COLOR)
	var ia := g + (a - g) * 0.55
	var ib := g + (b - g) * 0.55
	var ic := g + (apex_r - g) * 0.70
	var id := g + (apex_l - g) * 0.70
	_draw_triangle(img, ia, ib, ic, BODY_HIGHLIGHT)
	_draw_triangle(img, ia, ic, id, BODY_HIGHLIGHT)

## 实心三角形（重心坐标判定，顺时针/逆时针都吃）
func _draw_triangle(img: Image, a: Vector2, b: Vector2, c: Vector2, color: Color) -> void:
	# 传入坐标一律是 128 逻辑空间，这里统一乘上超采样缩放
	var s := _scale_of(img)
	a *= s
	b *= s
	c *= s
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
				_blend_pixel(img, x, y, color)

## 眼睛：眼眶 → 眼白 → 瞳孔 → 高光；blink < 1 时画成一条闭合线
func _draw_eye(img: Image, c: Vector2, k: float, blink: float) -> void:
	var r := Vector2(3.8, 4.2) * k
	if blink < 1.0:
		# 闭眼：保留压扁的眼白 + 一条横线，否则整张脸只剩两道黑杠，像眉毛
		_draw_ellipse(img, c, Vector2(r.x, r.y * 0.42), EYE_WHITE)
		_draw_ellipse(img, c, Vector2(r.x, 1.1), EYE_COLOR)
		return
	_draw_ellipse(img, c, r * 1.12, EYE_COLOR)
	_draw_ellipse(img, c, r, EYE_WHITE)
	# 瞳孔统一偏右：朝右时两只瞳孔都该往右边看，否则会变成"对眼"。
	# 瞳孔要大（≈0.75 眼径），小了会读成"戴眼镜"，萌感全无
	_draw_ellipse(img, c + Vector2(1.1 * k, 0.2 * k), r * Vector2(0.74, 0.82), EYE_COLOR)
	_draw_ellipse(img, c + Vector2(-0.9 * k, -1.7 * k), Vector2(0.95, 0.95) * k, EYE_WHITE)

## ω 形猫嘴：两个相邻的"∪"（屏幕 y 向下，20°~160° 正好是下半圈）
func _draw_cat_mouth(img: Image, c: Vector2) -> void:
	for sx in [-1.0, 1.0]:
		_draw_ellipse_ring(img, c + Vector2(2.3 * sx, 0.0),
			Vector2(2.5, 2.1), 1.10, 18.0, 162.0, EYE_COLOR)

## 猫须：只画朝向镜头一侧（远侧被脸挡掉，画出来像脸上的划痕），
## is_attack 时下压一点，配合前扑的"嘶"气。
func _draw_whiskers(img: Image, face: Vector2, is_attack: bool) -> void:
	var droop := 1.8 if is_attack else 0.0
	var specs := [
		[Vector2(8.4, 0.4), Vector2(23.5, -4.2)],
		[Vector2(9.0, 4.4), Vector2(25.0, 4.8 + droop)],
		[Vector2(8.4, 8.2), Vector2(22.5, 13.2 + droop)],
	]
	for sp in specs:
		_draw_tapered(img, face + sp[0], face + sp[1], 1.55, 0.45, WHISKER)

## 触须内侧吸盘：每个折点一枚，放大后才看得出"这是章鱼触手"而不是尖刺
func _draw_suckers(img: Image, arm: Dictionary) -> void:
	var pts: Array[Vector2] = arm["pts"]
	var col := Color(BODY_HIGHLIGHT.r, BODY_HIGHLIGHT.g, BODY_HIGHLIGHT.b, 0.70)
	for i in range(2, pts.size()):
		_draw_ellipse(img, pts[i], Vector2(0.95, 0.95), col)

## 超采样缩放：画布宽度 / 逻辑帧宽（1× 时为 1.0，2× 时为 2.0）
func _scale_of(img: Image) -> float:
	return float(img.get_width()) / float(FRAME_SIZE)

func _draw_ellipse(img: Image, center: Vector2, radii: Vector2, color: Color) -> void:
	if radii.x <= 0.0 or radii.y <= 0.0:
		return
	var s := _scale_of(img)
	var c := center * s
	var r := radii * s
	var min_x := maxi(0, int(floor(c.x - r.x)))
	var max_x := mini(img.get_width() - 1, int(ceil(c.x + r.x)))
	var min_y := maxi(0, int(floor(c.y - r.y)))
	var max_y := mini(img.get_height() - 1, int(ceil(c.y + r.y)))
	for y in range(min_y, max_y + 1):
		for x in range(min_x, max_x + 1):
			var d := Vector2((float(x) + 0.5 - c.x) / r.x,
				(float(y) + 0.5 - c.y) / r.y)
			if d.length_squared() <= 1.0:
				_blend_pixel(img, x, y, color)

## 受光渐变椭圆：按"沿光方向的投影"在 hi/lo 之间插值。
## 平涂 + 单个高光斑在放大后会显得很"贴纸"，渐变才有球体感。
func _draw_ellipse_shaded(
	img: Image, center: Vector2, radii: Vector2, hi: Color, lo: Color,
	light: Vector2
) -> void:
	if radii.x <= 0.0 or radii.y <= 0.0:
		return
	var s := _scale_of(img)
	var c := center * s
	var r := radii * s
	var l := light.normalized() if light.length() > 0.001 else Vector2(-0.6, -0.8)
	var min_x := maxi(0, int(floor(c.x - r.x)))
	var max_x := mini(img.get_width() - 1, int(ceil(c.x + r.x)))
	var min_y := maxi(0, int(floor(c.y - r.y)))
	var max_y := mini(img.get_height() - 1, int(ceil(c.y + r.y)))
	for y in range(min_y, max_y + 1):
		for x in range(min_x, max_x + 1):
			var d := Vector2((float(x) + 0.5 - c.x) / r.x,
				(float(y) + 0.5 - c.y) / r.y)
			if d.length_squared() > 1.0:
				continue
			# 投影 -1..1 → 0..1（亮面在光方向一侧），并做一次轻微 gamma 让亮部更大
			var t := clampf(d.dot(l) * 0.5 + 0.5, 0.0, 1.0)
			_blend_pixel(img, x, y, lo.lerp(hi, pow(t, 0.75)))

## 椭圆环的一段（角度用屏幕坐标，y 向下）：做轮廓反光 / ω 形嘴
func _draw_ellipse_ring(
	img: Image, center: Vector2, radii: Vector2, thickness: float,
	from_deg: float, to_deg: float, color: Color
) -> void:
	if radii.x <= 0.0 or radii.y <= 0.0:
		return
	var s := _scale_of(img)
	var c := center * s
	var r := radii * s
	var th := maxf(0.6, thickness * s)
	var mean_r := maxf(0.001, (r.x + r.y) * 0.5)
	var inner := clampf(1.0 - th / mean_r, 0.0, 0.999)
	var a0 := deg_to_rad(from_deg)
	var a1 := deg_to_rad(to_deg)
	var min_x := maxi(0, int(floor(c.x - r.x)))
	var max_x := mini(img.get_width() - 1, int(ceil(c.x + r.x)))
	var min_y := maxi(0, int(floor(c.y - r.y)))
	var max_y := mini(img.get_height() - 1, int(ceil(c.y + r.y)))
	for y in range(min_y, max_y + 1):
		for x in range(min_x, max_x + 1):
			var d := Vector2((float(x) + 0.5 - c.x) / r.x,
				(float(y) + 0.5 - c.y) / r.y)
			var dist := d.length()
			if dist > 1.0 or dist < inner:
				continue
			var ang := d.angle()
			if a1 >= a0:
				if ang < a0 or ang > a1:
					continue
			elif ang > a0 or ang < a1:
				continue
			_blend_pixel(img, x, y, color)

## 锥形线段（宽度 width_a → width_b）：像素级胶囊判定
func _draw_tapered(
	img: Image, a: Vector2, b: Vector2, width_a: float, width_b: float,
	color: Color
) -> void:
	var s := _scale_of(img)
	a *= s
	b *= s
	width_a *= s
	width_b *= s
	var ab := b - a
	var length_sq := ab.length_squared()
	if length_sq <= 0.0001:
		return
	var pad := maxf(width_a, width_b) + 1.0
	var min_x := maxi(0, int(floor(minf(a.x, b.x) - pad)))
	var max_x := mini(img.get_width() - 1, int(ceil(maxf(a.x, b.x) + pad)))
	var min_y := maxi(0, int(floor(minf(a.y, b.y) - pad)))
	var max_y := mini(img.get_height() - 1, int(ceil(maxf(a.y, b.y) + pad)))
	for y in range(min_y, max_y + 1):
		for x in range(min_x, max_x + 1):
			var p := Vector2(float(x) + 0.5, float(y) + 0.5)
			var t := clampf((p - a).dot(ab) / length_sq, 0.0, 1.0)
			var closest := a + ab * t
			var w := lerpf(width_a, width_b, t)
			if p.distance_squared_to(closest) <= w * w:
				_blend_pixel(img, x, y, color)

## 简易 alpha 混合（描边与触须重叠，直接覆盖会出硬边）
func _blend_pixel(img: Image, x: int, y: int, color: Color) -> void:
	if color.a >= 0.999:
		img.set_pixel(x, y, color)
		return
	var dst := img.get_pixel(x, y)
	var out_a := color.a + dst.a * (1.0 - color.a)
	if out_a <= 0.0001:
		return
	var rgb := (Vector3(color.r, color.g, color.b) * color.a
		+ Vector3(dst.r, dst.g, dst.b) * dst.a * (1.0 - color.a)) / out_a
	img.set_pixel(x, y, Color(rgb.x, rgb.y, rgb.z, out_a))
