# Rogue Incremental Demo（肉鸽增量战斗原型 v3.0）

Godot 4.x + GDScript 实现的**肉鸽（roguelike）× 增量（incremental）**战斗原型：
自动战斗 + 局内/局外双层成长 + Steering 高级移动 + 分层状态机 + 完整暂停/结算流程。
**无任何外部美术与音频素材**：所有图形用 `_draw()` 程序化绘制，音效用 16bit PCM 运行时合成。

---

## 1. 运行

```powershell
# 用编辑器打开（推荐）
& 'C:\Program Files\Godot\Godot_v4.7.2-stable_mono_win64.exe' -e --path 'D:\Game\1\turn_game2026\turn-project'

# 或直接运行游戏（跳过编辑器）
& 'C:\Program Files\Godot\Godot_v4.7.2-stable_mono_win64_console.exe' --path 'D:\Game\1\turn_game2026\turn-project'
```

- 引擎版本：Godot **4.7**（实测 4.7.2 mono；纯 GDScript，不需要 .NET SDK）
- 主场景：`res://scenes/main_menu.tscn`（菜单 → 开始 → `res://scenes/main.tscn`）
- 分辨率 1280×720，`canvas_items` 拉伸
- 仓库位置：`turn_game2026/turn-project`（远端 `CyberPilot2027/turn_game2026`）；`.godot/`、`build/` 与导出产物不入库

### 导出 Windows 可执行文件

```powershell
& 'C:\Program Files\Godot\Godot_v4.7.2-stable_mono_win64_console.exe' --headless `
  --path 'D:\Game\1\turn_game2026\turn-project' `
  --export-release "Windows Desktop" build\RogueIncrementalDemo.exe
```

- 预设写在 `export_presets.cfg`（x86_64 + 内嵌 pck，产物是**单文件**，双击即玩）
- 产物：`build\RogueIncrementalDemo.exe`（另有 `build\RogueIncrementalDemo.console.exe`，
  会在控制台窗口里输出日志，方便朋友贴报错）
- 验证：`build\RogueIncrementalDemo.exe --headless --quit-after 120` 应 exit code 0 且无 ERROR

## 2. 操作

| 按键 | 作用 |
|---|---|
| `WASD` / 方向键 | 移动（Steering 平滑加速 + 分离 + 避障） |
| `Shift` | 冲刺（短距高速位移，带冷却） |
| `F` | 切换**自动战斗**（角色自行索敌、追击、攻击） |
| `1` / `2` / `3` | 购买第 1/2/3 张局内升级卡（也可鼠标点击） |
| `ESC` | 暂停 / 继续（暂停菜单内可继续、重开、回主菜单、退出） |
| 手柄 `Start` | 暂停 / 继续（等效 ESC） |

## 3. 核心循环

```
开局(wave 1) → 环形外围刷怪 → 击杀掉金币(Pickup 自动吸附) → 金币买局内升级
      ↑                                                              ↓
   波次 +1 ← 4 秒间歇 ← 清空全场（额外金币奖励） ←── 越打越强 ──┘
                                                        ↓
                                              死亡 → 结算 → 灵魂(局外货币)
                                                        ↓
                                          主菜单买永久强化 → 下一局更强
```

### 波次
| 参数 | 值 | 位置 |
|---|---|---|
| 单波数量 | `4 + wave*2`，上限 44 | `src/core/main.gd::_wave_size` |
| 刷怪间隔 | `0.72 - 0.024*wave`，下限 0.15s | `main.gd::start_wave` |
| 同屏上限 | 46 | `main.gd::max_alive` |
| 清波奖励 | `3 + wave` 金币 | `main.gd::_check_wave_clear` |
| 波间间歇 | 4s | `main.gd::wave_break_time` |
| 敌人成长 | HP ×(1+0.16(w-1))、伤害 ×(1+0.09(w-1))、移速小幅提升 + 同型 ±8% 浮动 | `main.gd::_spawn_enemy` |

敌人生成在玩家视野外的环形区域（440~700px），且避开障碍物；`data/enemies.json` 里的
`min_wave` / `weight` 决定随波次解锁的敌人池与权重。

### 局内成长（一次性，用本局金币）
- 卡池：`data/upgrades.json`（10 张：伤害、攻速、生命、移速、暴击、吸血、护甲、回复、治疗、冲刺冷却）
- 每次购买后价格按 `(1 + bought_count * 0.22)` 上浮，并整组重 roll 三张卡
- 每清一波也整组重 roll

