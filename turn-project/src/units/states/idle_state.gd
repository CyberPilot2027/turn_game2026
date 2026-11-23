class_name IdleState
extends UnitState
## 待机：缓慢游走，发现目标后短暂"反应时间"再进入追击

var _reaction: float = 0.0

func enter() -> void:
	_reaction = randf_range(0.12, 0.4)

func physics_update(delta: float) -> void:
	if has_target():
		_reaction -= delta
		if _reaction <= 0.0:
			machine.transition_to("ChaseState")
			return
	# 缓慢游走（Wander），带分离与避障
	var desired := Vector2.ZERO
	if steering:
		desired = steering.wander(unit.global_position, delta) * 0.5
	steer_towards(desired, delta, 0.6, 1.0)
