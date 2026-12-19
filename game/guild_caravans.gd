extends RefCounted

const Roster = preload("res://crane_settlements.gd")
const Resident = preload("res://town_resident.gd")
const Town = preload("res://region17_town.gd")
const News = preload("res://world_news.gd")
const Freight = preload("res://herb_freight.gd")
const Industry = preload("res://city_specialties.gd")
const Market = preload("res://region_market.gd")

# Only the capital above the driver's personal goal can be co-invested.
static func personal(s, p: Resident) -> int:
	if s.Finances.goal(p,s.market)!=s.Finances.NONE:
		return 0
	return maxi(0,p.silver-s.LIVING_RESERVE)

static func shop(s, city: int, industrial: bool) -> Resident:
	return s.trading_post_keeper(city) if industrial else s.office_holder(city,&"alchemist")

static func offer(s, p: Resident, city: int, target := -1, limit := 96, sponsor := -1, ceiling := 2147483647) -> Dictionary:
	var industrial := Industry.product(city)>=0
	if sponsor<0:
		sponsor=city
	var a = s.guilds.accounts[sponsor]
	var budget := mini(ceiling,s.guilds.funds[sponsor])
	var percent := 25 if sponsor!=city else 20
	var price: int = Industry.ASK if industrial else s.market.price_at(0,Market.Item.MEDICINE_FIRST)
	var supply: int = s.specialties.available(city,p) if industrial else maxi(0,s.market.stock[0][Market.Item.MEDICINE_FIRST]-Market.LOCAL_RESERVE)
	var own := personal(s,p)
	var best := {}
	var rate := 0.0
	for to in Roster.CITY_COUNT:
		if to == city or (target>=0 and target!=to) or (industrial and Industry.product(to)!=1-Industry.product(city)):
			continue
		var packet: Dictionary = s.news.latest(city,to)
		if not News.fresh(packet,s.now-News.RUMOR_DAYS*s.DAY):
			continue
		var bids: PackedInt32Array = packet.quote.get("industry" if industrial else "bids",PackedInt32Array())
		if industrial:
			bids = bids.slice(s.specialties.committed(city,to,packet.at,p))
		var available := mini(limit,mini(supply+a.inventory,bids.size()))
		if available<=0:
			continue
		var danger: bool = s.news.dangerous(city,to,s.now)
		var guard_possible: bool = (danger or available>Freight.CART) and s.escort_candidate(p,city)!=null
		for carts in (4 if industrial else 2):
			var guard := danger or carts>1
			if guard and not guard_possible:
				continue
			var rent: int = s.Caravans.extra_rent(p,carts)
			var expenses: int = rent+2*s.MERCHANT_ENTRY_DUTY+(s.ESCORT_FEE if guard else 0)
			var capacity := (Freight.CART*carts if carts>0 else Freight.capacity(p)) if industrial else Freight.pill_slots(p,carts>0)
			var count := mini(available,mini(capacity,a.inventory+floori((budget+own-expenses)/float(price))))
			if count<=0:
				continue
			var used := mini(count,a.inventory)
			var capital := count*price+expenses
			var contribution := mini(own,mini(capital-used*price,maxi(floori(capital*0.5),capital-budget-used*price)))
			var backing := capital-contribution
			if backing<=0 or backing-used*price>budget or backing<used*price:
				continue
			var sales := 0
			for i in count:
				sales += bids[i]
			var margin := sales-capital-(ceili(sales*s.PROTECTED_RISK) if danger else 0)
			var wage := floori(margin*percent/100.0)
			var pay := wage+floori((margin-wage)*contribution/float(capital))
			if margin<=0 or pay<=0 or margin<=pay:
				continue
			var daily: float = s.Caravans.speed(p,carts>0)*s.DAY/(2*s.portals.distance(city,to))
			if daily*margin>rate:
				rate = daily*margin
				best = {"sponsor":sponsor,"rate":percent,"target":to,"count":count,"own":contribution,"guild":backing,"used":used,"unit":price,
					"guard":guard,"carts":carts,"pay":daily*pay,"daily":rate}
	return best