### 局外成长（跨局，用灵魂）
- 结算公式：`灵魂 = 5 + wave*4 + 击杀数`
- 主菜单可购买：攻击（+2/级）、生命（+12/级）、移速（+6/级），价格 `10 + 12*等级`，上限 10 级
- 存档：`user://meta_save.cfg`（Windows 下 `%APPDATA%\Godot\app_userdata\Rogue Incremental Demo\`）
- **重置存档**：直接删掉上面这个 `meta_save.cfg` 即可

## 4. 目录结构

```
data/
  enemies.json            敌人原型（属性 / 颜色 / 形状 / AI 行为 / 解锁波次 / 权重）
  upgrades.json           局内升级卡池
scenes/
  main.tscn               战场（Units/Pickups/Obstacles/Walls + HUD + UI + Timer）
  main_menu.tscn          主菜单（开始 / 局外强化 / 退出）
  units/                  player / enemy / pickup / projectile
  fx/                     damage_number / slash
  ui/                     hud / upgrade_panel / pause_menu / run_summary
  world/                  obstacle
src/
  autoload/game_manager.gd   单例：局外&局内数据、输入映射、存档读写
  autoload/sfx_manager.gd    单例：程序化 16bit PCM 音效合成与播放
  core/game_data.gd          JSON 载入、按波次权重抽敌人、抽升级卡
  core/main.gd               波次调度、刷怪、掉落、升级购买、结算
  units/unit_base.gd         单位基类：HP/护甲/暴击/吸血/感知/近战锥形攻击/远程弹道/FX
  units/player_unit.gd       玩家：WASD + Steering + 冲刺 + 自动战斗 + 局内升级
  units/unit_visual.gd       程序化外观（圆/方/菱形/三角 + 朝向指示）
  units/unit_state_machine.gd + states/    HFSM：Idle/Chase/Attack/Flee/Reposition
  units/steering/steering_component.gd     Seek/Flee/Separation/Avoidance/Orbit/Wander
  items/ projectile / pickup
  fx/    combat_fx / damage_number / slash_fx
  fx/camera_shake.gd      相机震动（trauma 模型，挂在玩家 Camera2D）
  ui/    hud / upgrade_panel / pause_manager / pause_menu / run_summary / main_menu
tests/
  smoke_test.tscn + .gd    headless 冒烟测试（自动跑一波 + 死亡结算 + 局外购买）
export_presets.cfg        Windows Desktop 导出预设（单文件 + 内嵌 pck）
```

### 碰撞层
| 层 | 位值 | 用途 |
|---|---|---|
| 1 | 1 | 玩家 |
| 2 | 2 | 敌人 |
| 3 | 4 | 障碍物（ShapeCast 避障只查这层） |
| 4 | 8 | 掉落物 |
| 5 | 16 | 弹道 |
| — | 32 | 竞技场边界墙 |

单位 `collision_mask = 36`（障碍 + 墙），弹道 `mask = 5`（玩家 + 敌人）。

### 暂停实现
- `PauseManager`（`process_mode = ALWAYS`）用 `_unhandled_input` 监听 `ESC`
- 暂停用 `get_tree().paused = true`，世界节点保持 `PAUSABLE` 被整体冻结
- `PauseMenu` 为 `WHEN_PAUSED`(2)，`RunSummary` 为 `ALWAYS`(3) 保证结算界面可交互
- 死亡时 `PauseManager.blocked = true`，屏蔽 ESC 防止把结算界面顶掉

### 打击感 / 音频 / 调试可视化
| 能力 | 实现 |
|---|---|
| 屏幕震动 | `src/fx/camera_shake.gd`（`trauma` 线性衰减、位移按 `trauma²` 缩放）。触发点：玩家受伤 `0.32`、玩家暴击命中 `0.16`、敌人死亡 `0.07`。暂停时随 `PAUSABLE` 自动冻结 |
| 背景乐 | `SfxManager._make_bgm()` 运行时合成 8s 循环（Am-F-C-G，低音 + 琶音），`process_mode = ALWAYS` 所以暂停时不停；暂停/结算时 `set_bgm_ducked(true)` 把音量从 `-18dB` 压到 `-30dB`（不静音） |
| 面板入场 | `PauseMenu.pop_in()` / `RunSummary.pop_in()` 用 `TWEEN_PAUSE_PROCESS`，0.15~0.22s 缩放淡入 |
| 转向调试 | `UnitBase.debug_steering = true`（运行时只会画线，关闭时零开销）；或命令行 `-- --debug-steering` 一次打开全部单位：画 velocity 箭头 / 分离半径 / ShapeCast 探测线 |

## 5. 冒烟测试（headless 自动化）

```powershell
& 'C:\Program Files\Godot\Godot_v4.7.2-stable_mono_win64_console.exe' --headless `
  --path 'D:\Game\1\turn_game2026\turn-project' res://tests/smoke_test.tscn
```

