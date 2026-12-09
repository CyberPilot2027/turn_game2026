# 像素素材替换目录（v6.0 → v7.7）

游戏默认用**程序化生成的像素立绘**（`src/units/pixel_art.gd`，运行时画进 `ImageTexture`，
不落盘、不需要导入）。把真素材 PNG 按下面的命名丢进本目录，就会**自动优先使用真素材**，
不用改一行代码（`GameData.sprite_for()` 先查这里，查不到才回落程序化占位）。

## 目录 / 命名

```
assets/pixel_mod/
  enemies/   <art_id>.png   + <art_id>_attack.png     # 杂兵
  bosses/    <art_id>.png   + <art_id>_attack.png     # 精英 / Boss
  player/    hero.png       + hero_attack.png         # 玩家
  weapons/   weapon_knife.png / weapon_bow.png / weapon_laser.png   # 手持武器（单帧，无 _attack）
  world/     background.png  + merchant.png           # 场景（v7.5，见下）
  items/     boots.png / bolt.png / swords.png / heart.png / big_heart.png   # 限时道具（v7.7）
```

- `world/` 是 v7.5 新增的两个**场景级**钩子（都不是单位立绘，不走 `_attack` 那一套）：
  - `world/background.png`：竞技场地砖。存在时 `main.gd::_setup_background()` 会建一张
    `Sprite2D`，用 `region_rect = 竞技场尺寸` + `TEXTURE_REPEAT_ENABLED` **平铺**贴图
    （32×32 的地砖不会被拉成 2200px 的一大块糊图）；同时 `_draw()` 不再画程序化地砖与网格，
    只保留最上层 3px 的竞技场边框。建议 32×32 或 64×64 无缝四方连续。
    没图时回落程序化 `src/world/arena_art.gd::ArenaArt`（64×64 无缝砖）；
    `tools\run_tests.ps1 -Mode preview` 会把同一张砖落地到本目录的 background.png。
  - `world/merchant.png`：固定商人的立绘。存在时 `merchant.gd::_setup_art()` 会在摊位底座上
    立起一张贴图（底边对齐底座 y=26、水平居中），并跳过程序化画的斗篷/尖帽；
    交互光圈、底座、环绕金币光点仍然程序化（那些是玩法提示，不能被贴图顶掉）。
    建议 ≤ 48×64、透明背景、朝右。

- `items/` 是 v7.7 新增：5 个限时道具图标，文件名 = `data/pickups.json` 里的 `id`。
  `TimedPickup` 先 `GameData.load_sprite("items/<id>.png")`，缺失才回落
  `src/items/pickup_art.gd` 的程序化 32×32 图标。建议 32×32、透明背景；
  道具本体只有一张图，闪烁/收缩/染色都由代码做，不需要额外帧。
  重新生成占位图：`godot --headless --path . --script res://tools/export_pickup_art.gd`。

- `weapons/` 是 v6.9 新增：只放**手持武器**大图，`weapon_knife.png` 是单帧（甩动由代码做，
  不需要第二帧）。白底必须先转透明：`tools\run_tests.ps1 -Mode knife -SrcImage <白底图>`，
  产物直接写回 `assets/weapons/weapon_knife.png`（这条通道优先级更高）
- 换刀图后跑一次 `-Mode pixel`：支点（`hilt_uv`）、甩幅、拖尾、镜像都有断言；
  刀柄/刀尖的 UV 在 `src/weapons/weapon_sprite.gd::CFG["Melee"]`
- v7.6 起弓 / 激光也有手持模型（`WeaponSprite.CFG["Bow"]` / `["Laser"]`，切到哪把就显哪把）：
  `weapons/weapon_bow.png`：弓背朝右、弓弦朝左、握把居中（约 24×36）；
  `weapons/weapon_laser.png`：枪口朝右、枪身在左（约 32×20）。
  真素材要额外给 `pivot_uv` / `muzzle_uv`（0~1，握把 / 枪口）两个字段；
  缺省按左上→右下默认 (0.10, 0.90) / (0.90, 0.10)，程序化图自带正确值。

- `art_id` 与 `data/enemies.json` 里的 `art` 字段一致（没写 `art` 的用 `game_data.gd::ENEMY_ART` 内置映射）
- 没有 `_attack.png` 时，攻击帧**复用待机帧**（不会和其他立绘风格混搭）
- 建议尺寸：32×32（大 Boss 可用 48×48 / 64×64）；必须是**透明背景 RGBA**
- 素材默认**朝右**（往左走时引擎翻 `flip_h`）
- 导入设置保持默认即可：代码里强制 `TEXTURE_FILTER_NEAREST`，放大不会糊
- 换图后如果游戏里没刷新：`GameData.clear_sprite_cache()`（Mod 热更用）

## 当前 art id 一览

| 目录 | art id | 用到的敌人 |
|---|---|---|
| player | `hero` | 玩家（白金甲 + 红羽饰） |
| enemies | `blue_drop` | `grunt` 啃噬者 |
| enemies | `red_bat` | `skirmisher` 疾掠者 |
| enemies | `gray_gunner` | `spitter` 刃射者 / `gray_gunner` 灰枪手 |
| enemies | `egg_turtle` | `brute` 重甲兽 |
| enemies | `blue_soldier` | `blue_grunt` 蓝甲兵 |
| enemies | `purple_spider` | `silk_spider` 蛛网蛛 |
| enemies | `purple_frog` | `bile_frog` 紫液蛙 |
| enemies | `yellow_crab` | `carapace_crab` 铁甲蟹 |
| enemies | `brain_monster` | `brain_gazer` 脑怪 |
| enemies | `green_zombie` | `green_splitter` 绿僵 / `zombie_spawn` 小僵尸 |
| bosses | `frostmourn` | `elite` 碎裂督军（精英） |
| bosses | `mecha_twin` | `boss` 深渊暴君（Boss，48×48） |
| bosses | `plague_skull` | `plague_skull` 瘟疫骷髅（Boss，40×40）/ `plague_spawn` 疫骨小鬼 |
| bosses | `eye_palm` | `eye_palm` 百目魔掌（Boss，40×40） |
| bosses | `filth_golem` | `filth_golem` 腐泥巨怪（Boss，48×48） |
| bosses | `raging_brain` | `raging_brain` 暴走脑髓（Boss，36×36） |

`octo_meow`（章鱼喵）与 `abyss_overlord`（深渊督军）自带手绘立绘（`hide_base_visual`），
**不走**这套像素管线。

## 导出占位图当参照

```powershell
powershell -ExecutionPolicy Bypass -File tools\run_tests.ps1 -Mode preview
# 产物：build/pixel_art_preview/<id>_idle.png、<id>_attack.png、_sheet.png（4× 放大拼图），
#       weapon_*.png（3 把武器）、_sheet_weapons.png、world_background.png
# 顺带：assets/pixel_mod/world/background.png 不存在时会由程序化地砖补一张落盘
```

限时道具图标单独导出（v7.7）：

```powershell
& 'C:\Program Files\Godot\Godot_v4.7.2-stable_mono_win64_console.exe' --headless `
  --path 'D:\Game\1\turn_game2026\turn-project' --script res://tools/export_pickup_art.gd
# 产物：assets/pixel_mod/items/{boots,bolt,swords,heart,big_heart}.png
```

照着一模一样的尺寸重画，覆盖到本目录即可完成替换。
