extends RefCounted

const Roster = preload("res://crane_settlements.gd")
const Resident = preload("res://town_resident.gd")
const Calendar = preload("res://world_calendar.gd")
const News = preload("res://world_news.gd")
const Town = preload("res://region17_town.gd")

const Partners = preload("res://guild_partners.gd")
const Account = preload("res://guild_accounts.gd")
const Convoys = preload("res://guild_caravans.gd")
var accounts: Array[Account] = []

const HERO := -1
const NONE := -2
const PRICE := 100
const FOUNDING := 15
const BUFFER := 500
const MAX_SHARES := 21474836

# Registry keys are stable population indices. Each city has its own subscriptions.
var members: Array[Dictionary] = []
var funds := Roster.ints(Roster.CITY_COUNT)
var leaders := Roster.ints(Roster.CITY_COUNT,NONE)

func _init() -> void:
	for city in Roster.CITY_COUNT:
		members.append({})
		accounts.append(Account.new())

func total(city: int) -> int:
	var units := 0
	for count in members[city].values():
		units += count
	return units

func active(city: int) -> bool:
	return total(city)>=FOUNDING

func trip_for(s,p: Resident) -> Dictionary:
	for a in accounts:
		if not a.trip.is_empty() and s.all_people[a.trip.id]==p:
			return a.trip
	return {}

func finance_pills(s,city: int,quantity: int) -> void:
	if city<=0 or quantity<=0 or not active(city):
		return
	var bill := 0
	for i in mini(quantity,s.Market.IMPORT_LIMIT-s.market.stock[city][s.Market.Item.MEDICINE_FIRST]):
		bill += s.market.freight_bid(i,city)
	accounts[city].lend(s,city,"alchemy",bill-s.market.funds[city])

func yard_credit(s,city: int,quantity: int) -> int:
	if quantity<=0 or not active(city) or accounts[city].loans.has("yard"):
		return 0
	var held: int = s.specialties.stock[city][1-s.Specialties.product(city)]
	var bill: int = s.Specialties.RESERVE
	for i in mini(quantity,s.Specialties.LIMIT-held):
		bill += s.Specialties.bid(held+i)
	if bill<=s.Specialties.RESERVE:
		return 0
	return clampi(bill-s.business_cash(city)[1],0,mini(Account.LIMIT,floori(funds[city]/3.0)))

func finance_goods(s,city: int,quantity: int) -> void:
	var amount := yard_credit(s,city,quantity)
	if amount>0:
		accounts[city].lend(s,city,"yard",amount)

func pay_hero(sim) -> void:
	for a in accounts:
		if a.hero_due>0:
			sim.silver += a.hero_due
			a.hero_due = 0

func redemption(city: int, count: int) -> int:
	var units := total(city)
	if count<=0 or count>units:
		return 0
	var value := accounts[city].assets(funds[city])
	return value if count==units else mini(PRICE*count,floori(value*count/float(units)))

func leader_name(s, city: int) -> String:
	var id := leaders[city]
	if id == NONE:
		return "ещё не избран"
	return name_for(s,id)

func name_for(s,id: int) -> String:
	if id==NONE:
		return "—"
	if id<=Partners.First:
		return Partners.title(id)
	return "Вы" if id == HERO else s.all_people[id].person_name

func bulletin(s,city: int) -> Dictionary:
	var a := accounts[city]
	if total(city)==0:
		return {}
	return {"units":total(city),"budget":funds[city] if active(city) else 0,
		"paid":a.last_payout if s.last_day-a.payday<=Calendar.DAYS_PER_SEASON else 0,
		"profit":a.profit(),"available":active(city) and a.trip.is_empty()}

func elect(city: int) -> void:
	leaders[city] = NONE
	if not active(city):
		return
	# One vote per share, self-nomination. The earlier subscriber wins a tie.
	var most := 0
	for id in members[city]:
		if members[city][id] > most:
			leaders[city] = id
			most = members[city][id]

