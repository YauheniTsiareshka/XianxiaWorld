extends RefCounted

const R = preload("res://town_resident.gd")
const Roster = preload("res://crane_settlements.gd")
const Calendar = preload("res://world_calendar.gd")
const SEASON := Calendar.DAYS_PER_SEASON
const PRICE := {"slander":60,"bribe":150,"contract":400,"coup":300}
const TITLE := {"slander":"Клевета","bribe":"Подкуп","contract":"Заказ на убийство","coup":"Вооружённый переворот"}
const TASK := &"clan_fight"
const PENALTY := 20
const LIMIT := 3

# One undertaking per sponsoring house per season. Only the roster slots
# travel through saves. The combat index is rebuilt from active orders.
var plans := {}
var fighters := {}
var vacancies := {}

func save_state() -> Dictionary:
	return {"plans":plans,"vacancies":vacancies}.duplicate(true)

static func valid_id(id: Variant,people: Array) -> bool:
	return id is int and id>=0 and id<people.size()

func restore(data: Variant,f,day: int,people: Array) -> bool:
	if not data is Dictionary or not data.get("plans",{}) is Dictionary or not data.get("vacancies",{}) is Dictionary:
		return false
	plans=data.get("plans",{}).duplicate(true)
	vacancies=data.get("vacancies",{}).duplicate()
	fighters.clear()
	for city in vacancies:
		if not Roster.city(city) or not valid_id(vacancies[city],people):
			return false
		var dead: R=people[vacancies[city]]
		if dead.alive or dead.office!=&"lord" or dead.home_city!=city:
			return false
	var cities:={}
	for clan in plans:
		var plan: Variant=plans[clan]
		if not f.clans.has(clan) or not plan is Dictionary or not PRICE.has(plan.get("kind")) or plan.get("clan")!=clan:
			return false
		if not Roster.city(plan.get("city")) or plan.city!=f.houses.books[clan].city or not plan.get("day") is int or plan.day<0 or plan.day>day:
			return false
		if not valid_id(plan.get("target"),people) or not plan.get("actor") is int or (plan.actor!=-1 and not valid_id(plan.actor,people)):
			return false
		if not plan.get("sponsor") is String or f.clan_of(plan.sponsor)!=clan:
			return false
		if plan.actor>=0 and people[plan.actor].person_name!=plan.sponsor:
			return false
		if not plan.get("rival") is String or (plan.rival!="" and not f.houses.books.has(plan.rival)) or plan.rival==clan:
			return false
		if not plan.get("note") is String or not plan.get("revealed") is bool or not plan.get("started") is bool or not plan.get("team") is Array:
			return false
		if not plan.get("ruler","") is String or (plan.get("ruler","")!="" and plan.ruler!=f.FIRST and not f.parents.has(plan.ruler)):
			return false
		if plan.get("state") not in ["active","done","failed"]:
			return false
		if plan.state!="active":
			continue
		if plan.kind in ["slander","bribe"]:
			if not plan.team.is_empty() or (plan.kind=="bribe" and not f.clans.has(plan.rival)):
				return false
			continue
		if plan.kind=="coup" and (people[plan.target].office!=&"lord" or people[plan.target].home_city!=plan.city):
			return false
		if cities.has(plan.city) or (not hunts_player(plan) and not people[plan.target].alive) or fighters.has(plan.target) or day>=plan.day+LIMIT:
			return false
		if plan.team.is_empty() or plan.team.size()>3 or (plan.kind=="contract" and plan.team.size()!=1):
			return false
		cities[plan.city]=true
		if not hunts_player(plan):
			fighters[plan.target]=clan
		for id in plan.team:
			if not valid_id(id,people) or id==plan.target or fighters.has(id):
				return false
			var p: R=people[id]
			if not p.alive or p.task!=TASK or not p.managed or p.home_city!=plan.city or (plan.kind=="coup")!=(f.clan_of(p.person_name)==clan):
				return false
			fighters[id]=clan
	for i in people.size():
		if people[i].alive and people[i].task==TASK and (not fighters.has(i) or not plans[fighters[i]].team.has(i)):
			return false
	return true

