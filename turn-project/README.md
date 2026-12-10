# Rogue Incremental Demo（肉鸽增量战斗原型 v7.9 + v7.6 回填）

Godot 4.x + GDScript 实现的**肉鸽（roguelike）× 增量（incremental）**战斗原型：
波次战斗 + 局内/局外双层成长 + Steering 高级移动 + 分层状态机 + 暂停/结算流程 +
**左键三武器攻击（魔焰刃 / 弓 / 激光）** + **每 3 波精英、每 5 波 Boss**（第 40 波起换四只新 Boss）。
`F` 自动战斗复用同一套武器与冷却（自动索敌，不会比手动打得更快）。
**无任何外部美术与音频素材**：地图与特效用 `_draw()` 程序化绘制，敌人/玩家立绘是
**运行时生成的 32×32 像素精灵**（`src/units/pixel_art.gd`，支持同名 PNG 一键替换），
手持刀是**单帧甩动**（`src/weapons/weapon_sprite.gd`，同样支持真图一键接管），
音效用 16bit PCM 运行时合成。
**v7.7 新增限时道具**：玩家周围会刷出 3s 强化（加速 / 攻速 / 大剑化）与
3.5s 回血（15% / 30% 最大生命），**只有进入镜头视野才开始倒计时**，同名再拾取只刷新时间。
**v7.8 新增感电传导**：激光命中有 25% 概率让目标定身 0.8s，并从每个被穿透命中的目标
**各自**向 60px 内最近的未感电敌人跳 2 跳电弧（伤害 5 → 3 → 2）。
**v7.9 新增武器专属强化券**：商店加入 3 张通用券（磨刀石 / 淬火锻柄 / 灵巧手套）与
2 张专精券（弓的**火药囊**、激光的**避雷针**），**只强化买下时手持的那把武器**、每把武器限购一次；
弓获得 45px / 40% 的命中爆裂，激光的感电与跳链可继续强化并各有封顶。每轮货摊**保底 1 张当前武器可用券**，
已买过的券不会再刷给同一把武器。
**v7.6 回填**：三把武器各自独立暴击（刀 20% / 3.0×、弓 5% / 2.0×、激光 5% / 1.5×，
弓在出箭瞬间快照；**溅射与感电链永不暴击**），局外永久攻击改为 **AD**（每级 +1.5，
100 级后软衰减、1000 级封顶 825 AD），AD 在 `weapon_damage_for()` 里并入加法区，
因此局内升级 / 武器券 / 道具乘区都会把它一起放大。数值集中在 `data/meta.json`。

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

### 一键脚本（自动找 Godot）

```powershell
powershell -ExecutionPolicy Bypass -File tools\run_tests.ps1                # headless 冒烟测试（默认）
powershell -ExecutionPolicy Bypass -File tools\run_tests.ps1 -Mode pixel   # 像素立绘自检（约 2s）
powershell -ExecutionPolicy Bypass -File tools\run_tests.ps1 -Mode pickup  # 限时道具自检（v7.7，约 2s）
powershell -ExecutionPolicy Bypass -File tools\run_tests.ps1 -Mode shock   # 感电传导自检（v7.8，约 2s）
powershell -ExecutionPolicy Bypass -File tools\run_tests.ps1 -Mode goods   # 武器券自检（v7.9，约 3s）
powershell -ExecutionPolicy Bypass -File tools\run_tests.ps1 -Mode crit    # 局外 AD / 武器暴击自检（v7.6，约 3s）
powershell -ExecutionPolicy Bypass -File tools\run_tests.ps1 -Mode preview # 导出立绘 PNG（挑图/给美术参照）
powershell -ExecutionPolicy Bypass -File tools\run_tests.ps1 -Mode knife   # 白底大图 → 透明 PNG（v6.9 刀贴图）
powershell -ExecutionPolicy Bypass -File tools\run_tests.ps1 -Mode editor  # 打开编辑器，按 F5 手动试玩
powershell -ExecutionPolicy Bypass -File tools\run_tests.ps1 -Mode game    # 直接启动游戏
powershell -ExecutionPolicy Bypass -File tools\run_tests.ps1 -Mode export  # 导出 Windows 单文件 exe
```

脚本依次找 `-GodotExe` 参数 → `$env:GODOT_BIN` → `C:\Program Files\Godot` → `D:\Godot` →
`%LOCALAPPDATA%\Programs\Godot`，找不到时再告诉你手动指定。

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
| **鼠标左键** | 朝鼠标方向用**当前武器**攻击（激光可按住连发） |
| **鼠标右键** / `Q` | 循环切换武器：刀 → 弓 → 激光 → 刀 |
| `Shift` | 冲刺（短距高速位移，带冷却） |
| `F` | 切换**自动战斗**（自动索敌，用当前武器开火；冷却与手动一致） |
| `E` | 靠近固定商人时打开/关闭货摊（商店内 `1`/`2`/`3` 快捷购买，`ESC` 也可离开） |
| `ESC` | 暂停 / 继续（暂停菜单内可继续、重开、回主菜单、退出） |
| 手柄 `Start` | 暂停 / 继续（等效 ESC） |

## 3. 核心循环

```
开局(wave 1) → 环形外围刷怪 → 击杀掉金币(Pickup 自动吸附) → 金币找商人买强化
	  ↑                                                              ↓
   波次 +1 ← 4 秒间歇 ← 清空全场（额外金币奖励） ←── 越打越强 ──┘
														↓
											  死亡 → 结算 → 灵魂(局外货币)
														↓
										  主菜单买永久强化 → 下一局更强
```

波次节奏：第 3/6/9… 波为**精英波**（追加 1~2 只精英），第 5/10/15… 波为 **Boss 波**
（1 只 Boss + 2 护卫）；同时满足时（如第 15 波）优先 Boss。

### 波次
| 参数 | 值 | 位置 |
|---|---|---|
| 波次类型 | `wave % 5 == 0` → Boss；否则 `wave % 3 == 0` → 精英；其余普通 | `main.gd::wave_kind_for` |
| 普通波数量 | `4 + wave*2`，上限 44 | `main.gd::_wave_size` |
| 精英波 | 小怪数量 ×0.6 + 开波立刻出现 **1~2 只精英** | `main.gd::start_wave` / `_spawn_rank` |
| Boss 波 | **1 只 Boss + 2 个护卫**（开波立刻出现） | `main.gd::_pending_spawns_for` |
| 刷怪间隔 | `0.72 - 0.024*wave`，下限 0.15s | `main.gd::start_wave` |
| 同屏上限 | 46（精英/Boss 不受该上限限制） | `main.gd::max_alive` |
| 清波奖励 | 普通 `3+wave`；精英额外 +8；Boss 额外 +20 金币 | `main.gd::_check_wave_clear` |
| 波间间歇 | 4s | `main.gd::wave_break_time` |
| 敌人成长 | HP ×(1+0.16(w-1))；精英/Boss ×(1+0.22(w-1))；伤害 ×(1+0.09(w-1))；同型移速 ±8% | `main.gd::_spawn_from_data` |

敌人生成在玩家视野外的环形区域（普通 440~700px，精英/Boss 560~780px），且避开障碍物；
`data/enemies.json` 里的 `rank`（minion / elite / boss）、`min_wave` / `weight` 决定
随机池与解锁波次（精英/Boss 不参与随机池，由波次规则单独投放）。

### 精英 / Boss（第八章）
| 敌人 | 外观 | 半径 | 基础 HP（第 3/5 波实际） | 基础伤害 | 奖励 |
|---|---|---|---|---|---|
| 精英「碎裂督军」 | 橙色菱形 + 发光轮廓 + 4 颗环绕光点 + 110×12 血条 + 名字 | 28 | 150（216） | 12 | 金币 ×2，掉 4 堆 |
| Boss「深渊暴君」 | 红色三角 + 粗发光轮廓 + 旋转尖刺 + 180×16 血条 + 名字 | 50 | 460（865） | 18 | 金币 ×4，掉 8 堆，清波 +20 |
| Boss「章鱼喵」（第 5/10/15 波） | 程序化 128×128 九帧精灵（idle×4 + attack×5，2× 超采样 + 渐变上色 + 猫脸细节） | 40（第 5 波实际 42） | 300（713） | 14 | 同上（金币 ×4，掉 8 堆） |
| Boss「深渊督军」（第 20 波起） | 程序化斗篷法师立绘（兜帽发光眼 + 胸核 + 环绕法球 + 地面法阵 + 飘带） + 扇形齐射/追踪弹 | 30 | 300 | 8（弹幕） | 同上 |
| Boss「瘟疫骷髅」（第 40 波） | `plague_skull` 40×40 像素立绘（骨白颅骨 + 病毒绿眼窝） | 34 | 310（第 40 波 **10230**） | 16 | 同 Boss（+ 死亡裂 3 只疫骨小鬼） |
| Boss「百目魔掌」（第 45 波） | `eye_palm` 40×40（五指 + 掌心巨眼 + 掌缘小眼睛） | 32 | 340（第 45 波 **13728**） | 10（弹幕） | 同上 |
| Boss「腐泥巨怪」（第 50 波） | `filth_golem` 48×48（泥块堆成的胖子 + 泥浆滴落） | 46 | 500（第 50 波 **24250**） | 20 | 同上 |
| Boss「暴走脑髓」（第 55 波） | `raging_brain` 36×36（双叶大脑 + 触须 + 精神波） | 30 | 265（第 55 波 **15204**） | 11（弹幕） | 同上 |

- 登场：中央横幅（颜色取自敌人本体色）+ 镜头震动 + 波次音效
- **Boss 半血狂暴**：HP ≤ 50% 时移速 ×1.5、攻速 ×1.35、本体泛红、弹「狂暴！」提示，只触发一次
- 精英/Boss 血条**常驻显示**（小怪仅受伤后显示），由 `UnitBase._apply_rank_look()` 运行时放大并换色
- 击杀反馈：精英横幅「精英已击杀」；Boss 横幅「BOSS 已击杀！」+ 双倍死亡粒子 + 强震动

