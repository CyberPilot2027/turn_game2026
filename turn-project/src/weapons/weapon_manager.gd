class_name WeaponManager
extends Node
## ============================================================
## 武器管理器（挂在玩家身上）
## 左键：朝鼠标方向攻击；右键 / Q：循环切换 刀 → 弓 → 激光
## 激光 hold_to_fire = true，按住左键连发；切枪立即就绪
## ============================================================

signal weapon_changed(weapon: WeaponData)

const WEAPONS: Array[WeaponData] = [
	preload("res://src/weapons/data/knife.tres"),
	preload("res://src/weapons/data/bow.tres"),
	preload("res://src/weapons/data/laser.tres"),
]

var current_index: int = 0

var _cooldown: float = 0.0
var _is_firing: bool = false

@onready var player: PlayerUnit = get_parent() as PlayerUnit
@onready var melee: MeleeWeapon = get_node_or_null("MeleeWeapon")
@onready var bow: BowWeapon = get_node_or_null("BowWeapon")
@onready var laser: LaserWeapon = get_node_or_null("LaserWeapon")

func _ready() -> void:
	# 子武器只负责判定/表现，玩家引用与伤害换算统一由管理器注入
	if melee != null:
		melee.player = player
	if bow != null:
		bow.player = player
	if laser != null:
		laser.player = player
	weapon_changed.emit(get_current())

func get_current() -> WeaponData:
	return WEAPONS[current_index]

func switch_weapon() -> WeaponData:
	current_index = (current_index + 1) % WEAPONS.size()
	_cooldown = 0.0  # 切枪立即就绪，手感更爽
	_is_firing = false
	var weapon := get_current()
	weapon_changed.emit(weapon)
	if player != null and is_instance_valid(player):
		CombatFx.popup_text(player.get_parent(), player.global_position + Vector2(0, -52.0),
			weapon.display_name, weapon.icon_color)
	SfxManager.play("ui", 0.05, -6.0)
	return weapon

func _unhandled_input(event: InputEvent) -> void:
	if player == null or not is_instance_valid(player) or not player.alive:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_is_firing = mb.pressed
			if mb.pressed:
				try_attack_at(player.get_global_mouse_position())
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			switch_weapon()
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("weapon_switch"):
		switch_weapon()
		get_viewport().set_input_as_handled()

func _physics_process(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	if player == null or not is_instance_valid(player) or not player.alive:
		return
	var cur := get_current()
	# 激光：按住左键连发；弓/刀只在按下瞬间出手
	# 用 Input.is_mouse_button_pressed 兜底：鼠标在 UI 上松开时事件可能收不到
	if cur.hold_to_fire and _is_firing and _cooldown <= 0.0 \
			and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		try_attack_at(player.get_global_mouse_position())

## 朝指定世界坐标攻击（左键 / 激光连发 / 自动化测试都走这里）
func try_attack_at(target_pos: Vector2) -> bool:
	if player == null or not is_instance_valid(player) or not player.alive:
		return false
	if _cooldown > 0.0:
		return false
	var cur := get_current()
	_cooldown = cur.attack_interval
	var origin: Vector2 = player.global_position
	var aim := target_pos - origin
	if aim.length() > 0.01:
		player.facing_angle = aim.angle()
	match cur.weapon_type:
		"Melee":
			if melee != null:
				melee.attack(cur, origin, target_pos)
		"Bow":
			if bow != null:
				bow.attack(cur, origin, target_pos)
		"Laser":
			if laser != null:
				laser.attack(cur, origin, target_pos)
	return true

func cooldown_left() -> float:
	return _cooldown

func is_firing() -> bool:
	return _is_firing
