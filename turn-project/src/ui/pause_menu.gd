extends CanvasLayer
## 暂停菜单（第六章）：继续 / 重新开始 / 回主菜单 / 退出
## 本节点 process_mode = WHEN_PAUSED，只在暂停时处理输入

@onready var resume_btn: Button = $Center/Panel/VBox/ResumeButton
@onready var restart_btn: Button = $Center/Panel/VBox/RestartButton
@onready var main_menu_btn: Button = $Center/Panel/VBox/MainMenuButton
@onready var quit_btn: Button = $Center/Panel/VBox/QuitButton
@onready var panel: PanelContainer = $Center/Panel

func _ready() -> void:
	resume_btn.pressed.connect(_on_resume)
	restart_btn.pressed.connect(_on_restart)
	main_menu_btn.pressed.connect(_on_main_menu)
	quit_btn.pressed.connect(_on_quit)

## 弹出动画：在暂停状态下播放，Tween 必须设 TWEEN_PAUSE_PROCESS（文档 6.6 / 6.7）
func pop_in() -> void:
	panel.pivot_offset = panel.size * 0.5
	panel.scale = Vector2(0.94, 0.94)
	panel.modulate.a = 0.0
	var tw := create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.set_parallel(true)
	tw.tween_property(panel, "scale", Vector2.ONE, 0.16) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(panel, "modulate:a", 1.0, 0.12)
	resume_btn.grab_focus()

func _on_resume() -> void:
	SfxManager.play("ui", 0.05, -6.0)
	get_tree().paused = false
	visible = false
	resume_btn.release_focus()

func _on_restart() -> void:
	# 保留局外成长（GameManager Autoload），重置局内进度
	get_tree().paused = false
	visible = false
	GameManager.start_run()
	get_tree().reload_current_scene()

func _on_main_menu() -> void:
	get_tree().paused = false
	visible = false
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")

func _on_quit() -> void:
	get_tree().quit()