#### Boss 分派（v5.1 / v5.2 / v7.4）
- `main.gd::_spawn_boss_for_wave()` 三级分流，**新链条必须先判断**（否则 40 波会落进"深渊督军"的 else）：
  - `5 / 10 / 15` → **章鱼喵**（近战 120° 横扫）
  - `20 / 25 / 30 / 35` → **深渊督军**（7 发扇形齐射 + 单发追踪弹）
  - `≥ 40`（`NEW_BOSS_START_WAVE`）→ `(w - 40) / boss_every` 取模 `NEW_BOSS_CHAIN`：
	`40 瘟疫骷髅 → 45 百目魔掌 → 50 腐泥巨怪 → 55 暴走脑髓 → 60 瘟疫骷髅 …`（四只循环，数值继续按曲线长）
- 文档里的 38/43/48/53 已对齐到本工程的 `boss_every = 5` → **40/45/50/55**
- **血量照曲线、不照文档**：`EnemyScaler` 是二次曲线（`1 + 0.2w + 0.015w²`，40 波 ×33、55 波 ×57），
  文档的 560/620/900/480 直接用会变成 18k+ 的墙；JSON 里给 310/340/500/265 的基数，成长交给曲线
- 全部 Boss 都复用 `scenes/units/enemy.tscn` 骨架（只换脚本 + 子节点），波次/掉落/结算逻辑完全共用；
  属性由 `main.gd::_apply_boss_stats()` 在 `add_child()` **之前**写入（`_ready()` 会据此建碰撞/外观/状态机），
  像素立绘也必须在 `add_child()` **之前**注入（`_apply_pixel_look()`，否则 `_ready()` 建不出 `PixelVisual`）
- 新 Boss 的装配顺序固定在 `_spawn_new_boss()` 里：
  `_apply_boss_stats → 分裂字段 → _apply_pixel_look → add_child → 位置 → apply_special_visuals`

##### 四只新 Boss 的机制（各管一件事，不是四根血条）
| Boss | 机制 | 代码 |
|---|---|---|
| 瘟疫骷髅 | 死亡裂 **3 只疫骨小鬼**（HP = 父 HP × 0.10），复用 v6.9 的 `_spawn_split_children`；纯数据 Boss，没有专属脚本 | `data/enemies.json` + `main.gd::_spawn_split_children` |
| 百目魔掌 | 每 **4s 凝视**视线内最近的玩家：减速到 **0.55×** 持续 1.8s + 一条预警光束；**被岩石/墙挡住就凝不到**（射线走 4\|32 层）。状态机入口是 5 发小扇形点射 | `src/enemies/eye_palm.gd` |
| 腐泥巨怪 | **150px 泥沼**每 0.5s 刷一次减速（0.50×/0.7s）；拍中玩家再叠一段更狠的（0.45×/1.6s）。减速走 `UnitBase.slow_mult`，Boss 死了泥沼自然消失 | `src/enemies/filth_golem.gd` |
| 暴走脑髓 | 每 2.4s 两发**慢速追踪碎片**（turn_rate 1.1，垂直变向即可甩）+ 每 6s **环形冲击**（10 发）并把贴身玩家**击退 320px/s**（走 `UnitBase.recoil`，不硬改 velocity） | `src/enemies/raging_brain.gd` |

- 减速/击退都收敛到 `UnitBase`：`apply_slow(mult, duration)` 只改 `steering.max_speed`
  （玩家与敌人共用同一上限），到期自动恢复；`add_recoil(dir, force)` 累加到 `recoil`，
  由 `UnitBase._unit_tick` 按 325px/s² 衰减 —— **不能直接写 `velocity`**，否则下一帧被
  `steering.update_velocity()` 覆盖
- 弹丸生成统一走 `UnitBase.spawn_bullet(dir, dmg, speed, color, tracked, turn_rate)`
  （原本是深渊督军的私有 `_spawn_bullet`，v7.4 提上来给新 Boss 复用）
- 数据来自 `data/enemies.json` 的 `octo_meow` / `abyss_overlord`（`rank: boss`，不参与随机池）；
  条目缺失时回退 `main.gd` 里的内置兜底字典，不会因为改坏 JSON 就开不了局
- 章鱼喵外观是程序化生成的 128×128 九帧精灵（`OctoMeowVisual`）：把 9 张 PNG 放进
  `res://assets/bosses/octo_meow/`（`frame_1..4` + `attack_1..5`）就自动改用美术帧，无需改代码
- 精灵单位设 `hide_base_visual = true`：几何体交给自己的立绘节点（`AnimatedSprite2D` / 自绘 `Node2D`），
  `UnitVisual` 不再叠画那几圈"精英/Boss 光环"（会横切在立绘上，放大后尤其糊），只保留转向调试可视化；
  体型按 `body_radius / 21px` 缩放（不是按整帧），血条用各自立绘的 `visual_top_offset()` 顶到头顶
- 状态机只调 `perform_attack()`：章鱼喵在起手时**锁定方向**再播动画，伤害由 `attack_2` 帧事件回调；
  覆写 `perform_attack()` 时必须自己调 `_begin_attack_cooldown()`，否则会绕过狂暴攻速加成

#### Boss 美术（v5.3 美化）
两只 Boss 依旧**零外部素材**，但观感从"几何占位"提升到"能看出设定"：

| 项目 | 做法 | 位置 |
|---|---|---|
| 章鱼喵抗锯齿 | 帧先画在 2× 画布（256×256），再 `Image.resize()` LANCZOS 缩回 128；程序化帧额外设 `texture_filter = LINEAR`（换成 Piskel 美术帧时保持工程默认，不糊像素画） | `octo_meow_visual.gd::_make_texture` |
| 章鱼喵上色 | 身体按受光方向做亮→暗渐变 + 顶部高光 + 上缘反光；触须"根深尖浅"逐段渐变，折点加吸盘 | `_draw_ellipse_shaded` / `_draw_tentacle` / `_draw_suckers` |
| 章鱼喵猫脸 | ω 形嘴、三根猫须（只画朝向镜头一侧，远侧被脸挡掉，画了像划痕）、腮红、瞳孔加大；触须整组偏向"前下方"（等分一圈会读成海星） | `_draw_cat_mouth` / `_draw_whiskers` / `TENTACLE_ANGLES` |
| 章鱼喵狂暴 | 半血时整只泛红：走 `AnimatedSprite2D.modulate`，父节点 `Visual` 的 modulate 留给受击白闪，两套反馈互不覆盖 | `octo_meow.gd` + `OctoMeowVisual.set_enraged()` |
| 深渊督军立绘 | `AbyssOverlordVisual`：斗篷（布褶 + 下摆滚边 + 肩甲）+ 尖顶兜帽（双眼发光）+ 胸核 + 3 颗环绕法球 + 地面双环法阵/刻度 + 侧向飘带；登场 0.82→1.0 倍"浮现" | `src/enemies/abyss_overlord_visual.gd` |
| 督军打击表现 | 出膛瞬间 `pulse()`：法球外扩变亮、双眼变亮、身外扫出一圈冲击环；法阵主色取 `aura_color`（随波次紫→红，狂暴转红） | `abyss_overlord.gd::_fire_barrage` / `_fire_tracked_shot` |
| 立绘与判定分离 | 立绘尺寸按 `ART = 1.5 × body_radius` 放大（碰撞圈仍只是判定），血条用 `visual_top_offset()` 顶到兜帽上方 | `abyss_overlord_visual.gd::ART` |
| Boss 血条 | 圆角 + 2px 描边 + 5px 投影，名字与血条再拉开 6px（小屏不再粘在一起） | `unit_base.gd::_apply_rank_look` |


### 武器（第七章 · v7.2 重调）
| 武器 | 类型 | 伤害（基础） | 射程 | 攻击间隔 | 形态 | DPS |
|---|---|---|---|---|---|---|
| 刀 | 近战 | **30**（原 15） | **51px**（原 35） | 0.6s | 朝鼠标的 **105°** 扇形（原 90°），可同时命中多个敌人 | 50 |
| 弓 | 中远程 | **15**（原 9） | 220px | 0.4s | 箭矢投射物（可被障碍物挡下） + **±8° 软锁** + **后坐 26px/s** + 命中后 **45px / 40% 爆裂** | 37.5 |
| 激光 | 远程 | 5 | 450px | **0.22s**（原 0.15，按住连发） | 即时射线，**穿透 3 个**敌人 / 撞墙即停；25% 感电 + 每个穿透目标各自跳 2 链（v7.9 可强化到 45% / 3 跳） | 22.7（单体） |

- 三把武器是三个 `.tres`（`src/weapons/data/`），**数值只写在这里**，代码不做二次乘系数
- 实际伤害 = 武器基础伤害 + `weapon_damage_bonus`（局内「磨砺利刃」与局外攻击等级带来的玩家攻击成长）
- 命中统一走 `UnitBase.strike()`，因此**暴击、吸血、伤害数字、受击白闪**对左键与自动战斗完全一致
- **`F` 自动战斗复用同一套武器与冷却**：`WeaponManager.auto_fire = true` 后自动瞄准最近目标（射程内才开火），
  不会出现"自动比手动打得快"；自动战斗不会自动切枪，想用弓/激光风筝就先右键切好再按 `F`
- 攻速升级只加 `player.attack_rate_mult`，三把武器同时变快（`current_interval()`，下限 0.06s）
- `WeaponManager.suppressed = true` 是硬闸：全屏 UI 打开时鼠标与自动战斗都不再开火（暂停本身已冻结输入）
- HUD 显示当前武器名/类型/实际伤害/攻击间隔，并随 `icon_color` 变色；切枪会清空冷却并弹出武器名

### 局内成长（一次性，用本局金币）
- **固定商人**站在出生点上方 `(0, -170)`：靠近（交互半径 92px）按 `E` 开摊，商店期间世界暂停、武器停火
- 货摊固定 3 个货位，货物来自 `data/upgrades.json`（15 张：10 张通用 + 5 张 v7.9 武器券），按**稀有度加权**抽取（普通×6 / 稀有×3 / 史诗×1），且同摊不重复
- **武器券保底（v7.9）**：每轮备货至少有 1 张当前手持武器**能用的券**；已经买给这把武器的券不会再出现，
  换一把武器后可以重新买同名券（每把武器各自限购一次）