func change(s, city: int, id: int, amount: int, hero = null, estate := false) -> bool:
	if not Roster.city(city) or amount == 0 or amount > MAX_SHARES or amount < -MAX_SHARES:
		return false
	var public_owner := Partners.valid(id,city)
	if public_owner and amount>0 and (members[city].is_empty() or amount>Partners.capacity(s,city,id)):
		return false
	if not public_owner and id != HERO and (id < 0 or id >= s.all_people.size() or not s.all_people[id].alive):
		return false
	var owner = hero if id < 0 else s.all_people[id]
	if not public_owner and owner == null:
		return false
	var count: int = members[city].get(id,0)+amount
	if count < 0 or (not public_owner and amount*PRICE > owner.silver) or funds[city]+amount*PRICE > MAX_SHARES*PRICE:
		return false
	var a := accounts[city]
	var paid := maxi(0,amount)*PRICE
	var refund := redemption(city,-amount)
	if amount<0 and (refund>funds[city] or refund==0) and not estate:
		return false
	if amount>0 and a.stats.bankrupt>0 and s.last_day-a.stats.last_failure<Calendar.DAYS_PER_SEASON:
		return false
	refund = mini(refund,funds[city])
	var founded := active(city)
	var old := leaders[city]
	if count == 0:
		members[city].erase(id)
	else:
		members[city][id] = count
	if public_owner:
		Partners.pay(s,id,refund-paid)
	else:
		owner.silver += refund-paid
	funds[city] += paid-refund
	a.shares_changed(id,paid,refund)
	if a.promoter==id and count==0:
		a.promoter=NONE
	if a.promoter==NONE:
		for candidate: int in members[city]:
			if candidate>=HERO:
				if not founded and not public_owner and not active(city):
					Partners.proposal(s,city,candidate,s.last_day)
				else:
					a.promoter=candidate
				break
	if members[city].is_empty():
		a.season = 0
	elect(city)
	var town: String = Town.CITY_NAMES[city]
	if not founded and active(city):
		if a.stats.opened==0:
			a.first_promoter=a.promoter if a.promoter!=NONE else id
			a.opening_partner=id
			a.opened_day=s.last_day
		a.stats.opened += 1
		s.news_recorded.emit("%s · основана торговая гильдия. Глава · %s." % [town,leader_name(s,city)],null,city)
	elif founded and not active(city):
		s.news_recorded.emit("%s · торговая гильдия снова собирает паи." % town,null,city)
	elif old != leaders[city]:
		s.news_recorded.emit("%s · новый глава торговой гильдии · %s." % [town,leader_name(s,city)],null,city)
	return true

func on_death(s, p: Resident) -> void:
	if not trip_for(s,p).is_empty():
		Convoys.finish(s,p,accounts[trip_for(s,p).get("sponsor",p.home_city)],true)
	var id: int = s.all_people.find(p)
	for city in Roster.CITY_COUNT:
		var count: int = members[city].get(id,0)
		if count > 0:
			change(s,city,id,-count,null,true)

func outlook(s, city: int) -> int:
	var score := 0
	for target in Roster.CITY_COUNT:
		if city == target:
			continue
		if s.news.dangerous(city,target,s.now):
			score -= 15
		elif News.fresh(s.news.latest(city,target),s.now-News.RUMOR_DAYS*s.DAY):
			score += 10
	return score

# Stable appetite for a season. Avoid daily rerolls and spending a percentage
# of the same capital again tomorrow.
func desired(s, p: Resident, id: int, city: int, day: int, score: int, invited := false, merchant := false) -> int:
	var owned: int = members[city].get(id,0)
	var cushion: int = Partners.TRADE_FLOAT if merchant else BUFFER+s.LIVING_RESERVE
	var spare: int = p.silver-cushion-s.Finances.reserve(p,s.market)
	if spare < PRICE or p.life.needs_pill(p.cultivation):
		return 0
	var cautious := p.personality.contains("Осторожн")
	var enterprising := p.personality.contains(s.Finances.CALCULATING)
	var wealth := spare+owned*PRICE
	var appetite := 35+score+mini(20,floori(wealth/200.0))
	appetite += 25 if enterprising else (-25 if cautious else 0)
	if hash([p.person_name,id,city,floori(day/float(Calendar.DAYS_PER_SEASON))])%100 >= clampi(appetite,0,95):
		return 0
	var portion := 0.35 if enterprising else (0.10 if cautious else 0.20)
	if merchant:
		portion=maxf(portion,0.35)
	var target := mini(FOUNDING,floori(wealth*portion/PRICE))
	if invited or merchant:
		target=maxi(target,1)
	return maxi(0,mini(target-owned,floori(spare/float(PRICE))))