static func same_season(plan: Dictionary,day: int) -> bool:
	return plan.get("day",-1)>=day-day%SEASON

func can_act(s,clan: String) -> bool:
	var plan: Dictionary=plans.get(clan,{})
	return not same_season(plan,s.last_day) and plan.get("state")!="active"

func active_force(city: int) -> Dictionary:
	for plan in plans.values():
		if plan.city==city and plan.state=="active" and plan.kind in ["contract","coup"]:
			return plan
	return {}

func paid_vote(s,city: int,voter: String,entries: Dictionary) -> String:
	for plan in plans.values():
		if plan.city==city and plan.state=="active" and plan.kind=="bribe" and plan.rival==voter and entries.has(plan.clan):
			if s.all_people[plan.target].alive:
				return plan.clan
	return ""

func undermine(s,city: int,entries: Dictionary) -> void:
	for plan in plans.values():
		if plan.city==city and plan.state=="active" and plan.kind=="slander" and entries.has(plan.rival):
			var entry: Dictionary=entries[plan.rival]
			if entry.person.social_id==plan.target and still_rules(s,plan):
				entry.total-=PENALTY
				entry.backers.append("слухи −%d"%PENALTY)

static func available(s,p: R,city: int) -> bool:
	return p.alive and p.managed and p.room<0 and not p.on_trip and not p.admission.pending() and p.cultivation!=null \
		and p.life.age(s.last_day)>=18 and s.available_for_office(p,city) and p.mountain_id<0

func force(s,city: int,clan: String,victim: R,kind: String,champion: int,hunt:=false) -> Array:
	var pool:=[]
	for p: R in s.living:
		if p==victim or fighters.has(p.social_id) or not available(s,p,city):
			continue
		var family: String=s.families.clan_of(p.person_name)
		if kind=="coup":
			if family!=clan:
				continue
		else:
			var opponent: int=-1 if hunt else victim.social_id
			if family==clan or s.families.kin(p.person_name,s.ties.who(s,opponent)) or s.ties.close(s,p.social_id,opponent):
				continue
			if s.ties.temperament(p) in [s.ties.Nature.KIND,s.ties.Nature.LOYAL] and not s.ties.hostile(p.social_id,opponent):
				continue
		pool.append(p)
	pool.sort_custom(func(a,b):return a.cultivation.rank>b.cultivation.rank)
	if kind=="contract":
		return [pool[0].social_id] if not pool.is_empty() else []
	var team:=[]
	for p: R in pool:
		if p.social_id==champion:
			team.push_front(champion)
		else:
			team.append(p.social_id)
	return team.slice(0,3) if team.size()>=2 and team[0]==champion else []

func options(s,city: int,clan: String,funds: int) -> Array:
	var choices:=[]
	var f=s.families
	if not f.clans.has(clan) or f.houses.books[clan].city!=city or not can_act(s,clan):
		return choices
	var lord: R=s.office_holder(city,&"lord")
	if lord==null:
		return choices
	var poll: Dictionary=f.politics.ballot(s,city,lord)
	var voters: Dictionary=f.houses.succession_scores(s,city)
	if not voters.has(clan):
		return choices
	var champion: R=poll.entries[clan].person if poll.entries.has(clan) else null
	var open:=active_force(city).is_empty()
	for rival: String in poll.entries:
		if rival==clan:
			continue
		var target: R=poll.entries[rival].person
		if funds>=PRICE.slander:
			choices.append(option("slander",target,rival,[]))
		if champion!=null and funds>=PRICE.bribe and voters.has(rival) and paid_vote(s,city,rival,poll.entries).is_empty():
			choices.append(option("bribe",target,rival,[]))
		if not open or f.politics.score(clan,rival)>=f.politics.ALLY:
			continue
		for kind in ["contract","coup"]:
			if funds<PRICE[kind] or (kind=="coup" and (target!=lord or champion==null)):
				continue
			var hunt: bool=kind=="contract" and target==lord and s.factions.rule.leader==city
			if hunt:
				var player: Dictionary=s.hero_status.call()
				if not player.alive or s.town.city_at(player.point)!=city:
					continue
			elif target.on_trip or target.mountain_id>=0 or s.town.city_at(target.point)!=city:
				continue
			var team:=force(s,city,clan,target,kind,champion.social_id if champion!=null else -1,hunt)
			if not team.is_empty():
				choices.append(option(kind,target,rival,team))
	if s.factions.rule.leader==city:
		for choice in choices:
			if choice.target==lord.social_id and choice.kind in ["slander","contract"]:
				choice.label=choice.label.replace(lord.person_name,f.hero_name)
	return choices