- 货物价格只由货物本身决定，不随购买次数上涨；**付费刷新**价格 `5 → 10 → 15 …`（每次 +5），清波后归零，换波时整组重 roll 补货
- 买过的货位显示"已售罄"，本波内不再补货；`1`/`2`/`3` 快捷购买，`E` 或 `ESC` 离开
- 券不满足条件时按钮直接写明原因（`需要装备弓` / `已购 · 本武器` / `需要 N 金币`）；先校验再扣钱，**失败一定退款**

### 局外成长（跨局，用灵魂）
- 结算公式：`灵魂 = 5 + wave*4 + 击杀数`
- 主菜单可购买：攻击（+2/级）、生命（+12/级）、移速（+6/级），价格 `10 + 12*等级`，上限 10 级
- 存档：`user://meta_save.cfg`（Windows 下 `%APPDATA%\Godot\app_userdata\Rogue Incremental Demo\`）
- **重置存档**：直接删掉上面这个 `meta_save.cfg` 即可

## 4. 目录结构

```
data/
  enemies.json            敌人原型（rank / 属性 / 颜色 / 形状 / AI / 解锁波次 / 权重）
  upgrades.json           商人货池（含 rarity / cost / min_wave / weight；v7.9 增加 5 张武器券）
  pickups.json            限时道具（v7.7：刷新间隔 / 同屏上限 / 5 个 def 的数值与颜色）
scenes/
  main.tscn               战场（Merchant/Units/Pickups/Obstacles/Walls + HUD + UI + Timer）
  main_menu.tscn          主菜单（开始 / 局外强化 / 退出）
  units/                  player / enemy / pickup / projectile
  items/                  timed_pickup.tscn（v7.7 限时道具 Area2D）
  enemies/                octo_meow / abyss_overlord（Boss 原型场景）
  fx/                     damage_number / slash
  ui/                     hud / shop_ui / pause_menu / run_summary
  world/                  obstacle / merchant（固定商人）
src/
  autoload/game_manager.gd   单例：局外&局内数据、输入映射、存档读写
  autoload/sfx_manager.gd    单例：程序化 16bit PCM 音效合成与播放
  core/game_data.gd          JSON 载入、按波次权重抽敌人、按阶级取精英/Boss、抽商人货池（稀有度加权）
  core/main.gd               波次调度（普通/精英/Boss）、刷怪、掉落、商人装配、结算
  units/unit_base.gd         单位基类：HP/护甲/暴击/吸血/感知/攻击/阶级外观/Boss 狂暴/感电定身/FX
  units/shock_status.gd      感电状态与传导：概率 / Boss 0.4 时长 / 60px 最近未感电目标 / 伤害衰减
  units/player_unit.gd       玩家：WASD + Steering + 冲刺 + 自动战斗（当前武器）+ 局内升级 + 武器加成
  units/unit_visual.gd       程序化外观（圆/方/菱形/三角 + 朝向指示 + 精英/Boss 光环）
  units/pixel_art.gd         程序化像素立绘工厂：17 张（32/36/40/48）待机/攻击帧，运行时画进 ImageTexture + 静态缓存
  units/pixel_sprite_visual.gd 把像素立绘贴到单位：NEAREST 过滤 / 按碰撞半径定尺寸 / 底部对齐 / 攻击帧限时 / 受击闪白 / 狂暴染红
  units/unit_state_machine.gd + states/    HFSM：Idle/Chase/Attack/Flee/Reposition
  units/steering/steering_component.gd     Seek/Flee/Separation/Avoidance/Orbit/Wander
  enemies/enemy_scaler.gd    精英/Boss 波次成长曲线（HP 二次曲线 + 速度/体型软上限）
  enemies/octo_meow.gd       章鱼喵：起手锁方向 + 播 5 帧前扑，attack_2 帧结算 120° 横扫
  enemies/octo_meow_visual.gd 128×128 程序化九帧精灵（2× 超采样 + 渐变上色；放齐 9 张 PNG 则优先用美术帧）
  enemies/abyss_overlord.gd  深渊督军：扇形齐射 + 限转向速率的追踪弹
  enemies/abyss_overlord_visual.gd 督军立绘：斗篷/兜帽发光眼/胸核/环绕法球/地面法阵/飘带（全程序化）
  enemies/eye_palm.gd        百目魔掌：凝视（有视线才生效）减速 + 5 发小扇形点射
  enemies/filth_golem.gd     腐泥巨怪：150px 泥沼持续减速 + 重击叠减速
  enemies/raging_brain.gd    暴走脑髓：慢速追踪碎片 + 环形冲击 + 贴身击退
  weapons/weapon_data.gd     武器 Resource（类型/伤害/射程/间隔/连发/颜色 + v7.8 感电/链 + v7.9 爆裂/封顶）
  weapons/weapon_manager.gd  挂玩家：左键攻击、右键/Q 切枪、激光按住连发、F 自动索敌、suppressed 禁火、v7.9 武器券状态
  weapons/melee_weapon.gd    刀：扇形范围瞬时判定（可多目标）+ 命中顿帧/震屏
  weapons/bow_weapon.gd      弓：±8° 软锁 + 后坐 + 发射 Arrow 投射物
  weapons/laser_weapon.gd    激光：穿透式空间射线查询（最多 3 个）+ 每个穿透目标独立感电/跳链
  weapons/laser_fx.gd        0.08s 渐隐射线绘制
  weapons/data/              knife.tres / bow.tres / laser.tres（只改数据即可调平衡）
  weapons/projectile/        arrow.gd + arrow.tscn（v7.9 命中后爆裂 / 溅射）
  items/ projectile / pickup / timed_pickup / pickup_art / pickup_effects / pickup_spawner
  fx/    combat_fx / damage_number / slash_fx / hit_spark_fx / shock_aura_fx / zap_arc_fx / zap_chain_fx / blast_ring_fx
  fx/camera_shake.gd      相机震动（trauma 模型，挂在玩家 Camera2D）
  fx/hit_stop.gd          命中顿帧（time_scale 0.05× / 0.04s，三条硬规则见文件头）
  shop/shop_manager.gd    商店逻辑：3 货位 / 售罄占位 / 付费刷新（5·N）/ 波次换货 / v7.9 券保底与退款
  world/merchant.gd       固定商人：光圈摊位程序化绘制 + 交互范围 + 按 E 开摊（可换 world/merchant.png）
  ui/    hud / shop_ui / pause_manager / pause_menu / run_summary / main_menu
assets/
  pixel_mod/              替换用像素素材目录（enemies/ bosses/ player/ weapons/ world/ items/）+ README 说明命名规则
tests/
  smoke_test.tscn + .gd    headless 冒烟测试（波次/武器/精英/Boss/暂停/商店购买/死亡结算）
  pixel_art_test.tscn + .gd headless 像素立绘自检（贴图生成/数据映射/外观绑定/玩家立绘/分裂死亡）
  pickup_test.tscn + .gd   headless 限时道具自检（v7.7：视野门控/到期/刷新/商店独立/回血/武器射程/同屏上限）
  shock_chain_test.tscn + .gd headless 感电传导自检（v7.8：概率/链几何/Boss 规则/定身/多目标各自起链）
  weapon_goods_test.tscn + .gd headless 武器券自检（v7.9：按武器隔离/限购/爆裂/感电封顶/商店保底与退款）
tools/
  run_tests.ps1            一键脚本（smoke / pixel / pickup / shock / goods / preview / game / editor / export）
  export_pixel_art.gd      把程序化立绘导出成 4× 放大 png + 拼图（--script 运行）
  export_pickup_art.gd     把 5 个限时道具图标导出到 assets/pixel_mod/items/（v7.7）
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
弓箭 `Arrow` 为 `collision_layer = 16`、`collision_mask = 6`（敌人 + 障碍）；激光用同样的 `mask = 6` 做空间射线查询。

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

### 像素立绘（v6.0）
| 层 | 文件 | 说明 |
|---|---|---|
| 生成 | `src/units/pixel_art.gd` | 纯代码画像素：`_rect` / `_disc` / `_disc_grad` / `_outline`（1px 描边）。13 个 art id，每张有待机 + 攻击两帧，攻击帧靠**后坐 + 枪口火光 + 姿态偏移**区分。首次访问时生成 `ImageTexture` 并静态缓存（`_cache`），之后零开销 |
| 绑定 | `src/units/pixel_sprite_visual.gd` | `Sprite2D` 子节点：`TEXTURE_FILTER_NEAREST`、按碰撞半径算 `pixel_art_scale`（`sprite 高 = 2r × scale`）、**底部对齐**（精灵底边贴单位脚下）、`flip_h` 跟随朝向、攻击帧只显示 `attack_frame_time` 秒、受击 `modulate` 闪白、狂暴整体染红 |
| 注入 | `src/core/main.gd::_apply_pixel_look()` | 刷怪时读 `data.art` / `ENEMY_ART` 内置映射 → `pixel_idle/pixel_attack/pixel_height/pixel_art_scale`，再 `add_child`。JSON 里写 `art_scale` 可单独放大某只怪 |
| 玩家 | `src/units/player_unit.gd` | 用独立 art id `hero`（白金甲 + 金盔 + 红羽饰），**故意和蓝甲兵 `blue_soldier` 不同色**，防止混在杂兵堆里找不到自己 |
| 替换 | `assets/pixel_mod/{enemies,bosses,player}/<art_id>.png` | `GameData.sprite_for()` 先找真素材，找不到才回落程序化占位；有 `_attack.png` 就用，没有就复用待机帧。命名规则见 `assets/pixel_mod/README.md` |

- 原有的程序化外观（`unit_visual.gd` 的圆/方/菱形 + 朝向指示）仍然保留并垫在像素精灵下，
  **玩家脚下的阵营光环半径会按 `pixel_art_scale` 放大**（`r × scale + 6`），不会被大立绘盖住
- `octo_meow`（章鱼喵）与 `abyss_overlord`（深渊督军）在 `enemies.json` 里标了 `hide_base_visual`，
  走各自的 `_visual.gd` 手绘立绘，**不注入**像素精灵
- 想看图不用开游戏：`-Mode preview` 会把全套立绘导出成 4× 放大的 png，
  `build/pixel_art_preview/_sheet.png` 是一张两行拼图（上排待机 / 下排攻击）

