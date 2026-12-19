extends RefCounted

const R = preload("res://town_resident.gd")
const Roster = preload("res://crane_settlements.gd")
const Calendar = preload("res://world_calendar.gd")
const SEASON := Calendar.DAYS_PER_SEASON
const YEAR := Calendar.DAYS_PER_YEAR
const ALLY := 40
const FEUD := -40
const MARRIAGE := 45
const MARGIN := 10
const INCUMBENT := 20
const ENDORSEMENT := 15
const GIFT := 100

# One symmetric record per pair. Derive marriage ties from the register so
# widowhood and loading cannot grant a permanent or duplicate bonus.
var bonds := {}
var marriages := {}
var councils := {}
var pledge := {}
var lockouts := {}

func remaining(city: int,day: int) -> int:
	return maxi(0,lockouts.get(city,0)-day)

func depose(s,city: int,reason: String) -> void:
	if s.factions.rule.leader!=city:
		return
	s.factions.rule.leader=-1
	lockouts[city]=s.last_day+YEAR
	pledge.clear()
	if councils.has(city):
		councils[city].claim=""
		councils[city].lord=""
	s.order_notice.emit("%s · ты потерял власть. %s Гражданство сохранено. Вернуться к власти можно через %d дней." % [R.Town.CITY_NAMES[city],reason,YEAR])

func save_state() -> Dictionary:
	return {"bonds":bonds,"councils":councils,"pledge":pledge,"lockouts":lockouts}.duplicate(true)

func restore(data: Variant,f,day: int,known: Dictionary) -> bool:
	if not data is Dictionary or not data.get("bonds",{}) is Dictionary or not data.get("councils",{}) is Dictionary or not data.get("pledge",{}) is Dictionary:
		return false
	if not data.get("lockouts",{}) is Dictionary:
		return false
	lockouts=data.get("lockouts",{}).duplicate()
	for city in lockouts:
		if not Roster.city(city) or not valid_day(lockouts[city],day+YEAR):
			return false
	var links: Dictionary=data.get("bonds",{})
	for a in links:
		if not f.clans.has(a) or not links[a] is Dictionary:
			return false
		for b in links[a]:
			var r: Variant=links[a][b]
			if not f.clans.has(b) or a>=b or not r is Dictionary or not r.get("value") is int or r.value< -100 or r.value>100:
				return false
			if not r.get("reason") is String or not valid_day(r.get("day"),day) or not valid_day(r.get("gift"),day,true):
				return false
	var seats: Dictionary=data.get("councils",{})
	for city in seats:
		var seat: Variant=seats[city]
		if not Roster.city(city) or not seat is Dictionary or not valid_day(seat.get("day"),day) or seat.day%SEASON!=0:
			return false
		if not valid_day(seat.get("changed"),day,true) or not seat.get("report") is String or not seat.get("claim") is String or not seat.get("lord") is String:
			return false
		if seat.claim!="" and (not f.clans.has(seat.claim) or f.houses.books[seat.claim].city!=city or not known.has(seat.lord)):
			return false
	var support: Dictionary=data.get("pledge",{})
	if not support.is_empty():
		if not Roster.city(support.get("city")) or not f.clans.has(support.get("clan")) or not valid_day(support.get("day"),day):
			return false
		if f.houses.books[support.clan].city!=support.city or support.get("hero")!=f.hero_name:
			return false
	bonds=links.duplicate(true)
	councils=seats.duplicate(true)
	pledge=support.duplicate()
	rebuild(f)
	return true

static func valid_day(value: Variant,day: int,optional:=false) -> bool:
	return value is int and value>=(-1 if optional else 0) and value<=day

func rebuild(f) -> void:
	marriages.clear()
	for u in f.unions:
		if not u.active:
			continue
		var a: String=f.clan_of(u.a)
		var b: String=f.clan_of(u.b)
		if a!=b and f.clans.has(a) and f.clans.has(b):
			for pair in [[a,b],[b,a]]:
				if not marriages.has(pair[0]):
					marriages[pair[0]]={}
				marriages[pair[0]][pair[1]]=true

func record(a: String,b: String) -> Dictionary:
	return bonds.get(a,{}).get(b,{}) if a<b else bonds.get(b,{}).get(a,{})

func score(a: String,b: String) -> int:
	var value: int=record(a,b).get("value",0)
	if marriages.has(a) and marriages[a].has(b):
		value+=MARRIAGE
	return clampi(value,-100,100)

