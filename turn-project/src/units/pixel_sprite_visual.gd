class_name PixelSpriteVisual
extends Node2D
## ============================================================
## 像素精灵外观（v6.0）：Node2D + 单个 Sprite2D 子节点
## ------------------------------------------------------------
## 为什么不用 Sprite2D 直接当单位子节点：
##   - 攻击帧 / 呼吸缩放 / 受击白闪 / 狂暴染色要分层叠加，Sprite2D 只有一个
##     modulate 与 scale，容易互相覆盖；套一层 Node2D 后职责清晰：
##       PixelSpriteVisual.scale  → 呼吸
##       Sprite2D.scale           → 体型（sync_scale）
##       Sprite2D.modulate        → 狂暴染色 / 受击白闪
##   - 朝向用 flip_h，不用负 scale —— 负 scale 会让 CollisionShape 之外的东西
##     （血条 / 名字标签不在此节点下，但后续若挂特效）镜像出错。
## - 贴图由 UnitBase 注入（pixel_idle / pixel_attack），来源可能是 Mod 真素材，
##   也可能是 PixelArt 程序化占位图；本类不关心，只负责播放与缩放。
## ============================================================

## 攻击帧显示时长（秒）；实际时长再除以 attack_rate_mult
@export var attack_frame_time: float = 0.14
## 呼吸幅度（±0.8%）：再大就会让 32px 像素图抖动得像故障
@export var breath_amplitude: float = 0.008
## 呼吸频率（rad/s）
@export var breath_speed: float = 2.2
## 体型倍率：让精灵"看上去"比碰撞圈大一点（美术留白），必须显式配置，
## 否则 48px 立绘按半径缩到 0.57× 反而比判定圈还小
@export var art_scale: float = 1.0
## 程序化立绘的原始像素高（0 = 用贴图自身高度；真素材请留 0）
@export var base_pixel_height: float = 0.0
## 立绘本身是否朝左（本工程全部朝右，留字段给 Mod 替换素材时翻转）
@export var art_faces_left: bool = false

var _spr: Sprite2D = null
var _idle_texture: Texture2D = null
var _attack_texture: Texture2D = null
var _attack_left: float = 0.0
var _scale: float = 1.0
var _face_sign: float = 1.0
var _t: float = 0.0
var _enrage_color: Color = Color.WHITE
var _flash_tween: Tween = null

func _ready() -> void:
	if _spr != null:
		return
	_spr = Sprite2D.new()
	_spr.name = "Sprite"
	_spr.centered = true
	# 像素画放大必须最近邻：线性过滤会把 1px 描边糊成灰边
	_spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_spr)

func _process(delta: float) -> void:
	if _spr == null or _spr.texture == null:
		return
	# 攻击帧计时：不用 Tween，攻速倍率变化时直接改剩余时间即可
	if _attack_left > 0.0:
		_attack_left -= delta
		if _attack_left <= 0.0:
			_attack_left = 0.0
			_restore_idle()
	# 呼吸：横向 ×k、纵向 ×(2-k)，保证面积基本不变，读作"呼吸"而不是"抖动"
	_t += delta
	var k := 1.0 + sin(_t * breath_speed) * breath_amplitude
	scale = Vector2(k, 2.0 - k)

# ============================================================
# 对外 API（UnitBase 调用）
# ============================================================
func has_sprite() -> bool:
	return _spr != null and _spr.texture != null

## 注入贴图并立即按当前体型缩放。idle 为空表示该单位没有像素外观（回落几何体）
func bind(idle: Texture2D, attack: Texture2D, height: float, scale_mult: float) -> void:
	_ready()
	_spr.texture = idle
	_idle_texture = idle
	_attack_texture = attack
	base_pixel_height = maxf(0.0, height)
	art_scale = maxf(0.05, scale_mult)
	var unit := get_parent() as UnitBase
	if unit != null:
		sync_scale(unit.body_radius)

## 体型同步：让"立绘高度"= body_radius*2*art_scale。每帧调用也无所谓（纯赋值）
func sync_scale(radius: float) -> void:
	if _spr == null:
		return
	var h := _texture_height()
	if h <= 0.0:
		return
	_scale = (radius * 2.0 / h) * art_scale
	_spr.scale = Vector2(_scale, _scale)

## 立绘顶端相对单位原点的距离（世界像素）：精英/Boss 血条据此上移
func visual_top_offset() -> float:
	return _texture_height() * _scale * 0.5

## 朝向：素材统一朝右，向左走时水平翻转
func set_facing(dir: Vector2) -> void:
	if _spr == null or absf(dir.x) < 0.05:
		return
	_face_sign = -1.0 if dir.x < 0.0 else 1.0
	_spr.flip_h = (dir.x < 0.0) != art_faces_left

func is_attacking() -> bool:
	return _attack_left > 0.0

## 播放攻击帧；缺失攻击帧时只做一次缩放脉冲，保证"出手"有反馈
func play_attack(rate_mult: float = 1.0) -> void:
	if _spr == null or _spr.texture == null:
		return
	if _attack_texture == null:
		_pulse()
		return
	_spr.texture = _attack_texture
	_attack_left = attack_frame_time / clampf(rate_mult, 0.4, 4.0)

## 受击白闪：走 Sprite2D.modulate，父节点 Visual.modulate 留给别的反馈
func flash() -> void:
	if _spr == null:
		return
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_spr.modulate = Color(2.2, 2.2, 2.2)
	_flash_tween = create_tween()
	_flash_tween.tween_property(_spr, "modulate", _enrage_color, 0.16)

## 半血狂暴：整只泛红。只改基准色，不直接抢 modulate（否则会盖掉白闪）
func set_enraged(on: bool) -> void:
	_enrage_color = Color(1.32, 0.58, 0.6) if on else Color.WHITE
	if _spr != null and not is_attacking():
		_spr.modulate = _enrage_color

# ============================================================
# 内部
# ============================================================
func _restore_idle() -> void:
	if _spr != null and _idle_texture != null:
		_spr.texture = _idle_texture

## 没有攻击帧时的出手反馈：朝当前面向顶一下（不改 scale —— 呼吸每帧都会覆写）
func _pulse() -> void:
	if _spr == null:
		return
	var tw := create_tween()
	tw.tween_property(_spr, "position", Vector2(2.5 * _face_sign, 0.0), 0.05)
	tw.tween_property(_spr, "position", Vector2.ZERO, 0.09)

func _texture_height() -> float:
	if base_pixel_height > 0.0:
		return base_pixel_height
	if _spr == null or _spr.texture == null:
		return 0.0
	if _spr.texture is AtlasTexture:
		var at := _spr.texture as AtlasTexture
		if at.region.size.y > 0.0:
			return at.region.size.y
	return float(_spr.texture.get_height())
