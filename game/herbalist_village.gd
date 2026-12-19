extends RefCounted

const Town = preload("res://region17_town.gd")
const Resident = preload("res://town_resident.gd")
const Market = preload("res://region_market.gd")
const Freight = preload("res://herb_freight.gd")
const Wildlife = preload("res://region_wildlife.gd")
const CENTER := Town.VILLAGE
const CITY := Town.VILLAGE_CITY
const COUNTER := CENTER + Vector2(0, -3.5)
const HERBS := [1, 2]
const ASK := [0, 10, 8]
const PAY := [0, 5, 4]
const LIMIT := 50
const STAFF := [&"herb_elder", &"herb_grower", &"herb_watch", &"herb_carrier", &"herb_local"]
const Farms = preload("res://crane_farms.gd")
static var TASKS := [&"village", &"village_market", &"village_home", &"village_buyer", &"village_sale"] + Farms.TASKS
var farms := Farms.new()
const NAMES := ["Тун Жун", "Ло Цяо", "Хуа Жу", "Цю Фэн", "Шао Лань", "Инь Юэ",
	"Ду Тао", "Гао Лу", "Цинь Сю", "У Мэй", "Пэн Чжэнь", "Дэн Сун", "Сы Юй", "Чэнь Бо", "Цюй Нин"]

var treasury := 380
var stock := PackedInt32Array([0, 0, 0])
var fields := {} # References to the live plants, rebuilt after loading.
var shipped := 0
var last_tribute_day := 0

func populate(s) -> void:
	for i in NAMES.size():
		var office := &"herb_grower"
		var role := "Сборщик трав"
		var art := i % 2
		var route := PackedVector2Array()
		match i:
			0:
				office = &"herb_elder"
				role = "Староста Лунного Луга"
				art = 3
				route.append(COUNTER + Vector2(-1.8, -1.5))
			11, 12:
				office = &"herb_watch"
				role = "Дозорный Лунного Луга"
				art = Resident.GUARD_ART
				var side := -1 if i == 11 else 1
				for point in [Vector2(24, -4), Vector2(24, 16), Vector2(4, 18), Vector2(4, 4)]:
					route.append(CENTER + Vector2(side * point.x, point.y))
			13:
				office = &"herb_carrier"
				role = "Торговец травами"
				route.append(COUNTER + Vector2(2, 0))
			14:
				office = &"herb_local"
				role = "Житель Лунного Луга"
				route.append(CENTER + Vector2(-12, -4))
			_:
				# A personal drop-off point and one plot in each of two rows.
				var side := -1 if i <= 5 else 1
				var col := (i - 1) % 5
				route.append(CENTER + Vector2(side * (2.5 + col * 1.15), -1.5 + (col % 2) * 1.2))
				for row in 2:
					var point := CENTER + Vector2(side * (9 + col * 3), 8 + row * 4)
					route.append(point)
					var plant := {"city": -1, "point": point, "kind": 1 if side < 0 else 2, "ripe": true, "ready_on": 0}
					s.plants.append(plant)
					fields[point] = plant
		var level := Resident.MORTAL if office == &"herb_grower" else Resident.BEGINNER
		var person := Resident.new(NAMES[i], role, s.TEMPERS[i % s.TEMPERS.size()], route[0], art, -1, level, Color("c6dfa7"))
		person.silver = 320 if office == &"herb_carrier" else 45 + i * 3
		person.managed = true
		person.market_city = CITY
		person.office = office
		person.route = route
		person.task = &"village"
		person.activity = "В Лунном Лугу"
		s.add_person(person)
	farms.populate(s)

func save_state() -> Dictionary:
	return {"last_tribute_day": last_tribute_day, "treasury": treasury, "stock": stock.duplicate(), "shipped": shipped}

