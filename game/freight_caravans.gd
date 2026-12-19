extends RefCounted

const Freight = preload("res://herb_freight.gd")
const Transport = preload("res://road_transport.gd")
const Resident = preload("res://town_resident.gd")
const News = preload("res://world_news.gd")
const Town = preload("res://region17_town.gd")

static func speed(p: Resident, cart: bool) -> float:
	if cart:
		return Transport.WAGON_SPEED
	return Transport.HORSE_SPEED if p.horse else p.walking_speed()

static func extra_rent(p: Resident, count: int) -> int:
	if count <= p.freight_carts:
		return 0
	if p.freight_cart:
		return (count-p.freight_carts)*Freight.TEAM_RENT
	return Freight.rent(p)+(count-1)*Freight.TEAM_RENT

static func rent_cart(s, p: Resident, city: int, count := 1, purse := {}) -> void:
	var fee := extra_rent(p,count)
	if purse.is_empty():
		p.silver -= fee
	else:
		purse.cash -= fee
	p.freight_carts = count
	if city < 0:
		s.village.treasury += fee
	else:
		s.treasuries[city] += fee
	s.event_recorded.emit("%s · грузовой караван · аренда до возвращения за %d серебра." % [p.person_name,fee])

const LOCAL_TRIPS := 2

static func recruit(s,speaker: Resident = null) -> void:
	if s.town.portals.size() < 3:
		return
	s.specialties.maintain(s)
	s.guilds.Convoys.recruit(s,speaker)
	var busy := {}
	var herbs := {}
	var candidates := {}
	for p: Resident in s.living:
		var city := p.home_city
		if city <= 0:
			continue
		if p.task == &"merchant":
			busy[city] = busy.get(city,0)+1
			if not p.industry_trip:
				herbs[city] = true
			continue
		if p == speaker or p.admission.pending() or not p.managed or p.silver <= 2*s.MERCHANT_ENTRY_DUTY or p.medicines[0] > 0 or Freight.cargo(p) > 0:
			continue
		if not s.free_for_trade(p,city) or s.Finances.goal(p,s.market) != s.Finances.NONE:
			continue
		if not candidates.has(city) or p.silver > candidates[city].silver:
			candidates[city] = p
	for city in candidates:
		if busy.get(city,0) >= LOCAL_TRIPS:
			continue
		var p: Resident = candidates[city]
		var offer := {} if herbs.has(city) else return_plan(s,p,city)
		var goods: Dictionary = s.specialties.plan(s,p,city)
		var industrial: bool = not goods.is_empty() and (offer.is_empty() or goods.daily > offer.daily)
		if industrial:
			offer = goods
		var vendor: Resident = s.trading_post_keeper(city) if industrial else s.office_holder(city,&"alchemist")
		if offer.is_empty() or vendor == null:
			continue
		p.task = &"merchant"
		p.industry_trip = industrial
		if industrial:
			s.specialties.book(s,p,offer)
		p.market_city = offer.city
		p.merchant_destination = city
		p.merchant_duty_charged = true
		p.activity = "Идёт за товаром для прямого рейса в " + Town.DESTINATIONS[offer.city]
		s.route_to(p,vendor.point+s.SHOP_COUNTER_OFFSET,city)

static func local_counter(s, p: Resident, city: int) -> void:
	var home := p.home_city
	if city != home or p.freight_stop:
		var before := p.silver
		Freight.unload(s,p,city)
		if p.silver > before:
			p.last_income_at = s.now
	if city != home:
		load_return(s,p,city)
		s.start_merchant_trip(p,city,home)
		return
	if not p.freight_stop:
		var target := load_return(s,p,city)
		if target != home:
			p.market_city = target
			s.start_merchant_trip(p,city,target)
			return
	finish_local(s,p)

static func finish_local(s,p: Resident) -> void:
	var home := p.home_city
	if s.escorts.has(p):
		s.release_escort(p)
	var trip: Dictionary = s.guilds.trip_for(s,p)
	if not trip.is_empty():
		s.guilds.Convoys.finish(s,p,s.guilds.accounts[trip.get("sponsor",home)],false)
	s.specialties.release(s,p)
	p.industry_trip = false
	p.freight_stop = false
	p.freight_cart = false
	p.merchant_destination = -1
	p.merchant_robbed = false
	p.merchant_duty_charged = false
	p.market_city = home
	s.end_trade_errand(p)
	p.activity = "Завершил торговый рейс"

# One extra stop per circuit keeps the supplier and the escort's home in reach.
# Compare the entire remaining distance, including the empty return leg.
static func return_plan(s, p: Resident, city: int) -> Dictionary:
	var best := {}
	var best_daily := 0.0
	var home := maxi(0,p.home_city)
	var starting := city == home
	for destination in s.town.portals.size():
		if destination == city or (home != 0 and destination == 0) or (destination != home and p.freight_stop):
			continue
		var packet: Dictionary = s.news.latest(city,destination)
		if not News.fresh(packet,s.now-News.RUMOR_DAYS*s.DAY):
			continue
		var distance: float = s.portals.distance(city,destination)
		var toll: int = s.MERCHANT_ENTRY_DUTY
		if destination != home:
			distance += s.portals.distance(destination,home)
			toll *= 2
		var danger: bool = s.news.dangerous(city,destination,s.now)
		var protected_trip: bool = s.escorts.has(p)
		var guard_available: bool = danger and not protected_trip and s.escort_candidate(p,city) != null
		for hire in [false,true]:
			if hire and p.freight_cart:
				continue
			var cart: bool = p.freight_cart or hire
			var rent := Freight.rent(p) if hire else 0
			var slots := Freight.CART if cart else Freight.capacity(p)
			for guard in [false,true]:
				if guard and not guard_available:
					continue
				var fee: int = s.ESCORT_FEE if guard else 0
				var order := Freight.plan(s.market,p,city,packet.quote,p.silver-toll-rent-fee,0,slots)
				if order.cost == 0 or (hire and not Freight.needs_cart(p,order,0)):
					continue
				# Unsold items already aboard use the buyer's budget and space.
				# Their value alone must not justify buying an unprofitable detour.
				var revenue: int = order.new_sales
				var margin: int = revenue - order.cost - rent - fee - (toll if starting else toll-s.MERCHANT_ENTRY_DUTY)
				if danger:
					margin -= ceili(revenue * (s.PROTECTED_RISK if protected_trip or guard else s.UNESCORTED_RISK))
				var daily: float = margin * speed(p,cart) * s.DAY / distance
				if starting and not s.accepts_trade_risk(p,margin):
					continue
				if daily > best_daily:
					best_daily = daily
					best = {"order":order,"city":destination,"hire":hire,"guard":guard,"margin":margin,"daily":daily}
	return best

static func load_return(s, p: Resident, city: int) -> int:
	var plan := return_plan(s,p,city)
	var home := maxi(0,p.home_city)
	if plan.is_empty():
		return home
	if plan.guard and not s.hire_escort(p,city):
		return home
	if plan.hire:
		rent_cart(s,p,city)
	if not Freight.load_goods(s,p,city,plan.order):
		return home
	if plan.city != home:
		p.freight_stop = true
		s.news_recorded.emit("%s · прямой рейс · %s → %s · %s." % [p.person_name,Town.CITY_NAMES[city],
			Town.DESTINATIONS[plan.city],Freight.manifest(p)],p,city)
	return plan.city
