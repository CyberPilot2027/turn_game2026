# 肉鸽增量战斗 Demo（Godot 4.7.2 / GDScript）

极简但完整的一局循环：画面中央的蓝色方块自动攻击，敌人从画面外涌入，击杀掉落金币，
金币购买「三选一」升级；死亡后用本局表现换结晶，结晶买永久成长，重开即生效。

## 运行

- 编辑器：Godot 4.7.2 打开 `turn-project/`，按 F5。
- 命令行：
  ```powershell
  & '<Godot目录>\Godot_v4.7.2-stable_mono_win64_console.exe' --path 'D:\Game\1\turn_game2026\turn-project'
  ```
- 导出 Windows 包：
  ```powershell
  & '<Godot目录>\Godot_v4.7.2-stable_mono_win64_console.exe' --headless `
      --path 'D:\Game\1\turn_game2026\turn-project' `
      --export-release 'Windows Desktop' 'D:\Game\1\turn_game2026\builds\windows\turn_project.exe'
  ```

## 操作

| 按键 | 作用 |
| --- | --- |
| 空格 / U / 右下角按钮 | 打开三选一升级面板（游戏暂停） |
| 1 / 2 / 3 | 选择对应卡牌 |
| ESC | 稍后再说（不扣钱） |

玩家不移动，所有决策都在「什么时候买、买哪个」上。

## 一局流程

1. 第 N 波敌人从屏幕外走进来，玩家自动攻击射程内最近的敌人。
2. 击杀掉金币，金币自动飞向玩家（300px 内强磁吸，更远处缓慢漂移，保证不丢钱）。
3. 场上敌人清空 → 波次奖励金币 → 1.6 秒后开下一波。
4. 随时可以花金币开三选一；价格随购买次数按 `upgrade_cost_growth` 增长。
5. 玩家死亡 → 结算：`波次 × 3 + 击杀 × 0.2` 结晶 → 可买永久攻击 / 生命 / 攻速 → 再来一局。

## 数值与内容（改这里不用碰逻辑）

| 文件 | 内容 |
| --- | --- |
| `data/balance.json` | 波次数量与节奏、敌人成长系数、升级价格、结晶收益 |
| `data/upgrades/*.tres` | 升级卡（`stat` 决定走哪个分支） |
| `data/enemies/*.tres` | 敌人原型（血量、速度、权重、解锁波次） |

新增一张卡 = 复制一个 `.tres` 并把它加进 `data/upgrade_library.gd` 的 `FILES`。
新增一种敌人同理，改 `data/enemy_library.gd`。

## 目录

```
autoload/       events.gd（信号总线）、game_manager.gd（状态/存档/主题）
data/           balance.json、升级与敌人 Resource + 抽卡库
scenes/main/    main.gd/.tscn —— 波次编排、掉落、面板控制
scenes/units/   unit.gd（基类）/ player.gd / enemy.gd
scenes/pickups/ coin_pickup.gd
scenes/fx/      damage_number.gd
scenes/ui/      hud.gd / upgrade_panel.gd / game_over_panel.gd
tests/          smoke_test.tscn —— 无头冒烟测试
```

## 验证

```powershell
# 1) 冒烟测试：波次推进 → 买升级 → 死亡结算 → 存档落盘
& '<Godot控制台exe>' --headless --path 'D:\Game\1\turn_game2026\turn-project' res://tests/smoke_test.tscn

# 2) 纯启动检查（无报错即通过）
& '<Godot控制台exe>' --headless --path 'D:\Game\1\turn_game2026\turn-project' --quit-after 900
```

冒烟测试会打印 `[SMOKE]` 行，最后一行是 `[SMOKE] DONE`。

> 注意：新增带 `class_name` 的脚本后，`.godot/global_script_class_cache.cfg` 需要重新扫描，
> 先跑一次 `--headless --editor --quit` 再跑游戏，否则会报 `Could not find base class`。

## 实现要点

- 战斗只用**距离判定**，没有物理碰撞体：几百个单位也不会互推卡位。
- 索敌每 0.2 秒刷新一次，不是每帧遍历。
- 暂停用 `get_tree().paused` + `process_mode = ALWAYS` 的 UI，绝不碰 `Engine.time_scale`。
- 中文 UI 用 `SystemFont`（微软雅黑等）兜底，因为 Godot 内置字体不含 CJK 字形。
- 玩家/敌人/UI 的节点在代码里构建，`.tscn` 只保留挂脚本的根节点，避免手写场景出错。
- 存档走 `ConfigFile` → `user://save.cfg`
  （Windows：`%APPDATA%\Godot\app_userdata\Rogue Incremental Demo\save.cfg`）。
