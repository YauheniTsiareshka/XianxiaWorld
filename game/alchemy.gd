extends "res://craft_skill.gd"

# 0..4 medicines, 5..7 breakthrough pills, 8..10 longevity pills.
const LONGEVITY := 8
const RARE := ["Столетний женьшень", "Плод дерева долголетия"]
const LIFE_NAMES := ["Пилюля весенней росы", "Пилюля вечной молодости", "Пилюля небесного долголетия"]
const COMMON_TITLES := ["Лечебная пилюля", "Пилюля ци", "Сильная лечебная пилюля",
	"Сильная пилюля ци", "Пилюля понимания", "Пилюля основания", "Пилюля ядра", "Пилюля зарождения души"]
const TITLES := COMMON_TITLES + LIFE_NAMES
const GRADES := [1, 1, 2, 2, 2, 2, 3, 4, 2, 3, 4]
const ROMAN := ["I", "II", "III", "IV"]
const PRICES := [120, 150, 400, 450, 600, 1500, 4000, 9000, 1800, 6000, 18000]
const BOOK_PRICES := [2500, 12000]
const FURNACE_CITY := 2
const FURNACE_OFFER := -2
const COMMON_MATERIALS := ["Кроволист", "Лунная мята", "Нефритовый корень", "Звёздный лотос", "Ядро зверя", "Лилия ясности", "Киноварная ягода"]
const MATERIALS := COMMON_MATERIALS + RARE
const RECIPES := [
	[2,0,1,0,0,0,0,0,0], [0,2,1,0,0,0,0,0,0], [1,0,0,0,0,0,0,0,0], [0,1,1,0,0,0,0,0,0],
	[0,2,1,0,0,0,0,0,0], [1,1,1,0,0,0,0,0,0], [0,0,0,1,1,0,0,0,0], [0,0,2,2,2,1,1,0,0],
	[0,3,3,0,0,0,1,0,0], [0,0,0,2,2,1,0,1,0], [0,0,0,0,3,0,0,3,1],
]
const MEDICINES := 5
var learned := 0
var batches := 0

func _init() -> void:
	super(0)

func save_state() -> Dictionary:
	return {"skill": skill, "experience": experience, "learned": learned, "batches": batches}

func restore(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	if data.is_empty():
		return true
	if not data.get("learned") is int:
		return false
	if data.learned < 0 or data.learned >= (1 << RECIPES.size()):
		return false
	var count: Variant = data.get("batches", 0)
	if not count is int or count < 0:
		return false
	if not super.restore(data):
		return false
	batches = count
	learned = data.learned
	return true

func knows(id: int) -> bool:
	return id >= 0 and id < RECIPES.size() and (learned & (1 << id)) != 0

func learn(id: int) -> bool:
	if id < 0 or id >= RECIPES.size() or knows(id):
		return false
	learned |= 1 << id
	return true

static func title(id: int) -> String:
	return "%s · %s" % [ROMAN[GRADES[id] - 1], TITLES[id]]

func chance(id: int, mastery: int) -> int:
	return success_percent(GRADES[id],mastery) if id >= 0 and id < RECIPES.size() else 0

func attempt(id: int, mastery: int, roll: int) -> bool:
	return knows(id) and resolve(GRADES[id],mastery,roll)

func shop_batch(id: int, mastery: int, city: int) -> bool:
	# Local deterministic rolls let quotes preview a sequence without spending experience.
	batches += 1
	return attempt(id, mastery, posmod(hash(Vector3i(city, batches, id)), 100))

static func requirements(id: int, inventory: PackedInt32Array) -> String:
	var parts := PackedStringArray()
	for i in MATERIALS.size():
		var count: int = RECIPES[id][i]
		if count > 0:
			parts.append("%s %d/%d" % [MATERIALS[i], inventory[i], count])
	return " · ".join(parts)

func blocked(id: int, mastery: int, inventory: PackedInt32Array) -> String:
	if not knows(id):
		return "Нужен рецепт"
	var minimum: int = MIN_LEVEL[GRADES[id] - 1]
	if mastery < minimum:
		return "Нужно освоение алхимии %d" % minimum
	for i in MATERIALS.size():
		if inventory[i] < RECIPES[id][i]:
			return "Не хватает ингредиентов"
	return ""

# Negative IDs identify manuals.
static func price(id: int) -> int:
	return BOOK_PRICES[-id - 1] if id < 0 else PRICES[id]

static func stock(city: int) -> Array:
	if city == FURNACE_CITY:
		return [-1, FURNACE_OFFER, 0, 1, 4, 7, 8, 10]
	return [-1, 0, 1, 2, 3, 4, 5, 6, 8, 9] if city == 1 else [-1, 0, 1, 4, 8]
