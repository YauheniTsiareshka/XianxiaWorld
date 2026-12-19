extends RefCounted

const Resident = preload("res://town_resident.gd")
const Market = preload("res://region_market.gd")
const Alchemy = preload("res://alchemy.gd")
const Gathering = preload("res://herb_gathering.gd")
const Loot = preload("res://beast_loot.gd")
const Funds = preload("res://resident_finances.gd")
const Sect = preload("res://three_branches.gd")
const Town = preload("res://region17_town.gd")
const TASKS := [&"brew_pick", &"brew_shop"]

static func independent(p: Resident) -> bool:
	if p.cultivation == null or p.paid_guard or p.cultivation.alchemy_level() == 0 or p.pending_fruit():
		return false
	if Sect.belongs(p):
		return p.office == &"disciple" and p.merits != null and p.merits.task < 0 and p.merits.band.is_empty()
	return p.office.is_empty() and p.faction.is_empty()

static func ingredients(p: Resident) -> PackedInt32Array:
	var bag := p.herbs.duplicate()
	bag.append(p.beast_materials[Loot.Item.CORE])
	bag.append_array(p.spirit_herbs)
	bag.append_array(p.life.goods.slice(3))
	return bag

static func personal(p: Resident, id: int) -> bool:
	if id >= Alchemy.LONGEVITY:
		var i := id - Alchemy.LONGEVITY
		return p.life.goods[i] == 0 and p.life.gain(i, p.cultivation) > 0 and p.life.needs_pill(p.cultivation)
	if id >= Alchemy.MEDICINES:
		var stage := id - Alchemy.MEDICINES
		return p.cultivation.realm() == stage and p.cultivation.pills[stage] + p.breakthrough_pills[stage] == 0
	if id == Market.INSIGHT:
		return p.medicines[id] == 0 and p.cultivation.can_gain_knowledge()
	return id == 0 and p.medicines[0] == 0

static func choose(s, p: Resident, city: int) -> int:
	var c := p.cultivation
	var bag := ingredients(p)
	var best := -1
	var score := 0.0
	for id in Alchemy.RECIPES.size():
		if not c.alchemy.knows(id):
			continue
		var chance := c.alchemy.chance(id, c.alchemy_level())
		if chance <= 0:
			continue
		var own := personal(p, id)
		var bid: int = s.market.pill_bid(city, id)
		if not own and bid == 0:
			continue
		var missing := 0
		var cost: Array = Alchemy.RECIPES[id]
		for k in cost.size():
			if cost[k] > bag[k]:
				if k >= p.herbs.size():
					missing = -1
					break
				missing += cost[k] - bag[k]
		if missing < 0:
			continue
		if missing > 0 and s.closest_order_plant(p, city, PackedInt32Array(cost)) < 0:
			continue
		var value := float(1000 if own else bid) * chance / (1 + missing)
		if value > score:
			score = value
			best = id
	return best

static func next_recipe(s, p: Resident, city: int) -> int:
	var c := p.cultivation
	var wallet: int = p.silver - maxi(20, Funds.reserve(p, s.market))
	for id in [0, 4, 5, 2, 1, 3, 6, 7, 8, 9, 10]:
		if c.alchemy.knows(id) or c.alchemy.chance(id, c.alchemy_level()) == 0:
			continue
		if not personal(p, id) and s.market.pill_bid(city, id) == 0:
			continue
		if id in Alchemy.stock(city) and wallet >= Alchemy.price(id):
			return id
	return -1

static func buy_recipe(s, p: Resident, city: int) -> bool:
	var id := next_recipe(s, p, city)
	if id < 0:
		return false
	var paid: int = s.market.sell_alchemy(city, id, p.silver)
	if paid == 0:
		return false
	p.silver -= paid
	p.cultivation.alchemy.learn(id)
	s.event_recorded.emit("%s купил рецепт «%s» за %d серебра." % [p.person_name, Alchemy.TITLES[id], paid])
	return true

