class_name CombatFx
extends RefCounted
## 战斗表现工具：伤害数字 / 斩击弧 / 死亡粒子
## 全部程序化生成，无美术资源依赖

const DAMAGE_SCENE := preload("res://scenes/fx/damage_number.tscn")
const SLASH_SCENE := preload("res://scenes/fx/slash.tscn")
const HIT_SPARK_SCRIPT := preload("res://src/fx/hit_spark_fx.gd")

## 飘出伤害数字（is_crit 时更大更黄）
static func damage_number(host: Node, world_pos: Vector2, amount: int, is_crit: bool = false) -> void:
	if host == null or not is_instance_valid(host):
		return
	var n := DAMAGE_SCENE.instantiate()
	host.add_child(n)
	n.global_position = world_pos
	n.setup_damage(amount, is_crit)

## 飘出文本（金币、提示等）
static func popup_text(host: Node, world_pos: Vector2, content: String, color: Color) -> void:
	if host == null or not is_instance_valid(host):
		return
	var n := DAMAGE_SCENE.instantiate()
	host.add_child(n)
	n.global_position = world_pos
	n.setup_text(content, color)

## 近战斩击弧（angle 为中心角，radius 为弧长；v7.1 起可传 alpha 画"落空弱弧"）
static func slash(host: Node, world_pos: Vector2, angle: float, radius: float, color: Color,
		alpha: float = 1.0) -> void:
	if host == null or not is_instance_valid(host):
		return
	var s := SLASH_SCENE.instantiate()
	host.add_child(s)
	s.global_position = world_pos
	s.setup(angle, radius, color, alpha)

## 扇形弧光：判定回放专用 —— 中心角 / 半角 / 半径 全部由判定结果给出
## 调用方不传"猜出来的值"，因此不会出现"弧扫到敌人却没伤害"
static func slash_arc(host: Node, world_pos: Vector2, center_angle: float, half_arc: float,
		radius: float, color: Color, alpha: float = 1.0) -> void:
	if host == null or not is_instance_valid(host):
		return
	var s := SLASH_SCENE.instantiate()
	host.add_child(s)
	s.global_position = world_pos
	s.setup_arc(center_angle, half_arc, radius, color, alpha)

## 命中火花：位置必须是真实受击点；没打中就不该有
static func hit_spark(host: Node, world_pos: Vector2, color: Color) -> void:
	if host == null or not is_instance_valid(host):
		return
	var fx: Node2D = HIT_SPARK_SCRIPT.new()
	host.add_child(fx)
	fx.global_position = world_pos
	fx.setup(color)

## 死亡迸散粒子
static func death_burst(host: Node, world_pos: Vector2, color: Color, radius: float) -> void:
	if host == null or not is_instance_valid(host):
		return
	var p := CPUParticles2D.new()
	p.amount = 14
	p.lifetime = 0.5
	p.one_shot = true
	p.explosiveness = 0.95
	p.direction = Vector2.UP
	p.spread = 180.0
	p.initial_velocity_min = 50.0
	p.initial_velocity_max = 170.0
	p.gravity = Vector2.ZERO
	p.damping_min = 70.0
	p.damping_max = 140.0
	p.scale_amount_min = maxf(1.5, radius * 0.12)
	p.scale_amount_max = maxf(3.0, radius * 0.24)
	p.color = color.lightened(0.2)
	host.add_child(p)
	p.global_position = world_pos
	p.emitting = true
	host.get_tree().create_timer(0.9).timeout.connect(p.queue_free)