### 手持武器（v6.9 魔焰刃 → v7.6 补齐弓 / 激光）
| 件 | 文件 | 说明 |
|---|---|---|
| 程序化刀 | `src/weapons/weapon_art.gd` | 32×32 品红焰刃：刃身按“到中轴的距离”着色（外深紫 → 品红 → 白炽），锯齿焰边 + 金护手 + 深紫柄。静态缓存；`hilt_uv()/tip_uv()` 给出刀柄/刀尖在贴图里的位置 |
| 程序化弓 | `src/weapons/weapon_art.gd` | 24×36 紫杉长弓：二次贝塞尔画上下弓臂（中段鼓向 +X、握把处最厚）+ 弯弓弦 + 皮革握把 + 金弓梢 / 箭台；`BOW_GRIP` / `BOW_MUZZLE` 给出支点与箭台 UV |
| 程序化激光 | `src/weapons/weapon_art.gd` | 32×20 能量枪：机匣 + 枪管 + 青色能量管 + 枪口环 + 散热鳍 + 能量电池 + 扳机护圈；`LASER_GRIP` / `LASER_MUZZLE` 同上 |
| 持握表现 | `src/weapons/weapon_sprite.gd` | `Node2D` 挂玩家下：**单帧**不切帧，靠 `rotation` tween（0.08s 甩出 / 0.10s 回弹）+ **刀柄支点** + **品红拖尾**读出挥砍；弓 / 激光横放，靠 **后坐角 + 枪口闪光** 读出出手（拖尾关掉，免得和箭 / 光束重复） |
| 真素材 | `assets/weapons/weapon_knife.png` | 存在即优先使用（其次 `assets/pixel_mod/weapons/weapon_knife.png`），缺失回落程序化刀 |
| 真素材（弓 / 激光） | `assets/pixel_mod/weapons/weapon_bow.png` / `weapon_laser.png` | v7.6：可选，存在即优先（其次 `assets/weapons/`），缺失回落程序化弓 / 激光；换图后要补 `pivot_uv` / `muzzle_uv` |
| 预处理 | `tools/white_bg_to_alpha.gd` | 白底 → 透明：四边洪水填充（刀身内部高光不会被抠）+ 去白边 + 裁到内容边界，并打印 `hilt_uv/tip_uv` 参考值 |
| 接入 | `src/units/player_unit.gd` | `weapon_changed → set_weapon()`（刀 / 弓 / 激光三把都有持握配置，切哪把显哪把；未知武器隐藏）、`fired → play_attack()`；`_ready` 里主动同步一次（`WeaponManager` 在子节点 `_ready` 时已经发过信号了） |

换图时最容易踩的三个坑：

- **支点必须是刀柄**：`Sprite2D.offset = -(hilt_uv - 0.5) × 贴图尺寸`。写死像素值只对某一张裁切图成立，
  换图后就会变成“以图心转圈”的飞刀
- **朝左用负 `scale.x` 镜像**（不是 `flip_h`）：`offset` 跟着一起镜像，刀柄仍在原点，左右共用同一套角度
- **对齐角 `align_deg = 46°`**：美术里刀尖相对刀柄朝右上 −46°，要指向“面向”就得 +46°；镜像后同样成立

每把武器一套 `CFG`（`weapon_sprite.gd`）：`align_deg / rest_deg / swing_deg` 管“怎么动”，
`pixel_scale / world_length` 管“多大”，`trail / flash` 管“出手反馈的颜色”：

| 武器 | 程序化 id | 朝向 | 出手动作 | 缩放 | 拖尾 | 枪口闪光 |
|---|---|---|---|---|---|---|
| 刀 `Melee` | `magenta_flame_knife` | `align_deg = 46`（斜画） | 前甩 +75° | `world_length = 40` 反算 | 有 | 品红 `(0.95, 0.55, 0.92)` |
| 弓 `Bow` | `yew_longbow` | `align_deg = 0`（横放） | 后坐 −18° | `pixel_scale = 0.86` | 无 | 箭台金 `(1, 0.84, 0.52)` |
| 激光 `Laser` | `arc_laser` | `align_deg = 0`（横放） | 后坐 −10° | `pixel_scale = 0.82` | 无 | 枪口青 `(0.55, 0.96, 1)` |

> 枪口闪光是一个独立 `Sprite2D`（`z_index = 6`）：画在 `WeaponSprite` 自己身上会被武器贴图（`z = 4`）盖住。

换成真素材（白底大图）：

```powershell
# 1) 抠图 + 去白边 + 裁边界（产物默认覆盖 assets/weapons/weapon_knife.png）
powershell -ExecutionPolicy Bypass -File tools\run_tests.ps1 -Mode knife `
  -SrcImage 'D:\art\weapon_knife_src.png' -Crop '60,20,1150,1200' -MaxSize 512