static func brew(s, p: Resident, city: int, id: int) -> bool:
	var c := p.cultivation
	if id < 0 or c == null or c.injured or c.breaking_through() or p.contract_city >= 0:
		return false
	if not c.alchemy.blocked(id, c.alchemy_level(), ingredients(p)).is_empty():
		return false
	var cost: Array = Alchemy.RECIPES[id]
	for k in p.herbs.size():
		p.herbs[k] -= cost[k]
	p.beast_materials[Loot.Item.CORE] -= cost[4]
	for k in p.spirit_herbs.size():
		p.spirit_herbs[k] -= cost[k + 5]
	for k in 2:
		p.life.goods[3 + k] -= cost[7 + k]
	p.hidden_fruit = mini(p.hidden_fruit,p.life.goods[4])
	var success := c.alchemy.attempt(id, c.alchemy_level(), s.rng.randi_range(0, 99))
	var paid := 0
	if success:
		if not personal(p, id):
			paid = s.market.receive_pill(city, id, s.market.pill_bid(city, id))
		if paid > 0:
			p.silver += paid
			p.last_income_at = s.now
			p.daily_needs |= Resident.SUPPLIES
		elif id >= Alchemy.LONGEVITY:
			p.life.goods[id - Alchemy.LONGEVITY] += 1
		elif id < Alchemy.MEDICINES:
			p.medicines[id] += 1
		else:
			p.breakthrough_pills[id - Alchemy.MEDICINES] += 1
	var result := "оставил себе" if success else "неудачная варка"
	if paid > 0:
		result = "продано алхимику за %d серебра" % paid
	s.event_recorded.emit("%s · %s · %s." % [p.person_name, Alchemy.TITLES[id], result])
	s.pill_brewed.emit(p, id, success, paid)
	return success

static func start(s, p: Resident, city: int, hour: float) -> bool:
	if not independent(p) or hour < 6.0 or hour >= 18.0 or p.last_forage_day == s.last_day:
		return false
	if p.contract_city >= 0 or p.on_trip or p.admission.pending() or p.mountain_id >= 0 or p.rival != null or p.den_order >= 0:
		return false
	if p.cultivation.injured or p.cultivation.breaking_through() or city < 0:
		return false
	if Sect.belongs(p):
		if p.task != &"sect" or hour < 12.0 or p.last_trip_day == s.last_day or (p.last_forage_day >= 0 and s.last_day - p.last_forage_day < 3):
			return false
	elif s.town.city_at(p.point) != city:
		return false
	var vendor: Resident = s.office_holder(city, &"alchemist")
	if vendor == null:
		return false
	p.last_forage_day = s.last_day
	var id := choose(s, p, city)
	if id < 0 and next_recipe(s, p, city) < 0:
		return false
	if Sect.belongs(p):
		p.last_trip_day = s.last_day
	p.meditating = false
	dispatch(s, p, city, id, vendor)
	return true

static func dispatch(s, p: Resident, city: int, id: int, vendor: Resident) -> void:
	if id >= 0:
		var index: int = s.closest_order_plant(p, city, PackedInt32Array(Alchemy.RECIPES[id]))
		if index >= 0:
			p.task = &"brew_pick"
			p.activity = "Ищет ингредиенты · " + Alchemy.TITLES[id]
			s.route_to(p, s.plants[index].point, -1)
			return
	p.task = &"brew_shop"
	p.activity = "Идёт в лавку для варки пилюль"
	s.route_to(p, vendor.point + s.SHOP_COUNTER_OFFSET, city)

static func finish(s, p: Resident) -> void:
	if Sect.belongs(p):
		p.task = &"herb_return"
		p.activity = "Возвращается в секту после варки"
		s.route_to(p, Town.SECT_COURT + Vector2(3, 2), -1)
	else:
		Gathering.finish(s, p)

static func advance(s, p: Resident) -> void:
	var city: int = s.herb_buyer_city(p)
	if city < 0 or not independent(p) or s.last_day > p.last_forage_day + 1:
		finish(s, p)
		if not Sect.belongs(p) and city >= 0 and s.town.city_at(p.point) != city:
			p.task = &"arrival" if p.home_city < 0 else &"visit_home"
			s.route_to(p, s.town.portals[city], city)
		return
	if not p.path.is_empty():
		return
	var vendor: Resident = s.office_holder(city, &"alchemist")
	if vendor == null:
		finish(s, p)
		return
	if p.task == &"brew_pick" and not p.cultivation.injured:
		for plant: Dictionary in s.plants:
			if plant.city == city and plant.ripe and p.point.distance_to(plant.point) <= Gathering.REACH and s.loot_reachable(p.point, plant.point):
				Gathering.pick(s, p, plant)
				break
		dispatch(s, p, city, choose(s, p, city), vendor)
		return
	if p.task == &"brew_pick":
		dispatch(s, p, city, -1, vendor)
		return
	if p.point.distance_to(vendor.point + s.SHOP_COUNTER_OFFSET) <= s.SHOP_COUNTER_REACH and not p.cultivation.injured:
		var id := choose(s, p, city)
		brew(s, p, city, id)
		buy_recipe(s, p, city)
	finish(s, p)
