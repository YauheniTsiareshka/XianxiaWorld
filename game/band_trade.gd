extends RefCounted

const Resident = preload("res://town_resident.gd")
const Funds = preload("res://resident_finances.gd")
const Market = preload("res://region_market.gd")
const CITY := Funds.CITY
const TASKS := [&"broker_meet", &"broker_shop", &"broker_deliver", &"broker_refund"]
const GOODS := [Market.Item.QI_TEMPERING, Market.Item.ICE_FOUNDATION, Market.Item.FOUNDATION_PILL, Market.Item.CORE_PILL, Market.LIFE_FIRST, Market.LIFE_FIRST + 1, Market.LIFE_FIRST + 2]
const REACH := 3.2
const FEE_PERCENT := 20

# Payment and purchases travel in the carrier's normal inventory. If killed,
# the carrier drops them through the same path as any other belongings.
var jobs: Dictionary[Resident, Dictionary] = {}

func save_state(indices: Dictionary) -> Array:
	var result := []
	for carrier in jobs:
		var job := jobs[carrier]
		result.append([indices[carrier], indices[job.buyer], job.item, job.day])
	return result

func restore(data: Variant, people: Array[Resident], day: int) -> bool:
	if not data is Array:
		return false
	for row in data:
		if not row is Array or row.size() != 4 or not row.all(func(v):return v is int and v >= 0):
			return false
		if row[0] >= people.size() or row[1] >= people.size() or row[0] == row[1] or row[2] not in GOODS or row[3] > day:
			return false
		var courier := people[row[0]]
		var buyer := people[row[1]]
		if not courier.alive or not buyer.alive or courier.task not in TASKS or jobs.has(courier) or pending(buyer):
			return false
		if courier.task == &"broker_deliver" and not has_item(courier, row[2]):
			return false
		jobs[courier] = {"buyer": buyer, "item": row[2], "day": row[3]}
	for person in people:
		if person.alive and person.task in TASKS and not jobs.has(person):
			return false
	return true

func pending(buyer: Resident) -> bool:
	for job in jobs.values():
		if job.buyer == buyer:
			return true
	return false

static func fee(price: int) -> int:
	return ceili(price * FEE_PERCENT / 100.0)

static func has_item(person: Resident, item: int) -> bool:
	var offer: Dictionary = Market.CATALOG[item]
	if offer.kind == &"longevity":
		return person.life.goods[offer.index] > 0
	return person.scrolls[offer.index] > 0 if offer.kind == &"manual" else person.breakthrough_pills[offer.index] > 0

static func order_for(buyer: Resident, market: Market) -> int:
	if not buyer.alive or buyer.task != &"outlaw" or buyer.rival != null:
		return -1
	var item := Funds.purchase(buyer, market) if buyer.cultivation != null or buyer.life.needs_pill(null) else Market.Item.QI_TEMPERING
	if item not in GOODS or has_item(buyer, item):
		return -1
	var cost := market.price_at(CITY, item)
	return item if buyer.silver >= cost + fee(cost) and market.stock[CITY][item] != 0 else -1

func recruit(s, speaker: Resident) -> void:
	if s.office_holder(CITY, &"alchemist") == null:
		return
	for band in s.bands:
		if band.raid_city >= 0:
			continue
		for buyer: Resident in band.members:
			if buyer == speaker or pending(buyer) or buyer.point.distance_to(band.camp) > s.BANDIT_CAMP_RADIUS:
				continue
			var item := order_for(buyer, s.market)
			if item < 0:
				continue
			var carrier: Resident
			var best := INF
			for p: Resident in s.living:
				if p == speaker or p.task not in [&"settlement_wait", &"idle"] or not p.managed or p.paid_guard or p.rival != null:
					continue
				if not p.faction.is_empty() or not p.office.is_empty() or p.contract_city >= 0 or p.den_order >= 0 or p.on_trip or p.is_trading_post_keeper():
					continue
				if p.task == &"idle" and s.now - p.last_income_at < s.DAY or p.cultivation != null and p.cultivation.breaking_through():
					continue
				var distance := p.point.distance_squared_to(buyer.point)
				if distance < best:
					best = distance
					carrier = p
			if carrier == null:
				return
			jobs[carrier] = {"buyer": buyer, "item": item, "day": s.last_day}
			carrier.task = &"broker_meet"
			carrier.activity = "Идёт договариваться с шайкой «%s»" % band.name
			s.route_to(carrier, buyer.point, -1)
			return

