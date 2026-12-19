extends RefCounted

const R = preload("res://town_resident.gd")
const C = R.Cultivation
const Calendar = preload("res://world_calendar.gd")
const SEASON := Calendar.DAYS_PER_SEASON
const SHARE := 100
const RESERVE := 200
const MASTERY := 5

# Indexed by the founding union. Membership follows the birth line, even
# after marriage into a different family or a change of player character.
var books := {}
var affiliation := {}

func register(u: Dictionary) -> void:
	if not books.has(u.clan):
		books[u.clan] = {"city":u.city,"silver":0,"deposits":0,"spent":0,"archive":{},"aid":{},"settled":-1}
	for key in [u.a,u.b]+u.kids:
		if not affiliation.has(key):
			affiliation[key] = u.clan

func restore(data: Variant, unions: Array, day: int) -> bool:
	books.clear()
	affiliation.clear()
	for u in unions:
		register(u)
	if not data is Dictionary:
		return false
	for clan in data:
		var b: Variant = data[clan]
		if not books.has(clan) or not b is Dictionary or not b.get("city") is int or b.city != books[clan].city:
			return false
		for field in ["silver","deposits","spent"]:
			if not b.get(field) is int or b[field]<0:
				return false
		if b.deposits-b.spent != b.silver or not b.get("settled") is int or b.settled < -1 or b.settled > day:
			return false
		if not b.get("archive") is Dictionary or not b.get("aid") is Dictionary:
			return false
		for id in b.archive:
			if not id is int or id<0 or id>=C.MANUALS.size() or affiliation.get(b.archive[id])!=clan:
				return false
		for key in b.aid:
			if affiliation.get(key)!=clan or not b.aid[key] is int or b.aid[key]<0 or b.aid[key]>day:
				return false
		books[clan] = b.duplicate(true)
	return true

func members(s) -> Dictionary:
	var groups := {}
	for p: R in s.living:
		if p.alive and affiliation.has(p.person_name):
			add_member(groups,p.person_name,p.cultivation,p.life.age(s.last_day),p)
	for p: R in s.families.home.values():
		add_member(groups,p.person_name,p.cultivation,p.life.age(s.last_day),p)
	var hero: String = s.families.hero_name
	if affiliation.has(hero) and s.hero_profile.is_valid():
		var age: int=s.hero_age.call(s.last_day) if s.hero_age.is_valid() else s.families.ADULT
		add_member(groups,hero,s.hero_profile.call(),age,null)
	return groups

func add_member(groups: Dictionary,key: String,c: C,age: int,p: R) -> void:
	var clan: String = affiliation[key]
	if not groups.has(clan):
		groups[clan] = {"roster":[],"adults":0,"head":"","strength":0,"influence":0}
	var group: Dictionary = groups[clan]
	group.roster.append({"key":key,"age":age,"person":p,"profile":c})
	if age < 18 or c==null or c.active_manual<0:
		return
	group.adults+=1
	group.influence+=c.rank
	if c.rank>group.strength or (c.rank==group.strength and key<group.head):
		group.strength=c.rank
		group.head=key

func influence(clan: String,group: Dictionary) -> int:
	@warning_ignore("integer_division")
	return group.influence + mini(20,books[clan].silver / 100) + 2*books[clan].archive.size()

func succession_scores(s,city: int) -> Dictionary:
	var scores := {}
	if s.families.clans.is_empty():
		return scores
	var groups := members(s)
	for clan in groups:
		if s.families.clans.has(clan) and books[clan].city==city and groups[clan].adults>=3:
			scores[clan]=influence(clan,groups[clan])
	return scores

static func deposit(b: Dictionary,amount: int) -> void:
	b.silver+=amount
	b.deposits+=amount

static func allowance(b: Dictionary,key: String,wallet: int,day: int) -> int:
	@warning_ignore("integer_division")
	if b.aid.has(key) and day/SEASON==int(b.aid[key])/SEASON:
		return 0
	return mini(b.silver,maxi(0,SHARE-wallet))

static func pay(b: Dictionary,key: String,amount: int,day: int) -> void:
	b.silver-=amount
	b.spent+=amount
	b.aid[key]=day

static func can_record(b: Dictionary,c: C) -> bool:
	return c!=null and c.active_manual>=0 and c.manual_levels[c.active_manual]>=MASTERY and not b.archive.has(c.active_manual)

static func study(s,b: Dictionary,member: Dictionary) -> void:
	var c: C=member.profile
	if c==null or c.breaking_through() or member.age<R.Life.START_AGE:
		return
	var best:=c.active_manual
	for id: int in b.archive:
		if best<0 or C.MANUALS[id].ceiling>C.MANUALS[best].ceiling:
			best=id
	if best<0 or best==c.active_manual:
		return
	if c.learn_manual(best):
		s.event_recorded.emit("Наследие рода · %s изучает «%s». Запись оставил %s." % [member.key,C.MANUALS[best].name,b.archive[best]])
	c.select_manual(best)