static func state(value: int) -> String:
	if value>=ALLY: return "союз"
	if value<=FEUD: return "вражда"
	if value<0: return "соперничество"
	return "доверие" if value>0 else "нейтралитет"

func change(s,a: String,b: String,amount: int,reason: String) -> void:
	var f=s.families
	if a==b or not f.clans.has(a) or not f.clans.has(b):
		return
	if a>b:
		change(s,b,a,amount,reason)
		return
	var before:=state(score(a,b))
	if not bonds.has(a):
		bonds[a]={}
	var r:=record(a,b)
	bonds[a][b]={"value":clampi(r.get("value",0)+amount,-100,100),"reason":reason,"day":s.last_day,"gift":r.get("gift",-1)}
	var after:=state(score(a,b))
	if before!=after:
		s.event_recorded.emit("Кланы %s и %s · %s. Причина — %s." % [a,b,after,reason])

func incident(s,first: String,second: String,amount: int,reason: String) -> void:
	var f=s.families
	change(s,f.clan_of(first),f.clan_of(second),amount,reason)

func wedding(s,a: String,b: String) -> void:
	var f=s.families
	var x: String=f.clan_of(a)
	var y: String=f.clan_of(b)
	if x==y or not f.clans.has(x) or not f.clans.has(y):
		return
	rebuild(f)
	s.event_recorded.emit("Династический брак · %s и %s. Кланы %s и %s · %s (%+d)." % [a,b,x,y,state(score(x,y)),score(x,y)])

# Keep the normal seasonal quota. Search among available adults in the
# same city, giving unallied families a chance to establish a new bond.
func match_couples(s,day: int) -> Dictionary:
	var f=s.families
	var matched:={}
	if f.clans.size()<2:
		return matched
	var pools:={}
	for p: R in s.living:
		var city:=p.home_city
		if city<0 or s.Factions.of(p)!=city or not f.clans.has(f.clan_of(p.person_name)):
			continue
		if not f.eligible(p,day) or p.rival!=null or p.on_trip or p.room>=0 or s.town.city_at(p.point)!=city:
			continue
		if not pools.has(city):
			pools[city]=[]
		pools[city].append(p)
	for city in pools:
		var people: Array=pools[city]
		var best:=[]
		var priority:=-1000
		for i in people.size():
			var a: R=people[i]
			var x: String=f.clan_of(a.person_name)
			for j in range(i+1,people.size()):
				var b: R=people[j]
				var y: String=f.clan_of(b.person_name)
				if x==y or a.point.distance_to(b.point)>35 or score(x,y)<=FEUD or f.related(a.person_name,b.person_name):
					continue
				if s.ties.hostile(a.social_id,b.social_id) or s.ties.hostile(b.social_id,a.social_id):
					continue
				var weight: int=s.ties.score(a.social_id,b.social_id)+s.ties.score(b.social_id,a.social_id)+score(x,y)
				if score(x,y)<ALLY:
					weight+=100
				if weight>priority:
					best=[a.person_name,b.person_name]
					priority=weight
		if not best.is_empty() and f.marry(s,best[0],best[1],city):
			matched[city]=true
	return matched

static func candidate(p: R,clan: String,base: int) -> Dictionary:
	var rank:=p.cultivation.rank if p.cultivation!=null else 0
	return {"person":p,"clan":clan,"weight":base+rank,"total":base+rank,"backers":[]}

func backed(s,city: int,clan: String) -> bool:
	return not pledge.is_empty() and pledge.city==city and pledge.clan==clan and pledge.hero==s.families.hero_name \
		and s.last_day-pledge.day<=SEASON and s.factions.hero==city