func finish(s, p: Resident) -> void:
	jobs.erase(p)
	p.path.clear()
	p.path_index = 0
	if not p.alive:
		return
	if p.home_city < 0:
		p.task = &"arrival"
		s.route_arrival(p)
	else:
		p.task = &"visit_home"
		p.activity = "Возвращается после сделки"
		s.route_between_cities(p, s.town.portals[p.home_city], p.home_city)

func on_death(s, person: Resident) -> void:
	jobs.erase(person)
	for p in jobs.keys():
		if jobs[p].buyer == person:
			finish(s, p)

func advance(s, p: Resident) -> void:
	var job := jobs[p]
	var buyer: Resident = job.buyer
	var item: int = job.item
	var offer: Dictionary = Market.CATALOG[item]
	var cost: int = offer.price
	var commission := fee(cost)
	if not buyer.alive or (p.task == &"broker_meet" and s.last_day - job.day > 12):
		finish(s, p)
		return
	if p.task == &"broker_shop":
		var seller: Resident = s.office_holder(CITY, &"alchemist")
		if s.last_day - job.day <= 12 and seller != null and s.market.can_buy(CITY, offer.id, p.silver):
			var counter: Vector2 = seller.point + s.SHOP_COUNTER_OFFSET
			if p.point.distance_to(counter) > s.SHOP_COUNTER_REACH or s.town.city_at(p.point) != CITY:
				if p.path.is_empty():
					s.route_between_cities(p, counter, CITY)
				return
			var sale: Dictionary = s.market.buy(CITY, offer.id, p.silver)
			if not sale.is_empty():
				p.silver -= sale.price
				var key := "scrolls" if offer.kind == &"manual" else "pills"
				s.store_item(p, "longevity" if offer.kind == &"longevity" else key, offer.index)
				p.task = &"broker_deliver"
		if p.task == &"broker_shop":
			p.task = &"broker_refund"
		p.activity = "Несёт заказ в лагерь" if p.task == &"broker_deliver" else "Возвращает серебро за сорванную сделку"
		s.route_to(p, buyer.point, -1)
		return
	if p.point.distance_to(buyer.point) > REACH:
		if p.path.is_empty():
			s.route_to(p, buyer.point, -1)
		return
	if p.task == &"broker_meet":
		if order_for(buyer, s.market) != item:
			finish(s, p)
			return
		buyer.silver -= cost + commission
		p.silver += cost + commission
		p.task = &"broker_shop"
		p.activity = "Покупает для шайки · " + offer.name
		p.path.clear()
		p.path_index = 0
		s.event_recorded.emit("%s договорился с %s о доставке «%s» за %d серебра." % [p.person_name, buyer.person_name, offer.name, commission])
		return
	if p.task == &"broker_refund":
		var refund := mini(cost + commission, p.silver)
		p.silver -= refund
		buyer.silver += refund
	elif has_item(p, item):
		if offer.kind == &"manual":
			p.scrolls[offer.index] -= 1
			buyer.scrolls[offer.index] += 1
			if buyer.cultivation != null:
				s.use_owned_manual(buyer)
		elif offer.kind == &"longevity":
			p.life.goods[offer.index] -= 1
			buyer.life.goods[offer.index] += 1
			s.take_longevity(buyer)
		else:
			p.breakthrough_pills[offer.index] -= 1
			buyer.breakthrough_pills[offer.index] += 1
		p.last_income_at = s.now
		s.event_recorded.emit("%s доставил «%s» для %s. Заработок · %d серебра." % [p.person_name, offer.name, buyer.person_name, commission])
	finish(s, p)