# 2) 日志末尾会给「支点参考」：把 hilt_uv / tip_uv 填进 weapon_sprite.gd::CFG["Melee"]
# 3) 跑一次 -Mode pixel：贴图来源、画布、支点、甩幅、拖尾、镜像、切枪全都有断言
```

- `world_length = 40`（世界像素）配 `world_length / 刀柄→刀尖像素距离` 自动缩放，
  **多大的图进来都长同一个尺寸**，不用手调 `scale`
- 甩刀期间 `_process` 不碰 `rotation`（交给 tween）；拖尾用世界坐标（`top_level`）采样刀尖，
  面朝左/右、跑动中都不会“拖尾黏在身上”
- 弧光 / HUD 武器文本 / 刀身荧光 都取 `knife.tres::icon_color`（品红 `(1, 0.30, 0.85)`），
  改一处三处一起变

### 攻击特效 = 判定的回放（v7.1）

> 旧写法：判定用 `half_arc / reach`，特效用"命中就画全径、落空就画半径"的猜测值 —— 两边一脱节，
> 就会出现「弧明明扫在敌人身上却没伤害」和「伤害跳了但看不见弧」。
> 新写法：`attack()` 判定时把每个命中者的真实几何记下来，`_sync_fx()` **只用这份记录**作图。

| 层 | 文件 | 说明 |
|---|---|---|
| 刀判定 | `src/weapons/melee_weapon.gd` | `HitRecord{pos, dist, angle}` 逐条记录判定真相；命中吃满 `body_radius`（旧版 0.6 系数取消）；`_sync_fx()` 是唯一的特效出口 |
| 弧光 | `src/fx/slash_fx.gd` | 新增 `setup_arc(中心角, 半角, 半径, 颜色, 透明度)`；旧 `setup()` 保留（敌人近战仍画 110° 挥砍感）。`arc_center / arc_half / arc_radius / arc_alpha` 公开给测试核对 |
| 火花 | `src/fx/hit_spark_fx.gd` | 0.15s 四芒星，只在**真的扣了血**时生成，位置 = 受害者坐标 |
| 工具 | `src/fx/combat_fx.gd` | `slash(..., alpha)` / `slash_arc(...)` / `hit_spark(...)`；弧与火花分别进 `fx_slash` / `fx_spark` 组 |

三条硬规则：

1. **特效只从命中数据生成** —— `_sync_fx()` 的入参就是判定结果，特效层没有"自己拍一个"的机会
2. **判定不过度保守** —— 敌人半径用全额 `body_radius`，弧压到身体边缘就算命中，不再"贴脸空挥"
3. **落空必须长得不一样** —— 半径 = `reach`、透明度 `0.45` 的弱弧，**没有火花**，一眼分辨"没砍到"

| 武器 | 同步点 |
|---|---|
| 🗡️ 刀 | 弧中心 = 命中扇区中心；半角 = 扇区半宽 + 判定半角 × 0.15；半径 = 最远命中 + 10；每个命中者一个火花 |
| 🏹 弓 | 箭在 `body_entered` 里结算伤害**之后**才生成火花；撞墙 / 超射程消散 → 无火花 |
| ⚡ 激光 | 光束终点本来就是射线真实命中点（打多远画多远）；只有打中敌人（真扣血）才补火花 |

- 没上 hit-stop：本项目打击感走 `CameraShake` + 受击闪白 + 伤害数字；`Engine.time_scale`
  会连带影响暂停/结算与自动化测试里的计时器，收益不如风险
  - **v7.3 已补上**（见下一节），代价是三条硬规则必须一条不落地写对
- 敌人近战（`unit_base.gd::_melee_strike`）仍是固定弧：那是给玩家看的**起手预告**，
  故意允许"挥空"，不参与同步

### 命中手感：顿帧 + 穿透（v7.3）

#### 顿帧 `HitStop`（`src/fx/hit_stop.gd`）
真打中的那一瞬间把 `Engine.time_scale` 压到 **0.05** 持续 **0.04s（真实时间）**，然后弹回 1.0。
只在**刀命中**（`melee_weapon.gd`）、**箭命中**（`arrow.gd`，0.03s）、**激光命中**（0.02s）时触发；
落空、打墙**不顿**（和"火花只在真受伤时出现"同一条原则）。

三条硬规则（缺一条都会出事，代码里逐条注释过）：

| # | 规则 | 不这么做会怎样 |
|---|---|---|
| 1 | 已在顿帧里（`time_scale < 1`）直接 `return` | 连砍 5 刀把时间叠加成永久冻结 |
| 2 | 计时用 `delta / Engine.time_scale` 换算回真实时间 | 普通 `Timer` / `create_timer` 的 delta 会被 `time_scale` 缩放，0.05 倍速下 0.04s 要跑 0.8s，容易永远停不回来 |
| 3 | `_exit_tree()` 无条件 `time_scale = 1.0` | 切场景/结算后主菜单一直 0.05 倍速 |

> 顿帧节点是 `PROCESS_MODE_ALWAYS`：`get_tree().paused`（死亡结算）时也能正常到期复位。

#### 激光穿透（`src/weapons/laser_weapon.gd`）
一束光最多打穿 **`MAX_PIERCE = 3`** 个敌人，撞墙/障碍立即停止：

1. 循环 `intersect_ray`，每命中一个敌人就把它加进 `excluded: Array[RID]`
   —— **不排除的话下一次查询会再次命中最近那只**，永远打不穿
2. 从体表 `pos + dir * 0.5` 继续往后查（+0.5 防自碰撞）
3. 命中墙/障碍/已死单位 → `end = pos` 并 `break`（不能"隔墙打死怪"）
4. 一只都没打中 → 光束画满射程（打空也要看得见这一枪放出去了）
5. 火花按受害者逐个生成，位置 = 本体中心；真命中才顿帧 0.02s + 震屏 0.05
   （激光单发只有 5 点伤害，反馈要比刀轻，否则 0.22s 连发会被顿帧拖成"卡顿"）

### 感电传导（v7.8，`src/units/shock_status.gd` + `laser_weapon.gd`）

激光从"单体穿透"升级为**群体控制 + 电弧跳链**：

1. 一束激光仍然最多穿透 3 个敌人，每个受害者先各自结算直伤
2. **每个被穿透命中的目标独立掷 `shock_chance`**（不是整束光只掷一次）
3. 命中后从每个感电目标**各自**向 60px 内最近的"未感电"敌人跳链，最多 2 跳
4. 链伤害按 `chain_falloff` 逐跳衰减：5 → 3 → 2（10 → 6 → 4）；链上目标**必定感电**
5. 已感电目标不会重复受链 / 重复起链；Boss 可以作为中间点，但**不能作为链尾**

| 参数 | 默认 | 位置 |
|---|---|---|
| 感电概率 | 0.25 | `laser.tres::shock_chance` |
| 感电时长 | 0.8s（Boss ×0.4 = 0.32s） | `laser.tres::shock_duration` + `ShockStatus.BOSS_DURATION_MULT` |
| 链搜索半径 | 60px + 目标 `body_radius` | `laser.tres::chain_radius` |
| 最大跳数 | 2 | `laser.tres::chain_max_jumps` |
| 每跳衰减 | 0.6 | `laser.tres::chain_falloff` |

**为什么是"两段式"**：如果边直伤边跳链，A 的链可能先把 B 感电，B 自己的 25% 触发就会被
"已感电"提前吃掉，结果依赖命中顺序。`laser_weapon.attack()` 因此先完成所有直伤 + 所有感电判定，
再按 `shocked_victims` 各自起链 —— 3 个穿透目标就是 3 条独立链，互不抢触发。

**定身边界**：`UnitBase.shock_left` 是唯一状态源；`_unit_tick()` 在感电期间冻结移动 / 后坐 /
攻击冷却，状态机、玩家 `_physics_process`、`WeaponManager.try_attack_at()` 与 5 个 Boss 的
独立计时器（督军齐射 / 魔掌凝视 / 巨怪泥沼 / 脑髓碎片+冲击 / 章鱼喵横扫回调）都有 gate。
所以"感电 = 靠谱的控场"，而不是"只是画一圈黄光"。

**表现**：`CombatFx.shock_aura()` 黄色光环（跟随单位）+ `zap_arc()` 主目标电弧 +
`zap_chain()` 折线电弧；后者公开 `a / b` 局部坐标，自动化测试用 `host.to_global()` 反推，
确保电弧起止点就是真实链跳位置。调平衡优先改 `chain_radius`（60→50），再改 `chain_max_jumps`
（2→1），最后才动衰减。

### 武器专属强化券（v7.9，`weapon_manager.gd` + `upgrades.json`）

商店从"全局属性"扩展到"**针对手里这把武器**"的强化。核心约束只有一句：
**只强化买下时手持的那把武器，绝不改共享的 `.tres`**。

| 券 | 适用 | 效果 | 价格 | 封顶 |
|---|---|---|---|---|
| 磨刀石 | 任意武器 | 该武器伤害 **+15%** | 35 | — |
| 淬火锻柄 | 任意武器 | 该武器射程 **+12%** | 30 | — |
| 灵巧手套 | 任意武器 | 该武器攻速 **+10%** | 40 | — |
| 火药囊 | **仅弓** | 爆裂半径 **+15px**、溅射倍率 **+15%** | 45 | 90px / 0.70 |
| 避雷针 | **仅激光** | 感电概率 **+10%**、链半径 **+10px**、跳数 **+1** | 40 | 45% / 90px / 3 跳 |

四条实现要点：

1. **按武器隔离**：所有增量存在 `WeaponManager.weapon_mods[武器类型]` 的字典里
   （`damage_bonus / range_bonus / rate_bonus / blast_* / shock_*`），`damage_for()`、
   `current_range()`、`current_interval()` 都接受 `weapon_type` 参数。给刀买磨刀石后切到弓，
   弓的伤害仍是 15；换回刀仍是 35。新开一局 = 新 `WeaponManager`，状态自然清零。
2. **每把武器限购一次**：`coupon_purchases["Bow|blast_up"]` 这样的键记录购买；
   `can_apply_coupon()` 先校验（不改状态），`apply_coupon()` 成功后才写记录。
   商店 `restock()` 会把**当前武器已买过的券**从池子里排除，换武器后同名券可再次出现。
3. **封顶不压基础**：`min(base + bonus, max(base, cap))`。所以把 `.tres` 的基础值调高到
   超过 cap 时，封顶不会反而削弱武器；避雷针最多把感电推到 45%、链半径 90px、3 跳。
4. **爆裂快照**：`BowWeapon.attack()` 在出箭瞬间把有效半径 / 溅射倍率写进 `Arrow`；
   箭飞行途中再买火药囊，**这支箭仍按发射时数值结算**。命中主目标后 `_explode()` 只打
   周围其他敌人（主目标绝不重复受伤），火花只给真正掉血的溅射目标，爆裂环半径 = 真实判定半径。

商店侧：`GameData.roll_shop_stock(wave, count, "weapon_coupon", current_weapon, excluded_ids)`
在正常加权抽取前先**保底放 1 张当前武器可用券**；`ShopManager.try_buy()` 先校验再扣钱，
若扣费后应用失败（例如测试中手动换枪）会**原价退回**，不会吞金币。UI 会把
`需要装备弓` / `已购 · 本武器` / `需要 N 金币` 直接写在按钮上。

### 背景 / 商人贴图钩子（v7.5；v7.6 地砖补程序化兜底）

两个**场景级**美术钩子，都是"有 PNG 就用、没有就程序化"，不改一行代码：

| 贴图 | 落地逻辑 | 没有贴图时 |
|---|---|---|
| `assets/pixel_mod/world/background.png` | `main.gd::_setup_background()` 建 `Sprite2D`，`region_rect = arena_size` + `TEXTURE_REPEAT_ENABLED` **平铺**（不是拉伸），`z_index = -10`；`_draw()` 不再画地砖与网格，只保留 3px 竞技场边框 | 程序化 `src/world/arena_art.gd::ArenaArt` 的 64×64 无缝地砖（固定种子 `20260708`，运行时不落盘）+ 160px 网格 |
| `assets/pixel_mod/world/merchant.png` | `merchant.gd::_setup_art()` 在摊位底座上立一张贴图（底边对齐底座 `y=26`、水平居中、`NEAREST`），并跳过斗篷/尖帽/眼睛；光圈、底座、金币光点仍程序化 | 程序化斗篷 + 尖帽商人 |

> 为什么背景要平铺而不是缩放：32×32 的地砖拉成 2200px 会糊成一整块色斑；
> 为什么商人只换人、不换光圈：光圈是"可以按 E"的玩法提示，不能被贴图顶掉。
> 地砖同一张图两条路：`-Mode preview` 会把程序化那张砖**落到** `assets/pixel_mod/world/background.png`
> （已存在就不覆盖），之后游戏走真素材通道 —— 玩家改图不用碰代码。

### 限时道具（v7.7）

不打断战斗的"踩到就爽"补给：`PickupSpawner` 每 6~11s 在玩家周围 **300~540px** 环形刷 1 个，
同屏最多 3 个（按 `timed_pickups` 组计数，不数已 `queue_free` 的节点）。

| 道具 | 形状 | 效果 | 持续时间 |
|---|---|---|---|
| 疾跑靴 | 黄色靴 + 青色翼 | `speed_mult = 1.4`（+40% 移速） | 3.0s |
| 攻速狂潮 | 青色闪电 | `rate_bonus = +0.35`（与商店攻速**相加**） | 3.0s |
| 大剑化 | 交叉双剑 | 射程 ×1.5、伤害 ×1.1（刀/弓/激光同时生效） | 3.0s |
| 红心 | 红心 | 回复 **15% 最大生命** | 3.5s |
| 大红心 | 亮红心 + 星芒 | 回复 **30% 最大生命**（封顶不溢出） | 3.5s |

三条关键实现（也是最容易写错的地方）：

1. **进视野才倒数**：`TimedPickup._physics_process` 先用
   `Camera2D.get_screen_center_position()` + 半视口×`zoom` + 32px 余量判断；
   在镜头外 `_remaining` 一动不动，玩家绕路发现后才开始 3/3.5s 倒计时。
   （不能读 `camera.global_position`：镜头有 smoothing 与 limit，会和真实画面错位。）
2. **计时用 `delta`**：暂停时物理帧不走，倒计时自然冻结；用
   `Time.get_ticks_msec()` 会出现"暂停 3 秒回来道具没了"。
3. **乘区从零重算**：`PickupEffects` 保存 `{id: {def, remaining}}`，任何增删/到期都
   重新把所有 active 道具加一遍，写回 `WeaponManager.range_mult / damage_mult / rate_bonus`
   与 `UnitBase.speed_mult`。**不做 `*= / ÷`**，所以同名刷新不叠加、到期不残留，
   也不会把商店买的攻速/移速一起抹掉。

- 数值全部在 `data/pickups.json`（`lifetime / value / damage_mult / heal_ratio / tint`），
  改数值不用改代码；缺文件时只是"本局不刷道具"，主流程照常启动。
- 图标优先用 `assets/pixel_mod/items/<id>.png`，缺失则回落到
  `src/items/pickup_art.gd` 的 32×32 程序化图标（与敌人立绘同一套思路）。
- 拾取反馈：`CombatFx.buff_ring()` 扩散圆环 + 名称飘字；回血用 `heal_burst()` 绿色粒子；
  剩余 <1s 时图标闪烁并收缩；`SfxManager.play("pickup")` 是独立合成的上滑音。
- 染色优先级：大剑化 > 攻速 > 疾跑（只染 `PixelVisual` 父节点，不覆盖受击白闪）。

## 5. 测试

### 5.1 编辑器内手动测试（推荐先跑一遍）

```powershell
& 'C:\Program Files\Godot\Godot_v4.7.2-stable_mono_win64.exe' -e --path 'D:\Game\1\turn_game2026\turn-project'
```

首次打开等右下角导入完成，然后：

| 步骤 | 操作 | 预期 |
|---|---|---|
| 1 | 按 `F5`（运行项目） | 进入主菜单（`main_menu.tscn`） |
| 2 | 点"开始游戏" | 进入 `main.tscn`，角色出现在竞技场中央，HUD 显示"波次 1"与"武器 魔焰刃 · 近战 · 35 伤害 / 0.60s"（数值含本机局外加成） |
| 3 | `WASD` 移动、`Shift` 冲刺 | 平滑加速、分离、绕开障碍；冲刺有冷却 |
| 4 | 鼠标左键攻击，右键 / `Q` 切换武器 | 刀：品红扇形斩击弧 + 手上刀绕刀柄甩一下并拖出荧光尾；弓：箭矢飞出并在命中处掉血；激光：瞬发青色射线（0.08s 渐隐），命中后 25% 概率冒黄色感电光环/电弧。HUD 武器名/伤害/间隔随之变化 |
| 5 | 按住左键用激光 | 每 0.22s 连发一条射线（弓/刀按住不会连发）；感电目标会被定身，并各自向 60px 内最近的未感电敌人跳 2 跳电弧 |
| 6 | 按 `F` 开自动战斗 | 角色自行索敌、追击，并用**当前武器**开火（切枪后立刻换招）；伤害数字与手动一致 |
| 7 | 走到出生点上方的商人身上（90px 内）按 `E`，点第一件货（或按 `1`） | 货摊 3 件货，显示稀有度/名称/说明/价格；购买后金币减少、属性生效、该货位变"已售罄"；刷新价 `5 → 10` |
| 8 | 挂机到第 3 波 | 橙色发光精英「碎裂督军」登场，带名字与 110×12 常驻血条 |
| 9 | 挂机到第 5 波 | 粉色 Boss「章鱼喵」+ 2 护卫（九帧精灵：猫耳/猫须/ω 嘴/触须吸盘）；打到半血整只泛红狂暴（提速、攻速提升） |
| 10 | `ESC` | 暂停菜单（继续 / 重开 / 回主菜单 / 退出），背景乐压低不静音 |
| 11 | 继续挂机到死亡 | 结算面板显示击杀/金币/灵魂，灵魂入账 |
| 12 | 回主菜单买"攻击/生命/移速" | 灵魂减少、等级 +1，重开一局应看到属性加成 |

调试辅助（编辑器内）：

- **断点**：在脚本行号左侧点击 → `F5` 启动后命中；`F10` 单步、`F11` 步入
- **错误/输出**：底部「调试器 → 错误」面板；运行时 `print()` 在「输出」
- **性能**：调试器「监视 / 性能」看 FPS、物理时间
- **转向可视化**：选中敌人/玩家，Inspector 勾 `debug_steering`（或启动参数 `-- --debug-steering`）
- **F6**：只运行当前打开的场景（想在 `main.tscn` 里反复调参时用）

### 5.2 headless 自动化冒烟测试

```powershell
& 'C:\Program Files\Godot\Godot_v4.7.2-stable_mono_win64_console.exe' --headless `
  --path 'D:\Game\1\turn_game2026\turn-project' res://tests/smoke_test.tscn
```

