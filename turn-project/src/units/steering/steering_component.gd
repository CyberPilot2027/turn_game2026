class_name SteeringComponent
extends Node
## ============================================================
## Steering 转向行为组件（第五章核心）
## 把多种行为（追踪/逃离/分离/避障/环绕/游走）加权合成为最终速度
## 宿主：任意带 velocity + move_and_slide() 的 CharacterBody2D
## ============================================================

## ---------- 可调参数 ----------
@export_group("速度")
@export var max_speed: float = 120.0
@export var acceleration: float = 900.0        # 越大转向越干脆
@export var deceleration_radius: float = 46.0  # 到达减速半径（防抖动）

@export_group("群体")
@export var separation_radius: float = 30.0    # 建议 ≈ 碰撞直径 × 1.5
@export var separation_strength: float = 90.0  # 过大会让群体"炸开"

@export_group("避障")
@export var avoidance_strength: float = 160.0
@export var avoidance_look_ahead: float = 46.0

@export_group("游走")
@export var wander_jitter: float = 0.25

var velocity := Vector2.ZERO

## 每个单位固定一个绕行方向（避免每帧随机导致抖动）
var _avoid_side: float = 1.0
var _wander_dir := Vector2.RIGHT

func _ready() -> void:
	_avoid_side = 1.0 if randf() > 0.5 else -1.0
	_wander_dir = Vector2.RIGHT.rotated(randf() * TAU)

# ============================================================
# 行为 1：Seek 追踪（含 Arrival 到达减速）
# ============================================================
func seek(target_pos: Vector2, self_pos: Vector2) -> Vector2:
	var to_target := target_pos - self_pos
	var dist := to_target.length()
	if dist < 0.01:
		return Vector2.ZERO
	var desired_speed := max_speed
	if dist < deceleration_radius:
		# 距离越近期望速度越低：贴近目标时平滑停下，不来回抖
		desired_speed = max_speed * (dist / deceleration_radius)
	return to_target.normalized() * desired_speed

# ============================================================
# 行为 2：Flee 逃离（Seek 反向）
# ============================================================
func flee(target_pos: Vector2, self_pos: Vector2) -> Vector2:
	return -seek(target_pos, self_pos)

# ============================================================
# 行为 3：Separation 群体分离
# peers 由宿主缓存（每 0.15s 刷新一次，避免每帧全量查询）
# ============================================================
func separation(self_pos: Vector2, peers: Array) -> Vector2:
	var push := Vector2.ZERO
	for peer in peers:
		if peer == null or not is_instance_valid(peer):
			continue
		if not (peer is Node2D):
			continue
		var away: Vector2 = self_pos - (peer as Node2D).global_position
		var dist := away.length()
		if dist > 0.01 and dist < separation_radius:
			# 越近推力越强（线性衰减）
			push += away.normalized() * (1.0 - dist / separation_radius)
	if push.length() <= 0.01:
		return Vector2.ZERO
	return push.normalized() * separation_strength

# ============================================================
# 行为 4：Obstacle Avoidance 前方障碍规避
# 基于 ShapeCast2D 探测：法线推离 + 侧向绕行
# ============================================================
func avoid_obstacle(self_pos: Vector2, desired_dir: Vector2, shape_cast: ShapeCast2D) -> Vector2:
	if shape_cast == null or not shape_cast.is_colliding():
		return Vector2.ZERO
	var normal: Vector2 = shape_cast.get_collision_normal(0)
	var steer_away := normal * avoidance_strength
	# 沿期望方向的正交方向绕行，方向固定为 _avoid_side，保证行为连贯
	var dir := desired_dir
	if dir.length() < 0.01:
		dir = Vector2.RIGHT
	var side := dir.orthogonal().normalized() * _avoid_side
	return steer_away + side * avoidance_strength * 0.6

# ============================================================
# 行为 5：Orbit 环绕（Reposition 侧翼绕行 / 远程风筝）
# ============================================================
func orbit(target_pos: Vector2, self_pos: Vector2, radius: float, clockwise: bool = true) -> Vector2:
	var to_target := target_pos - self_pos
	var dist := to_target.length()
	if dist < 0.01:
		return Vector2.ZERO
	var tangent := to_target.orthogonal().normalized()
	if not clockwise:
		tangent = -tangent
	# 径向修正：太远靠近、太近远离
	var radial := to_target.normalized() * (dist - radius) * 0.9
	return (tangent * max_speed + radial).limit_length(max_speed)

# ============================================================
# 行为 6：Wander 游走（Idle 巡逻）
# ============================================================
func wander(_self_pos: Vector2, delta: float) -> Vector2:
	_wander_dir = _wander_dir.rotated(
		randf_range(-wander_jitter, wander_jitter) * delta * 10.0
	).normalized()
	return _wander_dir * max_speed * 0.35

# ============================================================
# 最终合成：把期望速度平滑成实际速度
# ============================================================
func update_velocity(
	_self_pos: Vector2,
	desired: Vector2,
	separation_force: Vector2 = Vector2.ZERO,
	avoidance_force: Vector2 = Vector2.ZERO,
	delta: float = 1.0 / 60.0
) -> Vector2:
	var steering_total := desired - velocity
	steering_total += separation_force + avoidance_force
	# 限幅：防止多行为叠加造成瞬移
	steering_total = steering_total.limit_length(acceleration * delta)
	velocity = (velocity + steering_total).limit_length(max_speed)
	return velocity
