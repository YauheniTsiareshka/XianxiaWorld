extends RefCounted

const Partners = preload("res://guild_partners.gd")
const Roster = preload("res://crane_settlements.gd")
const Town = preload("res://region17_town.gd")
const Calendar = preload("res://world_calendar.gd")
const Industry = preload("res://city_specialties.gd")
const Market = preload("res://region_market.gd")
const LIMIT := 500
const TERM := 30
const MINIMUM := 500
const RATE := 5
const COUNTERS := ["opened","started","completed","lost","wages","freight","loans","issued","repaid","interest","defaults","dividends","bankrupt","subscribed","redeemed","last_season","last_failure"]
var stats := {}
var season := 0
var trip := {}
var loans := {}
var investors := {}
var inventory := 0
var cost := 0
var hero_due := 0
var promoter := -2
var proposed := -1
var opened_day := -1
var opening_partner := -2
var first_promoter := -2
var pitch_day := -1
var appeal_day := -1
var payday := -1
var last_payout := 0
var invites := 0
var convinced := 0
var merchant_shares := 0
var contests := 0
var away_wins := 0
var depot := -1
var calls := {}
var approached := {}
const RECORDS := ["promoter","proposed","opened_day","opening_partner","first_promoter","pitch_day","appeal_day","payday","last_payout","invites","convinced","merchant_shares","contests","away_wins","depot"]
const MAPS := ["calls","approached"]

func _init() -> void:
	for key in COUNTERS:
		stats[key] = 0

func investor(id: int) -> Dictionary:
	if not investors.has(id):
		investors[id] = {"in":0,"out":0,"dividends":0,"written_off":0}
	return investors[id]

func shares_changed(id: int, paid: int, redeemed: int) -> void:
	var record := investor(id)
	record["in"] += paid
	record.out += redeemed
	stats.subscribed += paid
	stats.redeemed += redeemed

func profit() -> int:
	return stats.freight+stats.interest-stats.defaults

func credit() -> int:
	var outstanding := 0
	for loan in loans.values():
		outstanding += loan.principal
	return outstanding

func assets(cash: int) -> int:
	return cash+credit()+cost+int(trip.get("guild",0))

func valid_balance(cash: int) -> bool:
	return cash >= 0 and assets(cash) == stats.subscribed-stats.redeemed+profit()-stats.dividends

# Credit is extended at the receiving shop, only against deliverable stock.
func lend(s, city: int, shop: String, shortage: int) -> int:
	var g = s.guilds
	if shortage <= 0 or not g.active(city) or loans.has(shop):
		return 0
	var amount := mini(shortage,mini(LIMIT,floori(g.funds[city]/3.0)))
	if amount <= 0:
		return 0
	var cash: int = s.market.funds[city] if shop == "alchemy" else s.business_cash(city)[1]
	var first: int = s.market.freight_bid(0,city) if shop == "alchemy" else s.Specialties.RESERVE+s.Specialties.bid(s.specialties.stock[city][1-s.Specialties.product(city)])
	if amount+cash < first:
		return 0
	loans[shop] = {"principal":amount,"fee":ceili(amount*RATE/100.0),"day":s.last_day}
	g.funds[city] -= amount
	if shop == "alchemy":
		s.market.funds[city] += amount
	else:
		s.business_cash(city)[1] += amount
	stats.loans += 1
	stats.issued += amount
	s.news_recorded.emit("%s · гильдия выдала %d серебра в кредит · %s." % [Town.CITY_NAMES[city],amount,"алхимик" if shop=="alchemy" else "торговый двор"],null,city)
	return amount

