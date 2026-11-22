class_name EnemyLibrary
extends RefCounted
## 敌人池：按权重随机，且受 min_wave 限制逐步解锁更难的原型。

const FILES := [
	"res://data/enemies/grunt.tres",
	"res://data/enemies/runner.tres",
	"res://data/enemies/brute.tres",
]


static func all() -> Array[EnemyStats]:
	var list: Array[EnemyStats] = []
	for path in FILES:
		var res: Resource = load(path)
		if res is EnemyStats:
			list.append(res)
		else:
			push_error("敌人资源加载失败：%s" % path)
	return list


static func pick(rng: RandomNumberGenerator, wave: int) -> EnemyStats:
	var candidates: Array[EnemyStats] = []
	for stats in all():
		if wave >= stats.min_wave:
			candidates.append(stats)
	if candidates.is_empty():
		return null
	var total := 0.0
	for stats in candidates:
		total += stats.weight
	var roll := rng.randf() * total
	for stats in candidates:
		roll -= stats.weight
		if roll <= 0.0:
			return stats
	return candidates[candidates.size() - 1]