func restore(data: Variant, plants: Array[Dictionary], people: Array[Resident]) -> bool:
	if not data is Dictionary or not data.get("treasury") is int or data.treasury < 0 or not data.get("shipped") is int or data.shipped < 0:
		return false
	if not Resident.valid_stack(data.get("stock"), 3) or data.stock[0] != 0 or data.stock[1] > LIMIT or data.stock[2] > LIMIT:
		return false
	if not data.get("last_tribute_day",0) is int or data.get("last_tribute_day",0) < 0:
		return false
	last_tribute_day = data.get("last_tribute_day",0)
	if not farms.restore(plants,people):
		return false
	fields.clear()
	for plant in plants:
		if plant.city == -1 and Town.VILLAGE_BOUNDS.has_point(plant.point):
			if plant.kind not in HERBS or fields.has(plant.point):
				return false
			fields[plant.point] = plant
	for p in people:
		if p.office not in STAFF:
			if p.task in [&"village", &"village_market", &"village_home"]:
				return false
			continue
		if p.route.is_empty() or p.home_city != -1 or not p.managed:
			return false
		if p.office == &"herb_grower" and (p.route.size() != 3 or not fields.has(p.route[1]) or not fields.has(p.route[2])):
			return false
	treasury = data.treasury
	stock = data.stock.duplicate()
	shipped = data.shipped
	return true

func elder(s) -> Resident:
	return s.office_holder(-1, &"herb_elder")

func info(s = null) -> String:
	var title: String = s.campaigns.Protection.status(s) + "\n" if s != null else ""
	return title + "Лунный Луг · казна %d серебра\nЛунная мята ×%d · Нефритовый корень ×%d\nВ город доставлено %d шт." % [treasury, stock[1], stock[2], shipped]

func sell(kind: int, amount: int, wallet: int, bag: PackedInt32Array) -> int:
	if kind not in HERBS or amount <= 0 or amount > stock[kind] or wallet < ASK[kind] * amount:
		return 0
	var cost: int = ASK[kind] * amount
	stock[kind] -= amount
	bag[kind] += amount
	treasury += cost
	return cost

func new_day(s) -> void:
	# A villager takes over an empty post. No new money or people are spawned.
	var local: Resident = s.office_holder(-1, &"herb_local")
	if local != null and local.task == &"village":
		if elder(s) == null:
			local.office = &"herb_elder"
			local.role = "Староста Лунного Луга"
			local.route[0] = COUNTER + Vector2(-1.8, -1.5)
		elif s.office_holder(-1, &"herb_carrier") == null:
			local.office = &"herb_carrier"
			local.role = "Торговец травами"
			local.route[0] = COUNTER + Vector2(2, 0)
	for p: Resident in s.living:
		if p.office in [&"herb_watch", &"herb_elder"] and treasury > 2 * Freight.CAPACITY * PAY[1]:
			treasury -= 1
			p.silver += 1
			p.last_income_at = s.now
	s.campaigns.Protection.tribute(s,s.last_day)

func decide(s, p: Resident, day: int, hour: float) -> void:
	if p.task in Farms.TASKS:
		farms.decide(s,p,day,hour)
		return
	if p.office == &"herb_watch" and defend(s, p, day):
		return
	if not p.path.is_empty():
		return
	if p.task in [&"village_market", &"village_sale"]:
		arrive_at_market(s, p, day)
		return
	if p.task == &"village_buyer":
		load_cart(s, p, day)
		return
	var home := p.route[0]
	if p.point.distance_to(home) > 1.1 and (p.task == &"village_home" or p.office not in [&"herb_watch", &"herb_grower"]):
		s.route_to(p, home, -1)
		return
	if p.task == &"village_home":
		p.freight_cart = false
		p.task = &"village"
		resell_supplies(s, p, day)
	if p.office == &"herb_grower" and work_fields(s, p, day, hour):
		return
	if p.office == &"herb_watch" and hour >= 6 and hour < 22:
		p.next_stop = (p.next_stop + 1) % p.route.size()
		p.activity = "Обходит поля и дома"
		s.route_to(p, p.route[p.next_stop], -1)
		return
	if p.office == &"herb_carrier" and hour >= 6 and hour < 18 and day > p.last_trip_day:
		if stock[1] + stock[2] + Freight.cargo(p) >= Freight.CAPACITY or Freight.cargo(p) > 0:
			load_cart(s, p, day)
			return
	p.meditating = p.cultivation != null and (hour >= 18 or hour < 6 or p.office == &"herb_local")
	p.activity = p.practice_activity("Медитирует в Лунном Лугу") if p.meditating else "Отдыхает в Лунном Лугу"
	if p.office == &"herb_elder" and not p.meditating:
		p.activity = "Ведёт учёт запасов"
	elif p.office == &"herb_carrier" and not p.meditating:
		p.activity = "Ждёт новую партию трав"