static func recruit(s, speaker: Resident) -> void:
	var g = s.guilds
	var busy := {}
	var any := false
	for i in Roster.CITY_COUNT:
		var t: Dictionary = g.accounts[i].trip
		if not t.is_empty():
			busy[t.get("origin",i)]=true
		elif g.active(i):
			any=true
	if not any:
		return
	# Rotate the order of the trading posts. A guild can honour one mandate
	# at a time, and only the winning bid can reserve a driver and a lot.
	for offset in Roster.CITY_COUNT:
		var city: int = (offset+floori(4*s.now/s.DAY))%Roster.CITY_COUNT
		if busy.has(city) or s.trading_post_keeper(city)==null:
			continue
		var industrial := Industry.product(city)>=0
		var vendor := shop(s,city,industrial)
		if vendor==null:
			continue
		var mandates := {}
		for sponsor in Roster.CITY_COUNT:
			var account = g.accounts[sponsor]
			if not g.active(sponsor) or not account.trip.is_empty() or (account.inventory>0 and account.depot!=city):
				continue
			if sponsor==city:
				mandates[sponsor]=g.funds[sponsor]
				continue
			if s.factions.enemies(city,sponsor):
				continue
			var packet: Dictionary = s.news.latest(city,sponsor)
			if not News.fresh(packet,s.now-News.RUMOR_DAYS*s.DAY):
				continue
			var ad: Dictionary = packet.quote.get("guild",{})
			if ad.get("available",false):
				mandates[sponsor]=mini(ad.budget,g.funds[sponsor])
		if mandates.is_empty():
			continue
		var hired: Resident
		var best := {}
		var contested := false
		for p: Resident in s.living:
			if p.home_city!=city or p==speaker or not p.managed or p.admission.pending() or not s.free_for_trade(p,city):
				continue
			if p.medicines[0]>0 or Freight.cargo(p)>0 or p.wares[0]+p.wares[1]>0 or p.injury().severity!=0:
				continue
			var bids := []
			for sponsor: int in mandates:
				var to := sponsor if sponsor!=city else -1
				var deal := offer(s,p,city,to,96,sponsor,mandates[sponsor])
				if not deal.is_empty():
					bids.append(deal)
			if bids.is_empty():
				continue
			var winner: Dictionary = bids[0]
			for bid in bids:
				if bid.pay>winner.pay or (bid.pay==winner.pay and bid.daily>winner.daily):
					winner=bid
			if not best.is_empty() and winner.daily-winner.pay<=best.daily-best.pay:
				continue
			if industrial and personal(s,p)>0:
				var private_bid: Dictionary = s.specialties.plan(s,p,city)
				if private_bid.get("daily",0.0)>winner.pay:
					continue
			hired=p
			best=winner
			contested=bids.size()>1
		if hired == null:
			continue
		var id: int = s.all_people.find(hired)
		var a = g.accounts[best.sponsor]
		a.trip = {"id":id,"origin":city,"sponsor":best.sponsor,"rate":best.rate,"budget":mandates[best.sponsor],
			"target":best.target,"count":best.count,"guild":0,"own":0,"cash":0,"unit":best.unit,"day":s.last_day,"loaded":false}
		if contested:
			a.contests+=1
			s.news_recorded.emit("%s сравнил предложения гильдий и выбрал %s · доля за работу %d%%." % [hired.person_name,Town.DESTINATIONS[best.sponsor],best.rate],hired,city)
		hired.task = &"merchant"
		hired.industry_trip = industrial
		hired.market_city = best.target
		hired.merchant_destination = city
		hired.merchant_duty_charged = true
		hired.activity = "Нанят торговой гильдией · "+Town.DESTINATIONS[best.target]
		if industrial and best.count>best.used:
			s.specialties.book(s,hired,{"city":best.target,"count":best.count-best.used})
		s.route_to(hired,vendor.point+s.SHOP_COUNTER_OFFSET,city)

