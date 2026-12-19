extends RefCounted

const Roster = preload("res://crane_settlements.gd")
const Town = preload("res://region17_town.gd")
const Freight = preload("res://herb_freight.gd")
const Transport = preload("res://road_transport.gd")
const Resident = preload("res://town_resident.gd")

enum Goods { INGOT, STONE }
const NAMES := ["Слиток духовного железа","Духовный камень"]
const Mines = preload("res://metal_mines.gd")
const LIMIT := 96
const LOT := 4
const IMPORT_COST := 44
const OPERATING_RESERVE := RESERVE + 3*IMPORT_COST
const ASK := 10
const RESERVE := 80 # Keep a day's eight trading-post wages.
const PREMIUM := 64
const BONUS := 4
var stock: Array[PackedInt32Array] = []

static func product(city: int) -> int:
	return Roster.CITIES[city].get("product",-1) if Roster.city(city) else -1

static func empty() -> PackedInt32Array:
	return PackedInt32Array([0,0])

func _init() -> void:
	for city in Roster.CITY_COUNT:
		var bag := empty()
		if product(city) >= 0:
			bag[product(city)] = 8
		stock.append(bag)

func restore(data: Variant) -> bool:
	if not data is Array or data.size() != Roster.CITY_COUNT:
		return false
	for city in Roster.CITY_COUNT:
		var bag: Variant = data[city]
		if not Resident.valid_stack(bag,NAMES.size()) or maxi(bag[0],bag[1]) > LIMIT:
			return false
		stock[city] = bag.duplicate()
	return true

static func bid(held: int) -> int:
	if held >= LIMIT:
		return 0
	return 44 if held < 4 else (34 if held < 10 else 22)

static func input_kind(city: int) -> int:
	match product(city):
		Goods.INGOT: return 0
		Goods.STONE: return Mines.ROUGH
	return -1

func produce(s,city: int) -> void:
	var kind := product(city)
	if kind < 0 or stock[city][kind] > LIMIT-LOT:
		return
	var raw := input_kind(city)
	var cash: PackedInt32Array = s.business_cash(city)
	var cost: int = s.mines.ask(city,raw)
	if cost <= 0 or cash[1] < cost + OPERATING_RESERVE:
		return
	cash[1] -= cost
	s.mines.funds[city] += cost
	s.mines.stock[city][raw] -= 1
	stock[city][kind] += LOT

# The smith buys locally from the yard only when all other ingredients are ready.
func forge_supply(s,city: int) -> bool:
	var own := product(city)
	if own < 0 or stock[city][1-own] < 1 or s.mines.funds[city] < IMPORT_COST:
		return false
	stock[city][1-own] -= 1
	s.mines.funds[city] -= IMPORT_COST
	s.business_cash(city)[1] += IMPORT_COST
	s.event_recorded.emit("%s · кузница купила «%s» за %d серебра." % [Town.CITY_NAMES[city],NAMES[1-own],IMPORT_COST])
	return true

# Outside customers pay a premium for a finished commission using the
# complementary import. A shift or an order must actually be completed.
func finish_order(s, worker: Resident) -> void:
	var city := worker.home_city
	var own := product(city)
	if own < 0 or stock[city][1-own] <= s.smithies.reserved_import(city):
		return
	stock[city][1-own] -= 1
	worker.silver += BONUS
	var cash: PackedInt32Array = s.business_cash(city)
	cash[1] += PREMIUM - BONUS - s.collect_shop_tax(city,PREMIUM-BONUS)
	worker.activity = "Особый заказ · %s · +%d серебра" % [NAMES[1-own],s.CRAFT_WAGE+BONUS]

func bids(s, city: int, credit := 0) -> PackedInt32Array:
	var result := PackedInt32Array()
	var own := product(city)
	if own < 0 or s.trading_post_keeper(city) == null:
		return result
	var cash: int = s.business_cash(city)[1] + credit - RESERVE
	for i in range(stock[city][1-own],LIMIT):
		var price := bid(i)
		if cash < price:
			break
		result.append(price)
		cash -= price
	return result

static func valid_quote(city: int, quote: Dictionary) -> bool:
	if not quote.has("industry"):
		return true
	var prices: Variant = quote.industry
	if product(city) < 0 or not prices is PackedInt32Array or prices.size() > LIMIT:
		return false
	var last := 44
	for price in prices:
		if price not in [22,34,44] or price > last:
			return false
		last = price
	return true

# Only the departure post knows its bookings and dispatches. A later observation
# from the buyer replaces the estimate after delivery.
var bookings := {}
var shipments: Array = []

func available(city: int, buyer: Resident = null) -> int:
	var kind := product(city)
	if kind < 0:
		return 0
	var left := stock[city][kind]
	for p in bookings:
		if p != buyer and bookings[p].origin == city:
			left -= bookings[p].count
	return maxi(0,left)