或直接 `powershell -ExecutionPolicy Bypass -File tools\run_tests.ps1`（自动找 Godot 并打印日志）。

会自动：加载战场 → 暂停/恢复 → 三武器切换 + 三种攻击命中木桩 → 相机震动 →
购买升级 → 强制进入第 3 波（精英）→ 强制进入第 5 波（Boss）+ 半血狂暴 →
自动战斗（`suppressed` 禁火 + 当前武器开火 + 与手动共用冷却）→
**新 Boss 链（40/45/50/55/60）+ 四套机制** → **激光穿透** → **顿帧** →
死亡触发结算 → 校验局外灵魂购买 → 退出（exit code 0）。

> 跳波使用 `main.gd::debug_start_wave(n)`（仅供调试/测试：停表、清空 pending、立即开波），
> 正常游玩仍由"清空全场 → 4s 间歇 → wave+1"推进。

日志同时写入 `user://smoke_log.txt`（headless 下 stdout 是块缓冲，重定向时看不到实时输出）。
用 PowerShell 查看时加 `-Encoding UTF8`，否则中文会乱码：

```powershell
Get-Content "$env:APPDATA\Godot\app_userdata\Rogue Incremental Demo\smoke_log.txt" -Tail 30 -Encoding UTF8
```

已通过的行为（实测数据，武器伤害会随本机存档的攻击等级提高）：
- 武器循环：`刀(Melee) → 弓(Bow) → 激光(Laser) → 刀`，HUD 标签同步为「武器 魔焰刃 · 近战 · 50 伤害 / 0.60s (右键/Q)」
- 刀 26px 命中 `30 + 攻击加成`；弓 180px 箭矢命中 `15 + 攻击加成`（箭速 775 + 软锁 8°）；激光 280px 射线命中 `5 + 攻击加成`
  （本机存档加成 +20 时实测为 `50 / 35 / 25`；新存档加成为 0，即 `30 / 15 / 5`）
- 自动战斗：`suppressed=true` 时 `try_attack_at` 被拒、木桩 0 伤害；`auto_fire=true` 时自动开火一次造成 52（刀），
  随后手动攻击被同一冷却拒绝（共用冷却）
- 波次规则：`1:Normal  3:Elite  5:Boss  6:Elite  10:Boss  15:Boss`
- 精英波：第 3 波生成 1~2 只「碎裂督军」，半径 28、HP 216/216、血条 `110×12` 可见、名字可见、金币 24
- Boss 波：第 5 波「章鱼喵」+ 2 护卫，半径 42、HP 713；打到约 356 触发狂暴（速度约 ×1.5、攻速倍率 1.00→1.35、本体泛红），血条 `150×13`、`max=713`
- 自动战斗开启后 2 秒内击杀 4 只（kills `0→4`）；约 12s 被第 5 波 Boss 围攻阵亡并进入结算
- 金币掉落/吸附、清波奖励、商人购买/付费刷新与属性生效（伤害/生命/攻速等）
- 暂停 → 恢复、死亡 → `run_summary.visible = true` → 结算文本正确
- `finish_run` 灵魂入账 → `buy_meta` 购买成功 → `meta_save.cfg` 落盘，**跨进程重开仍生效**
- 相机震动：`shake(0.6)` → `trauma=0.58 offset=(-0.41,-1.51)` → 1s 后 `trauma=0.000 offset=(0.00,0.00)`
- BGM 压低：暂停 `bgm_ducked=true vol=-30.0dB` → 恢复 `bgm_ducked=false vol=-18.0dB`
- 同型速度浮动：6 只同型 `min=90.6 max=100.9 均值=97.0`（离差 -6.6%/+4.0%，落在 ±8% 内）
- 特效同步（v7.1）：刀命中 2 只木桩 → 真实受伤 2 / 火花 2，弧半径 `36.7 + 10 = 46.7`、半角 40.6°、
  全部命中点被罩住（`溢出 0.00°`）；刀落空 → 火花 0、弱弧透明度 `0.45`、半径 = `reach 51`；
  弓 1 命中 → 1 火花；激光 1 命中 → 1 火花，火花落在木桩本体
- 新 Boss 链（v7.4）：`40→瘟疫骷髅(HP 10230) / 45→百目魔掌(13728) / 50→腐泥巨怪(24250) / 55→暴走脑髓(15204) / 60→瘟疫骷髅`
  —— 五只全部有像素立绘、全部 `is_boss`，第 60 波回到链条第一个（说明会循环）
- 新 Boss 机制：瘟疫骷髅击杀后裂出 **3 只疫骨小鬼**；百目魔掌 `cast_gaze=true` 且玩家移速倍率 `0.55`
  （上限 `111/202`）；腐泥巨怪泥沼把玩家压到 `0.50`（`101/202`），**1.0s 后自动恢复 1.00/202**；
  暴走脑髓 `scream()` 生成 **10 发**环形弹幕并把贴身玩家击退 `320px/s`
- 激光穿透（v7.3）：4 只木桩排成 130/200/270/340px 直线 → 掉血 `[1]25 [2]25 [3]25 [4]0`，
  正好打穿 3 只（`MAX_PIERCE`），火花 3 个 = 真实受伤 3 个
- 顿帧（v7.3）：`freeze()` → `time_scale=0.050`；再 `freeze(0.5s, 0.02×)` 仍 `0.050`（**不叠加**）；
  0.15s 真实时间后回到 `1.000`（自动复位）

### 5.3 headless 像素立绘自检

```powershell
powershell -ExecutionPolicy Bypass -File tools\run_tests.ps1 -Mode pixel
# 等价于：godot --headless --path . res://tests/pixel_art_test.tscn
```

约 2 秒跑完，退出码 0 即通过；日志在 `user://pixel_art_test_log.txt`。分八段：

