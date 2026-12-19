extends RefCounted

const R = preload("res://town_resident.gd")
const STUDY := "study"
const WEALTH := "wealth"
const POWER := "power"
const AIMS := [STUDY,WEALTH,POWER]
var profiles := {}
var stats := {"fulfilled":0,"envies":0,"betrayals":0,"offices":0}

func choose(s,p: R,g: Dictionary) -> void:
	var roll:=posmod(hash([p.person_name,g.wins,p.social_id]),10)
	var nature: int=s.ties.temperament(p)
	var power: bool=R.Town.Roster.city(p.home_city) and p.office.is_empty() and p.faction.is_empty() and not p.paid_guard
	var rank:=p.cultivation.rank if p.cultivation!=null else 0
	if power and roll<(5 if nature==s.ties.Nature.BITTER else 3):
		g.aim=POWER
		g.target=p.home_city
	elif rank>=R.Cultivation.MAX_RANK or roll>=(5 if nature==s.ties.Nature.FRUGAL else 8):
		g.aim=WEALTH
		g.target=maxi(250,p.silver+maxi(100,p.silver/2))
	else:
		g.aim=STUDY
		g.target=mini(R.Cultivation.MAX_RANK,rank+1)
	g.envy=0
	g.rival=-1

func daily(s,day: int) -> void:
	for p: R in s.living:
		var id:=p.social_id
		if id<0 or p.life.age(day)<18:
			continue
		if not profiles.has(id):
			profiles[id]={"wins":0,"cool":0,"disgraced":0}
			choose(s,p,profiles[id])
		var g: Dictionary=profiles[id]
		var success:=false
		match g.aim:
			POWER:
				success=not p.office.is_empty() and p.home_city==g.target
				if success: stats.offices+=1
				elif p.home_city!=g.target or not p.faction.is_empty() or p.paid_guard:
					choose(s,p,g)
			STUDY: success=p.cultivation!=null and p.cultivation.rank>=g.target
			WEALTH: success=p.silver>=g.target
		if success:
			stats.fulfilled+=1
			g.wins+=1
			choose(s,p,g)
		if g.rival>=0:
			g.envy=maxi(0,g.envy-2) if s.all_people[g.rival].alive else 0
			if g.envy==0: g.rival=-1

func pursuing(p: R,aim: String) -> bool:
	return profiles.has(p.social_id) and profiles[p.social_id].aim==aim

func influence(p: R,day: int) -> int:
	if not profiles.has(p.social_id): return 0
	var g: Dictionary=profiles[p.social_id]
	return (3 if g.aim==POWER else 0)- (6 if g.disgraced>day else 0)

func compare(s,p: R,q: R,day: int) -> bool:
	var a:=p.social_id
	var b:=q.social_id
	if not profiles.has(a) or not profiles.has(b): return false
	var g: Dictionary=profiles[a]
	if day<g.cool or (g.rival>=0 and g.rival!=b): return false
	match g.aim:
		POWER:
			if q.home_city!=g.target or (q.office.is_empty() and not pursuing(q,POWER)): return false
		STUDY:
			if q.cultivation==null or q.cultivation.rank<g.target+1: return false
		WEALTH:
			if q.silver<maxi(g.target,p.silver+150): return false
	var ties=s.ties
	var nature: int=ties.temperament(p)
	if g.rival<0:
		g.rival=b
		stats.envies+=1
		ties.remember(a,b,day,0,"Завидует успехам")
	var gain:=9 if nature in [ties.Nature.BITTER,ties.Nature.FRUGAL] else 5
	g.envy=mini(100,g.envy+gain)
	if g.envy<70 or nature in [ties.Nature.LOYAL,ties.Nature.KIND] or ties.get_bond(a,b).get("favor",false):
		return false
	if not ties.close(s,a,b) or not ties.close(s,b,a): return false
	if posmod(hash([a,b,day]),100)>=(12 if gain==9 else 3): return false
	# A trusted insider publicly discredits a rival. Neither office nor
	# assets change hands automatically, the next election still decides.
	ties.remember(a,b,day,-70,"Из зависти распустил слухи")
	ties.remember(b,a,day,-140,"Предал доверие и оклеветал")
	for id in [a,b]:
		if s.abodes.pupils.get(id)==(b if id==a else a):
			s.abodes.release(id)
	profiles[b].disgraced=day+30
	g.cool=day+60
	g.envy=0
	g.rival=-1
	stats.betrayals+=1
	s.event_recorded.emit("Предательство · %s из зависти оклеветал близкого человека. Репутация %s пострадала на 30 дней."%[p.person_name,q.person_name])
	return true

func describe(s,p: R) -> String:
	if not profiles.has(p.social_id): return ""
	var g: Dictionary=profiles[p.social_id]
	var text: String
	match g.aim:
		STUDY: text="начать культивацию" if g.target==1 else R.Cultivation.rank_title(g.target)
		WEALTH: text="накопить %d серебра"%g.target
		POWER: text="получить должность · "+R.Town.DESTINATIONS[g.target]
	if g.rival>=0: text+=" · завидует %s (%d/100)"%[s.ties.who(s,g.rival),g.envy]
	if g.disgraced>s.last_day: text+=" · оклеветан ещё на %d дн."%(g.disgraced-s.last_day)
	return "Личная цель · "+text

func save_state() -> Dictionary:
	return {"profiles":profiles.duplicate(true),"stats":stats.duplicate()}

func restore(data: Variant,s) -> bool:
	if not data is Dictionary or not data.get("profiles") is Dictionary or not data.get("stats") is Dictionary: return false
	for key in stats:
		if not data.stats.get(key) is int or data.stats[key]<0: return false
	for id in data.profiles:
		var g: Variant=data.profiles[id]
		if not id is int or id<0 or id>=s.all_people.size() or not g is Dictionary or g.get("aim") not in AIMS: return false
		for k in ["target","envy","wins","cool","disgraced","rival"]:
			if not g.get(k) is int or g[k]<(-1 if k=="rival" else 0): return false
		if g.rival>=s.all_people.size() or g.rival==id or g.envy>100 or (g.rival<0)!=(g.envy==0): return false
		if g.aim==POWER and g.target>=R.Town.DESTINATIONS.size(): return false
		if g.aim==STUDY and (g.target<1 or g.target>R.Cultivation.MAX_RANK): return false
	profiles=data.profiles.duplicate(true)
	stats=data.stats.duplicate()
	return true
