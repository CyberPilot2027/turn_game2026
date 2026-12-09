class_name UnitStateMachine
extends Node
## ============================================================
## 分层状态机（HFSM 简化版）：自动收集子节点中的 UnitState
## 由 UnitBase._ready() 调用 boot() 注入宿主与组件引用
## ============================================================

@export var initial_state: String = "IdleState"
@export var attack_range: float = 36.0

var states: Dictionary = {}
var current_state: UnitState = null
var current_state_name: String = ""
var unit: UnitBase = null
var steering: SteeringComponent = null
var enemy_group: String = "players"
var state_time: float = 0.0
var orbit_clockwise: bool = true

var _target: UnitBase = null
var _booted: bool = false

func _ready() -> void:
	for child in get_children():
		if child is UnitState:
			states[String(child.name)] = child
			var gname := _script_global_name(child)
			if gname != "":
				states[gname] = child

func _script_global_name(node: Node) -> String:
	var s := node.get_script() as Script
	if s == null:
		return ""
	if not s.has_method("get_global_name"):
		return ""
	var gn: StringName = s.get_global_name()
	return String(gn)

## 注入宿主（父节点 _ready 时调用，此时子节点的 @onready 已完成初始化）
func boot(owner_unit: UnitBase) -> void:
	unit = owner_unit
	steering = owner_unit.steering
	enemy_group = owner_unit.hostile_group
	attack_range = owner_unit.attack_range
	for key in states.keys():
		var st: UnitState = states[key]
		st.unit = unit
		st.machine = self
		st.steering = steering
	_booted = true
	if states.has(initial_state):
		transition_to(initial_state)
	elif states.size() > 0:
		transition_to(String(states.keys()[0]))

func get_current_target() -> Node2D:
	return _target

func set_target(t: Node2D) -> void:
	_target = t

func time_in_state() -> float:
	return state_time

func transition_to(state_name: String) -> void:
	if not states.has(state_name):
		push_warning("状态不存在: %s" % state_name)
		return
	var next: UnitState = states[state_name]
	if next == current_state:
		return
	if current_state:
		current_state.exit()
	current_state = next
	current_state_name = String(next.name)
	state_time = 0.0
	current_state.enter()

func _physics_process(delta: float) -> void:
	if not _booted or current_state == null:
		return
	if unit == null or not unit.alive:
		return
	# v7.8 感电定身：状态机整体暂停（state_time 也不走，避免"解控瞬间立刻出招"）
	if unit.is_shocked():
		unit.velocity = Vector2.ZERO
		return
	state_time += delta
	current_state.physics_update(delta)
