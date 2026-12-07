class_name WeaponSprite
extends Node2D
## ============================================================
## 手持武器表现（v6.9 单帧刀 → v7.6 补齐弓 / 激光）
## ------------------------------------------------------------
## 为什么不是切帧：程序化贴图 / 真素材都只有一张单帧图。单帧靠
## 「旋转 tween + 握把支点 + 枪口闪光（刀另有荧光拖尾）」读出出手：
##   刀   → 向前甩 75°，拖一道品红弧（trail = true）
##   弓   → 向后坐 18°，箭台闪金光（箭本体由 BowWeapon 发射）
##   激光 → 向后坐 10°，枪口闪青光（光束由 LaserFx 画，不重复画）
##
## 职责分层（与 PixelSpriteVisual 同一思路）：
##   WeaponSprite.position/rotation → 永远不动（local == 玩家的 local）
##   Sprite2D.position              → 手的位置（面朝左时 x 镜像）
##   Sprite2D.rotation              → 待机角 / 甩动角
##   Sprite2D.offset                → 旋转支点：把纹理原点挪到握把
##   Sprite2D.scale.x 取 -s         → 面朝左时整把武器镜像（握把仍在原点）
##   MuzzleFlash (Sprite2D)         → 枪口闪光，z_index 压在武器贴图之上
##
## 支点为什么不用固定像素值：offset 的单位是“纹理像素”，且会被 scale 一起
## 缩放；写死 (140,140) 只对某一张裁切图成立。改成
## -(pivot_uv - 0.5) * 纹理尺寸 后，换任何尺寸的图都只要一个 0~1 的 pivot_uv。
##
## 朝向对齐 align_deg：刀在美术里刀尖相对刀柄朝右上 ≈ -46°，要指向“面向”需要
## +46°；面朝左镜像后刀尖在 θ=0 时指向左上 ≈ 134°，同样 +46° 才指向左。
## —— 左右共用同一个 align_deg。弓 / 激光是横着画的（+X 就是指向），align_deg = 0。
## ============================================================

## 真素材缺失 pivot_uv / muzzle_uv 时的保守默认值（握把左下、指向右上）
const DEFAULT_HILT_UV := Vector2(0.10, 0.90)
const DEFAULT_TIP_UV := Vector2(0.90, 0.10)
## 拖尾最多保留的点数（再多只会糊成一团）
const TRAIL_MAX_POINTS := 16
## 下面 CFG 的 trail 开关默认值（弓/激光关掉拖尾）
const DEFAULT_TRAIL := false

## 每把武器的持握配置（v7.6 起刀 / 弓 / 激光三把都有，切哪把就显哪把）
##   paths       —— 真素材候选路径（先查 Mod 目录，再查 assets/weapons/）
##   art         —— 程序化兜底 id（WeaponArt.ART_*）
##   align_deg   —— 贴图里"+X 指向"要补偿的角度（刀画成斜的 → +46°；弓/激光横放 → 0°）
##   rest_deg    —— 待机角（在面向基础上再偏一点，别让武器死贴准星）
##   swing_deg   —— 出手角增量：刀向前甩（正数），弓/激光后坐（负数）
##   pixel_scale —— 世界缩放；0 = 按 world_length / 图上刀长 反算（只有刀用这条）
##   trail       —— 是否记荧光拖尾（激光光束由 LaserFx 负责，别重复画）
##   flash       —— 出手闪光颜色（弓=箭台金 / 激光=枪口青）
const CFG: Dictionary = {
	"Melee": {
		"paths": [
			"res://assets/weapons/weapon_knife.png",
			"res://assets/pixel_mod/weapons/weapon_knife.png",
		],
		"art": "magenta_flame_knife",
		"align_deg": 46.0,
		"rest_deg": -35.0,
		"swing_deg": 75.0,
		"world_length": 40.0,
		"pixel_scale": 0.0,

		"hand_right": Vector2(18.0, -4.0),
		"hand_left": Vector2(-18.0, -4.0),
		"trail": true,
		"flash": Color(0.95, 0.55, 0.92),

		},
	"Bow": {
		"paths": [
			"res://assets/pixel_mod/weapons/weapon_bow.png",
			"res://assets/weapons/weapon_bow.png",
		],
		"art": "yew_longbow",
		"align_deg": 0.0,
		"rest_deg": -12.0,
		"swing_deg": -18.0,
		"world_length": 0.0,
		"pixel_scale": 0.86,
		"hand_right": Vector2(15.0, -2.0),
		"hand_left": Vector2(-15.0, -2.0),
		"trail": false,
		"flash": Color(1.0, 0.84, 0.52),
	},
	"Laser": {
		"paths": [
			"res://assets/pixel_mod/weapons/weapon_laser.png",
			"res://assets/weapons/weapon_laser.png",
		],
		"art": "arc_laser",
		"align_deg": 0.0,
		"rest_deg": -6.0,
		"swing_deg": -10.0,
		"world_length": 0.0,
		"pixel_scale": 0.82,
		"hand_right": Vector2(14.0, 2.0),
		"hand_left": Vector2(-14.0, 2.0),
		"trail": false,
		"flash": Color(0.55, 0.96, 1.0),
	},

}

