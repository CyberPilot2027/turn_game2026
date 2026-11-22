class_name UpgradeLibrary
extends RefCounted
## 升级池：从 data/upgrades/*.tres 载入，运行时随机抽 3 个不重复选项。

const FILES := [
	"res://data/upgrades/damage.tres",
	"res://data/upgrades/attack_speed.tres",
	"res://data/upgrades/max_hp.tres",
	"res://data/upgrades/range.tres",
	"res://data/upgrades/crit.tres",
]


static func all() -> Array[UpgradeData]:
	var list: Array[UpgradeData] = []
	for path in FILES:
		var res: Resource = load(path)
		if res is UpgradeData:
			list.append(res)
		else:
			push_error("升级资源加载失败：%s" % path)
	return list


static func roll(rng: RandomNumberGenerator, count: int) -> Array[UpgradeData]:
	var pool := all()
	var picked: Array[UpgradeData] = []
	while picked.size() < count and not pool.is_empty():
		var index := rng.randi_range(0, pool.size() - 1)
		picked.append(pool[index])
		pool.remove_at(index)
	return picked
