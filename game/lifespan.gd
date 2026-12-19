extends RefCounted

const Calendar = preload("res://world_calendar.gd")
const Cultivation = preload("res://cultivation_state.gd")
const YEAR := Calendar.DAYS_PER_YEAR
const LIMITS := Cultivation.LIFESPANS
const EFFECTS := [[3,10,30], [3,10,30], [1,10,30], [0,5,30], [0,0,15], [0,0,0]]
const DOSES := 3
const START_AGE := 16
const MORTAL_MIN := 70
const MORTAL_MAX := 90
const AGE_RANGES := [Vector2i(16, 65), Vector2i(16, 90), Vector2i(30, 180),
	Vector2i(60, 350), Vector2i(100, 750), Vector2i(200, 1500)]

# Day zero is the first spring day. Negative birth dates predate the campaign.
var birth_day := -START_AGE * YEAR
var mortal_years := 80
var death_day := -1
# Inventory travels with the owner, but consumed doses and gained days cannot be looted.
var goods := PackedInt32Array([0,0,0,0,0])
var doses := PackedInt32Array([0,0,0])
var extra_days := 0
# Updated once per day by the resident simulation.
var today := 0

func needs_pill(c: Cultivation, fraction := 0.1) -> bool:
	var base: int = mortal_years if stage(c) < 0 else LIMITS[stage(c)]
	return last_day(c) - today <= base * YEAR * fraction

func preference(c: Cultivation) -> Array:
	# Near death, take the largest available gain. Earlier, start cheaply.
	var order := [0,1,2]
	if needs_pill(c, 0.05):
		order.sort_custom(func(a: int, b: int) -> bool: return gain(a,c) > gain(b,c))
	return order

func gain(index: int, c: Cultivation) -> int:
	if index < 0 or index >= doses.size() or doses[index] >= DOSES or death_day >= 0:
		return 0
	return (int(EFFECTS[stage(c) + 1][index]) * YEAR) >> doses[index]

func consume(index: int, c: Cultivation) -> int:
	var days := gain(index, c)
	if days <= 0 or goods[index] <= 0 or (c != null and (c.hp <= 0 or c.breaking_through())):
		return 0
	goods[index] -= 1
	doses[index] += 1
	extra_days += days
	return days

static func duration(days: int) -> String:
	@warning_ignore("integer_division")
	var full := days / YEAR
	var tail := days % YEAR
	if full == 0:
		return "%d дн." % tail
	return year_text(full) + (" и %d дн." % tail if tail else "")

func pill_text(index: int, c: Cultivation) -> String:
	var days := gain(index, c)
	var effect := "+" + duration(days) + " жизни" if days > 0 else ("Привыкание" if doses[index] >= DOSES else "Слишком слабая для этой стадии")
	return "%s · принято %d из %d" % [effect, doses[index], DOSES]

func start_hero(world_seed: String) -> void:
	extra_days = 0
	doses.fill(0)
	goods.fill(0)
	birth_day = -START_AGE * YEAR
	mortal_years = MORTAL_MIN + posmod((world_seed + "/hero").hash(), MORTAL_MAX - MORTAL_MIN + 1)
	death_day = -1

static func stage(c: Cultivation) -> int:
	return c.realm() if c != null and c.active_manual >= 0 else -1

func start_resident(person_name: String, c: Cultivation, arrival: int) -> void:
	extra_days = 0
	doses.fill(0)
	goods.fill(0)
	# Do not draw from the society RNG: spawning and loading must not change combat rolls.
	var key := person_name + "/" + str(arrival)
	var ages: Vector2i = AGE_RANGES[stage(c) + 1]
	var days := ages.x * YEAR + posmod(key.hash(), (ages.y - ages.x + 1) * YEAR)
	today = arrival
	birth_day = arrival - days
	mortal_years = MORTAL_MIN + posmod((key + "/life").hash(), MORTAL_MAX - MORTAL_MIN + 1)
	death_day = -1

func years(c: Cultivation) -> int:
	var realm := stage(c)
	@warning_ignore("integer_division")
	return (mortal_years if realm < 0 else LIMITS[realm] - c.years_lost) + extra_days / YEAR

func last_day(c: Cultivation) -> int:
	return birth_day + years(c) * YEAR + extra_days % YEAR

# Pressure rises over the final tenth of a lifespan and peaks in the last year.
func desperation(day: int, c: Cultivation) -> float:
	var left := last_day(c) - day
	var window: float = LIMITS[c.realm()] * YEAR * 0.1
	return clampf((window - left) / maxf(1.0, window - YEAR), 0.0, 1.0)

func failure_is_fatal(day: int, c: Cultivation) -> bool:
	return last_day(c) - day <= Cultivation.YEARS_AT_RISK[c.realm()] * YEAR

static func cost_text(c: Cultivation) -> String:
	return year_text(Cultivation.YEARS_AT_RISK[c.realm()])

static func failure_description(c: Cultivation, natural: bool) -> String:
	var text := "Подготовка сброшена."
	if natural:
		text += " Срок жизни сокращён на %s." % cost_text(c)
	if c.injured:
		text += " " + c.injury.description()
	return text

func age(day: int) -> int:
	@warning_ignore("integer_division")
	return ((death_day if death_day >= 0 else day) - birth_day) / YEAR

static func year_text(value: int) -> String:
	var unit := "лет"
	if value % 100 not in [11, 12, 13, 14]:
		if value % 10 == 1:
			unit = "год"
		elif value % 10 in [2, 3, 4]:
			unit = "года"
	return "%d %s" % [value, unit]

func description(day: int, c: Cultivation) -> String:
	return "Возраст · %s    Предел · %s" % [year_text(age(day)), duration(last_day(c) - birth_day)]

func remaining(day: int, c: Cultivation) -> String:
	return "Осталось · " + duration(maxi(0, last_day(c) - day))

func save_state() -> Dictionary:
	return {"birth_day": birth_day, "mortal_years": mortal_years, "death_day": death_day,
		"goods": goods.duplicate(), "doses": doses.duplicate(), "extra_days": extra_days}

func restore(data: Variant, day: int, alive: bool) -> bool:
	if not data is Dictionary or not data.get("birth_day") is int or not data.get("mortal_years") is int or not data.get("death_day") is int:
		return false
	if data.mortal_years < MORTAL_MIN or data.mortal_years > MORTAL_MAX or data.birth_day < -LIMITS[-1] * YEAR:
		return false
	if data.birth_day > day or data.death_day < -1 or data.death_day > day or alive != (data.death_day == -1):
		return false
	if not alive and data.death_day < data.birth_day:
		return false
	var held: Variant = data.get("goods", PackedInt32Array([0,0,0,0,0]))
	var used: Variant = data.get("doses", PackedInt32Array([0,0,0]))
	var bonus: Variant = data.get("extra_days", 0)
	if not held is PackedInt32Array or held.size() != 5 or not used is PackedInt32Array or used.size() != 3 or not bonus is int:
		return false
	for count in held:
		if count < 0:
			return false
	var maximum := 0
	for i in 3:
		if used[i] < 0 or used[i] > DOSES:
			return false
		for n in used[i]:
			maximum += (int(EFFECTS[0][i]) * YEAR) >> n
	if bonus < 0 or bonus > maximum:
		return false
	goods = held.duplicate()
	doses = used.duplicate()
	extra_days = bonus
	today = day
	birth_day = data.birth_day
	mortal_years = data.mortal_years
	death_day = data.death_day
	return true
