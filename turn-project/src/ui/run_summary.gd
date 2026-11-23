extends CanvasLayer
## 结算界面：玩家死亡后展示本局成绩并给出下一步
## process_mode = ALWAYS：树处于暂停状态时仍可交互

@onready var title_label: Label = $Center/Panel/VBox/Title
@onready var stats_label: Label = $Center/Panel/VBox/Stats
@onready var retry_btn: Button = $Center/Panel/VBox/RetryButton
@onready var menu_btn: Button = $Center/Panel/VBox/MenuButton
@onready var panel: PanelContainer = $Center/Panel

func _ready() -> void:
	visible = false
	retry_btn.pressed.connect(_on_retry)
	menu_btn.pressed.connect(_on_menu)

func show_summary(data: Dictionary) -> void:
	visible = true
	title_label.text = "循环结束 · 第 %d 波" % int(data.get("wave", 0))
	stats_label.text = "击杀单位：%d\n本局金币：%d\n获得灵魂：+%d\n灵魂总数：%d\n历史最佳波次：%d" % [
		int(data.get("kills", 0)),
		int(data.get("coins", 0)),
		int(data.get("souls_earned", 0)),
		int(data.get("souls_total", 0)),
		int(data.get("best_wave", 0)),
	]
	pop_in()
	retry_btn.grab_focus()

## 结算面板入场动画（树已暂停，故用 TWEEN_PAUSE_PROCESS）
func pop_in() -> void:
	panel.pivot_offset = panel.size * 0.5
	panel.scale = Vector2(0.92, 0.92)
	panel.modulate.a = 0.0
	var tw := create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.set_parallel(true)
	tw.tween_property(panel, "scale", Vector2.ONE, 0.22) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(panel, "modulate:a", 1.0, 0.16)

func _on_retry() -> void:
	get_tree().paused = false
	SfxManager.set_bgm_ducked(false)
	GameManager.start_run()
	get_tree().reload_current_scene()

func _on_menu() -> void:
	get_tree().paused = false
	SfxManager.set_bgm_ducked(false)
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
