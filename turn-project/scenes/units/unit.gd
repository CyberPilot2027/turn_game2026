class_name Unit
extends Node2D
## 单位基类：血量、自动索敌、攻击冷却、受伤与死亡。
## 战斗全程使用"距离判定"而不是物理碰撞，避免大量单位互推卡位。

enum Team { PLAYER, ENEMY }

signal died(unit: Unit)

@export var team: Team = Team.ENEMY
@export var body_color: Color = Color(0.86, 0.34, 0.34)
@export var body_size: Vector2 = Vector2(26.0, 26.0)
@export var show_health_bar: bool = true

var max_hp: float = 30.0
var current_hp: float = 30.0
var damage: float = 3.0
var attack_interval: float = 1.0
var attack_range: float = 30.0
var move_speed: float = 0.0
var gold_reward: int = 1

var _attack_cd: float = 0.0
var _retarget_cd: float = 0.0
var _target: Node2D = null
var _dead: bool = false

var _body: Polygon2D
var _bar_bg: ColorRect
var _bar_fill: ColorRect
var _hp_label: Label
var _bar_width: float = 38.0
var _flash_tween: Tween


func _ready() -> void:
	_apply_base_stats()
	_build_visuals()
	current_hp = max_hp
	_update_health_bar()


func _process(delta: float) -> void:
	if _dead:
		return
	_attack_cd = maxf(_attack_cd - delta, 0.0)
	_retarget_cd -= delta
	if _retarget_cd <= 0.0:
		_retarget_cd = 0.2
		_target = _find_target()
	_tick(delta)


## 子类在这里设置初始数值，调用时机早于视觉与血条初始化。
func _apply_base_stats() -> void:
	pass


## 子类在这里实现移动与攻击。
func _tick(_delta: float) -> void:
	pass


func is_dead() -> bool:
	return _dead


func _find_target() -> Node2D:
	var group := "enemies" if team == Team.PLAYER else "player"
	var best: Node2D = null
	var best_dist := INF
	for node in get_tree().get_nodes_in_group(group):
		if not is_instance_valid(node):
			continue
		var candidate := node as Node2D
		if candidate == null or candidate.is_queued_for_deletion():
			continue
		if node.get("_dead") == true:
			continue
		var dist := global_position.distance_squared_to(candidate.global_position)
		if dist < best_dist:
			best_dist = dist
			best = candidate
	return best


func can_attack() -> bool:
	return _attack_cd <= 0.0


func attack(_target_unit: Node2D) -> void:
	_attack_cd = attack_interval


func take_damage(amount: float, is_crit: bool = false) -> void:
	if _dead:
		return
	current_hp -= amount
	Events.damage_dealt.emit(
		global_position + Vector2(0.0, -body_size.y * 0.5),
		amount,
		is_crit
	)
	_flash()
	_update_health_bar()
	if current_hp <= 0.0:
		_die()


func _die() -> void:
	_dead = true
	died.emit(self)
	queue_free()


# ---------------------------------------------------------------- 视觉
func _build_visuals() -> void:
	var half := body_size * 0.5
	_body = Polygon2D.new()
	_body.polygon = PackedVector2Array([
		Vector2(-half.x, -half.y),
		Vector2(half.x, -half.y),
		Vector2(half.x, half.y),
		Vector2(-half.x, half.y),
	])
	_body.color = body_color
	add_child(_body)

	if not show_health_bar:
		return

	_bar_width = maxf(body_size.x + 12.0, 36.0)
	var bar_y := -half.y - 12.0

	_bar_bg = ColorRect.new()
	_bar_bg.color = Color(0.07, 0.07, 0.1, 0.85)
	_bar_bg.size = Vector2(_bar_width, 5.0)
	_bar_bg.position = Vector2(-_bar_width * 0.5, bar_y)
	_bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bar_bg)

	_bar_fill = ColorRect.new()
	_bar_fill.color = Color(0.35, 0.85, 0.45)
	_bar_fill.size = Vector2(_bar_width, 5.0)
	_bar_fill.position = _bar_bg.position
	_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bar_fill)

	_hp_label = Label.new()
	_hp_label.text = "0/0"
	_hp_label.position = Vector2(-_bar_width, bar_y - 18.0)
	_hp_label.size = Vector2(_bar_width * 2.0, 16.0)
	_hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hp_label.add_theme_font_size_override("font_size", 11)
	_hp_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.9))
	_hp_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hp_label)


func _update_health_bar() -> void:
	if _bar_fill == null:
		return
	var ratio := clampf(current_hp / maxf(max_hp, 1.0), 0.0, 1.0)
	_bar_fill.size = Vector2(_bar_width * ratio, 5.0)
	_bar_fill.color = Color(0.86, 0.28, 0.3).lerp(Color(0.35, 0.88, 0.45), ratio)
	if _hp_label != null:
		_hp_label.text = "%d/%d" % [ceili(maxf(current_hp, 0.0)), ceili(max_hp)]


func _flash() -> void:
	if _body == null:
		return
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_body.modulate = Color(2.4, 2.4, 2.4)
	_flash_tween = create_tween()
	_flash_tween.tween_property(_body, "modulate", Color.WHITE, 0.14)


## 攻击瞬间的一条短线，作为最低成本的开火反馈。
func _spawn_line(from: Vector2, to: Vector2, color: Color) -> void:
	var line := Line2D.new()
	line.width = 3.0
	line.default_color = color
	line.add_point(from)
	line.add_point(to)
	line.z_index = -1
	var parent := get_parent()
	if parent == null:
		line.queue_free()
		return
	parent.add_child(line)
	var tween := line.create_tween()
	tween.tween_property(line, "modulate:a", 0.0, 0.12)
	tween.finished.connect(line.queue_free)