| 段 | 校验内容 |
|---|---|
| 1. 程序化贴图 | **17 个 art id** 全部可生成、画布尺寸对（32×32，`mecha_twin`/`filth_golem` 48×48，`plague_skull`/`eye_palm` 40×40，`raging_brain` 36×36）、不透明像素 ≥ 80（防止画空）、攻击帧与待机帧**逐像素不同**、同 id 二次访问命中静态缓存（同一实例）、未知 id 返回 `null` |
| 2. 数据映射 | `GameData.enemy_art()` 内置映射、`sprite_for()` 取到对应贴图、`sprite_height()` 原始像素高、`clear_sprite_cache()` 后仍能重新解析 |
| 3. 外观绑定 | 实例化 `enemy.tscn` + 注入像素字段 → `Sprite2D.texture` 正确、`TEXTURE_FILTER_NEAREST`、`scale` 与 `pixel_art_scale` 一致、精灵底边对齐脚下、`flip_h` 随朝向、攻击帧到点自动回落待机、受击闪白、狂暴染红、精英血条位置随立绘高度上移；**反向用例**：不注入时回落到几何外观且 `has_pixel_sprite() == false` |
| 4. 玩家 / 5. 分裂 | 玩家用 `hero` 立绘（≠ 蓝甲兵）、`PlayerUnit` 已挂像素精灵；刷 `green_splitter` → 打死 → **先**分裂出 2 只 `zombie_spawn`（HP = 父 HP × `split_hp_scale`、金币压到 1、不会再分裂、血条 `max` 与血量一致、子代同样带立绘）**再**判清波 |
| 6. 手持武器（v6.9 / v7.6） | 三把武器都有持握配置与可解析贴图；`TEXTURE_FILTER_NEAREST`、`z_index=4`、**支点 = 握把**（`offset` 对齐 `-(pivot_uv-0.5)×尺寸`）、出手 0.04s 内 Δ>0.2rad、0.18s 后回弹待机角；**弓 / 激光**出手有枪口闪光、闪光中心与 `muzzle_position()` 重合（差 0px）、0.14s 后自动收起、拖尾开关为 `false`（刀为 `true` 并记 ≥2 点）；朝左负 `scale.x` 镜像；切刀 → 弓 → 激光逐把显形、真实 `try_attack_at()` 能打到桩 |
| 7. 武器程序化贴图（v7.6） | 弓 `24×36` / 激光 `32×20` 画布、握把与枪口像素**不透明**（支点不悬空、闪光有落点）、不透明像素 ≥ 80、同 id 二次访问命中静态缓存；`bow.tres` / `laser.tres` 的 `icon_color` 与美术主色一致（弓身金 / 枪身青） |
| 8. 竞技场地砖（v7.6） | `ArenaArt.tile()` 能出 64×64 无缝砖、整块不透明（平铺不留洞）、命中静态缓存；`main.tscn` 里 Background 精灵存在、`TEXTURE_REPEAT_ENABLED`（不是拉伸）、`region_rect` 覆盖整个竞技场、`z_index=-10`；日志打印「地面来源：真素材 / 程序化」 |

> 分裂必须先于 `_check_wave_clear`：否则场面已"清空"，子代成了永远打不完的孤儿。
> 这条顺序在 `main.gd::_on_enemy_died` 里，测试第 4 段就是它的回归护栏。

### 5.4 headless 限时道具自检（v7.7）

```powershell
powershell -ExecutionPolicy Bypass -File tools\run_tests.ps1 -Mode pickup
# 等价于：godot --headless --path . res://tests/pickup_test.tscn
```

约 2 秒跑完，退出码 0 即通过；日志在 `user://pickup_test_log.txt`。分九段：

| 段 | 校验内容 |
|---|---|
| 1. 配置 / 素材 | `pickups.json` 正好 5 个 def、生命周期 ≥3s、同屏上限 3；未知道具返回空字典；5 张 `assets/pixel_mod/items/*.png` 已导入 |
| 2. 程序化图标 | 5 个 id 都能生成 32×32 贴图、不透明像素 ≥60（防止画空） |
| 3. 视野门控 | 900px 外 `in_player_view()==false` → 喂 0.5s delta 后 `is_counting()==false` 且剩余仍 3.0s；玩家上方 100px → 开始倒数 |
| 4. 到期 | 3.5s 红心首帧后剩 3.4s、3.49s 仍在、3.51s `queue_free`；3.0s 靴首帧后剩 2.9s |
| 5. 乘区 | 大剑化 `range_mult=1.5 / damage_mult=1.1`、武器射程 51→76.5；攻速 `rate_bonus=0.35` 且间隔 0.600→0.444；疾跑 `speed_mult=1.4` 且 `steering.max_speed = move_speed×1.4`；染色取大剑化；`tick(3.0)` 后全部复位 |
| 6. 刷新 | 同名靴走 2s 后剩 1s → 再拾取回到 3s，`speed_mult` 仍 1.4（**不是 1.8**） |
| 7. 商店独立 | 先买攻速 +0.12 / 移速 +20，再叠道具，到期后 `attack_rate_mult` 与 `move_speed` 原值不变，`rate_bonus` 归零 |
| 8. 回血 | 红心 15%：40 → 60；大红心 30% 封顶在 `max_hp`；视野外 `try_pickup()` 返回 false（不能隔空拾取） |
| 9. 武器 / 上限 | 刀在 1.35×射程处无 buff 砍不到、吃大剑化后能砍到且掉血 = `damage_for(30)`；spawner 连催 6 次仍只有 3 个，最近生成距离 ≥300px |

### 5.5 headless 感电传导自检（v7.8）

```powershell
powershell -ExecutionPolicy Bypass -File tools\run_tests.ps1 -Mode shock
# 等价于：godot --headless --path . res://tests/shock_chain_test.tscn
```

约 2 秒跑完，退出码 0 即通过；日志在 `user://shock_chain_test_log.txt`。分九段：

| 段 | 校验内容 |
|---|---|
| 1. 数据 | `laser.tres` 的 `shock_chance / shock_duration / chain_radius / chain_max_jumps / chain_falloff` 与默认值一致 |
| 2. 概率 | 概率 0 → 不感电、无电弧；概率 1 → 感电 0.8s、生成主目标电弧 |
| 3. 链几何 | 2 跳命中 2 个目标；5 → 3 → 2 伤害；起点不掉血；链目标必定感电 |
| 4. 链规则 | 60px 内无人立即断裂；已感电目标跳过；`max_jumps=2` 时第 3 个目标完全安全 |
| 5. Boss | Boss 不能做链尾（链在中间点后停止）；Boss 做中间点时长 0.32s，后一个普通目标仍 0.8s |
| 6. 特效回放 | `ZapChainFx.a/b` 用 `host.to_global()` 反推后与真实 from→b / b→c 位置逐点一致 |
| 7. 定身 | 感电时 velocity / recoil 清零、攻击冷却冻结、`can_attack=false`、状态机 `state_time` 冻结、玩家 `try_attack_at` 被拒且不能移动；到期自动恢复 |
| 8. 乘区 | `damage_mult=2` 时直伤 10，链伤害 6 → 4（不再二次乘 2） |
| 9. 多目标 | 3 个穿透直伤目标各 5，侧目标各 3，生成 **3 条独立链**，6 个目标全部感电 |

### 5.6 headless 武器券自检（v7.9）

```powershell
powershell -ExecutionPolicy Bypass -File tools\run_tests.ps1 -Mode goods
# 等价于：godot --headless --path . res://tests/weapon_goods_test.tscn
```

约 3 秒跑完，退出码 0 即通过；日志在 `user://weapon_goods_test_log.txt`。分七段：

| 段 | 校验内容 |
|---|---|
| 1. 数据 | 5 张券都有 `tag=weapon_coupon` + `once_per_weapon`；火药囊限定弓且 `radius=15 / mult=0.15`；避雷针限定激光且 `shock=0.10 / radius=10 / jumps=1`；`bow.tres` 基础爆裂 45px / 0.40，`laser.tres` 三个 cap 正确 |
| 2. 通用券 | 刀买磨刀石：刀 30→35，**弓仍 15**；再买同券被拒（`磨刀石已经强化过这刀了`）；淬火锻柄只把弓射程 220→246.4，刀射程不变；灵巧手套把刀间隔 0.600→0.545；切到弓可再买磨刀石，弓只吃自己的券，刀的 35 不被重复结算 |
| 3. 弓爆裂 | 裸弓命中主目标 15 + 副目标 6（40%）；一次命中只生成 1 个 `fx_blast` 环，环半径 = 45；箭飞行中买火药囊，**这支箭仍是旧数值**；升级后主目标仍只吃一次 15、副目标 8（55%），环半径 = 60 |
| 4. 爆裂封顶 | 用一张 `radius=500 / mult=10` 的测试券把有效值推到 90 / 0.70，验证封顶且不压 `.tres` 基础 |
| 5. 避雷针 | 裸激光 25% / 60px / 2 跳 → 避雷针 35% / 70px / 3 跳；同激光不能重复买；4 个木桩排成 40px 直线，链伤害 `10→6→4→2` 且起点不掉血；封顶测试券把值锁在 45% / 90px / 3 跳 |
| 6. 跨武器 | 避雷针在刀上返回 `需要装备激光`，火药囊在刀上返回 `需要装备弓` |
| 7. 商店 | 波次 3 至少 1 张刀可用券；买下后金币按该券价格扣除（实测 `1000→965` 或 `1000→960`，取决于抽到磨刀石/灵巧手套）、购买记录写进 `Melee`、格子变售罄；连续 8 次刷新都不出现已购券、且每次都保底 1 张可用券；持刀买火药囊被拒且**不扣钱/不写记录**，换弓后可买；同一把弓第二次买被拒且不扣钱；0 金币买避雷针被拒、金币不被扣成负数 |

> 这套测试的重点不是"数值对不对"，而是三条边界：**券跟着武器走、不污染共享 `.tres`；
> 限购按武器各算一次；扣钱前必须已经确认能应用**。任何一条写漏，上面都有对应断言会红。

## 6. 常调参数速查

