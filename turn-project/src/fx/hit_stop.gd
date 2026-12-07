class_name HitStop
extends Node
## ============================================================
## 命中顿帧（v7.3）：真打中的那一瞬间把时间放慢 ~0.04s，再弹回 1.0
## ------------------------------------------------------------
## 为什么不用 get_tree().create_timer()：
##   普通 Timer / create_timer 的 delta 会被 Engine.time_scale 缩放，
##   顿帧期间计时器跟着变慢，很容易"永远停不回来"（0.05 倍速下 0.04s 要跑 0.8s 真实时间，
##   而且一旦出任何差错，整局游戏就是永久慢动作）。
##   这里改成自己挂一个 PROCESS_MODE_ALWAYS 的节点，用
##     remaining -= delta / max(time_scale, 0.001)
##   把缩放后的 delta 换算回真实时间，再加上 _exit_tree 无条件复位兜底。
##
## 三条硬规则（缺一条都会出事）：
##   1. 已在顿帧里（time_scale < 1）直接 return —— 连砍 5 刀不能叠加成"永久冻结"
##   2. 计时用真实时间（上面的 delta / time_scale）
##   3. _exit_tree 必须复位 —— 否则切场景/结算后主菜单会一直 0.05 倍速
##
## 落空 / 打墙不调用本类：顿帧是"打到了"的反馈，和火花一样只在真受伤时出现。
## ============================================================

## 默认放慢时长（真实秒）
const DEFAULT_DURATION := 0.04
## 默认放慢系数（0.05 = 二十分之一速）
const DEFAULT_SCALE := 0.05

static var _instance: Node = null

## 触发一次顿帧。duration = 真实时间，scale = 目标 time_scale
static func freeze(duration: float = DEFAULT_DURATION, scale: float = DEFAULT_SCALE) -> void:
	if duration <= 0.0 or scale <= 0.0 or scale >= 1.0:
		return
	# 规则 1：已经在顿帧里就忽略，绝不叠加/延长
	if Engine.time_scale < 1.0:
		return
	if _instance != null and is_instance_valid(_instance):
		_instance.queue_free()
		_instance = null
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return
	var node := HitStop.new()
	node.name = "HitStop"
	node.process_mode = Node.PROCESS_MODE_ALWAYS
	node._remaining = duration
	tree.root.add_child(node)
	_instance = node
	Engine.time_scale = scale

## 显式复位（测试 / 退出战斗用）：任何情况下都保证 time_scale 回到 1.0
static func reset() -> void:
	Engine.time_scale = 1.0
	if _instance != null and is_instance_valid(_instance):
		_instance.queue_free()
	_instance = null

static func is_active() -> bool:
	return Engine.time_scale < 1.0

var _remaining: float = 0.0

func _process(delta: float) -> void:
	# 规则 2：delta 已被 time_scale 缩放，换算回真实时间
	_remaining -= delta / maxf(Engine.time_scale, 0.001)
	if _remaining > 0.0:
		return
	_finish()

func _exit_tree() -> void:
	# 规则 3：场景树退出时无条件复位（防止主菜单永久慢动作）
	_finish()

func _finish() -> void:
	Engine.time_scale = 1.0
	if _instance == self:
		_instance = null
	queue_free()