## 出手甩刀时长（0.08s ≈ 4~5 帧）
@export var swing_time: float = 0.08
## 收刀回弹时长
@export var return_time: float = 0.10
## 出手瞬间的品红荧光时长（别压过受击白闪 0.16s）
@export var flash_time: float = 0.14
## 拖尾保留时长（秒）
@export var trail_time: float = 0.16
## 拖尾线宽（px）
@export var trail_width: float = 7.0
## 待机跟随速度：太小会“人转了刀还赖在原地”
@export var follow_speed: float = 14.0
## 枪口闪光直径（世界像素）：16 与 32px 立绘同屏不抢视线
@export var muzzle_flash_size: float = 16.0

var _type: String = ""
var _cfg: Dictionary = {}
var _spr: Sprite2D = null
var _trail: Line2D = null
var _tw: Tween = null
var _swinging: bool = false
var _trail_left: float = 0.0
var _tex_size: Vector2 = Vector2.ONE
var _scale: float = 1.0
var _align_rad: float = 0.0
var _rest_off_rad: float = 0.0
var _swing_rad: float = 0.0
var _hand_right: Vector2 = Vector2.ZERO
var _hand_left: Vector2 = Vector2.ZERO
## v7.6：这把武器是否记荧光拖尾（只有刀有；弓/激光走枪口闪光）
var _trail_on: bool = false
## v7.6：枪口 / 箭台闪光（独立 Sprite2D：z_index 压在武器贴图之上）
var _flash: Sprite2D = null
var _flash_left: float = 0.0
var _glow_color: Color = Color.WHITE

func _ready() -> void:
	if _spr == null:
		_spr = Sprite2D.new()
		_spr.name = "Sprite"
		_spr.centered = true
		# 像素刀放大必须最近邻；真素材也统一 NEAREST，否则 1px 描边糊成灰边
		_spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_spr.z_index = 4  # 压在人物立绘之上、血条(5) 之下
		_spr.visible = false
		add_child(_spr)
	if _trail == null:
		_trail = Line2D.new()
		_trail.name = "Trail"
		_trail.top_level = true  # 点用世界坐标记录，不吃玩家位移/朝向
		_trail.z_index = 3
		_trail.width = trail_width
		var c := WeaponArt.MAGENTA
		_trail.default_color = Color(c.r, c.g, c.b, 0.55)
		_trail.begin_cap_mode = Line2D.LINE_CAP_ROUND
		_trail.end_cap_mode = Line2D.LINE_CAP_ROUND
		_trail.joint_mode = Line2D.LINE_JOINT_ROUND
		_trail.visible = false
		add_child(_trail)
	if _flash == null:
		# 枪口闪光：独立 Sprite2D 才能压在武器贴图（z=4）之上；
		# 直接 draw_circle 画在本节点上的话会被子节点盖住
		_flash = Sprite2D.new()
		_flash.name = "MuzzleFlash"
		_flash.texture = WeaponArt.flash_dot()
		_flash.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_flash.z_index = 6  # 血条(5) 之上，一闪而过不会挡视野
		_flash.visible = false
		add_child(_flash)

