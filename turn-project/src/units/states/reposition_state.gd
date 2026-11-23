class_name RepositionState
extends UnitState
## 绕行侧翼 / 远程风筝：Orbit 保持理想距离，射程内持续开火

func physics_update(delta: float) -> void:
	if not has_target():
		machine.transition_to("IdleState")
		return
	var target := machine.get_current_target()
	var to: Vector2 = target.global_position - unit.global_position
	var dist := to.length()

	# 目标跑太远 → 回到追击
	if dist > unit.preferred_distance * 2.1:
		machine.transition_to("ChaseState")
		return

	unit.facing_angle = to.angle()
	if dist <= unit.attack_range and unit.can_attack():
		unit.perform_attack(target)

	# 绕圈同时修正半径；分离力略降，允许保持队形
	steer_towards(orbit_desired(target.global_position, unit.preferred_distance), delta, 0.8, 1.0)
