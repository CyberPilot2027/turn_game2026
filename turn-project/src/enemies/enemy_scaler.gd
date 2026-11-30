class_name EnemyScaler
extends RefCounted
## ============================================================
## 精英 / Boss 的波次成长曲线（第八章）
## 血量按二次曲线成长，速度 / 体型带软上限，避免后期数值爆炸
## ============================================================

const ELITE_HP_LINEAR := 0.15
const ELITE_HP_QUAD := 0.010
const ELITE_SPEED_CAP := 0.50
const ELITE_SIZE_CAP := 0.25

const BOSS_HP_LINEAR := 0.20
const BOSS_HP_QUAD := 0.015
const BOSS_SPEED_CAP := 0.40
const BOSS_SIZE_CAP := 0.30

## 返回 {hp, speed, damage, size, multiplier}
static func get_scaled_stats(base: Dictionary, wave: int) -> Dictionary:
	var w := maxi(1, wave)
	var is_boss := bool(base.get("is_boss", false))
	var hp_mult := 1.0
	var speed_mult := 1.0
	var size_mult := 1.0
	var dmg_bonus := 0.0
	if is_boss:
		hp_mult = 1.0 + float(w) * BOSS_HP_LINEAR + float(w * w) * BOSS_HP_QUAD
		speed_mult = 1.0 + minf(float(w) * 0.015, BOSS_SPEED_CAP)
		size_mult = 1.0 + minf(float(w) * 0.010, BOSS_SIZE_CAP)
		dmg_bonus = float(w) * 3.0
	else:
		hp_mult = 1.0 + float(w) * ELITE_HP_LINEAR + float(w * w) * ELITE_HP_QUAD
		speed_mult = 1.0 + minf(float(w) * 0.02, ELITE_SPEED_CAP)
		size_mult = 1.0 + minf(float(w) * 0.008, ELITE_SIZE_CAP)
		dmg_bonus = float(w) * 2.0
	return {
		"hp": maxi(1, int(round(float(base.get("max_hp", 20)) * hp_mult))),
		"speed": float(base.get("speed", 90.0)) * speed_mult,
		"damage": int(round(float(base.get("damage", 5)) + dmg_bonus)),
		"size": float(base.get("body_radius", 14.0)) * size_mult,
		"multiplier": hp_mult,
	}

## 精英偏橙、Boss 偏红；随波次逐渐加深，作为"这一波很难"的视觉信号
static func get_aura_color(wave: int, is_boss: bool = false) -> Color:
	var t := clampf(float(wave) / 30.0, 0.0, 1.0)
	var from := Color(1.0, 0.35, 0.25, 0.60) if is_boss else Color(1.0, 0.62, 0.22, 0.50)
	var to := Color(1.0, 0.18, 0.12, 0.78)
	return from.lerp(to, t)