| 想改什么 | 改哪里 |
|---|---|
| 难度曲线 | `main.gd::_wave_size` / `start_wave`（间隔）/ `_spawn_from_data`（成长系数） |
| 玩家手感 | `player_unit.gd::_base_move_speed`、`scenes/units/player.tscn`（HP/伤害/射程/冷却）、`SteeringComponent` 的加速度与分离参数 |
| 武器数值 | `src/weapons/data/knife.tres` / `bow.tres` / `laser.tres`（伤害 / 射程 / 间隔 / 连发 / 颜色） |
| 武器伤害成长 | `player_unit.gd::BASE_DAMAGE` 与 `weapon_damage_bonus`（升级/局外攻击力自动叠加） |
| 武器实际攻速 | `weapon_manager.gd::current_interval()`（下限 `0.06s`，攻速倍率下限 `0.25`） |
| 手持武器大小 / 持握位置 | `weapon_sprite.gd::CFG[<类型>]` 的 `pixel_scale`（刀用 `world_length` 反算）、`hand_right / hand_left` |
| 出手反馈（甩幅 / 后坐 / 闪光） | 同表 `swing_deg`（刀 +75°、弓 −18°、激光 −10°）、`flash`（颜色）、`muzzle_flash_size`（默认 16px）、`flash_time`（0.14s） |
| 自动索敌宽容度 | `weapon_manager.gd::_auto_fire_tick()` 的 `current_range() + t.body_radius`（v7.2 去掉了 0.8 折扣：自动战斗的"能打"必须和刀的真实判定一致） |
| 弓的软锁 / 后坐 / 箭速 | `bow_weapon.gd::AIM_ASSIST_DEG`（±8°）/ `RECOIL_PUSH`（26）/ `ARROW_SPEED`（775） |
| 箭矢命中框 | `arrow.gd::HITBOX_MULT`（1.5；改的是 `duplicate()` 出来的副本，不动共享 sub-resource） |
| 激光穿透个数 | `laser_weapon.gd::MAX_PIERCE`（默认 3；撞墙永远停，不受这个值影响） |
| 感电概率 / 时长 / 链半径 / 跳数 / 衰减 | `src/weapons/data/laser.tres` 的 `shock_chance` / `shock_duration` / `chain_radius` / `chain_max_jumps` / `chain_falloff` |
| 武器券效果 / 价格 / 适用武器 | `data/upgrades.json` 的 `effect` / `value` / `radius` / `mult` / `shock` / `jumps` / `cost` / `requires_weapon` |
| 武器券封顶 | `.tres` 的 `shock_chance_cap` / `chain_radius_cap` / `chain_max_jumps_cap` / `blast_radius_cap` / `blast_mult_cap`（`weapon_manager.gd::effective_*` 读取） |
| 弓爆裂基础值 | `bow.tres` 的 `explode_radius` / `explode_damage_mult` / `explode_color`（判定在 `arrow.gd::_explode`） |
| 商店武器券保底 | `shop_manager.gd::restock()` 传入的 `weapon_coupon` 与 `game_data.gd::roll_shop_stock()` 的 `guarantee_tag` |
| Boss 感电时长倍率 | `src/units/shock_status.gd::BOSS_DURATION_MULT`（默认 0.4，即 0.8→0.32s） |
| 顿帧时长 / 强度 | `src/fx/hit_stop.gd::DEFAULT_DURATION`（0.04s）/ `DEFAULT_SCALE`（0.05）；调用点在刀/箭/激光的真命中分支 |
| 减速 / 击退 | `unit_base.gd::apply_slow(mult, duration)`、`add_recoil(dir, force)`、`RECOIL_DECAY`（325px/s²）；Boss 侧参数在各自脚本的 `@export` |
| 新 Boss 链起点 / 顺序 | `main.gd::NEW_BOSS_START_WAVE`（40）与 `NEW_BOSS_CHAIN`（四只 id 的顺序） |
| 自动战斗站位 | `player_unit.gd::_auto_direction()` 的 `current_range() * 0.78`（夹在 26~260px） |
| 波次类型频率 | `main.gd::elite_every` / `boss_every`（默认 3 / 5） |
| 精英 / Boss 属性 | `data/enemies.json` 的 `elite` / `boss` 条目（`rank` 必须保持 `elite` / `boss`，否则会进随机池） |
| 精英 / Boss 成长 | `main.gd::_spawn_from_data` 的 `hp_growth`（精英/Boss 0.22，小怪 0.16） |
| Boss 狂暴 | `unit_base.gd::take_damage` 的 0.5 阈值与 `_enrage()` 里的速度/攻速倍率 |
| 敌人种类 | `data/enemies.json`（新增 `rank: "minion"` 条目即生效，无需改代码） |
| 商人货池 | `data/upgrades.json`（`rarity` / `cost` / `min_wave` / `weight`） |
| 商人货位 / 刷新涨 / 稀有度权重 | `scenes/ui/shop_ui.tscn` 里 Card1~3 数量、`shop_manager.gd::REFRESH_BASE_COST`、`game_data.gd::RARITY_WEIGHT` |
| 商人位置 / 交互半径 | `scenes/main.tscn` 的 `Merchant.position`、`src/world/merchant.gd::interact_range` |
| 竞技场地砖（种子 / 砖块 / 色阶） | `src/world/arena_art.gd::SEED`（固定 → 每次启动同一张）、`BRICK_W / BRICK_H / TILE`、`BASE / BRICK_A / BRICK_B`、`MOSS` |
| 经济 | `game_manager.gd::finish_run`（灵魂公式）、`shop_manager.gd::get_refresh_cost`（刷新涨价）、`main.gd::_check_wave_clear`（波次奖励） |
| 竞技场 | `main.gd::arena_size` / `obstacle_count` |
| 音效 | `sfx_manager.gd::_tone(f0, f1, duration, amp, wave_type)` |
| 屏幕震动强度 | `scenes/units/player.tscn → Camera2D` 上的 `max_offset / decay / jitter`；触发点在 `unit_base.gd`（受伤/暴击/精英死亡/狂暴）与 `main.gd::_on_enemy_died` |
| 背景乐 | `sfx_manager.gd::_make_bgm()`（和弦表 / BPM / 音量 `BGM_BASE_DB` `BGM_DUCK_DB`） |
| 敌人速度浮动 | `main.gd::_spawn_from_data` 里的 `randf_range(0.92, 1.08)` |
| 转向调试线 | `UnitBase.debug_steering`（Inspector 勾选），或启动加 `-- --debug-steering` |
| 立绘大小 | `main.gd::_apply_pixel_look()` 的默认 `art_scale`（1.15）；单只怪可在 `enemies.json` 里写 `art_scale` |
| 立绘"分辨率" | `pixel_art.gd::CANVAS`（32 改成 48/64 等于提一档细节，所有画法坐标要一并放大） |
| 立绘画法 / 配色 | `pixel_art.gd` 的 `_art_xxx()` 与 `_XXX_PALETTE`（改色板即可整体换皮，如 `_HERO_PALETTE`） |
| 攻击帧停留 | `pixel_sprite_visual.gd::attack_frame_time`（默认 0.14s，实际再除以攻速倍率） |
| 换真素材 | 同名 PNG 丢进 `assets/pixel_mod/{enemies,bosses,player}/`（命名见该目录 README） |
| 背景 / 商人贴图 | `assets/pixel_mod/world/background.png`、`world/merchant.png`（丢图即接管；逻辑在 `main.gd::_setup_background` / `merchant.gd::_setup_art`） |
| 限时道具刷新 / 同屏上限 / 环形半径 | `data/pickups.json` 的 `spawn_interval` / `max_on_field` / `spawn_min_radius` / `spawn_max_radius` | 6~11s / 3 / 300~540px |
| 限时道具数值 / 时长 / 染色 | 同文件每个 def 的 `value` / `damage_mult` / `heal_ratio` / `lifetime` / `tint` | 见 4.x 限时道具表 |
| 道具乘区重算 | `src/items/pickup_effects.gd::_recompute()`（从零累加，禁止 `*=` / `/=`） | — |
| 道具图标 | `assets/pixel_mod/items/<id>.png`（丢图即接管）；缺失回落 `src/items/pickup_art.gd` | 32×32 |
| 死亡分裂 | `data/enemies.json` 的 `split_count` / `split_hp_scale` / `split_enemy`（绿僵 2 只 ×0.30；瘟疫骷髅 3 只 ×0.10） |

## 7. 已知取舍

- 美术/音效 100% 程序化生成，属于"先跑通手感"的占位方案：敌人/玩家立绘是运行时画的
  32×32 像素精灵（`pixel_art.gd`），**替换通道已经打通**——同名 PNG 丢进 `assets/pixel_mod/`
  即覆盖，无需改代码；音效仍是 PCM 合成，后续可直接换成音频文件
- 障碍物为静态散布，敌人避障用 ShapeCast 前方探测，未做完整寻路（够用但会有绕行迟滞）
- 掉落物只被玩家吸附；不捡的金币 30s 后消失
- 敌我感知每 0.15s 才刷新一次靶子（性能考虑）
- **自动战斗不会自动切武器**：`F` 后仍使用当前武器（刀贴脸，弓/激光在 `current_range*0.78` 处停步），
  想远程风筝要先右键切好；`WeaponManager.suppressed` 为全屏 UI 预留硬闸，暂停本身已靠
  `get_tree().paused` 冻结 `_physics_process` 与输入，所以当前无需额外置位
- **激光不用 RayCast2D 节点**：`RayCast2D.force_raycast_update()` 在非物理帧会使用上一物理帧的变换，
  鼠标点击时容易漏检；改为 `PhysicsRayQueryParameters2D` 直接查询（`mask=6`，排除玩家自身，
  起点从身体边缘外开始）。视觉上仍是瞬发射线 + 0.08s 渐隐
- 精英/Boss 的差异来自"体型 + 专属立绘 + 常驻血条 + 半血狂暴 + 专属机制"；
  第 5/10/15 波章鱼喵与 20+ 深渊督军仍可用激光远距离风筝，40 波起的四只新 Boss
  才开始"惩罚站桩"（凝视减速 / 泥沼减速 / 环形击退）
- 测试里的木桩只关 `_physics_process`（含状态机），保留物理体；若直接
  `process_mode = DISABLED`，木桩会从物理空间消失，导致箭矢/射线都检测不到
- 导出用的是 **mono 模板**（本机只装了 mono 编辑器+模板）：产物约 105MB 单文件。纯 GDScript 工程不会加载 C# 程序集，
  但 exe 内仍含 .NET 宿主（`hostfxr`）；若朋友机器双击无反应，再换成标准版（非 mono）模板重导
- **本机组织的"应用程序控制策略"（WDAC/Device Guard）会拦截所有新生成的未签名 exe**，
  报"应用程序控制策略已阻止此文件"。这是环境策略，不是构建问题：
  - `--export-release` / `--export-pack` 均 exit 0、stderr 为空
  - 用导出的 **pck**（同一份资源集）在 Godot 运行时里 `--main-pack` 启动：exit 0，无 ERROR / 无 WARNING
  - 本轮首次导出的副本在策略生效前实测启动成功（`--headless --quit-after 120`，exit 0）
  - 换一台机器或把 `build/` 加入白名单即可双击试玩
- 强制退出（`--quit-after` / 冒烟测试里 `get_tree().quit()`）时仍会打印
  `2 ObjectDB instances were leaked at exit`，`--verbose` 显示泄漏的是
  `AudioStreamWAV` + `AudioStreamPlaybackWAV`（BGM 的播放对象，退出瞬间音频服务器尚未回收）；
  **不影响 exit code（仍为 0）**，加 `-- --no-bgm` 启动即可完全消除该警告。
  正常关窗口退出一般看不到；若需要"零警告"的 CI 日志，用 `-- --no-bgm` 跑测试
- 自动化调试可用 `-- --no-bgm` 关掉背景乐（便于定位音频相关问题）