会自动：加载战场 → 每秒打印战况 → 校验暂停/恢复 → 购买升级 → 开自动战斗 →
跑完第 1 波 → 进入第 2 波 → 死亡触发结算 → 校验局外灵魂购买 → 退出（exit code 0）。

日志同时写入 `user://smoke_log.txt`（headless 下 stdout 是块缓冲，重定向时看不到实时输出）。

已通过的行为（实测数据）：
- 第 1 波 6 只啃噬者，自动战斗可清空并在第 2 波阵亡
- 金币掉落/吸附、清波奖励、升级购买与属性生效（伤害/生命/攻速等）
- 暂停 → 恢复、死亡 → `run_summary.visible = true` → 结算文本正确
- `finish_run` 灵魂入账 → `buy_meta` 购买成功 → `meta_save.cfg` 落盘，**跨进程重开仍生效**
- 相机震动：`shake(0.6)` → `trauma=0.58 offset=(3.70,1.48)` → 1s 后 `trauma=0.000 offset=(0.00,0.00)`
- BGM 压低：暂停 `bgm_ducked=true vol=-30.0dB` → 恢复 `bgm_ducked=false vol=-18.0dB`
- 同型速度浮动：6 只同型 `min=93.0 max=104.3 均值=97.5`（离差 -4.7%/+6.9%，落在 ±8% 内）

## 6. 常调参数速查

| 想改什么 | 改哪里 |
|---|---|
| 难度曲线 | `main.gd::_wave_size` / `start_wave`（间隔）/ `_spawn_enemy`（成长系数） |
| 玩家手感 | `player_unit.gd::_base_move_speed`、`scenes/units/player.tscn`（HP/伤害/射程/冷却）、`SteeringComponent` 的加速度与分离参数 |
| 敌人种类 | `data/enemies.json`（新增条目即生效，无需改代码） |
| 升级卡池 | `data/upgrades.json` |
| 经济 | `game_manager.gd::finish_run`（灵魂公式）、`upgrade_panel.gd::current_cost`（涨价曲线） |
| 竞技场 | `main.gd::arena_size` / `obstacle_count` |
| 音效 | `sfx_manager.gd::_tone(f0, f1, duration, amp, wave_type)` |
| 屏幕震动强度 | `scenes/units/player.tscn → Camera2D` 上的 `max_offset / decay / jitter`；触发点在 `unit_base.gd`（受伤/暴击）与 `main.gd::_on_enemy_died` |
| 背景乐 | `sfx_manager.gd::_make_bgm()`（和弦表 / BPM / 音量 `BGM_BASE_DB` `BGM_DUCK_DB`） |
| 敌人速度浮动 | `main.gd::_spawn_enemy` 里的 `randf_range(0.92, 1.08)` |
| 转向调试线 | `UnitBase.debug_steering`（Inspector 勾选），或启动加 `-- --debug-steering` |

## 7. 已知取舍

- 美术/音效 100% 程序化生成，属于"先跑通手感"的占位方案，后续替换真实素材即可
- 障碍物为静态散布，敌人避障用 ShapeCast 前方探测，未做完整寻路（够用但会有绕行迟滞）
- 掉落物只被玩家吸附；不捡的金币 30s 后消失
- 敌我感知每 0.15s 才刷新一次靶子（性能考虑）
- 导出用的是 **mono 模板**（本机只装了 mono 编辑器+模板）：产物约 105MB 单文件。纯 GDScript 工程不会加载 C# 程序集，
  但 exe 内仍含 .NET 宿主（`hostfxr`）；若朋友机器双击无反应，再换成标准版（非 mono）模板重导
- **本机组织的"应用程序控制策略"（WDAC/Device Guard）会拦截所有新生成的未签名 exe**，
  报"应用程序控制策略已阻止此文件"。这是环境策略，不是构建问题：
  - `--export-release` / `--export-pack` 均 exit 0、stderr 为空
  - 用导出的 **pck**（同一份资源集）在 Godot 运行时里 `--main-pack` 启动：exit 0，无 ERROR / 无 WARNING
  - 本轮首次导出的副本在策略生效前实测启动成功（`--headless --quit-after 120`，exit 0）
  - 换一台机器或把 `build/` 加入白名单即可双击试玩
- 强制退出（`--quit-after` / 关窗口）时 BGM 仍在播放，旧版会报 `2 ObjectDB instances were leaked`；
  现在 `SfxManager._exit_tree()` 会 `stop()` + 断开 stream + 释放播放器节点，导出包实测已无该警告
- 自动化调试可用 `-- --no-bgm` 关掉背景乐（便于定位音频相关问题）