static func load_trip(s, p: Resident, a) -> void:
	var city := p.home_city
	var t: Dictionary = a.trip
	var sponsor: int = t.get("sponsor",city)
	var valid: bool = s.guilds.active(sponsor) and not s.factions.enemies(sponsor,city)
	var deal := offer(s,p,city,t.target,t.count,sponsor,t.get("budget",2147483647)) if valid else {}
	s.specialties.bookings.erase(p)
	if deal.is_empty():
		s.Caravans.finish_local(s,p)
		return
	var used: int = deal.used
	var price: int = deal.unit
	var order: int = deal.count-used
	var advance: int = deal.guild-used*price
	s.guilds.funds[sponsor] -= advance
	a.inventory -= used
	a.cost -= used*price
	p.silver -= deal.own
	t.merge({"own":deal.own,"guild":deal.guild,"count":deal.count,"cash":advance+deal.own,"unit":price,"loaded":true},true)
	if deal.guard and not s.hire_escort(p,city,t):
		s.guilds.funds[sponsor] += advance
		p.silver += deal.own
		a.inventory += used
		a.cost += used*price
		a.trip = {}
		s.Caravans.finish_local(s,p)
		return
	if deal.carts>0:
		s.Caravans.rent_cart(s,p,city,deal.carts,t)
	if p.industry_trip:
		t.cash -= s.specialties.buy(s,city,p.wares,order,t.cash)
		p.wares[Industry.product(city)] += used
		s.specialties.shipments.append({"origin":city,"target":t.target,"carrier":t.id,"count":t.count,"closed":-1.0})
	else:
		var count: int = s.market.buy_freight(t.cash,order)
		t.cash -= price*count
		p.medicines[0] += count+used
	p.freight_stop = true
	a.stats.started += 1
	if sponsor!=city:
		a.away_wins+=1
	s.news_recorded.emit("%s · рейс гильдии в %s · вложено %d, из них гильдией %d." % [p.person_name,Town.DESTINATIONS[t.target],t.guild+t.own,t.guild],p,city)
	s.start_merchant_trip(p,city,t.target)

static func counter(s,p: Resident,city: int,a) -> void:
	var t: Dictionary = a.trip
	if not t.loaded:
		load_trip(s,p,a)
		return
	if city==p.home_city:
		finish(s,p,a,false)
		s.Caravans.finish_local(s,p)
		return
	s.specialties.release(s,p)
	var paid := 0
	if p.industry_trip:
		paid = s.specialties.sell(s,city,p.wares)
	else:
		s.guilds.finance_pills(s,city,p.medicines[0])
		var before: int = s.market.funds[city]
		var count: int = s.market.receive_freight(p.medicines[0],city)
		p.medicines[0] -= count
		paid = before-s.market.funds[city]
		if count>0:
			s.freight_delivered.emit(city,count)
	t.cash += paid
	s.news_recorded.emit("%s · продажа груза гильдии · %d серебра." % [p.person_name,paid],p,city)
	s.start_merchant_trip(p,city,p.home_city)

static func finish(s,p: Resident,a,death: bool) -> void:
	var t: Dictionary = a.trip
	a.trip = {}
	if not t.loaded:
		return
	var city := p.home_city
	var sponsor: int = t.get("sponsor",city)
	var returned := 0
	if death:
		# The unspent purse and physical goods are loot, never a second refund.
		p.silver += t.cash
		t.cash = 0
		a.stats.lost += 1
	else:
		var cargo := p.wares[Industry.product(city)] if p.industry_trip else p.medicines[0]
		returned = cargo*t.unit
		a.depot=city
		a.inventory += cargo
		a.cost += returned
		if p.industry_trip:
			p.wares[Industry.product(city)] = 0
		else:
			p.medicines[0] = 0
		a.stats.completed += 1
	var capital: int = t.guild+t.own
	var net: int = t.cash+returned-capital
	var wage := floori(maxi(0,t.cash-capital)*t.get("rate",20)/100.0)
	var owner_part := floori((net-wage)*t.own/float(capital))
	# If the guild keeps the returned goods, the driver is still entitled to
	# their share of cost. Settle from the till, then in whole units as needed.
	var payout := maxi(0,t.own+wage+owner_part)
	var shortfall: int = payout-t.cash-s.guilds.funds[sponsor]
	if shortfall>0:
		var units := mini(floori(returned/float(t.unit)),ceili(shortfall/float(t.unit)))
		var value: int = units*t.unit
		a.inventory -= units
		a.cost -= value
		returned -= value
		if p.industry_trip:
			p.wares[Industry.product(city)] += units
		else:
			p.medicines[0] += units
		payout = maxi(0,payout-value)
	var in_kind: int = (p.wares[Industry.product(city)] if p.industry_trip else p.medicines[0])*t.unit if not death else 0
	p.silver += payout
	if payout+in_kind>t.own:
		p.last_income_at = s.now
	var profit: int = t.cash-payout+returned-t.guild
	s.guilds.funds[sponsor] += t.cash-payout
	a.stats.freight += profit
	a.stats.wages += wage
	a.season += profit
	s.news_recorded.emit("%s · расчёт гильдии · результат %d, караванщик %d." % [p.person_name,profit,payout+in_kind-t.own],p,city)