func committed(origin: int, target: int, observed: float, buyer: Resident) -> int:
	var total := 0
	for p in bookings:
		var b: Dictionary = bookings[p]
		if p != buyer and b.origin == origin and b.target == target:
			total += b.count
	for b in shipments:
		if b.origin == origin and b.target == target and (b.closed < 0 or b.closed >= observed):
			total += b.count
	return total

func book(s, p: Resident, offer: Dictionary) -> void:
	bookings[p] = {"origin":p.home_city,"target":offer.city,"count":offer.count,"until":s.now+s.DAY*0.5}

func release(s, p: Resident) -> void:
	bookings.erase(p)
	for b in shipments:
		if b.closed < 0 and s.all_people[b.carrier] == p:
			b.closed = s.now

func maintain(s) -> void:
	for p: Resident in bookings.keys():
		if not p.alive or not p.industry_trip or p.task != &"merchant" or p.freight_stop:
			bookings.erase(p)
		elif s.now >= bookings[p].until:
			s.Caravans.finish_local(s,p)
	for i in range(shipments.size()-1,-1,-1):
		var b: Dictionary = shipments[i]
		if b.closed < 0:
			var p: Resident = s.all_people[b.carrier]
			if p.alive and p.industry_trip and p.task == &"merchant":
				continue
			b.closed = s.now
		var packet: Dictionary = s.news.latest(b.origin,b.target)
		if packet.get("at",-1.0) > b.closed or b.closed < s.now-2*s.WorldNews.RUMOR_DAYS*s.DAY:
			shipments.remove_at(i)

func save_orders(s) -> Array:
	var entries := shipments.duplicate(true)
	for p in bookings:
		var b: Dictionary = bookings[p].duplicate()
		b.carrier = s.all_people.find(p)
		entries.append(b)
	return entries

func restore_orders(s, entries: Variant, time: float) -> bool:
	if not entries is Array:
		return false
	bookings.clear()
	shipments.clear()
	var active := {}
	for b in entries:
		if not b is Dictionary or not b.get("carrier") is int or b.carrier < 0 or b.carrier >= s.all_people.size():
			return false
		if not b.get("origin") is int or not b.get("target") is int or product(b.origin) < 0 or product(b.target) != 1-product(b.origin):
			return false
		if not b.get("count") is int or b.count < 1 or b.count > LIMIT:
			return false
		var p: Resident = s.all_people[b.carrier]
		if b.has("until"):
			if b.has("closed") or not b.until is float or not is_finite(b.until) or b.until < 0 or b.until > time+s.DAY*0.5:
				return false
			if b.origin != p.home_city or p.market_city != b.target or p.freight_stop or b.count > available(b.origin):
				return false
			bookings[p] = b.duplicate()
		else:
			if not b.get("closed") is float or not is_finite(b.closed) or b.closed > time or (b.closed < 0 and b.closed != -1.0):
				return false
			shipments.append(b.duplicate())
			if b.closed >= 0:
				continue
			if not p.freight_stop or p.merchant_destination != b.target:
				return false
		if active.has(p) or not p.alive or not p.industry_trip or p.task != &"merchant":
			return false
		active[p] = true
	# A convoy can already be on the road when a yard first starts keeping records.
	for id in s.all_people.size():
		var p: Resident = s.all_people[id]
		if not p.alive or not p.industry_trip or not p.freight_stop or active.has(p):
			continue
		var target := p.merchant_destination
		var origin := p.home_city if target != p.home_city else p.market_city
		var kind := product(origin)
		if kind >= 0 and product(target) == 1-kind and p.wares[kind] > 0:
			shipments.append({"origin":origin,"target":target,"carrier":id,"count":p.wares[kind],"closed":-1.0})
	return true

func buy(s, city: int, bag: PackedInt32Array, count: int, wallet: int) -> int:
	var kind := product(city)
	if kind < 0 or s.trading_post_keeper(city) == null or count <= 0 or count > available(city) or wallet < ASK*count:
		return 0
	stock[city][kind] -= count
	bag[kind] += count
	s.business_cash(city)[1] += ASK*count
	return ASK*count

func sell(s, city: int, bag: PackedInt32Array) -> int:
	if product(city) < 0:
		return 0
	var kind := 1-product(city)
	s.guilds.finance_goods(s,city,bag[kind])
	var prices := bids(s,city)
	var count := mini(prices.size(),bag[kind])
	var total := 0
	for i in count:
		total += prices[i]
	bag[kind] -= count
	stock[city][kind] += count
	s.business_cash(city)[1] -= total
	return total

