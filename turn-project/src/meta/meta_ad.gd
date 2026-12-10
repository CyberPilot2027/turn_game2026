class_name MetaAD
extends RefCounted
## ============================================================
## 局外攻击 AD（v7.6）
## ------------------------------------------------------------
## 每级 +ad_per_level，超过 ad_softcap_level 后只对超出部分乘
## ad_softcap_factor（软衰减，永不回退）。
## 只做纯数学：等级由 GameManager 存档持久化，购买走
## GameManager.buy_meta("ad")；外部调试用 add_level() 后自行存档。
## 数值来源 data/meta.json（缺失时用 GameData 内置默认值）。
## ============================================================

## 当前局外 AD 等级（0 = 未投入：刀 30 / 弓 15 / 激光 5 的基准）
static var level: int = 0

static func cfg() -> Dictionary:
	return GameData.meta_cfg().get("meta", {})

static func max_level() -> int:
	return maxi(1, int(cfg().get("max_level", 1000)))

static func per_level() -> float:
	return maxf(0.0, float(cfg().get("ad_per_level", 1.5)))

static func softcap_level() -> int:
	return maxi(0, int(cfg().get("ad_softcap_level", 100)))

static func softcap_factor() -> float:
	return clampf(float(cfg().get("ad_softcap_factor", 0.5)), 0.0, 1.0)

## 等级 → 总 AD；软衰减段只对超出部分打折
static func total_ad_for(lv: int) -> float:
	var clamped := clampi(lv, 0, max_level())
	var soft := softcap_level()
	var effective := float(mini(clamped, soft))
	if clamped > soft:
		effective += float(clamped - soft) * softcap_factor()
	return effective * per_level()

static func total_ad() -> float:
	return total_ad_for(level)

## 只改等级（夹在 0..max_level）。存档由 GameManager.save_meta() 负责。
static func add_level(n: int) -> void:
	level = clampi(level + n, 0, max_level())

static func reset() -> void:
	level = 0
