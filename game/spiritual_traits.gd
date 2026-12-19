extends RefCounted

enum Root { METAL, ICE, WATER }
enum Gift { DILIGENCE, DEXTERITY }

const ROOTS := ["Металл", "Лёд", "Вода"]
const GIFTS := ["Усердие", "Сноровка"]
# Qi, Ice, Water, Fire, Steel, Vine, both alchemy manuals, Star, Crimson, both forging manuals, Frost, Eclipse, Pact.
const AFFINITY := [
	[20, 0, 0, 0, 20, 0, 10, 10, 0, 20, 20, 20, 0, 20, 10, 20, 10, 20, 0, 20, 0, 0],
	[0, 20, 0, 0, 0, 0, 0, 10, 20, 0, 0, 10, 20, 0, 10, 0, 20, 0, 10, 10, 20, 20],
	[10, 10, 20, 10, 10, 10, 20, 20, 10, 10, 10, 10, 10, 10, 10, 10, 10, 10, 20, 0, 10, 10],
]
const GIFT_PERCENT := 10

var root := Root.METAL
var gift := Gift.DILIGENCE

func assign_resident(person_name: String) -> void:
	# Names in the settlement are unique and stable, including the arrival suffix.
	# Avoid consuming the simulation RNG during birth or legacy save migration.
	var code := person_name.hash()
	root = Root.values()[code % ROOTS.size()]
	@warning_ignore("integer_division")
	gift = Gift.values()[(code / ROOTS.size()) % GIFTS.size()]

func root_bonus(manual: int) -> int:
	return AFFINITY[root][manual] if manual >= 0 and manual < AFFINITY[root].size() else 0

func gift_applies(skill: bool) -> bool:
	return gift == Gift.DEXTERITY if skill else gift == Gift.DILIGENCE

func practice_bonus(manual: int, skill: bool) -> int:
	return root_bonus(manual) + (GIFT_PERCENT if gift_applies(skill) else 0)

func identity() -> String:
	return "Корень · %s    Талант · %s" % [ROOTS[root], GIFTS[gift]]

func root_text(manual: int) -> String:
	return "%s +%d%%" % [ROOTS[root], root_bonus(manual)]

func gift_text() -> String:
	var focus := "к изучению мануалов" if gift == Gift.DILIGENCE else "к тренировке приёмов"
	return "%s +%d%% %s" % [GIFTS[gift], GIFT_PERCENT, focus]

func practice_text(manual: int, skill: bool) -> String:
	var result := root_text(manual)
	if gift_applies(skill):
		result += " · %s +%d%%" % [GIFTS[gift], GIFT_PERCENT]
	return result

func save_state() -> Dictionary:
	return {"root": root, "gift": gift}

func restore_state(data: Variant) -> bool:
	if not data is Dictionary or not data.get("root") is int or not data.get("gift") is int:
		return false
	if not data.root in Root.values() or not data.gift in Gift.values():
		return false
	root = data.root
	gift = data.gift
	return true
