class_name FleeState
extends UnitState
## 逃离：Flee(远离目标) + Separation，持续一小段后重新追击（"打了就跑"）

const FLEE_TIME := 1.8

var _timer: float = 0.0

func enter() -> void:
	_timer = FLEE_TIME * randf_range(0.8, 1.3)

func physics_update(delta: float) -> void:
	if not has_target():
		machine.transition_to("IdleState")
		return
	var target := machine.get_current_target()
	var dist := unit.global_position.distance_to(target.global_position)
	_timer -= delta
	# 时间到且已拉开安全距离 → 回头；硬超时强制回头防止无限逃
	if _timer <= 0.0 and (dist > machine.attack_range * 1.8 or _timer <= -2.5):
		machine.transition_to("ChaseState")
		return
	steer_towards(flee_desired(target.global_position), delta, 1.0, 1.0)
