extends RefCounted

# Output IDs 0..4 are medicines, 5..7 are breakthrough pills.
const TITLES := ["Лечебная пилюля", "Пилюля ци", "Сильная лечебная пилюля",
	"Сильная пилюля ци", "Пилюля понимания", "Пилюля основания", "Пилюля ядра", "Пилюля зарождения души"]
const GRADES := [1, 1, 2, 2, 2, 2, 3, 4]
const ROMAN := ["I", "II", "III", "IV"]
const PRICES := [120, 150, 400, 450, 600, 1500, 4000, 9000]
const BOOK_PRICES := [2500, 12000]
const FURNACE_CITY := 2
const FURNACE_OFFER := -2
const MIN_LEVEL := [1, 5, 10, 20]
const MATERIALS := ["Кроволист", "Лунная мята", "Нефритовый корень", "Звёздный лотос", "Ядро зверя", "Лилия ясности", "Киноварная ягода"]
const RECIPES := [
	[2,0,1,0,0,0,0], [0,2,1,0,0,0,0], [1,0,0,0,0,0,0], [0,1,1,0,0,0,0],
	[0,2,1,0,0,0,0], [1,1,1,0,0,0,0], [0,0,0,1,1,0,0], [0,0,2,2,2,1,1],
]
const MEDICINES := 5
const MAX_SKILL := 100
var skill := 1
var experience := 0
var learned := 0
var batches := 0

func save_state() -> Dictionary:
	return {"skill": skill, "experience": experience, "learned": learned, "batches": batches}

func restore(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	if data.is_empty():
		return true
	for key in ["skill", "experience", "learned"]:
		if not data.get(key) is int:
			return false
	if data.skill < 1 or data.skill > MAX_SKILL or data.experience < 0 or data.experience >= target(data.skill):
		return false
	if data.learned < 0 or data.learned >= (1 << RECIPES.size()):
		return false
	var count: Variant = data.get("batches", 0)
	if not count is int or count < 0:
		return false
	batches = count
	skill = data.skill
	experience = data.experience
	learned = data.learned
	return true

static func target(level: int) -> int:
	return 3 + floori(level / 5.0)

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
	if id < 0 or id >= RECIPES.size() or mastery < MIN_LEVEL[GRADES[id] - 1]:
		return 0
	return clampi(60 - 20 * (GRADES[id] - 1) + 2 * mastery + skill, 1, 100)

func attempt(id: int, mastery: int, roll: int) -> bool:
	if not knows(id) or roll < 0 or roll >= chance(id, mastery):
		return false
	if skill < MAX_SKILL:
		experience += GRADES[id]
		while skill < MAX_SKILL and experience >= target(skill):
			experience -= target(skill)
			skill += 1
		if skill == MAX_SKILL:
			experience = 0
	return true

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
		return [-1, FURNACE_OFFER, 0, 1, 4, 7]
	return [-1, 0, 1, 2, 3, 4, 5, 6] if city == 1 else [-1, 0, 1, 4]
