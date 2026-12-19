extends RefCounted

const Cultivation = preload("res://cultivation_state.gd")
const CORE_REALM := 2

enum Item { WOLF_HIDE, WOLF_FANG, BEAR_HIDE, BEAR_FANG, CORE, FOX_HIDE, FOX_FANG, MOON_FANG, STONE_PLATE, FLAME_TAIL, ESSENCE }

const NAMES := ["Шкура волка", "Клык волка", "Шкура медведя", "Клык медведя", "Ядро зверя",
	"Шкура лисицы", "Клык лисицы", "Лунный клык повелителя", "Пластина горного панциря", "Хвост лисьего пламени", "Эссенция повелителя"]
const LEGACY_STACK_SIZE := Item.CORE + 1

static func empty() -> PackedInt32Array:
	var items := PackedInt32Array()
	items.resize(NAMES.size())
	return items

static func restore_stack(value: Variant) -> Variant:
	if not value is PackedInt32Array or value.size() not in [LEGACY_STACK_SIZE, Item.MOON_FANG, NAMES.size()]:
		return null
	for count: int in value:
		if count < 0:
			return null
	var items: PackedInt32Array = value.duplicate()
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
		"fox":
			items[Item.FOX_HIDE] = 1
			items[Item.FOX_FANG] = 1
		_:
			return items
	if Cultivation.realm_of(rank) >= CORE_REALM:
		items[Item.CORE] = 1
	return items
