class_name PickupSpawner
extends Node2D
## ============================================================
## 限时道具生成器（v7.7）
## ------------------------------------------------------------
## · 6~11s 随机间隔；同屏最多 3 个（按 timed_pickups 组计数）
## · 位置：玩家周围 300~540px 环形，夹在竞技场内，避开障碍/商人/玩家
## · 优先刷在镜头外（玩家"绕路发现"），16 次尝试失败后才接受镜头内
## ============================================================

const PICKUP_SCENE := preload("res://scenes/items/timed_pickup.tscn")
const VIEW_MARGIN := 24.0

var player: PlayerUnit = null
var host: Node2D = null
var obstacles_root: Node2D = null
var arena_size := Vector2(2200, 1400)

var _defs: Array = []
var _interval_min := 6.0
var _interval_max := 11.0
var _max_on_field := 3
var _margin := 60.0
var _min_radius := 300.0
var _max_radius := 540.0
var _timer := 3.0

func setup(owner_player: PlayerUnit, pickup_host: Node2D, obstacles: Node2D, arena: Vector2) -> void:
	player = owner_player
	host = pickup_host
	obstacles_root = obstacles
	arena_size = arena
	var cfg := GameData.pickups_config()
	_defs = cfg.get("defs", [])
	var interval: Array = cfg.get("spawn_interval", [6.0, 11.0])
	if interval.size() >= 2:
		_interval_min = maxf(1.0, float(interval[0]))
		_interval_max = maxf(_interval_min, float(interval[1]))
	_max_on_field = maxi(1, int(cfg.get("max_on_field", 3)))
	_margin = float(cfg.get("spawn_margin", 60.0))
	_min_radius = float(cfg.get("spawn_min_radius", 300.0))
	_max_radius = float(cfg.get("spawn_max_radius", 540.0))
	_timer = _interval_min * 0.5   # 开局几秒内先给玩家一个

func _physics_process(delta: float) -> void:
	if _defs.is_empty():
		return
	if player == null or not is_instance_valid(player) or not player.alive:
		return
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = randf_range(_interval_min, _interval_max)
	if _count_on_field() >= _max_on_field:
		return
	_spawn_one()

func _count_on_field() -> int:
	var n := 0
	for node in get_tree().get_nodes_in_group("timed_pickups"):
		if is_instance_valid(node) and not node.is_queued_for_deletion():
			n += 1
	return n

func _spawn_one() -> void:
	var def: Dictionary = _defs[randi() % _defs.size()]
	var item := PICKUP_SCENE.instantiate() as TimedPickup
	if item == null:
		return
	item.setup(def, player)
	var parent: Node = host if host != null and is_instance_valid(host) else get_parent()
	if parent == null:
		item.queue_free()
		return
	parent.add_child(item)
	var p := _pick_point()
	if p == Vector2.INF:
		item.queue_free()
		return
	item.global_position = p

## 返回 Vector2.INF 表示 24 次都没找到空位
func _pick_point() -> Vector2:
	var center := player.global_position
	var half := arena_size * 0.5
	var fallback := Vector2.INF
	for attempt in 24:
		var a := randf() * TAU
		var p := center + Vector2(cos(a), sin(a)) * randf_range(_min_radius, _max_radius)
		p.x = clampf(p.x, -half.x + _margin, half.x - _margin)
		p.y = clampf(p.y, -half.y + _margin, half.y - _margin)
		if not _is_free(p):
			continue
		# 前 16 次只接受镜头外：让道具"藏在路上"，而不是贴脸出现
		if attempt < 16 and _in_view(p):
			if fallback == Vector2.INF:
				fallback = p
			continue
		return p
	return fallback

func _is_free(p: Vector2) -> bool:
	if player != null and is_instance_valid(player):
		if p.distance_to(player.global_position) < 120.0:
			return false
	if obstacles_root != null and is_instance_valid(obstacles_root):
		for o in obstacles_root.get_children():
			if o is Node2D:
				var r := 40.0
				if o.get("radius") != null:
					r = float(o.get("radius"))
				if p.distance_to((o as Node2D).global_position) < r + 50.0:
					return false
	for node in get_tree().get_nodes_in_group("timed_pickups"):
		if node is Node2D and is_instance_valid(node) and p.distance_to((node as Node2D).global_position) < 70.0:
			return false
	# 商人：main.tscn 里固定叫 Merchant，别把道具刷到商店脸上
	var parent := get_parent()
	if parent != null:
		var merchant := parent.get_node_or_null("Merchant") as Node2D
		if merchant != null and p.distance_to(merchant.global_position) < 90.0:
			return false
	return true

func _in_view(p: Vector2) -> bool:
	var cam := get_viewport().get_camera_2d()
	if cam == null:
		return false
	var center := cam.get_screen_center_position()
	var half := get_viewport().get_visible_rect().size * 0.5 / cam.zoom
	half += Vector2(VIEW_MARGIN, VIEW_MARGIN)
	var d := p - center
	return absf(d.x) <= half.x and absf(d.y) <= half.y

func time_to_next() -> float:
	return maxf(0.0, _timer)

func defs_count() -> int:
	return _defs.size()
