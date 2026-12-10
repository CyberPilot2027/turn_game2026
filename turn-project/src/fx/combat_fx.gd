class_name CombatFx
extends RefCounted
## 战斗表现工具：伤害数字 / 斩击弧 / 死亡粒子
## 全部程序化生成，无美术资源依赖

const DAMAGE_SCENE := preload("res://scenes/fx/damage_number.tscn")
const SLASH_SCENE := preload("res://scenes/fx/slash.tscn")
const HIT_SPARK_SCRIPT := preload("res://src/fx/hit_spark_fx.gd")
const BUFF_RING_SCRIPT := preload("res://src/fx/buff_ring_fx.gd")
const SHOCK_AURA_SCRIPT := preload("res://src/fx/shock_aura_fx.gd")
const ZAP_ARC_SCRIPT := preload("res://src/fx/zap_arc_fx.gd")
const ZAP_CHAIN_SCRIPT := preload("res://src/fx/zap_chain_fx.gd")
const BLAST_RING_SCRIPT := preload("res://src/fx/blast_ring_fx.gd")

## 感电统一色：主目标电弧 / 链电弧 / 光环共用，避免三处颜色漂移
const SHOCK_COLOR := Color(1.0, 0.86, 0.25)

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
## v7.6：scale_mult 给暴击用（金色 + 放大），普通命中保持 1.0
static func hit_spark(host: Node, world_pos: Vector2, color: Color, scale_mult: float = 1.0) -> void:
	if host == null or not is_instance_valid(host):
		return
	var fx: Node2D = HIT_SPARK_SCRIPT.new()
	host.add_child(fx)
	fx.global_position = world_pos
	fx.setup(color, scale_mult)

## v7.7 拾取强化：扩散圆环（位置 = 道具被拾取处）
static func buff_ring(host: Node, world_pos: Vector2, color: Color, radius: float = 90.0) -> void:
	if host == null or not is_instance_valid(host):
		return
	var fx: Node2D = BUFF_RING_SCRIPT.new()
	host.add_child(fx)
	fx.global_position = world_pos
	fx.setup(color, radius)

## v7.9 弓爆裂：暖橙扩散圆环（半径 = 真实溅射半径）
static func blast_ring(host: Node, world_pos: Vector2, color: Color, radius: float) -> void:
	if host == null or not is_instance_valid(host):
		return
	var fx: Node2D = BLAST_RING_SCRIPT.new()
	host.add_child(fx)
	fx.global_position = world_pos
	fx.setup(color, radius)

## v7.8 感电光环：挂在被感电单位身上，duration 与 shock_left 同步
static func shock_aura(host: Node, duration: float, color: Color = SHOCK_COLOR,
		radius: float = 20.0) -> Node2D:
	if host == null or not is_instance_valid(host):
		return null
	var fx: Node2D = SHOCK_AURA_SCRIPT.new()
	host.add_child(fx)
	fx.setup(duration, color, radius)
	return fx

## v7.8 主目标感电的小电弧：位置 = 真实被感电目标
static func zap_arc(host: Node, world_pos: Vector2, color: Color = SHOCK_COLOR) -> void:
	if host == null or not is_instance_valid(host):
		return
	var fx: Node2D = ZAP_ARC_SCRIPT.new()
	host.add_child(fx)
	fx.global_position = world_pos
	fx.setup(color)

## v7.8 感电传导折线：from/to 是真实链跳起止点（世界坐标）
## fx.a / fx.b 存局部坐标，测试可用 host.to_global() 反推，保证"特效=判定回放"
static func zap_chain(host: Node, from_pos: Vector2, to_pos: Vector2,
		color: Color = SHOCK_COLOR) -> void:
	if host == null or not is_instance_valid(host):
		return
	var fx: Node2D = ZAP_CHAIN_SCRIPT.new()
	host.add_child(fx)
	var a := from_pos
	var b := to_pos
	if host is Node2D:
		var host_2d := host as Node2D
		a = host_2d.to_local(from_pos)
		b = host_2d.to_local(to_pos)
	fx.setup(a, b, color)

## v7.7 回血：绿色上浮粒子（数字由调用方用 popup_text 输出）
static func heal_burst(host: Node, world_pos: Vector2, color: Color) -> void:
	if host == null or not is_instance_valid(host):
		return
	var p := CPUParticles2D.new()
	p.amount = 12
	p.lifetime = 0.55
	p.one_shot = true
	p.explosiveness = 1.0
	p.direction = Vector2.UP
	p.spread = 40.0
	p.initial_velocity_min = 40.0
	p.initial_velocity_max = 120.0
	p.gravity = Vector2(0, 60)
	p.damping_min = 20.0
	p.damping_max = 50.0
	p.scale_amount_min = 2.0
	p.scale_amount_max = 4.0
	p.color = Color(color.r, color.g, color.b, 0.95)
	host.add_child(p)
	p.global_position = world_pos
	p.emitting = true
	host.get_tree().create_timer(1.0).timeout.connect(p.queue_free)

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
