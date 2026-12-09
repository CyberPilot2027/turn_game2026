class_name WeaponManager
extends Node
## ============================================================
## 武器管理器（挂在玩家身上）
## 左键：朝鼠标方向攻击；右键 / Q：循环切换 刀 → 弓 → 激光
## 激光 hold_to_fire = true，按住左键连发；切枪立即就绪
## F 自动战斗：自动索敌并用当前武器开火，与手中共用同一套冷却
## suppressed = true 时（暂停/结算等）任何入口都不再开火
## ============================================================

signal weapon_changed(weapon: WeaponData)
signal fired(weapon: WeaponData)

const WEAPONS: Array[WeaponData] = [
	preload("res://src/weapons/data/knife.tres"),
	preload("res://src/weapons/data/bow.tres"),
	preload("res://src/weapons/data/laser.tres"),
]

## 由 PlayerUnit.set_auto_battle() 同步（F 键）
var auto_fire: bool = false
## 硬闸：暂停 / 结算 / 未来商店等全屏 UI 打开时置 true
var suppressed: bool = false

var current_index: int = 0

## v7.7 限时道具乘区：由 PickupEffects 从零重算（不做 *= / ÷，避免浮点残留）
## range/damage 只影响武器结算；rate_bonus 与玩家商店攻速相加，互不覆盖
var range_mult: float = 1.0
var damage_mult: float = 1.0
var rate_bonus: float = 0.0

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

func current_range() -> float:
	return get_current().range_length * range_mult

## 武器实际伤害：基础值 → 玩家升级/局外成长 → 道具伤害乘区
## 暴击/吸血仍在 UnitBase.strike() 里结算，这里只放大"基础伤害"
func damage_for(base_damage: float) -> int:
	var base: int = 1
	if player != null and is_instance_valid(player):
		base = player.weapon_damage_for(base_damage)
	else:
		base = maxi(1, int(round(base_damage)))
	return maxi(1, int(round(float(base) * damage_mult)))

## 实际攻击间隔：武器基础间隔 / 玩家攻速倍率（三把武器同时变快）
## 下限 0.06s：防止攻速叠满后一帧内无限次攻击
## v7.7：rate = 商店攻速 + 道具攻速（相加而不是覆盖，到期只减 rate_bonus）
func current_interval() -> float:
	var rate: float = 1.0
	if player != null and is_instance_valid(player):
		rate = player.attack_rate_mult + rate_bonus
	return maxf(0.06, get_current().attack_interval / maxf(0.25, rate))

func switch_weapon() -> WeaponData:
	return select_weapon((current_index + 1) % WEAPONS.size())

func select_weapon(index: int) -> WeaponData:
	if index < 0 or index >= WEAPONS.size():
		return get_current()
	current_index = index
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
	if suppressed:
		_is_firing = false
		return
	if player == null or not is_instance_valid(player) or not player.alive:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_is_firing = mb.pressed
			# 自动战斗时瞄准交给 _auto_fire_tick()，鼠标只负责切枪
			if mb.pressed and not auto_fire:
				try_attack_at(player.get_global_mouse_position())
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			switch_weapon()
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("weapon_switch"):
		switch_weapon()
		get_viewport().set_input_as_handled()

func _physics_process(delta: float) -> void:
	# v7.7 限时道具倒计时：放在 suppressed 之前，战斗中照常走；
	# 暂停时本节点不处理物理帧，自然冻结
	PickupEffects.tick(self, delta)
	_cooldown = maxf(0.0, _cooldown - delta)
	if suppressed or player == null or not is_instance_valid(player) or not player.alive \
			or player.is_shocked():
		return
	# F 自动战斗：自动瞄准最近目标，冷却与手动完全一致
	if auto_fire:
		if _is_firing:
			_is_firing = false
		_auto_fire_tick()
		return
	var cur := get_current()
	# 激光：按住左键连发；弓/刀只在按下瞬间出手
	# 用 Input.is_mouse_button_pressed 兜底：鼠标在 UI 上松开时事件可能收不到
	if cur.hold_to_fire and _is_firing and _cooldown <= 0.0 \
			and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		try_attack_at(player.get_global_mouse_position())

## 自动战斗：目标由 UnitBase 感知（每 0.15s 刷新）提供，射程内才开火
func _auto_fire_tick() -> void:
	if _cooldown > 0.0:
		return
	var t: UnitBase = player.target
	if t == null or not is_instance_valid(t) or not t.alive:
		return
	var to: Vector2 = t.global_position - player.global_position
	# 把目标半径算进来：近战看起来贴脸时不会因为中心点超出射程而空挥
	# v7.2：去掉 0.8 折扣 —— 自动战斗的"能打"必须和 melee_weapon 的真实判定一致
	# （判定是 reach + body_radius，这里少算 20% 就会出现"进了圈却不开火"）
	var reach: float = current_range() + t.body_radius
	if to.length() > reach:
		return
	try_attack_at(t.global_position)

## 朝指定世界坐标攻击（左键 / 激光连发 / F 自动战斗 / 自动化测试都走这里）
func try_attack_at(target_pos: Vector2) -> bool:
	if suppressed:
		return false
	if player == null or not is_instance_valid(player) or not player.alive:
		return false
	# v7.8 感电定身：手动点击 / 自动战斗 / 激光按住连发都走这个入口
	if player.is_shocked():
		return false
	if _cooldown > 0.0:
		return false
	var cur := get_current()
	_cooldown = current_interval()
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
	fired.emit(cur)
	return true

func cooldown_left() -> float:
	return _cooldown

func is_firing() -> bool:
	return _is_firing
