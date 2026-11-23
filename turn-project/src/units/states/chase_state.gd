class_name ChaseState
extends UnitState
## 追击 = Seek(含到达减速) + Separation + ObstacleAvoidance 加权合成

func physics_update(delta: float) -> void:
	if not has_target():
		machine.transition_to("IdleState")
		return
	var target := machine.get_current_target()
	var to: Vector2 = target.global_position - unit.global_position
	var dist := to.length()

	# 远程：距离合适就交给 Reposition（绕行风筝），避免贴脸站桩
	if unit.behavior == "ranged":
		if dist <= unit.preferred_distance * 1.2:
			machine.transition_to("RepositionState")
			return
	elif dist <= machine.attack_range * 0.92:
		machine.transition_to("AttackState")
		return

	# 胆小者：残血且已接触一段时间 → 逃离
	if unit.behavior == "coward" and machine.time_in_state() > 0.7 \
			and unit.current_hp < unit.max_hp * 0.45:
		machine.transition_to("FleeState")
		return

	# 远距离追击时权重略降分离力，冲锋更直接
	var sep_w := 1.0 if dist < 220.0 else 0.5
	steer_towards(seek_desired(target.global_position), delta, sep_w, 1.0)