# Allocate every clan's influence exactly once. Decide from unmodified
# strengths so iteration order cannot produce a chain of extra votes.
func ballot(s,city: int,lord: R=null) -> Dictionary:
	var f=s.families
	var weights: Dictionary=f.houses.succession_scores(s,city)
	var entries:={}
	var player: bool=lord!=null and s.factions.rule.leader==city
	var incumbent: String=f.clan_of(f.hero_name if player else lord.person_name) if lord!=null else ""
	if lord!=null:
		var seat:=candidate(lord,incumbent,INCUMBENT+s.ties.goals.influence(lord,s.last_day))
		if player:
			seat.weight=INCUMBENT+s.hero_profile.call().rank
			seat.total=seat.weight
			seat.title=f.hero_name+" (ты)"
		entries[incumbent]=seat
	if not weights.is_empty():
		for p: R in s.living:
			var clan: String=f.clan_of(p.person_name)
			if not weights.has(clan) or clan==incumbent or p.cultivation==null or p.cultivation.active_manual<0:
				continue
			if not s.available_for_office(p,city) or p.on_trip or p.admission.pending() or p.life.age(s.last_day)<f.ADULT:
				continue
			var bonus: int=s.ties.goals.influence(p,s.last_day)
			if not entries.has(clan) or entries[clan].weight<p.cultivation.rank+bonus:
				entries[clan]=candidate(p,clan,bonus)
	for voter: String in weights:
		var paid: String=f.schemes.paid_vote(s,city,voter,entries)
		if paid!="":
			entries[paid].total+=weights[voter]
			entries[paid].backers.append("%s +%d"%[voter,weights[voter]])
			continue
		var chosen: Dictionary={}
		var best:=-1
		for clan: String in entries:
			if voter!=clan and score(voter,clan)<ALLY:
				continue
			var strength: int=weights.get(clan,0)+entries[clan].weight
			if strength>best or (strength==best and voter==clan):
				best=strength
				chosen=entries[clan]
		if not chosen.is_empty():
			chosen.total+=weights[voter]
			chosen.backers.append("%s +%d"%[voter,weights[voter]])
	f.schemes.undermine(s,city,entries)
	var winner: Dictionary={}
	for clan: String in entries:
		var entry: Dictionary=entries[clan]
		if backed(s,city,clan):
			entry.total+=ENDORSEMENT
			entry.backers.append("герой +%d"%ENDORSEMENT)
		if winner.is_empty() or entry.total>winner.total:
			winner=entry
	return {"entries":entries,"winner":winner,"defense":entries[incumbent].total if lord!=null else 0,"voters":weights.size()}

func season(s,day: int) -> void:
	if day%SEASON!=0:
		return
	if s.families.clans.size()>=2:
		for city in Roster.CITY_COUNT:
			meet(s,city,day)
	if not pledge.is_empty() and day>pledge.day:
		pledge.clear()

func meet(s,city: int,day: int) -> void:
	if day!=s.last_day or day%SEASON!=0:
		return
	var previous: Dictionary=councils.get(city,{})
	if previous.get("day",-1)>=day:
		return
	var lord: R=s.office_holder(city,&"lord")
	var seat:={"day":day,"claim":"","lord":"","changed":previous.get("changed",-1),"report":"Нет претендента с перевесом в 10 очков."}
	councils[city]=seat
	if lord==null:
		seat.report="Должность свободна."
		return
	if not s.families.schemes.active_force(city).is_empty():
		seat.report="Совет отложен из-за угрозы лорду."
		return
	if seat.changed>=0 and day-seat.changed<YEAR:
		seat.report="Идёт первый год нового правления."
		return
	var poll:=ballot(s,city,lord)
	if poll.voters<2:
		seat.report="Для оспаривания власти нужны два местных клана."
		return
	var win: Dictionary=poll.winner
	if win.person==lord or win.total<poll.defense+MARGIN:
		return
	var player: bool=s.factions.rule.leader==city
	var ruler: String=s.families.hero_name if player else lord.person_name
	var home: String=s.families.clan_of(ruler)
	if home!="" and score(home,win.clan)>=ALLY:
		seat.report="Союзники сохранили за лордом его место."
		return
	var report: String="%s · %s против %s · %d против %d" % [win.clan,win.person.person_name,ruler,win.total,poll.defense]
	if previous.get("day",-1)!=day-SEASON or previous.claim!=win.clan or previous.lord!=ruler:
		seat.claim=win.clan
		seat.lord=ruler
		seat.report="Вызов лорду · "+report+". Нужен ещё один совет."
		change(s,home,win.clan,-20,"оспаривание власти")
		if player:
			s.order_notice.emit(seat.report)
	elif s.replace_city_lord(city,lord,win.person):
		seat.changed=day
		seat.report="Мирная смена лорда · "+report+"."
		change(s,home,win.clan,-25,"потеря власти")
		s.ties.remember(-1 if player else lord.social_id,win.person.social_id,day,-25,"Смещение советом города")
		if player:
			depose(s,city,seat.report)
	else:
		seat.claim=win.clan
		seat.lord=ruler
		seat.report="Передача власти отложена до возвращения лорда к делам."
	s.news_recorded.emit("%s · %s" % [R.Town.CITY_NAMES[city],seat.report],lord,city)