func _process(delta: float) -> void:
	if not has_visual():
		_hide_flash()
		return
	_update_hand()
	# 待机时朝向跟随玩家；甩刀期间交给 tween，别抢它的 rotation
	if not _swinging:
		_spr.rotation = lerp_angle(_spr.rotation, _rest_angle(), clampf(follow_speed * delta, 0.0, 1.0))
	if _trail_left > 0.0 and _trail_on:
		_trail_left -= delta
		_sample_trail()
		if _trail_left <= 0.0:
			_fade_trail()
	_update_flash(delta)

# ============================================================
# 静态解析（测试 / 工具也走这里，保证“看到的”和“断言的”一致）
# ============================================================
static func has_art(weapon_type: String) -> bool:
	return not CFG.get(weapon_type, {}).is_empty()

## 真素材路径（Mod 通道），没有则 null
static func mod_texture(weapon_type: String) -> Texture2D:
	var d: Dictionary = CFG.get(weapon_type, {})
	for p in d.get("paths", []):
		var path := String(p)
		if not ResourceLoader.exists(path):
			continue
		var res: Resource = load(path)
		if res is Texture2D:
			return res as Texture2D
	return null

## 贴图解析：真素材优先 → 程序化兜底（刀 / 弓 / 激光都走 WeaponArt）
static func resolve_texture(weapon_type: String) -> Texture2D:
	var real := mod_texture(weapon_type)
	if real != null:
		return real
	var d: Dictionary = CFG.get(weapon_type, {})
	if d.is_empty():
		return null
	return WeaponArt.texture(String(d.get("art", "")))

# ============================================================
# 对外 API（PlayerUnit 调用）
# ============================================================
## 切枪：显形 + 贴图 + 支点 + 自动缩放，并立刻摆回待机角
func set_weapon(weapon_type: String) -> void:
	_ready()
	_type = weapon_type
	_cfg = CFG.get(weapon_type, {})
	var tex := resolve_texture(weapon_type)
	if _cfg.is_empty() or tex == null:
		_stop_trail()
		_swinging = false
		_spr.visible = false
		_spr.texture = null
		return
	_spr.texture = tex
	_tex_size = tex.get_size()
	_align_rad = deg_to_rad(float(_cfg["align_deg"]))
	_rest_off_rad = deg_to_rad(float(_cfg["rest_deg"]))
	_swing_rad = deg_to_rad(float(_cfg["swing_deg"]))
	_hand_right = _cfg["hand_right"]
	_hand_left = _cfg["hand_left"]
	# v7.6：弓 / 激光没有"刀长"可反算，直接用配置的 pixel_scale；
	# 刀仍按 world_length 反算，换多大尺寸的图手感都不变
	var ps := float(_cfg.get("pixel_scale", 0.0))
	if ps > 0.0:
		_scale = clampf(ps, 0.05, 4.0)
	else:
		var axis := _tip_uv(tex) - _hilt_uv(tex)
		var blade_px := Vector2(axis.x * _tex_size.x, axis.y * _tex_size.y).length()
		_scale = clampf(float(_cfg.get("world_length", 40.0)) / maxf(blade_px, 1.0), 0.004, 4.0)
	# 支点：offset 让纹理原点落在握把上（旋转才是“握在手里”，不是“整把武器转圈飞”）
	_spr.offset = -(_hilt_uv(tex) - Vector2(0.5, 0.5)) * _tex_size
	_spr.rotation = _rest_angle()
	_spr.visible = true
	# 拖尾 / 枪口闪光：每把武器一套（激光的光束另有 LaserFx，不抢它的活）
	_trail_on = bool(_cfg.get("trail", DEFAULT_TRAIL))
	_glow_color = _cfg.get("flash", Color.WHITE)
	if _trail != null:
		_trail.default_color = Color(_glow_color.r, _glow_color.g, _glow_color.b, 0.55)
	if not _trail_on:
		_stop_trail()
	_hide_flash()
	_update_hand()