func collect(s, city: int, day: int) -> void:
	for shop in loans.keys():
		var loan: Dictionary = loans[shop]
		if day <= loan.day:
			continue
		var liquid: int = s.market.funds[city]-100 if shop=="alchemy" else s.business_cash(city)[1]-s.Specialties.RESERVE
		var amount := mini(maxi(0,liquid),loan.principal+loan.fee)
		var principal := mini(amount,loan.principal)
		var fee := amount-principal
		if shop == "alchemy":
			s.market.funds[city] -= amount
		else:
			s.business_cash(city)[1] -= amount
		s.guilds.funds[city] += amount
		loan.principal -= principal
		loan.fee -= fee
		stats.repaid += principal
		stats.interest += fee
		season += fee
		if loan.principal+loan.fee == 0:
			loans.erase(shop)
		elif day-loan.day >= TERM:
			stats.defaults += loan.principal
			season -= loan.principal
			s.news_recorded.emit("%s · срок кредита истёк. Списано %d серебра." % [Town.CITY_NAMES[city],loan.principal],null,city)
			loans.erase(shop)

func pay(s, id: int, amount: int) -> void:
	if id<=Partners.First:
		Partners.pay(s,id,amount)
	elif id == -1:
		hero_due += amount
	else:
		s.all_people[id].silver += amount

func close_season(s, city: int, day: int) -> void:
	var g = s.guilds
	var current := floori(day/float(Calendar.DAYS_PER_SEASON))
	if current <= stats.last_season:
		return
	stats.last_season = current
	var units: int = g.total(city)
	if units == 0 or season <= 0:
		return
	var surplus: int = assets(g.funds[city])-units*g.PRICE
	var budget := maxi(0,mini(surplus,mini(g.funds[city],floori(season/2.0))))
	var each := floori(budget/float(units))
	if each <= 0:
		return
	for id in g.members[city]:
		var amount: int = each*g.members[city][id]
		pay(s,id,amount)
		investor(id).dividends += amount
	last_payout=each
	payday=day
	stats.dividends += each*units
	g.funds[city] -= each*units
	season = maxi(0,season-2*each*units)
	s.news_recorded.emit("%s · дивиденды гильдии · %d серебра за пай, всего %d." % [Town.CITY_NAMES[city],each,each*units],null,city)

func insolvent(s, city: int, day: int) -> bool:
	var g = s.guilds
	if not g.active(city) or not trip.is_empty() or not loans.is_empty() or assets(g.funds[city]) >= MINIMUM:
		return false
	# A distressed company has no outstanding contracts. Return the remaining
	# silver pro rata and turn any leftover stock over to the local vendor.
	if inventory > 0:
		var yard := depot if depot>=0 else city
		if Industry.product(yard)<0:
			s.market.stock[yard][s.Market.Item.MEDICINE_FIRST] += inventory
		else:
			var kind: int = s.Specialties.product(yard)
			s.specialties.stock[yard][kind] = mini(s.Specialties.LIMIT,s.specialties.stock[yard][kind]+inventory)
		stats.freight -= cost
		inventory = 0
		cost = 0
	var units: int = g.total(city)
	for id in g.members[city]:
		var count: int = g.members[city][id]
		var refund := floori(g.funds[city]*count/float(units))
		pay(s,id,refund)
		shares_changed(id,0,refund)
		investor(id).written_off += count
		g.funds[city] -= refund
		units -= count
	promoter = g.NONE
	g.members[city].clear()
	g.elect(city)
	stats.bankrupt += 1
	stats.last_failure = day
	season = 0
	s.news_recorded.emit("%s · торговая гильдия обанкротилась. Остаток кассы разделён между пайщиками." % Town.CITY_NAMES[city],null,city)
	return true

func save_state() -> Dictionary:
	var details := {}
	for field in RECORDS+MAPS:
		details[field]=get(field)
	return {"details":details,"stats":stats,"season":season,"trip":trip,"loans":loans,"investors":investors,"inventory":inventory,"cost":cost,"hero_due":hero_due}.duplicate(true)

static func amounts(row: Variant, keys: Array) -> bool:
	if not row is Dictionary:
		return false
	for k in keys:
		if not row.get(k) is int or (row[k]<0 and k!="freight"):
			return false
	return true

