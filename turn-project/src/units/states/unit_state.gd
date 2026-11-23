class_name UnitState
extends Node
## 状态基类（分层状态机：UnitStateMachine 驱动）
## 每个状态的物理逻辑由物理机调用 physics_update(delta) 执行

var unit: UnitBase = null
var machine: UnitStateMachine = null
var steering: SteeringComponent = null

func enter() -> void:
	pass

func exit() -> void:
	pass

func physics_update(_delta: float) -> void:
	pass

# ============================================================
# 通用移动工具：期望速度 + 分离 + 避障 → move_and_slide
# ============================================================
func steer_towards(desired: Vector2, delta: float, sep_weight: float = 1.0, avoid_weight: float = 1.0) -> void:
	if unit == null:
		return
	if steering == null:
		unit.velocity = desired
		unit.move_and_slide()
		return
	var sep := steering.separation(unit.global_position, unit.peers) * sep_weight
	var dir := desired.normalized() if desired.length() > 1.0 else Vector2.RIGHT.rotated(unit.facing_angle)
	var avoid := steering.avoid_obstacle(unit.global_position, dir, unit.shape_cast) * avoid_weight
	# 需要绕行时临时提速，绕得更果断
	if avoid.length() > 1.0:
		steering.velocity = steering.velocity.limit_length(steering.max_speed * 1.25)
	steering.update_velocity(unit.global_position, desired, sep, avoid, delta)
	unit.velocity = steering.velocity
	if unit.velocity.length() > 8.0:
		unit.facing_angle = unit.velocity.angle()
	unit.move_and_slide()

func seek_desired(pos: Vector2) -> Vector2:
	if steering:
		return steering.seek(pos, unit.global_position)
	var d := pos - unit.global_position
	return d.normalized() * unit.move_speed if d.length() > 0.01 else Vector2.ZERO

func flee_desired(pos: Vector2) -> Vector2:
	if steering:
		return steering.flee(pos, unit.global_position)
	var d := unit.global_position - pos
	return d.normalized() * unit.move_speed if d.length() > 0.01 else Vector2.ZERO

func orbit_desired(pos: Vector2, radius: float) -> Vector2:
	if steering:
		return steering.orbit(pos, unit.global_position, radius, machine.orbit_clockwise)
	var to := pos - unit.global_position
	var tangent := to.orthogonal().normalized() * unit.move_speed
	var radial := to.normalized() * (to.length() - radius) * 0.9
	return (tangent + radial).limit_length(unit.move_speed)

func has_target() -> bool:
	var t := machine.get_current_target()
	return t != null and is_instance_valid(t) and t.alive
