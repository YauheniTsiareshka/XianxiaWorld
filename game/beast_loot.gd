extends RefCounted

const Cultivation = preload("res://cultivation_state.gd")
const CORE_REALM := 2

enum Item { WOLF_HIDE, WOLF_FANG, BEAR_HIDE, BEAR_FANG, CORE }

const NAMES := ["Шкура волка", "Клык волка", "Шкура медведя", "Клык медведя", "Ядро зверя"]

static func empty() -> PackedInt32Array:
	var items := PackedInt32Array()
	items.resize(NAMES.size())
	return items

static func drops(species: String, rank: int) -> PackedInt32Array:
	var items := empty()
	match species:
		"wolf":
			items[Item.WOLF_HIDE] = 1
			items[Item.WOLF_FANG] = 1
		"bear":
			items[Item.BEAR_HIDE] = 1
			items[Item.BEAR_FANG] = 1
		_:
			return items
	if Cultivation.realm_of(rank) >= CORE_REALM:
		items[Item.CORE] = 1
	return items
