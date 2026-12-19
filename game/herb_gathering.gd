extends RefCounted

const Resident = preload("res://town_resident.gd")
const Market = preload("res://region_market.gd")
const Funds = preload("res://resident_finances.gd")
const TASKS := [&"forage_quote", &"forage_pick", &"forage_back"]
const TRAVEL := [&"mountain_spring", &"mountain_door", &"mountain_home", &"hunt_trade", &"hunt_home",
	&"visit_white", &"visit_black", &"visit_home", &"goal_shop", &"goal_return", &"arrival", &"sect_trial", &"herb_return"]
const SIGHT := 7.0
const REACH := 2.2
const MIN_BID := 8

# Field positions are fixed for the lifetime of a region. The index refers to
# the same mutable plants used by contracts and the player's interaction.
var cells := {}
var by_point := {}

static func city_for(p: Resident) -> int:
	return p.home_city if p.home_city >= 0 else p.market_city

static func eligible(s, p: Resident, city: int) -> bool:
	if p.cultivation == null or p.cultivation.injured or p.cultivation.breaking_through() or p.last_forage_day == s.last_day:
		return false
	if p.paid_guard or p.contract_city >= 0 or p.rival != null or p.mountain_id >= 0 or p.on_trip or p.admission.pending():
		return false
	if p.task == &"settlement_wait":
		return p.home_city < 0 and p.faction.is_empty() and s.town.city_at(p.point) == city
	return p.managed and s.free_for_trade(p, city)

static func recruit(s, speaker: Resident) -> void:
	var hour: float = fposmod(s.now, s.DAY) * 24.0 / s.DAY
	if hour < 6.0 or hour >= 18.0:
		return
	var busy := {}
	var candidates := {}
	for p: Resident in s.living:
		var city := city_for(p)
		if p.task in TASKS or p.task == &"sell_herbs":
			busy[s.herb_buyer_city(p) if p.task == &"sell_herbs" else city] = true
			continue
		if p == speaker or p.task not in [&"idle", &"settlement_wait"] or busy.has(city) or city < 0:
			continue
		if not eligible(s, p, city) or s.now - p.last_income_at < s.DAY * 0.25:
			continue
		if p.silver >= maxi(100, Funds.reserve(p, s.market)) and p.herbs.count(0) == p.herbs.size():
			continue
		if not candidates.has(city) or candidates[city].silver > p.silver:
			candidates[city] = p
	for city: int in candidates:
		if busy.has(city) or s.market.funds[city] < MIN_BID:
			continue
		var vendor: Resident = s.office_holder(city, &"alchemist")
		if vendor == null:
			continue
		var p: Resident = candidates[city]
		p.last_forage_day = s.last_day
		p.task = &"forage_quote"
		p.activity = "Узнаёт закупочные цены на травы"
		s.route_to(p, vendor.point + s.SHOP_COUNTER_OFFSET, city)

static func choose(s, p: Resident, city: int) -> Dictionary:
	var bids := []
	for i in Market.HERB_NAMES.size():
		var quote: Dictionary = s.market.herb_quote(city, i, 1)
		bids.append(quote.total)
	var best := {}
	var rate := float(s.GUARD_WAGE)
	for plant: Dictionary in s.plants:
		if plant.city != city or not plant.ripe or bids[plant.kind] < MIN_BID:
			continue
		var gate: Vector2 = s.gate_toward(city, plant.point)
		var distance := 2.0 * (p.point.distance_to(gate) + gate.distance_to(plant.point))
		var daily: float = bids[plant.kind] * s.DAY / (distance / p.walking_speed() + 6.0)
		if daily > rate:
			best = plant
			rate = daily
	return best

static func finish(s, p: Resident) -> void:
	s.end_trade_errand(p)
	if p.home_city < 0:
		p.task = &"settlement_wait"
		p.activity = "Ждёт свободного места в городе"

