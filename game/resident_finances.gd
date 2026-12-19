extends RefCounted

const Resident = preload("res://town_resident.gd")
const Market = preload("res://region_market.gd")
const Cultivation = preload("res://cultivation_state.gd")
const CITY := Market.FOUNDATION_PILL_CITY
const SAVE_FROM_LEVEL := 8
const NONE := -1
const CALCULATING := Resident.Training.CALCULATING

static func plans_early(person: Resident) -> bool:
	var c := person.cultivation
	if c == null or c.active_manual != 0 or c.realm() != 0 or not person.personality.contains(CALCULATING):
		return false
	return c.level() >= (2 if c.traits.root_bonus(1) > 0 else 3)

# The target is derived from real possessions and progress. Money stays in the
# original wallet, including when a character dies, changes jobs or is robbed.
static func alternative(person: Resident) -> int:
	var c := person.cultivation
	if plans_early(person):
		return owned_for_rank(person, Cultivation.LEVELS_PER_REALM + 1)
	if c == null or not c.needs_higher_manual():
		return NONE
	return owned_for_rank(person, c.required_manual_rank())

static func owned_for_rank(person: Resident, required: int) -> int:
	var c := person.cultivation
	for known in [true, false]:
		for i in Cultivation.MANUALS.size():
			if Cultivation.MANUALS[i].ceiling >= required and (c.manual_levels[i] > 0 if known else person.scrolls[i] > 0):
				return i
	return NONE

static func cultivation_goal(person: Resident) -> int:
	var c := person.cultivation
	if c == null or c.active_manual < 0:
		return NONE
	var required := c.required_manual_rank()
	if (c.level() >= SAVE_FROM_LEVEL or plans_early(person)) and c.realm() + 1 < Cultivation.STAGES.size():
		required = (c.realm() + 1) * Cultivation.LEVELS_PER_REALM + 1
	if Cultivation.MANUALS[c.active_manual].ceiling < required and owned_for_rank(person, required) == NONE:
		if required <= Cultivation.MANUALS[1].ceiling:
			return Market.Item.ICE_FOUNDATION
		return NONE
	if c.level() < SAVE_FROM_LEVEL or c.realm() >= 2:
		return NONE
	var stage := c.realm()
	if c.pills[stage] > 0 or person.breakthrough_pills[stage] > 0:
		return NONE
	return Market.Item.FOUNDATION_PILL if stage == 0 else Market.Item.CORE_PILL

static func goal(person: Resident, market: Market = null) -> int:
	var advancement := cultivation_goal(person)
	var c := person.cultivation
	if not person.life.needs_pill(c):
		return advancement
	if c != null and c.ready_for_pill():
		# An owned or immediately affordable breakthrough pill takes priority.
		if c.pills[c.realm()] > 0 or person.breakthrough_pills[c.realm()] > 0:
			return NONE
		if advancement != NONE and (market == null or market.can_buy(CITY, Market.CATALOG[advancement].id, person.silver)):
			return advancement
	var saving := NONE
	for i: int in person.life.preference(c):
		if person.life.gain(i, c) <= 0:
			continue
		if person.life.goods[i] > 0:
			return NONE
		var item := Market.LIFE_FIRST + i
		if saving == NONE or item < saving:
			saving = item
		if market != null and person.silver >= Market.CATALOG[item].price and seller_city(person, market, item) >= 0:
			return item
	return saving if saving != NONE else advancement

static func seller_city(person: Resident, market: Market, item: int) -> int:
	if item < Market.LIFE_FIRST:
		return CITY
	for city in [person.home_city, CITY, 0, 2]:
		if Market.valid_city(city) and market.stock[city][item] > 0 and (not market.staffed or market.artisans[city] != null):
			return city
	return NONE

static func reserve(person: Resident, market: Market) -> int:
	var item := goal(person, market)
	return 0 if item == NONE else market.price_at(CITY, item)

static func purchase(person: Resident, market: Market) -> int:
	var item := goal(person, market)
	if item == NONE or (person.cultivation != null and (person.cultivation.breaking_through() or person.cultivation.injured)):
		return NONE
	if item >= Market.LIFE_FIRST:
		var city := seller_city(person, market, item)
		return item if city >= 0 and market.can_buy(city, Market.CATALOG[item].id, person.silver) else NONE
	if person.cultivation == null:
		return NONE
	if item != Market.Item.ICE_FOUNDATION and not person.cultivation.ready_for_pill():
		return NONE
	if not market.can_buy(CITY, Market.CATALOG[item].id, person.silver):
		return NONE
	return item

static func describe(person: Resident, market: Market) -> String:
	var item := goal(person, market)
	if item == NONE:
		if not person.life.needs_pill(person.cultivation) and person.life.needs_pill(person.cultivation, 0.2):
			for i in 3:
				if person.life.gain(i, person.cultivation) > 0:
					return "Узнаёт цены · %s · %d серебра" % [Market.CATALOG[Market.LIFE_FIRST+i].name, market.price_at(CITY,Market.LIFE_FIRST+i)]
		if person.cultivation != null and person.cultivation.needs_higher_manual() and alternative(person) == NONE:
			return person.cultivation.manual_requirement()
		return ""
	var price := market.price_at(CITY, item)
	var status := "Нужно ещё %d" % (price - person.silver)
	if person.silver >= price:
		if item >= Market.LIFE_FIRST:
			status = "Ищу продление жизни" if seller_city(person, market, item) >= 0 else "Жду поступления"
		elif item != Market.Item.ICE_FOUNDATION and not person.cultivation.ready_for_pill():
			status = "Жду готовности к прорыву"
		elif market.stock[CITY][item] == 0:
			status = "Жду поступления"
		else:
			status = "Сумма собрана"
	return "Цель · %s · %d из %d серебра · %s" % [Market.CATALOG[item].name, mini(person.silver, price), price, status]
