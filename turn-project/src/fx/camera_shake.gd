class_name CameraShake
extends Camera2D
## ============================================================
## 屏幕震动（trauma 模型）
## trauma ∈ [0,1]：受击/暴击/击杀时叠加，随时间线性衰减
## 位移量按 trauma² 缩放（衰减后期更柔和，不会"啪"地停住）
## 用两组不同频率的正弦模拟噪声，比每帧 randf() 更连贯
## 本节点随默认 PAUSABLE 冻结，暂停时不会继续抖（符合第六章约定）
## ============================================================

@export_group("震动")
@export var max_offset: float = 14.0   ## trauma=1 时的最大像素偏移
@export var decay: float = 2.4         ## 每秒衰减的 trauma 量
@export var jitter: float = 55.0       ## 抖动频率（Hz 尺度）

var trauma: float = 0.0

var _time: float = 0.0

## 静态入口：任何脚本直接调用，自动寻找当前视口相机
static func add_trauma(amount: float) -> void:
	if amount <= 0.0:
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return
	var cam := tree.root.get_camera_2d()
	if cam is CameraShake:
		(cam as CameraShake).shake(amount)

func shake(amount: float) -> void:
	trauma = clampf(trauma + amount, 0.0, 1.0)

func _process(delta: float) -> void:
	if trauma <= 0.001:
		if offset != Vector2.ZERO:
			offset = Vector2.ZERO
		return
	_time += delta * jitter
	var nx := sin(_time * 1.7) * 0.6 + sin(_time * 3.1) * 0.4
	var ny := cos(_time * 2.3) * 0.6 + cos(_time * 4.7) * 0.4
	var amp := max_offset * trauma * trauma
	offset = Vector2(nx, ny) * amp
	trauma = maxf(0.0, trauma - decay * delta)
