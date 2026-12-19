extends RefCounted

const Roster = preload("res://crane_settlements.gd")
const Town = preload("res://region17_town.gd")
const Resident = preload("res://town_resident.gd")
const Calendar = preload("res://world_calendar.gd")
const First := -3
const CITY_LIMIT := 8
const SCHOOL_LIMIT := 5
const SCHOOL_RESERVE := 1000
const TRADE_FLOAT := 750

static func key(side: int) -> int:
	return First-side

static func valid(id: int, city: int) -> bool:
	var side := First-id
	return side==city or Roster.sect(side)

static func title(id: int) -> String:
	var side := First-id
	if Roster.city(side):
		return "Казна · "+Town.DESTINATIONS[side]
	return Roster.sect_names[side-Roster.CITY_COUNT]

static func pay(s,id: int,amount: int) -> void:
	var side := First-id
	if Roster.city(side):
		s.treasuries[side] += amount
	else:
		s.economy.books[side].silver += amount

static func reserve(s,city: int) -> int:
	return s.FURNACE_RESERVE_DAYS*maxi(2,s.guard_count(city))*s.GUARD_WAGE

static func friendly(s,side: int,city: int) -> bool:
	if not Roster.sect(side) or s.factions.enemies(side,city):
		return false
	var book: Dictionary = s.economy.books[side]
	if book.closed or book.unpaid>0:
		return false
	return s.office_holder(city,&"lord")!=null

static func capacity(s,city: int,id: int) -> int:
	if not valid(id,city):
		return 0
	var g = s.guilds
	var side := First-id
	var held: int = g.members[city].get(id,0)
	var spare := 0
	var limit := 0
	if side==city:
		if s.office_holder(city,&"lord")==null or s.under_attack(city):
			return 0
		spare = s.treasuries[city]-reserve(s,city)
		limit = CITY_LIMIT
	elif friendly(s,side,city):
		spare = s.economy.books[side].silver-SCHOOL_RESERVE
		limit = SCHOOL_LIMIT
	return maxi(0,mini(limit-held,floori(spare/float(g.PRICE))))

static func petition(s,city: int,day: int) -> void:
	var g = s.guilds
	var a = g.accounts[city]
	if g.active(city) or a.promoter==g.NONE or not g.members[city].has(a.promoter):
		return
	if a.appeal_day==day:
		return
	a.appeal_day=day
	# The founder leaves the proposal at the trading post. Treasury subscriptions
	# only fill the gap, never open a fund without an individual subscriber.
	var sides := [city]
	sides.append_array(Roster.sect_ids)
	for side: int in sides:
		var count := mini(capacity(s,city,key(side)),g.FOUNDING-g.total(city))
		if count<=0:
			continue
		if g.change(s,city,key(side),count):
			s.news_recorded.emit("%s · гильдия · %s · оплачено паёв %d." % [Town.CITY_NAMES[city],title(key(side)),count],null,city)

static func reputation(s, city: int) -> int:
	var g = s.guilds
	var a = g.accounts[city]
	var recent: int = a.last_payout if s.last_day-a.payday<=Calendar.DAYS_PER_SEASON else 0
	var score := mini(30,recent*2)
	for source in Roster.CITY_COUNT:
		if source==city:
			continue
		var packet: Dictionary = s.news.latest(city,source)
		if not s.WorldNews.fresh(packet,s.now-s.WorldNews.RUMOR_DAYS*s.DAY):
			continue
		var report: Dictionary = packet.quote.get("guild",{})
		if report.has("paid"):
			# Success elsewhere builds confidence in a new company. Established
			# competitors must match the returns reported by travelling merchants.
			var paid: int = report.paid
			score += mini(10,paid) if not g.active(city) else clampi(recent-paid,-12,0)
	return score

static func proposal(s,city: int,id: int,day: int) -> void:
	var g = s.guilds
	var a = g.accounts[city]
	if a.promoter!=g.NONE or g.active(city):
		return
	a.promoter=id
	a.proposed=day
	s.news_recorded.emit("%s начал собирать паи торговой гильдии · %s." % [g.name_for(s,id),Town.DESTINATIONS[city]],null,city)

static func invite(s,city: int,day: int) -> void:
	var g = s.guilds
	var a = g.accounts[city]
	if g.active(city) or a.promoter<0 or a.pitch_day==day:
		return
	var founder: Resident = s.all_people[a.promoter]
	if not founder.alive or s.town.city_at(founder.point)!=city or founder.rival!=null:
		return
	a.pitch_day=day
	var candidates := []
	for p: Resident in s.living:
		if p==founder or p.cultivation==null or p.silver<g.BUFFER+s.LIVING_RESERVE+g.PRICE or s.town.city_at(p.point)!=city:
			continue
		if p.task in [&"merchant",&"escort",&"escort_return"] or p.task in s.BandTrade.TASKS or p.contract_city>=0 or p.rival!=null or p.cultivation.injured or p.cultivation.breaking_through() or p.life.needs_pill(p.cultivation):
			continue
		if s.factions.enemies(s.Factions.of(p),city):
			continue
		var id: int = s.all_people.find(p)
		if g.members[city].has(id) or day-a.approached.get(id,-100)<Calendar.DAYS_PER_SEASON:
			continue
		var spare: int = p.silver-g.BUFFER-s.LIVING_RESERVE-s.Finances.reserve(p,s.market)
		if spare>=g.PRICE:
			candidates.append([spare,id])
	candidates.sort_custom(func(x,y):return x[0]>y[0])
	for pair in candidates.slice(0,2):
		if g.active(city):
			break
		var id: int = pair[1]
		var p: Resident = s.all_people[id]
		a.approached[id]=day
		a.invites+=1
		var confidence: int = g.outlook(s,city)+reputation(s,city)+10+g.total(city)*2
		if founder.personality.contains(s.Finances.CALCULATING):
			confidence+=10
		var count: int = g.desired(s,p,id,city,day,confidence,true)
		count=mini(count,g.FOUNDING-g.total(city))
		if count>0 and g.change(s,city,id,count):
			a.convinced+=1
			s.news_recorded.emit("%s привлёк пайщика %s · взнос %d серебра в гильдию." % [founder.person_name,p.person_name,count*g.PRICE],p,city)

static func merchant(s,p: Resident,city: int) -> void:
	var g = s.guilds
	if p.task!=&"merchant" or not g.trip_for(s,p).is_empty() or p.rival!=null or s.town.city_at(p.point)!=city or s.trading_post_keeper(city)==null:
		return
	if p.medicines[0]>0 or s.Freight.cargo(p)>0 or p.wares[0]+p.wares[1]>0:
		return
	if p.silver<TRADE_FLOAT+g.PRICE or (p.cultivation!=null and (p.cultivation.injured or p.cultivation.breaking_through())):
		return
	var id: int = s.all_people.find(p)
	var a = g.accounts[city]
	if id<0 or a.calls.get(id,-1)==s.last_day:
		return
	a.calls[id]=s.last_day
	var count: int = g.desired(s,p,id,city,s.last_day,g.outlook(s,city)+reputation(s,city)+20,false,true)
	if count>0 and g.change(s,city,id,count):
		a.merchant_shares+=count
		s.news_recorded.emit("%s · путевой торговец вложил %d серебра в гильдию · %s." % [p.person_name,count*g.PRICE,Town.DESTINATIONS[city]],p,city)