func daily(s, day: int) -> void:
	var scores := {}
	for city in Roster.CITY_COUNT:
		var a := accounts[city]
		if not a.trip.is_empty() and not a.trip.loaded and day-a.trip.day>=1:
			s.Caravans.finish_local(s,s.all_people[a.trip.id])
		a.collect(s,city,day)
		if a.insolvent(s,city,day):
			continue
		a.close_season(s,city,day)
		if s.trading_post_keeper(city) != null:
			scores[city] = outlook(s,city)+Partners.reputation(s,city)
	for id in s.all_people.size():
		var p: Resident = s.all_people[id]
		if not p.alive or p.cultivation == null or p.cultivation.injured or p.cultivation.breaking_through():
			continue
		if p.rival != null or p.task in [&"merchant",&"escort",&"escort_return"] or p.contract_city >= 0:
			continue
		var city: int = s.town.city_at(p.point)
		if not scores.has(city) or p.task in s.BandTrade.TASKS or s.factions.enemies(s.Factions.of(p),city):
			continue
		var held: int = members[city].get(id,0)
		if held > 0:
			var needed: int = s.LIVING_RESERVE+s.Finances.reserve(p,s.market)-p.silver
			if needed > 0:
				change(s,city,id,-mini(held,ceili(needed/float(PRICE))))
				continue
		if p.silver < BUFFER+PRICE+s.LIVING_RESERVE:
			continue
		var count := desired(s,p,id,city,day,scores[city])
		if count > 0 and change(s,city,id,count):
			s.news_recorded.emit("%s вложил %d серебра в торговую гильдию · %s." % [p.person_name,count*PRICE,Town.CITY_NAMES[city]],p,city)

	for city: int in scores:
		Partners.invite(s,city,day)
		Partners.petition(s,city,day)

func save_state() -> Dictionary:
	var books := []
	for a in accounts:
		books.append(a.save_state())
	return {"members":members.duplicate(true),"funds":funds.duplicate(),"accounts":books}

func restore(data: Variant, people: Array) -> bool:
	if not data is Dictionary or not data.get("members") is Array or not data.get("funds") is PackedInt32Array:
		return false
	if data.has("accounts") and (not data.accounts is Array or data.accounts.size()!=Roster.CITY_COUNT):
		return false
	if data.members.size() != Roster.CITY_COUNT or data.funds.size() != Roster.CITY_COUNT:
		return false
	for city in Roster.CITY_COUNT:
		var row: Variant = data.members[city]
		if not row is Dictionary:
			return false
		var total := 0
		for id in row:
			if not id is int or (not Partners.valid(id,city) and id != HERO and (id < 0 or id >= people.size() or not people[id].alive)):
				return false
			if not row[id] is int or row[id] <= 0 or row[id] > MAX_SHARES-total:
				return false
			total += row[id]
		var a := Account.new()
		if data.has("accounts"):
			if not a.restore(data.accounts[city],people,city,data.funds[city]):
				return false
			for id in row:
				if not a.investors.has(id) or a.investors[id]["in"]<row[id]*PRICE:
					return false
		else:
			if data.funds[city] != total*PRICE:
				return false
			for id in row:
				a.shares_changed(id,row[id]*PRICE,0)
		accounts[city] = a
		members[city] = row.duplicate()
		funds[city] = data.funds[city]
		elect(city)
	return true
