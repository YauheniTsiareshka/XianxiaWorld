extends RefCounted

# A single entry per unordered pair. Local faction ids live in a different namespace.
const Data = preload("res://world_data.gd")
var wars := {}

func _init() -> void:
	for a in range(1, Data.REGION_COUNT + 1):
		for b in range(a + 1, Data.REGION_COUNT + 1):
			set_hostile(a, b, true)

func hostile(a: int, b: int) -> bool:
	return wars.has(Vector2i(mini(a,b), maxi(a,b)))

func set_hostile(a: int, b: int, active: bool) -> void:
	var pair := Vector2i(mini(a,b), maxi(a,b))
	if pair.x < 1 or pair.y > Data.REGION_COUNT or a == b:
		return
	if active:
		wars[pair] = true
	else:
		wars.erase(pair)

func enemies(id: int) -> int:
	var count := 0
	for other in range(1, Data.REGION_COUNT + 1):
		count += int(hostile(id, other))
	return count

func restore(saved: Variant) -> bool:
	if not saved is Dictionary:
		return false
	for pair in saved:
		if not pair is Vector2i or pair.x < 1 or pair.x >= pair.y or pair.y > Data.REGION_COUNT:
			return false
		if not saved[pair] is bool or not saved[pair]:
			return false
	wars = saved.duplicate()
	return true
