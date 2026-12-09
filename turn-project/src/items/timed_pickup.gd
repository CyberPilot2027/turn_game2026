class_name TimedPickup
extends Area2D
## ============================================================
## 限时道具（v7.7）
## ------------------------------------------------------------
## 规则：
##   · 放进场景时**不倒数**；第一次进入玩家视野才开始计时
##   · 3.0s（强化）/ 3.5s（回血）后自然消失，无惩罚
##   · 剩余 <1s 闪烁 + 收缩；同名强化只刷新时间，不叠加
##   · 计时用 delta（不是 Time.get_ticks_msec）：暂停时物理帧不走，
##     不会出现"暂停 3 秒回来道具没了"
## 视野判定用 Camera2D.get_screen_center_position()：
##   镜头有 smoothing / limit，直接读 camera.global_position 会偏。
## ============================================================

## 视野外扩余量（像素）：贴边生成的道具也算"看见了"
const VIEW_MARGIN := 32.0
## 没有 Camera2D 时的兜底半径（测试 / 特殊场景）
const FALLBACK_VIEW_DIST := 420.0

var pickup_data: Dictionary = {}
var player: PlayerUnit = null

var _remaining: float = 0.0
var _counting: bool = false
var _consumed: bool = false
var _age: float = 0.0
var _sprite: Sprite2D = null
var _tint: Color = Color.WHITE

## spawner 在 add_child 之前调用；重复调用安全
func setup(data: Dictionary, owner_player: PlayerUnit) -> void:
	pickup_data = data.duplicate(true)
	player = owner_player
	_remaining = float(pickup_data.get("lifetime", 3.0))
	_tint = _resolve_tint()
	_setup_visual()

func _ready() -> void:
	add_to_group("timed_pickups")
	z_index = 7
	body_entered.connect(_on_body_entered)
	if _sprite == null:
		_setup_visual()
	queue_redraw()

func _resolve_tint() -> Color:
	var t: Array = pickup_data.get("tint", [])
	if t.size() >= 3:
		return Color(float(t[0]), float(t[1]), float(t[2]))
	if String(pickup_data.get("kind", "buff")) == "heal":
		return Color(1.0, 0.38, 0.42)
	return Color(1.0, 0.85, 0.4)

## 真素材优先：res://assets/pixel_mod/items/<id>.png → PickupArt 程序化
func _setup_visual() -> void:
	if _sprite != null or pickup_data.is_empty():
		return
	var tex: Texture2D = null
	var rel := String(pickup_data.get("sprite", ""))
	if not rel.is_empty():
		tex = GameData.load_sprite(rel)
	if tex == null:
		tex = PickupArt.texture(String(pickup_data.get("id", "")))
	if tex == null:
		return
	_sprite = Sprite2D.new()
	_sprite.name = "Icon"
	_sprite.texture = tex
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_sprite)

func _physics_process(delta: float) -> void:
	_age += delta
	if _sprite != null:
		_sprite.position.y = sin(_age * 4.0) * 3.0
	if _consumed or pickup_data.is_empty():
		return
	if not _counting:
		if not in_player_view():
			_update_blink()
			queue_redraw()
			return
		_counting = true   # 一旦开始就持续倒数，离开视野也不暂停
	_remaining = maxf(0.0, _remaining - delta)
	_update_blink()
	queue_redraw()
	if _remaining <= 0.0:
		_consumed = true
		queue_free()

func _update_blink() -> void:
	if _sprite == null:
		return
	if _counting and _remaining < 1.0:
		var a := 0.35 + 0.65 * absf(sin(_age * 14.0))
		_sprite.modulate = Color(1.0, 1.0, 1.0, a)
		var s := 0.85 + 0.15 * clampf(_remaining, 0.0, 1.0)
		_sprite.scale = Vector2(s, s)
	else:
		_sprite.modulate = Color.WHITE
		_sprite.scale = Vector2.ONE

func _draw() -> void:
	var pulse := 1.0 + 0.08 * sin(_age * 5.0)
	var c := _tint
	draw_circle(Vector2.ZERO, 19.0 * pulse, Color(c.r, c.g, c.b, 0.08))
	draw_arc(Vector2.ZERO, 17.0 * pulse, 0.0, TAU, 28,
		Color(c.r, c.g, c.b, 0.55), 1.5, true)

## 是否已经在玩家视野内（供倒计时与测试使用）
func in_player_view() -> bool:
	var cam := get_viewport().get_camera_2d()
	if cam != null:
		var center := cam.get_screen_center_position()
		var half := get_viewport().get_visible_rect().size * 0.5 / cam.zoom
		half += Vector2(VIEW_MARGIN, VIEW_MARGIN)
		var d := global_position - center
		return absf(d.x) <= half.x and absf(d.y) <= half.y
	if player != null and is_instance_valid(player):
		return global_position.distance_to(player.global_position) < FALLBACK_VIEW_DIST
	return false

func is_counting() -> bool:
	return _counting

func remaining_left() -> float:
	return maxf(0.0, _remaining)

func _on_body_entered(body: Node) -> void:
	if body is PlayerUnit:
		try_pickup(body as PlayerUnit)

## 拾取入口：返回是否真的生效（便于测试/调试）
func try_pickup(who: PlayerUnit) -> bool:
	if _consumed or pickup_data.is_empty():
		return false
	if who == null or not is_instance_valid(who) or not who.alive:
		return false
	if _remaining <= 0.0:
		return false
	# 还没开始倒数时只允许"人已经在道具上"的情况（等价于已在视野内）
	if not _counting and not in_player_view():
		return false

	var kind := String(pickup_data.get("kind", "buff"))
	if kind == "heal":
		var ratio := float(pickup_data.get("heal_ratio", 0.15))
		var amount := maxi(1, int(round(float(who.max_hp) * ratio)))
		var before := who.current_hp
		who.heal(amount)
		var gained := who.current_hp - before
		CombatFx.popup_text(get_parent(), global_position + Vector2(0, -28.0),
			"+%d" % gained, Color(0.45, 1.0, 0.55))
		CombatFx.heal_burst(get_parent(), global_position, Color(0.45, 1.0, 0.55))
	else:
		if who.weapon_manager != null:
			PickupEffects.apply(who.weapon_manager, pickup_data)
		CombatFx.buff_ring(get_parent(), global_position, _tint)
		CombatFx.popup_text(get_parent(), global_position + Vector2(0, -28.0),
			String(pickup_data.get("name", "")), _tint)
	SfxManager.play("pickup", 0.06, -6.0)
	_consumed = true
	queue_free()
	return true