func work_fields(s, p: Resident, day: int, hour: float) -> bool:
	var home := p.route[0]
	# Keep the receiving area open after work. Each family rests near its house.
	var seat := Vector2(p.route[1].x, CENTER.y - (3.0 if hour < 6 or hour >= 18 else -3.0))
	if p.point.distance_to(home) <= 1.1:
		for kind in HERBS:
			var amount := mini(p.herbs[kind], LIMIT - stock[kind])
			amount = mini(amount, floori(float(treasury) / PAY[kind]))
			if amount > 0:
				p.herbs[kind] -= amount
				stock[kind] += amount
				treasury -= PAY[kind] * amount
				p.silver += PAY[kind] * amount
				p.last_income_at = s.now
	if hour >= 6 and hour < 18 and day > p.last_forage_day and p.herbs[1] + p.herbs[2] == 0:
		for index in [1, 2]:
			var plant: Dictionary = fields[p.route[index]]
			if not plant.ripe or treasury < PAY[plant.kind] or stock[plant.kind] >= LIMIT:
				continue
			if p.point.distance_to(plant.point) > 1.1:
				p.activity = "Собирает травы · " + Market.HERB_NAMES[plant.kind]
				s.route_to(p, plant.point, -1)
				return true
			plant.ripe = false
			plant.ready_on = day + 4
			p.herbs[plant.kind] += 1
			p.last_forage_day = day
			break
	var carrying := p.herbs[1] + p.herbs[2] > 0
	var destination := home if carrying else seat
	if p.point.distance_to(destination) > 1.1:
		p.activity = "Возвращается на склад" if carrying else "Идёт отдыхать после сбора"
		s.route_to(p, destination, -1)
		return true
	return false

func defend(s, p: Resident, day: int) -> bool:
	var bandit: Resident = s.closest_wildlife_person(p.point, 18.0, func(other: Resident) -> bool:
		return other.role == "Бандит" and Town.VILLAGE_BOUNDS.has_point(other.point) and s.local_segment_clear(p.point, other.point))
	var target: Variant = bandit
	if target == null:
		target = s.wildlife.hunt_target(p.point, 18.0, func(beast: Wildlife.Beast) -> bool:
			return Town.VILLAGE_BOUNDS.has_point(beast.point) and s.local_segment_clear(p.point, beast.point))
	if target == null:
		return false
	p.meditating = false
	p.activity = "Защищает Лунный Луг"
	if p.point.distance_to(target.point) > s.npc_attack_reach(p, s.HUNT_REACH):
		s.pursue(p, target.point)
	else:
		p.path.clear()
		p.path_index = 0
		if bandit == null:
			s.hunt_strike(p, target, day)
		else:
			s.attack_target(p, bandit, p.strength() * 0.30, s.HUNT_REACH, func(damage: float, from: Vector2) -> void:
				s.damage_person(bandit, damage, false, false, "дозор Лунного Луга", from, null, p))
	return true