func has_visual() -> bool:
	return _spr != null and _spr.visible and _spr.texture != null

func is_swinging() -> bool:
	return _swinging

## 出手：待机角 → 峰值 → 回弹（刀=前甩 / 弓=后坐 / 激光=后坐），
## 同时枪口闪光，刀额外记荧光拖尾
func play_attack() -> void:
	if not has_visual():
		return
	if _tw != null and _tw.is_valid():
		_tw.kill()
	var rest := _rest_angle()
	_swinging = true
	_tw = create_tween()
	_tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tw.tween_property(_spr, "rotation", rest + _swing_rad, maxf(0.01, swing_time))
	_tw.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tw.tween_property(_spr, "rotation", rest, maxf(0.01, return_time))
	_tw.finished.connect(_on_swing_done)
	# 武器本色荧光：出手一瞬提亮，0.14s 回白（不动 scale —— 那是体型/镜像）
	_spr.modulate = Color(
		minf(2.0, _glow_color.r * 1.35 + 0.25),
		minf(2.0, _glow_color.g * 1.35 + 0.25),
		minf(2.0, _glow_color.b * 1.35 + 0.25), 1.0)
	var glow := create_tween()
	glow.tween_property(_spr, "modulate", Color.WHITE, maxf(0.01, flash_time))
	# 枪口 / 箭台闪光：三把武器都有一瞬，位置在 WeaponArt 的 muzzle_uv
	_flash_left = maxf(0.02, flash_time)
	if _flash != null:
		_flash.visible = true
		_update_flash(0.0)
	if _trail_on:
		_start_trail()

## 刀尖的世界坐标（拖尾采样 + 测试用）
func trail_tip_position() -> Vector2:
	if _spr == null or _spr.texture == null:
		return Vector2.ZERO
	var local := (_tip_uv(_spr.texture) - _hilt_uv(_spr.texture)) * _tex_size
	return _spr.get_global_transform() * local

func trail_point_count() -> int:
	return 0 if _trail == null else _trail.points.size()

## 测试 / 工具用：拿到底层 Sprite2D
func sprite() -> Sprite2D:
	_ready()
	return _spr

func current_type() -> String:
	return _type

## 当前贴图是否走程序化兜底（真素材时返回 false，支点用 CFG 的 pivot_uv）
func is_procedural() -> bool:
	return _spr != null and _spr.texture != null and _uses_procedural(_spr.texture)

## 枪口 / 箭台的世界坐标（闪光画在这里，测试也断言这里）
func muzzle_position() -> Vector2:
	if _spr == null or _spr.texture == null:
		return global_position
	var local: Vector2 = (_tip_uv(_spr.texture) - _hilt_uv(_spr.texture)) * _tex_size
	return _spr.get_global_transform() * local

## 枪口闪光（测试断言"弓/激光出手有枪口反馈"）
func flash_visible() -> bool:
	return _flash != null and _flash.visible and _flash_left > 0.0

## 出手闪光中心（世界坐标）
func flash_position() -> Vector2:
	if _flash == null:
		return global_position
	return _flash.global_position

## 这把武器是否记荧光拖尾（刀 true / 弓·激光 false）
func trail_enabled() -> bool:
	return _trail_on

# ============================================================
# 内部
# ============================================================
func _on_swing_done() -> void:
	_swinging = false

func _face_angle() -> float:
	var u := get_parent() as UnitBase
	if u != null and is_instance_valid(u):
		return u.facing_angle
	return 0.0

## 面朝左 → -1：整把刀镜像（负 scale 让 offset 一起镜像，刀柄仍在原点）
func _sign() -> float:
	return -1.0 if cos(_face_angle()) < 0.0 else 1.0

