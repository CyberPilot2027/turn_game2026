class_name WeaponSprite
extends Node2D
## ============================================================
## 手持武器表现（v6.9：单帧方案）
## ------------------------------------------------------------
## 为什么不是切帧：真素材只有一张单帧大图，没有帧序列可切。
## 单帧靠「旋转 tween + 刀柄支点 + 品红荧光拖尾」就能读出挥砍。
##
## 职责分层（与 PixelSpriteVisual 同一思路）：
##   WeaponSprite.position/rotation → 永远不动（local == 玩家的 local）
##   Sprite2D.position              → 手的位置（面朝左时 x 镜像）
##   Sprite2D.rotation              → 待机角 / 甩动角
##   Sprite2D.offset                → 旋转支点：把纹理原点挪到刀柄
##   Sprite2D.scale.x 取 -s         → 面朝左时整把刀镜像（刀柄仍在原点）
##
## 支点为什么不用固定像素值：offset 的单位是“纹理像素”，且会被 scale 一起
## 缩放；写死 (140,140) 只对某一张裁切图成立。改成
## -(hilt_uv - 0.5) * 纹理尺寸 后，换任何尺寸的图都只要一个 0~1 的 hilt_uv。
##
## 朝向对齐 align_deg：美术里刀尖相对刀柄朝右上 ≈ -46°，要指向“面向”需要
## +46°；面朝左镜像后刀尖在 θ=0 时指向左上 ≈ 134°，同样 +46° 才指向左。
## —— 左右共用同一个 align_deg，不需要第二套角度。
## ============================================================

## 程序化兜底素材的 id（与 WeaponArt.ID 一致；写字面量避开 const 初始化顺序）
const PROC_ART_ID := "magenta_flame_knife"
## 真素材缺失 hilt_uv / tip_uv 时的保守默认值（刀柄左下、刀尖右上）
const DEFAULT_HILT_UV := Vector2(0.10, 0.90)
const DEFAULT_TIP_UV := Vector2(0.90, 0.10)
## 拖尾最多保留的点数（再多只会糊成一团）
const TRAIL_MAX_POINTS := 16

## 每把武器的持握配置；Bow / Laser 本工程没有手持表现，不登记即隐藏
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
		"hand_right": Vector2(18.0, -4.0),
		"hand_left": Vector2(-18.0, -4.0),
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

func _process(delta: float) -> void:
	if not has_visual():
		return
	_update_hand()
	# 待机时朝向跟随玩家；甩刀期间交给 tween，别抢它的 rotation
	if not _swinging:
		_spr.rotation = lerp_angle(_spr.rotation, _rest_angle(), clampf(follow_speed * delta, 0.0, 1.0))
	if _trail_left > 0.0:
		_trail_left -= delta
		_sample_trail()
		if _trail_left <= 0.0:
			_fade_trail()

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

## 贴图解析：真素材优先 → 程序化兜底
static func resolve_texture(weapon_type: String) -> Texture2D:
	var real := mod_texture(weapon_type)
	if real != null:
		return real
	var d: Dictionary = CFG.get(weapon_type, {})
	if d.is_empty():
		return null
	if String(d.get("art", "")) == PROC_ART_ID:
		return WeaponArt.blade()
	return null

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
	# 自动缩放：让刀在世界里长度固定，换多大尺寸的图观感都一致
	var axis := _tip_uv(tex) - _hilt_uv(tex)
	var blade_px := Vector2(axis.x * _tex_size.x, axis.y * _tex_size.y).length()
	_scale = clampf(float(_cfg["world_length"]) / maxf(blade_px, 1.0), 0.004, 4.0)
	# 支点：offset 让纹理原点落在刀柄上（旋转才是“握刀挥”，不是“整把刀转圈飞”）
	_spr.offset = -(_hilt_uv(tex) - Vector2(0.5, 0.5)) * _tex_size
	_spr.rotation = _rest_angle()
	_spr.visible = true
	_update_hand()

func has_visual() -> bool:
	return _spr != null and _spr.visible and _spr.texture != null

func is_swinging() -> bool:
	return _swinging

## 出手：待机角 → 峰值 → 回弹，同时泛品红荧光 + 记拖尾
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
	# 品红荧光：出手一瞬提亮，0.14s 回白（不动 scale —— 那是体型/镜像）
	_spr.modulate = Color(1.30, 0.90, 1.25)
	var glow := create_tween()
	glow.tween_property(_spr, "modulate", Color.WHITE, maxf(0.01, flash_time))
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
	return String(_cfg.get("art", "")) == PROC_ART_ID and tex == WeaponArt.blade()

func _hilt_uv(tex: Texture2D) -> Vector2:
	if _uses_procedural(tex):
		return WeaponArt.hilt_uv()
	return _uv_from_cfg("hilt_uv", DEFAULT_HILT_UV)

func _tip_uv(tex: Texture2D) -> Vector2:
	if _uses_procedural(tex):
		return WeaponArt.tip_uv()
	return _uv_from_cfg("tip_uv", DEFAULT_TIP_UV)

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