static func option(kind: String,target: R,rival: String,team: Array) -> Dictionary:
	var label: String=TITLE[kind]+" · "+target.person_name
	if kind=="bribe": label+=" · голос "+rival
	if kind=="coup": label+=" · бойцов %d"%team.size()
	return {"id":"plot/"+kind+"/"+str(target.social_id),"label":label+" · %d серебра"%PRICE[kind],
		"kind":kind,"target":target.social_id,"rival":rival,"team":team}

func stage(s,clan: String,choice: Dictionary,sim=null) -> String:
	var f=s.families
	var book: Dictionary=f.houses.books[clan]
	var city: int=book.city
	var actor: int=-1
	var amount: int=PRICE[choice.kind]
	var funds: int=sim.silver if sim!=null else book.silver
	if not options(s,city,clan,funds).has(choice):
		return "Замысел уже недоступен."
	if sim!=null:
		if f.clan_of(f.hero_name)!=clan or s.town.city_at(sim.hero_point)!=city or sim.life_ended() or sim.hero.hp<=0 or sim.hero.breaking_through():
			return "Замысел недоступен."
	else:
		var head: String=f.houses.members(s)[clan].head
		for p: R in s.living:
			if p.person_name==head:
				actor=p.social_id
				break
		if actor<0:
			return ""
	var target: R=s.all_people[choice.target]
	var plan:={"clan":clan,"city":city,"day":s.last_day,"actor":actor,"target":choice.target,"rival":choice.rival,
		"sponsor":s.ties.who(s,actor),"kind":choice.kind,"team":choice.team.duplicate(),"state":"active","started":false,"revealed":false,"note":""}
	# The governor anchors the seat. A personal contract follows the named ruler.
	plan.ruler=f.hero_name if s.factions.rule.leader==city and target.office==&"lord" else ""
	plans[clan]=plan
	var subject: String=plan.ruler if plan.ruler!="" and plan.kind in ["slander","contract"] else target.person_name
	var nature: int=s.ties.temperament(target)
	if plan.kind=="bribe" and (nature in [s.ties.Nature.LOYAL,s.ties.Nature.KIND] or s.ties.hostile(target.social_id,actor) or f.politics.score(clan,plan.rival)<=-40):
		plan.state="failed"
		reveal(s,plan,"Отказ от взятки")
		return plan.note
	if sim!=null:
		sim.silver-=amount
	else:
		book.silver-=amount
		book.spent+=amount
	match plan.kind:
		"slander":
			if posmod(hash([s.rng.seed,clan,plan.target,s.last_day]),100)<(45 if nature==s.ties.Nature.CAREFUL else 25):
				plan.state="failed"
				reveal(s,plan,"Клевета раскрыта")
			else:
				plan.note="Слухи о %s · −%d на ближайшем совете."%[subject,PENALTY]
		"bribe":
			target.silver+=amount
			plan.note="Подкуп · %s обещает голос клану %s."%[target.person_name,clan]
		"contract","coup":
			if not hunts_player(plan):
				fighters[plan.target]=clan
			for id in plan.team:
				var p: R=s.all_people[id]
				fighters[id]=clan
				p.task=TASK
				p.managed=true
				p.meditating=false
				p.path.clear()
				p.path_index=0
			plan.note="%s · цель %s · срок %d дн."%[TITLE[plan.kind],subject,LIMIT]
			if plan.kind=="coup":
				reveal(s,plan,"Мятеж клана "+clan)
				if plan.ruler!="":
					s.order_notice.emit("Мятеж в городе %s! Защити наместника %s. Предводитель · %s."%[R.Town.CITY_NAMES[city],target.person_name,s.all_people[plan.team[0]].person_name])
	return plan.note

