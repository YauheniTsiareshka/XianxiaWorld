extends RefCounted

const Resident = preload("res://town_resident.gd")
const Market = preload("res://region_market.gd")
const Cultivation = preload("res://cultivation_state.gd")
const CITY := Market.FOUNDATION_PILL_CITY
const SAVE_FROM_LEVEL := 8
const NONE := -1
const CALCULATING := "Предприимчивый и расчётливый."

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

static func goal(person: Resident) -> int:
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

static func reserve(person: Resident, market: Market) -> int:
	var item := goal(person)
	return 0 if item == NONE else market.price_at(CITY, item)

static func purchase(person: Resident, market: Market) -> int:
	var item := goal(person)
	if item == NONE or person.cultivation.breaking_through() or person.cultivation.injured:
		return NONE
	if item != Market.Item.ICE_FOUNDATION and not person.cultivation.ready_for_pill():
		return NONE
	if not market.can_buy(CITY, Market.CATALOG[item].id, person.silver):
		return NONE
	return item

static func describe(person: Resident, market: Market) -> String:
	var item := goal(person)
	if item == NONE:
		if person.cultivation != null and person.cultivation.needs_higher_manual() and alternative(person) == NONE:
			return person.cultivation.manual_requirement()
		return ""
	var price := market.price_at(CITY, item)
	var status := "Нужно ещё %d" % (price - person.silver)
	if person.silver >= price:
		if item != Market.Item.ICE_FOUNDATION and not person.cultivation.ready_for_pill():
			status = "Жду готовности к прорыву"
		elif market.stock[CITY][item] == 0:
			status = "Жду поступления"
		else:
			status = "Сумма собрана"
	return "Цель · %s · %d из %d серебра · %s" % [Market.CATALOG[item].name, mini(person.silver, price), price, status]