static func advance(s, p: Resident) -> void:
	if s.last_day > p.last_forage_day + 1:
		p.last_forage_day = s.last_day
		finish(s, p)
		if s.town.city_at(p.point) != city_for(p):
			p.task = &"arrival" if p.home_city < 0 else &"visit_home"
			s.route_to(p, s.town.portals[city_for(p)], city_for(p))
		return
	if not p.path.is_empty():
		return
	var city := city_for(p)
	var vendor: Resident = s.office_holder(city, &"alchemist")
	if vendor == null:
		finish(s, p)
		return
	var counter: Vector2 = vendor.point + s.SHOP_COUNTER_OFFSET
	if p.task == &"forage_pick":
		for plant: Dictionary in s.plants:
			if plant.city == city and plant.ripe and p.point.distance_to(plant.point) <= REACH and s.loot_reachable(p.point, plant.point):
				pick(s, p, plant)
				break
		p.task = &"forage_back"
		p.activity = "Возвращается к алхимику"
		s.route_to(p, counter, city)
		return
	if p.point.distance_to(counter) > s.SHOP_COUNTER_REACH:
		finish(s, p)
		return
	if p.task == &"forage_quote" and s.trade_surplus(p, city, false) == 0:
		var plant := choose(s, p, city)
		if not plant.is_empty():
			p.task = &"forage_pick"
			p.activity = "Собирает на продажу · " + Market.HERB_NAMES[plant.kind]
			s.route_to(p, plant.point, -1)
			return
	s.sell_herbs(p)
	if p.home_city < 0:
		finish(s, p)

static func pick(s, p: Resident, plant: Dictionary) -> void:
	plant.ripe = false
	plant.ready_on = s.last_day + 4
	p.herbs[plant.kind] += 1
	p.last_forage_day = s.last_day
	var reason := "сбор на продажу" if p.task == &"forage_pick" else "сбор по пути"
	if p.task == &"campaign":
		reason = "сбор по поручению секты"
	if p.task == &"brew_pick":
		reason = "сбор для варки"
	s.event_recorded.emit("%s · %s · %s." % [p.person_name, reason, Market.HERB_NAMES[plant.kind]])

func detour(s, p: Resident) -> void:
	if p.cultivation == null or p.task not in TRAVEL or p.last_forage_day == s.last_day or p.paid_guard or p.contract_city >= 0:
		return
	if p.cultivation.injured or p.guard_defending or p.rival != null or p.cultivation.breaking_through() or s.now - maxf(p.hurt_at, p.strike_at) < 3.0:
		return
	if s.town.city_at(p.point) >= 0 or s.nearby_gate(p.point).is_finite():
		return
	if cells.is_empty():
		for plant: Dictionary in s.plants:
			var key := Vector2i((Vector2(plant.point) / SIGHT).floor())
			if not cells.has(key):
				cells[key] = []
			cells[key].append(plant)
			by_point[plant.point] = plant
	var target := p.path[p.path_index]
	if by_point.has(target):
		return
	var cell := Vector2i((p.point / SIGHT).floor())
	var best := {}
	var score := 0.0
	for x in range(cell.x - 1, cell.x + 2):
		for y in range(cell.y - 1, cell.y + 2):
			for plant: Dictionary in cells.get(Vector2i(x, y), []):
				if not plant.ripe:
					continue
				var distance := p.point.distance_to(plant.point)
				if distance > SIGHT or distance * 2.0 > p.walking_speed() * 6.0:
					continue
				var value: float = Market.HERB_BIDS[plant.kind] / (distance + 1.0)
				if value > score and s.loot_reachable(p.point, plant.point):
					best = plant
					score = value
	if best.is_empty():
		return
	if p.point.distance_to(best.point) <= REACH:
		pick(s, p, best)
	else:
		# Return to the original path, including any carefully placed gate lanes.
		p.path.insert(p.path_index, p.point)
		p.path.insert(p.path_index, best.point)

func reached(s, p: Resident, point: Vector2) -> void:
	if by_point.has(point) and p.task in TRAVEL and p.cultivation != null and not p.paid_guard and p.last_forage_day != s.last_day:
		var plant: Dictionary = by_point[point]
		if plant.ripe:
			pick(s, p, plant)