func reveal(s,plan: Dictionary,reason: String) -> void:
	if plan.revealed:
		return
	plan.revealed=true
	var target: R=s.all_people[plan.target]
	var harm: int=-55 if plan.kind in ["contract","coup"] else -25
	s.families.politics.change(s,plan.clan,plan.rival,harm,reason)
	if target.alive and ((plan.actor>=0 and s.all_people[plan.actor].alive) or (plan.actor==-1 and s.families.hero_name==plan.sponsor)):
		s.ties.remember(plan.target,plan.actor,s.last_day,harm,reason)
	var against: String=target.person_name
	if plan.get("ruler","")!="" and still_rules(s,plan):
		against=plan.ruler
		if plan.actor>=0 and s.all_people[plan.actor].alive:
			s.ties.remember(-1,plan.actor,s.last_day,harm,reason)
	plan.note="%s · %s против %s."%[reason,plan.clan,against]
	s.news_recorded.emit(plan.note,target,plan.city)

func after_council(s,day: int) -> void:
	for plan in plans.values():
		if plan.state!="active" or plan.day>=day or plan.kind not in ["slander","bribe"]:
			continue
		plan.state="done"
		if plan.kind=="bribe" and posmod(hash([s.rng.seed,plan.clan,plan.day,"audit"]),3)==0:
			reveal(s,plan,"Совет раскрыл подкуп")
		else:
			plan.note=TITLE[plan.kind]+" · действие завершено."

func daily(s,day: int) -> void:
	for city in vacancies.keys():
		if s.office_holder(city,&"lord")==null:
			s.fill_vacancy(city,&"lord")
		if s.office_holder(city,&"lord")!=null:
			vacancies.erase(city)
	for plan in plans.values():
		if plan.state!="active" or plan.kind not in ["contract","coup"]:
			continue
		var victim: R=s.all_people[plan.target]
		if day>=plan.day+LIMIT or not still_rules(s,plan) or (not hunts_player(plan) and not victim.alive):
			finish(s,plan,false)
	if day%SEASON!=1 or s.families.clans.is_empty():
		return
	var f=s.families
	var groups: Dictionary=f.houses.members(s)
	for clan in f.clans:
		var book: Dictionary=f.houses.books[clan]
		if not groups.has(clan) or groups[clan].adults<3 or groups[clan].head==f.hero_name or book.silver<PRICE.slander:
			continue
		var player: bool=s.factions.rule.leader==book.city
		if not player and f.clans.size()<2:
			continue
		var grudge:=false
		if player:
			for m in groups[clan].roster:
				if m.person!=null and m.person.social_id>=0 and s.ties.hostile(m.person.social_id,-1):
					grudge=true
					break
		var best:={}
		var priority:=0
		for choice in options(s,book.city,clan,book.silver):
			var hostility: int=-f.politics.score(clan,choice.rival)
			var victim: R=s.all_people[choice.target]
			for member in choice.team:
				var profile: Dictionary=s.ties.goals.profiles.get(member,{})
				if profile.get("aim","")=="power":
					hostility+=10
				if profile.get("rival",-1)==choice.target:
					hostility+=mini(30,profile.envy/2)
			if player and victim.office==&"lord":
				var past: Dictionary=plans.get(clan,{})
				var escalation: bool=past.get("ruler","")==f.hero_name and past.day>=day-SEASON and past.kind in ["slander","bribe"]
				if grudge or (escalation and posmod(hash([clan,day,s.rng.seed]),3)==0):
					hostility=maxi(hostility,40)
			var motive: int=hostility+(20 if victim.office==&"lord" else 0)
			if hostility>=40 and choice.kind=="coup":
				motive+=70
			elif hostility>=40 and choice.kind=="contract":
				motive+=50
			elif choice.kind=="bribe" and hostility<40:
				motive+=10
			elif choice.kind!="slander":
				continue
			if motive>priority:
				best=choice
				priority=motive
		if not best.is_empty():
			stage(s,clan,best)