func restore(data: Variant, people: Array, city: int, cash: int) -> bool:
	if not amounts(data,["inventory","cost","hero_due"]) or not amounts(data.get("stats"),COUNTERS) or not data.get("season") is int:
		return false
	for key in ["loans","investors","trip"]:
		if not data.get(key) is Dictionary:
			return false
	var copy: Dictionary = data.duplicate(true)
	if copy.has("details"):
		if not copy.details is Dictionary:
			return false
		for field in RECORDS:
			if not copy.details.get(field) is int:
				return false
			set(field,copy.details[field])
		for field in MAPS:
			if not copy.details.get(field) is Dictionary:
				return false
			for id in copy.details[field]:
				if not id is int or (id<0 or id>=people.size()) or not copy.details[field][id] is int:
					return false
			set(field,copy.details[field])
		for id in [promoter,first_promoter,opening_partner]:
			if id>=people.size() or (id< -2 and not Partners.valid(id,city)):
				return false
		if depot!= -1 and not Roster.city(depot):
			return false
	stats = copy.stats
	season = copy.season
	loans = copy.loans
	investors = copy.investors
	trip = copy.trip
	inventory = copy.inventory
	cost = copy.cost
	hero_due = copy.hero_due
	var origin: Variant = trip.get("origin",city)
	if not Roster.city(origin) or trip.get("sponsor",city)!=city or trip.get("rate",20)!=(20 if origin==city else 25):
		return false
	if not trip.get("budget",0) is int or trip.get("budget",0)<0:
		return false
	if depot<0 and inventory>0:
		depot=city
	if inventory>0 and not trip.is_empty() and origin!=depot:
		return false
	var industrial := Industry.product(depot if inventory>0 else origin)>=0
	var max_goods := Industry.LIMIT if industrial else Market.IMPORT_LIMIT
	var unit: int = Industry.ASK if industrial else Market.CATALOG[Market.Item.MEDICINE_FIRST].price
	if inventory>max_goods or cost!=inventory*unit or hero_due>stats.dividends+stats.redeemed:
		return false
	if stats.started!=stats.completed+stats.lost+int(trip.get("loaded",false)==true):
		return false
	for shop in loans:
		if shop not in ["alchemy","yard"] or not amounts(loans[shop],["principal","fee","day"]) or loans[shop].principal>LIMIT or loans[shop].fee>ceili(LIMIT*RATE/100.0):
			return false
	if stats.issued != stats.repaid+stats.defaults+credit():
		return false
	var received := 0
	var returned := 0
	var distributed := 0
	for id in investors:
		if not id is int or (id < -1 and not Partners.valid(id,city)) or id>=people.size() or not amounts(investors[id],["in","out","dividends","written_off"]):
			return false
		received += investors[id]["in"]
		returned += investors[id].out
		distributed += investors[id].dividends
	if received != stats.subscribed or returned != stats.redeemed or distributed != stats.dividends:
		return false
	if not trip.is_empty():
		if not amounts(trip,["id","guild","own","cash","target","count","day","unit"]) or not trip.get("loaded") is bool or trip.id>=people.size():
			return false
		var p = people[trip.id]
		if not p.alive or p.task!=&"merchant" or p.home_city!=origin or not Roster.city(trip.target) or trip.target==origin or (origin!=city and trip.target!=city) or p.market_city!=trip.target:
			return false
		if p.industry_trip!=industrial or trip.count>max_goods or trip.count<=0 or trip.unit!=unit or trip.loaded!=p.freight_stop:
			return false
		if trip.loaded:
			var maximum_bid := Industry.bid(0) if industrial else Market.IMPORT_PRICE+Market.PRICE_STEP*3
			if trip.guild<=0 or trip.own+trip.guild<trip.count*unit or trip.cash>trip.own+trip.guild+maximum_bid*trip.count:
				return false
			if p.merchant_destination not in [trip.target,origin]:
				return false
		elif trip.guild+trip.cash+trip.own!=0 or p.merchant_destination!=origin:
			return false
	return valid_balance(cash)