func plan(s, p: Resident, city: int) -> Dictionary:
	var own := product(city)
	var supply := available(city,p)
	if bookings.has(p):
		supply = mini(supply,bookings[p].count)
	if own < 0 or supply == 0 or s.trading_post_keeper(city) == null:
		return {}
	var outward := city == p.home_city
	var tolls: int = s.MERCHANT_ENTRY_DUTY * (2 if outward else 1)
	var best := {}
	var rate := 0.0
	for target in Roster.CITY_COUNT:
		if bookings.has(p) and bookings[p].target != target:
			continue
		if product(target) != 1-own or (not outward and target != p.home_city):
			continue
		var packet: Dictionary = s.news.latest(city,target)
		if not s.WorldNews.fresh(packet,s.now-s.WorldNews.RUMOR_DAYS*s.DAY) or not packet.quote.has("industry"):
			continue
		var offers: PackedInt32Array = packet.quote.industry
		offers = offers.slice(committed(city,target,packet.at,p)+p.wares[own])
		if offers.is_empty():
			continue
		var distance: float = s.portals.distance(city,target) * (2 if outward else 1)
		var dangerous: bool = s.news.dangerous(city,target,s.now)
		var protected_trip: bool = s.escorts.has(p)
		var can_recruit: bool = not protected_trip and (dangerous or p.freight_carts > 1 or mini(offers.size(),supply)+p.wares[0]+p.wares[1] > Freight.CART) and s.escort_candidate(p,city) != null
		for carts in range(p.freight_carts,4):
			var hire_guard := can_recruit and (carts > 1 or dangerous)
			if carts > 1 and not (protected_trip or hire_guard):
				continue
			var fee: int = s.ESCORT_FEE if hire_guard else 0
			var rent: int = s.Caravans.extra_rent(p,carts)
			var slots := (Freight.CART*carts if carts > 0 else Freight.capacity(p))-p.wares[0]-p.wares[1]
			var count := mini(mini(slots,offers.size()),mini(supply,floori((p.silver-tolls-rent-fee)/float(ASK))))
			if count <= 0 or (carts > p.freight_carts and count+p.wares[0]+p.wares[1] <= maxi(Freight.capacity(p),Freight.CART*(carts-1))):
				continue
			var sales := 0
			for i in count:
				sales += offers[i]
			var margin: int = sales-count*ASK-rent-fee-(tolls if outward else 0)
			if dangerous:
				margin -= ceili(sales*(s.PROTECTED_RISK if protected_trip or hire_guard else s.UNESCORTED_RISK))
			if margin <= 0 or (outward and not s.accepts_trade_risk(p,margin)):
				continue
			var speed := Transport.WAGON_SPEED if carts > 0 or p.freight_cart else (Transport.HORSE_SPEED if p.horse else p.walking_speed())
			var daily: float = margin*speed*s.DAY/distance
			if daily > rate:
				rate = daily
				best = {"kind":own,"city":target,"count":count,"carts":carts,"guard":hire_guard,"daily":daily}
	return best

func counter(s, p: Resident, city: int) -> void:
	var home := p.home_city
	if city != home or p.freight_stop:
		release(s,p)
		var kind := 1-product(city)
		var before := p.wares[kind]
		var paid := sell(s,city,p.wares)
		if paid > 0:
			p.silver += paid
			p.last_income_at = s.now
			s.news_recorded.emit("%s доставил в %s · %s ×%d за %d серебра." % [p.person_name,Town.DESTINATIONS[city],NAMES[kind],before-p.wares[kind],paid],p,city)
	if city == home and p.freight_stop:
		s.Caravans.finish_local(s,p)
		return
	if bookings.has(p) and s.now >= bookings[p].until:
		s.Caravans.finish_local(s,p)
		return
	var order := plan(s,p,city)
	bookings.erase(p)
	if not order.is_empty():
		if order.guard and not s.hire_escort(p,city):
			if city == home:
				s.Caravans.finish_local(s,p)
			else:
				s.start_merchant_trip(p,city,home)
			return
		var cost := buy(s,city,p.wares,order.count,p.silver)
		if cost > 0:
			p.silver -= cost
			if order.carts > p.freight_carts:
				s.Caravans.rent_cart(s,p,city,order.carts)
			if city == home:
				p.market_city = order.city
				p.freight_stop = true
			s.news_recorded.emit("%s · прямой рейс · %s → %s · %s ×%d." % [p.person_name,Town.CITY_NAMES[city],Town.DESTINATIONS[order.city],NAMES[order.kind],order.count],p,city)
			shipments.append({"origin":city,"target":order.city,"carrier":s.all_people.find(p),"count":p.wares[order.kind],"closed":-1.0})
			s.start_merchant_trip(p,city,order.city)
			return
	if city == home:
		s.Caravans.finish_local(s,p)
	else:
		s.start_merchant_trip(p,city,home)