static func hunts_player(plan: Dictionary) -> bool:
	return plan.kind=="contract" and plan.get("ruler","")!=""

static func still_rules(s,plan: Dictionary) -> bool:
	return plan.get("ruler","")=="" or (s.factions.rule.leader==plan.city and s.families.hero_name==plan.ruler)

func threatens(s,p: R) -> bool:
	if not fighters.has(p.social_id):
		return false
	var plan: Dictionary=plans[fighters[p.social_id]]
	return plan.get("ruler","")!="" and still_rules(s,plan) and plan.team.has(p.social_id) and (plan.kind=="coup" or plan.started)

func hero_defeated(s,killer: R) -> void:
	var city: int=s.factions.rule.leader
	if not Roster.city(city):
		return
	var plan:=active_force(city)
	if plan.is_empty() or not hunts_player(plan) or not still_rules(s,plan):
		return
	var won: bool=killer!=null and killer.alive and plan.team.has(killer.social_id)
	finish(s,plan,won)
	if won:
		s.families.politics.depose(s,city,"Наёмник победил тебя. Управление перешло к наместнику.")

func hunt_hero(s,p: R,plan: Dictionary) -> bool:
	var player: Dictionary=s.hero_status.call()
	if not player.alive or s.town.city_at(player.point)!=plan.city:
		finish(s,plan,false)
		return false
	p.meditating=false
	if not s.sees_hero(p,player):
		p.activity="Ищет лорда у резиденции"
		var gate: Vector2=s.town.buildings[s.LORD_HOUSES[plan.city]].foot+Vector2.DOWN
		if p.path.is_empty() and p.point.distance_to(gate)>2.0:
			s.pursue(p,gate)
		return true
	var point: Vector2=player.point
	var room: int=s.town.building_at(point,0.0)
	var reach: float=s.npc_attack_reach(p,s.BANDIT_REACH)
	p.activity="Покушение на лорда"
	if p.point.distance_to(point)>reach or p.room!=room or not s.Factions.clear_path(s,p.point,point):
		pursue(s,p,point,room,plan.city)
		return true
	p.path.clear()
	p.path_index=0
	if not plan.started:
		plan.started=true
		s.order_notice.emit("Покушение! На тебя нападает "+p.person_name+".")
	if s.now-p.strike_at>=s.GUARD_STRIKE_PERIOD:
		s.hero_hit.call(p,p.strength()*0.30,s.BANDIT_REACH)
	return true

static func pursue(s,p: R,point: Vector2,room: int,city: int) -> void:
	if not p.path.is_empty() and p.path[-1].distance_to(point)<=3.0:
		return
	if room>=0 and p.room!=room:
		var door: Vector2=s.town.buildings[room].foot
		var path: PackedVector2Array=s.local_path(city,p.point,door+Vector2.DOWN)
		path.append(door+Vector2.UP)
		path.append(point)
		s.set_route(p,path)
	else:
		s.pursue(p,point)