# The track is shared with the map. Use the normal entrance lanes and city
# navigation for the last part, including the path around the shop building.
func travel(s, p: Resident, to_city: bool) -> void:
	var road := PackedVector2Array(Town.VILLAGE_ROAD)
	var gate: Vector2 = s.town.road_gate(CITY)
	var lane: Vector2 = s.gate_lane(p, CITY, gate, to_city)
	var inward: Vector2 = s.gate_inward(CITY, gate) * s.GATE_PASS_DEPTH
	var path := PackedVector2Array()
	if to_city:
		path.append_array(road)
		path.append_array(PackedVector2Array([lane - inward, lane, lane + inward]))
		var counter: Vector2 = s.office_position(Town.ALCHEMISTS[CITY]) + s.SHOP_COUNTER_OFFSET
		path.append_array(s.local_path(CITY, lane + inward, counter))
		p.activity = ("Грузовой караван · " if p.freight_cart else "") + "Везёт травы в " + Town.DESTINATIONS[CITY]
	else:
		path.append_array(s.local_path(CITY, p.point, lane + inward))
		path.append_array(PackedVector2Array([lane, lane - inward]))
		road.reverse()
		path.append_array(road)
		path.append(COUNTER)
		p.activity = "Возвращается в Лунный Луг" if p.task == &"village_home" else "Идёт за травами в Лунный Луг"
	s.set_route(p, path)

# A returning driver brings the prices seen on leaving the city. Stale
# information can still lose money, but an empty market never justifies a team.
func prepare_shipment(s, p: Resident) -> void:
	var packet: Dictionary = s.news.carried.get(s.all_people.find(p),{})
	var report: Dictionary = packet.get("quote",{}) if packet.get("origin",-1) == CITY else {}
	var best := {}
	var best_rate := 0.0
	if report.has("herb_bids") and p.task != &"village_buyer":
		for hire in [false,true]:
			var fee := Freight.rent(p) if hire else 0
			var slots := Freight.CART if hire else Freight.capacity(p)
			var order := Freight.match_bids(stock,p,report,p.silver-fee,0,slots,ASK)
			if hire and not Freight.needs_cart(p,order,0):
				continue
			var margin: int = order.new_sales - order.cost - fee
			var rate: float = margin * s.Caravans.speed(p,hire)
			if rate > best_rate:
				best_rate = rate
				best = {"order":order,"hire":hire}
	if not best.is_empty():
		if best.hire:
			s.Caravans.rent_cart(s,p,-1)
		for kind in HERBS:
			var amount: int = best.order.amounts[kind]
			if amount > 0:
				p.silver -= sell(kind,amount,p.silver,p.herbs)
		return
	# First trip or visiting buyer. With known weak demand, carry only a sample
	# to renew the quote, avoiding a permanent halt when the shop restocks.
	var limit := Freight.capacity(p)
	if not packet.is_empty() and p.task != &"village_buyer":
		limit = 2
	for i in maxi(0,limit-Freight.cargo(p)):
		var kind := 1 if p.herbs[1] <= p.herbs[2] else 2
		if stock[kind] == 0 or p.silver < ASK[kind]:
			kind = 3 - kind
		var cost := sell(kind,1,p.silver,p.herbs)
		if cost == 0:
			break
		p.silver -= cost

func load_cart(s, p: Resident, day: int) -> void:
	var visitor := p.task == &"village_buyer"
	if p.point.distance_to(COUNTER) > 2.5:
		s.route_to(p, COUNTER, -1)
		return
	p.last_trip_day = day
	var before := p.silver
	var keeper := elder(s)
	if keeper != null and keeper.point.distance_to(COUNTER) < 3.0:
		prepare_shipment(s,p)
	if p.silver < before:
		s.event_recorded.emit("%s · закупка в Лунном Лугу за %d серебра · %s." % [p.person_name, before - p.silver, Freight.manifest(p)])
	if not visitor and Freight.cargo(p) == 0:
		p.activity = "Ждёт торговли на складе"
		return
	p.task = &"village_sale" if visitor else &"village_market"
	travel(s, p, true)

func arrive_at_market(s, p: Resident, day: int) -> void:
	var vendor: Resident = s.office_holder(CITY, &"alchemist")
	var visitor := p.task == &"village_sale"
	if s.town.city_at(p.point) != CITY:
		s.route_to(p, s.office_position(Town.ALCHEMISTS[CITY]) + s.SHOP_COUNTER_OFFSET, CITY)
		return
	if vendor != null:
		var counter: Vector2 = vendor.point + s.SHOP_COUNTER_OFFSET
		if p.point.distance_to(counter) > s.SHOP_COUNTER_REACH:
			s.route_to(p, counter, CITY)
			return
		var amount := Freight.cargo(p)
		Freight.unload(s, p, CITY)
		shipped += amount - Freight.cargo(p)
		if amount > Freight.cargo(p):
			p.last_income_at = s.now
		if not visitor:
			invite_buyer(s)
			buy_supplies(s, p)
	if visitor:
		s.end_trade_errand(p)
		p.last_trip_day = day
		return
	p.task = &"village_home"
	travel(s, p, false)

