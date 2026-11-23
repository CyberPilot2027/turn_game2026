class_name AttackState
extends UnitState
## 攻击：平滑刹停 + 面向目标 + 冷却就绪即出手
## 近战贴脸攻击；远程若被贴脸则交回 Reposition 拉开距离

func enter() -> void:
	if unit:
		unit.velocity *= 0.35

func physics_update(delta: float) -> void:
	if not has_target():
		machine.transition_to("IdleState")
		return
	var target := machine.get_current_target()
	var to: Vector2 = target.global_position - unit.global_position
	var dist := to.length()
	unit.facing_angle = to.angle()

	# 平滑刹停（不用 Steering，避免贴脸抖动）
	unit.velocity = unit.velocity.move_toward(Vector2.ZERO, 1000.0 * delta)
	unit.move_and_slide()

	if unit.behavior == "ranged" and dist < unit.preferred_distance * 0.62:
		machine.transition_to("RepositionState")
		return
	if dist > machine.attack_range * 1.35:
		machine.transition_to("ChaseState")
		return
	if unit.can_attack():
		unit.perform_attack(target)