func engage(s,p: R) -> bool:
	var plan: Dictionary={}
	var enemy: R
	var attacking:=false
	if fighters.has(p.social_id):
		plan=plans[fighters[p.social_id]]
		attacking=plan.target!=p.social_id
	elif p.paid_guard and p.home_city>=0 and not p.on_trip and not p.guard_defending and p.rival==null:
		plan=active_force(p.home_city)
		if plan.is_empty() or (plan.kind=="contract" and not plan.started):
			return false
	else:
		return false
	if not still_rules(s,plan):
		finish(s,plan,false)
		return false
	if attacking and hunts_player(plan):
		return hunt_hero(s,p,plan)
	if attacking:
		enemy=s.all_people[plan.target]
		if not enemy.alive or enemy.mountain_id>=0 or enemy.on_trip or s.town.city_at(enemy.point)!=plan.city:
			finish(s,plan,false)
			return false
	else:
		var distance:=28.0 if plan.kind=="coup" else 14.0
		for id in plan.team:
			var rebel: R=s.all_people[id]
			var d:=p.point.distance_to(rebel.point)
			if rebel.alive and d<=distance:
				distance=d
				enemy=rebel
		if enemy==null:
			return false
	var reach: float=s.npc_attack_reach(p,s.BANDIT_REACH)
	p.activity=TITLE[plan.kind]+" · "+enemy.person_name if attacking else "Защищается от заговорщиков"
	p.meditating=false
	if p.point.distance_to(enemy.point)>reach or p.room!=enemy.room or not s.Factions.clear_path(s,p.point,enemy.point):
		if attacking or p.paid_guard:
			pursue(s,p,enemy.point,enemy.room,plan.city)
		return true
	p.path.clear()
	p.path_index=0
	if s.now-p.strike_at<s.GUARD_STRIKE_PERIOD:
		return true
	plan.started=true
	s.attack_target(p,enemy,p.strength()*0.30,s.BANDIT_REACH,
		func(hit: float,source: Vector2):
			if plan.state=="active" and p.alive and enemy.alive and still_rules(s,plan):
				s.damage_person(enemy,hit,false,false,TITLE[plan.kind]+" · "+p.person_name,source,null,p))
	return true

func death(s,dead: R,killer: R) -> void:
	if not fighters.has(dead.social_id):
		return
	var plan: Dictionary=plans[fighters[dead.social_id]]
	if dead.social_id==plan.target:
		var won: bool=killer!=null and killer.alive and plan.team.has(killer.social_id)
		if dead.office==&"lord":
			vacancies[plan.city]=dead.social_id
		finish(s,plan,won)
	elif dead.social_id==plan.team[0]:
		finish(s,plan,false)
	else:
		plan.team.erase(dead.social_id)
		fighters.erase(dead.social_id)

func finish(s,plan: Dictionary,won: bool) -> void:
	if plan.state!="active":
		return
	var leader: R=s.all_people[plan.team[0]]
	var victim: R=s.all_people[plan.target]
	var f=s.families
	plan.state="done" if won else "failed"
	fighters.erase(plan.target)
	if not hunts_player(plan) and victim.alive and victim.office==&"lord" and victim.room!=victim.home_room and victim.task in [&"",&"idle"] and victim.mountain_id<0:
		victim.task=&"furnace_home"
		victim.path.clear()
		victim.path_index=0
		s.advance_lord_purchase(victim)
	for id in plan.team:
		fighters.erase(id)
		var p: R=s.all_people[id]
		if p.task==TASK:
			p.task=&"idle"
			p.path.clear()
			p.path_index=0
			p.activity="Возвращается к обычным делам"
			if p.alive and p.room>=0:
				var door: Vector2=s.town.buildings[p.room].foot
				s.set_route(p,PackedVector2Array([door+Vector2.UP,door+Vector2.DOWN*2]))
	if plan.kind=="contract":
		if won:
			leader.silver+=PRICE.contract
		else:
			f.houses.deposit(f.houses.books[plan.clan],PRICE.contract)
			if plan.started or not leader.alive:
				reveal(s,plan,"Раскрыт заказ на убийство")
		plan.note="Заказ исполнен · %s получил %d серебра."%[leader.person_name,PRICE.contract] if won else "Заказ сорвался. Залог возвращён в казну рода."
	else:
		if won and leader.alive and s.office_holder(plan.city,&"lord")==null and still_rules(s,plan):
			f.politics.depose(s,plan.city,"Мятежники захватили резиденцию.")
			s.install_officer(plan.city,&"lord",leader)
			vacancies.erase(plan.city)
			f.politics.councils[plan.city]={"day":s.last_day-s.last_day%SEASON,"lord":"","claim":"","changed":s.last_day,"report":"Власть захвачена · "+leader.person_name}
			plan.note="Переворот · %s занял место лорда %s."%[leader.person_name,victim.person_name]
		else:
			plan.state="failed"
			plan.note="Мятеж клана %s потерпел поражение."%plan.clan
	if plan.revealed:
		s.news_recorded.emit(plan.note,leader,plan.city)