func _rest_angle() -> float:
	return _face_angle() + _align_rad + _rest_off_rad

func _update_hand() -> void:
	if _spr == null:
		return
	var s := _sign()
	_spr.position = _hand_left if s < 0.0 else _hand_right
	_spr.scale = Vector2(_scale * s, _scale)

## 枪口闪光：位置跟着枪口走、flash_time 内缩小淡出（不改 _spr.scale —— 那是武器本体）
func _update_flash(delta: float) -> void:
	if _flash == null:
		return
	if _flash_left <= 0.0:
		_hide_flash()
		return
	_flash_left = maxf(0.0, _flash_left - delta)
	if _flash_left <= 0.0:
		_hide_flash()
		return
	var k := clampf(_flash_left / maxf(0.01, flash_time), 0.0, 1.0)
	var size := muzzle_flash_size * (0.55 + 0.45 * k)
	_flash.global_position = muzzle_position()
	_flash.scale = Vector2.ONE * (size / float(WeaponArt.FLASH_CANVAS))
	_flash.modulate = Color(_glow_color.r, _glow_color.g, _glow_color.b, 0.85 * k)
	_flash.visible = true

func _hide_flash() -> void:
	_flash_left = 0.0
	if _flash != null:
		_flash.visible = false

func _start_trail() -> void:
	if _trail == null:
		return
	_trail.points = PackedVector2Array()
	_trail.modulate = Color.WHITE
	_trail.visible = true
	_trail_left = maxf(0.02, trail_time)
	_sample_trail()

func _stop_trail() -> void:
	_trail_left = 0.0
	if _trail == null:
		return
	_trail.points = PackedVector2Array()
	_trail.visible = false
	_trail.modulate = Color.WHITE

func _fade_trail() -> void:
	if _trail == null:
		return
	var tw := create_tween()
	tw.tween_property(_trail, "modulate:a", 0.0, 0.12)
	tw.tween_callback(_stop_trail)

func _sample_trail() -> void:
	if _trail == null:
		return
	var p := trail_tip_position()
	var pts := _trail.points
	if pts.size() > 0 and pts[pts.size() - 1].distance_to(p) < 1.5:
		return
	pts.append(p)
	if pts.size() > TRAIL_MAX_POINTS:
		pts = pts.slice(pts.size() - TRAIL_MAX_POINTS)
	_trail.points = pts

func _uses_procedural(tex: Texture2D) -> bool:
	var art := String(_cfg.get("art", ""))
	if art.is_empty():
		return false
	return tex == WeaponArt.texture(art)

func _hilt_uv(tex: Texture2D) -> Vector2:
	if _uses_procedural(tex):
		return WeaponArt.pivot_uv_for(String(_cfg.get("art", "")))
	return _uv_from_cfg("pivot_uv", DEFAULT_HILT_UV)

func _tip_uv(tex: Texture2D) -> Vector2:
	if _uses_procedural(tex):
		return WeaponArt.muzzle_uv_for(String(_cfg.get("art", "")))
	return _uv_from_cfg("muzzle_uv", DEFAULT_TIP_UV)

func _uv_from_cfg(key: String, fallback: Vector2) -> Vector2:
	var v: Variant = _cfg.get(key, fallback)
	return v if v is Vector2 else fallback

## 当前贴图上刀柄 / 刀尖的 UV（测试据此验证 offset 支点）
func hilt_uv() -> Vector2:
	_ready()
	if _spr == null or _spr.texture == null:
		return Vector2.ZERO
	return _hilt_uv(_spr.texture)

func tip_uv() -> Vector2:
	_ready()
	if _spr == null or _spr.texture == null:
		return Vector2.ZERO
	return _tip_uv(_spr.texture)

## 当前面向下的待机角（测试断言“收刀回位”用，面朝谁就回谁肩上）
func rest_angle() -> float:
	return _rest_angle()