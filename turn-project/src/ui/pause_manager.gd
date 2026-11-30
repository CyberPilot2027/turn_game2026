class_name PauseManager
extends Node
## 暂停中枢（第六章）
## process_mode = ALWAYS：任何时刻都能监听 ESC
## 世界节点保持默认 PAUSABLE，暂停时物理/AI/动画/Timer 全部冻结

signal paused_changed(is_paused: bool)

@export var pause_menu: CanvasLayer
@export var shop_ui: CanvasLayer  ## 商店打开时 ESC 由商店负责关闭

var blocked: bool = false  ## 结算界面显示时禁用暂停

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if pause_menu:
		pause_menu.visible = false

## 用 _unhandled_input：避免按钮聚焦时 ESC 被 UI 先吞掉
func _unhandled_input(event: InputEvent) -> void:
	if blocked:
		return
	# 商店打开时 ESC 由商店负责关闭（避免同时弹出暂停菜单）
	if shop_ui and shop_ui.visible:
		return
	if event.is_action_pressed("toggle_pause"):
		toggle_pause()
		get_viewport().set_input_as_handled()

func toggle_pause() -> void:
	if get_tree().paused:
		resume_game()
	else:
		pause_game()

func pause_game() -> void:
	if get_tree().paused:
		return
	get_tree().paused = true
	if pause_menu:
		pause_menu.visible = true
		if pause_menu.has_method("pop_in"):
			pause_menu.pop_in()
	# 暂停时轻压背景乐（不静音），菜单音效照常播放
	SfxManager.set_bgm_ducked(true)
	# 暂停瞬间保存局内快照（供"重新开始"选择性继承）
	GameManager.last_run_coins = GameManager.run_coins
	paused_changed.emit(true)
	SfxManager.play("ui", 0.05, -6.0)

func resume_game() -> void:
	get_tree().paused = false
	if pause_menu:
		pause_menu.visible = false
	SfxManager.set_bgm_ducked(false)
	paused_changed.emit(false)