# A local hears about the village only from an arriving carrier. Prices at
# departure are estimates. Neither stock nor payment is reserved in advance.
func invite_buyer(s) -> void:
	var margin := 0
	var budget: int = s.market.funds[CITY]
	for kind in HERBS:
		var quote: Dictionary = s.market.herb_quote(CITY, kind, 4)
		margin += mini(budget, quote.total) - 4 * ASK[kind]
		budget -= mini(budget, quote.total)
	var meters := 0.0
	for i in range(1, Town.VILLAGE_ROAD.size()):
		meters += Town.VILLAGE_ROAD[i - 1].distance_to(Town.VILLAGE_ROAD[i])
	if margin < 8 * 2 * meters / (Resident.SPEED * s.DAY):
		return
	var candidate: Resident
	for buyer: Resident in s.living:
		if buyer.task in [&"village_buyer", &"village_sale"]:
			return
		if buyer.managed and buyer.silver >= 80 and Freight.cargo(buyer) == 0 and s.free_for_trade(buyer, CITY):
			if candidate == null or buyer.silver > candidate.silver:
				candidate = buyer
	if candidate != null:
		candidate.task = &"village_buyer"
		travel(s, candidate, false)

func buy_supplies(s, p: Resident) -> void:
	# Leave working capital for a full load, even if nobody buys on return.
	if not p.horse and not p.freight_cart and p.silver >= s.Transport.HORSE_PRICE + Freight.PACK * ASK[1] + Market.CATALOG[Market.Item.QI_TEMPERING].price:
		p.horse = true
		p.silver -= s.Transport.HORSE_PRICE
		s.treasuries[CITY] += s.Transport.HORSE_PRICE
		s.event_recorded.emit("%s · куплена вьючная лошадь для Лунного Луга." % p.person_name)
	var capital: int = (Freight.PACK if p.horse else Freight.CAPACITY) * ASK[1]
	if p.scrolls[0] == 0:
		var offer: Dictionary = s.market.buy(CITY, &"manual_0", p.silver - capital)
		if not offer.is_empty():
			p.silver -= offer.price
			p.scrolls[0] += 1
	if p.medicines[Market.INSIGHT] == 0:
		var offer: Dictionary = s.market.buy(CITY, Market.INSIGHT_OFFER, p.silver - capital)
		if not offer.is_empty():
			p.silver -= offer.price
			p.medicines[Market.INSIGHT] += 1

func resell_supplies(s, p: Resident, day: int) -> void:
	var book: int = Market.CATALOG[Market.Item.QI_TEMPERING].price
	var pill: int = Market.CATALOG[Market.Item.MEDICINE_FIRST + Market.INSIGHT].price
	for buyer: Resident in s.living:
		if buyer == p or buyer.office not in STAFF or not Town.VILLAGE_BOUNDS.has_point(buyer.point):
			continue
		if buyer.cultivation == null and buyer.silver >= book and p.scrolls[0] > 0:
			p.scrolls[0] -= 1
			buyer.silver -= book
			p.silver += book
			buyer.begin_cultivation(0)
			s.event_recorded.emit("%s купил первый мануал в Лунном Лугу за %d серебра." % [buyer.person_name, book])
		elif buyer.cultivation != null and buyer.silver >= pill and p.medicines[Market.INSIGHT] > 0 and buyer.cultivation.can_take_insight(day):
			p.medicines[Market.INSIGHT] -= 1
			buyer.medicines[Market.INSIGHT] += 1
			buyer.silver -= pill
			p.silver += pill
			s.use_insight(buyer, day)