func season(s,day: int) -> void:
	var f=s.families
	var groups:=members(s)
	for clan in groups:
		var group: Dictionary=groups[clan]
		var b: Dictionary=books[clan]
		if group.adults>=3 and not f.clans.has(clan):
			f.clans[clan]=day
			s.event_recorded.emit("Основан клан культиваторов · %s. Глава · %s." % [clan,group.head])
		if b.settled>=day or day%SEASON!=0:
			continue
		b.settled=day
		var locals: Array=[]
		for member in group.roster:
			var p: R=member.person
			if p==null or p.on_trip or p.rival!=null or p.task==&"arrival":
				continue
			if not f.home.has(member.key) and s.town.city_at(p.point)!=b.city:
				continue
			locals.append(member)
			if day-p.life.birth_day<f.ADULT*R.Life.YEAR+SEASON or f.home.has(member.key):
				continue
			if can_record(b,p.cultivation):
				b.archive[p.cultivation.active_manual]=member.key
			if p.silver<=RESERVE or s.ties.loans.has(p.social_id):
				continue
			var surplus:=p.silver-maxi(RESERVE,s.Finances.reserve(p,s.market))
			@warning_ignore("integer_division")
			var amount:=mini(SHARE,surplus/10)
			if amount>0:
				p.silver-=amount
				deposit(b,amount)
		# Collect before distributing so the order of parents and children
		# in the roster cannot delay a lesson or spend uncollected silver.
		for member in locals:
			study(s,b,member)
			var p: R=member.person
			if day-p.life.birth_day<f.ADULT*R.Life.YEAR+SEASON or f.home.has(member.key) or p.cultivation==null or s.Finances.reserve(p,s.market)<=p.silver:
				continue
			var amount:=allowance(b,member.key,p.silver,day)
			if amount>0:
				pay(b,member.key,amount,day)
				p.silver+=amount
				s.event_recorded.emit("Помощь рода %s · %s получает %d серебра." % [clan,member.key,amount])

func actions(sim) -> Array:
	var result: Array=[]
	var f=sim.society.families
	var key: String=f.hero_name
	var b: Dictionary=books.get(f.clan_of(key),{})
	if b.is_empty() or sim.life_ended() or sim.hero.hp<=0 or sim.hero.breaking_through() or sim.society.town.city_at(sim.hero_point)!=b.city:
		return result
	if sim.silver>=SHARE:
		result.append(["deposit","Внести 100 серебра в семейную казну"])
	var amount:=allowance(b,key,sim.silver,sim.society.last_day)
	if amount>0:
		result.append(["aid","Попросить помощь рода · %d серебра" % amount])
	if can_record(b,sim.hero):
		result.append(["record","Записать в архив · "+sim.hero.technique_name()])
	for id: int in b.archive:
		if sim.hero.manual_levels[id]==0:
			result.append(["study%d"%id,"Изучить · "+C.MANUALS[id].name])
	return result

func act(sim,action: String) -> String:
	if not actions(sim).any(func(pair):return pair[0]==action):
		return "Действие недоступно."
	var s=sim.society
	var key: String=s.families.hero_name
	var b: Dictionary=books[affiliation[key]]
	match action:
		"deposit":
			sim.silver-=SHARE
			deposit(b,SHARE)
			return "В семейную казну внесено 100 серебра."
		"aid":
			var amount:=allowance(b,key,sim.silver,s.last_day)
			pay(b,key,amount,s.last_day)
			sim.silver+=amount
			return "Получено %d серебра от семьи." % amount
		"record":
			b.archive[sim.hero.active_manual]=key
			return "В архив рода добавлена техника «%s»." % sim.hero.technique_name()
	var id:=action.to_int()
	sim.hero.learn_manual(id)
	return "Изучена техника «%s» · уровень 1." % C.MANUALS[id].name

func status(sim) -> String:
	var s=sim.society
	var f=s.families
	var clan: String=f.clan_of(f.hero_name)
	var groups:=members(s)
	var rows:=PackedStringArray()
	if groups.has(clan):
		var g: Dictionary=groups[clan]
		var b: Dictionary=books[clan]
		rows.append(f.description(f.hero_name,s.last_day))
		rows.append("Глава · %s    Взрослых культиваторов · %d" % [g.head if g.head!="" else "нет",g.adults])
		if f.clans.has(clan):
			rows.append("Клан основан на %d-й день. Влияние · %d. Для поддержки кандидата в лорды нужны три взрослых культиватора." % [f.clans[clan]+1,influence(clan,g)])
		else:
			rows.append("Когда в роду будет три взрослых культиватора, в начале сезона появится клан.")
		rows.append("Казна · %d серебра    Внесено · %d    Выдано · %d" % [b.silver,b.deposits,b.spent])
		rows.append("Дом · %s. Здесь можно пополнить казну, получить помощь до 100 серебра раз в сезон и записать активную технику с 5-го уровня." % R.Town.CITY_NAMES[b.city])
		rows.append("Архив семьи · %d" % b.archive.size())
		for id: int in b.archive:
			rows.append("  «%s» · %s" % [C.MANUALS[id].name,b.archive[id]])
		rows.append("Дети начинают изучать семейные техники с 16 лет.")
		rows.append("Члены семьи")
		for m in g.roster:
			var age: int=m.age
			var rank: String=C.rank_title(m.profile.rank) if m.profile!=null and m.profile.active_manual>=0 and age>=R.Life.START_AGE else "без практики"
			rows.append("  %s · %s · %s" % [m.key,R.Life.year_text(age),rank])
	else:
		rows.append("Семья · с 18 лет после встреч в три разных дня можно предложить брак в разговоре с жителем. Три взрослых культиватора образуют клан.")
	rows.append(s.abodes.school_status(s))
	var scores: Dictionary={}
	for title in groups:
		if f.clans.has(title) and groups[title].adults>0:
			scores[title]=influence(title,groups[title])
	var titles:=scores.keys()
	titles.sort_custom(func(a,b):return scores[a]>scores[b])
	rows.append("Кланы Области Журавля · %d" % titles.size())
	for i in mini(5,titles.size()):
		var title: String=titles[i]
		rows.append("  %s · %s · влияние %d · глава %s" % [title,R.Town.CITY_NAMES[books[title].city],scores[title],groups[title].head])
	return "\n".join(rows)
