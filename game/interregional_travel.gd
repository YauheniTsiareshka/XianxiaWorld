extends RefCounted

# One link, two simulations. The winter clock handles the northern expedition.
# Southern residents walk to the ring on the normal city navigation grid.
const Town = preload("res://region17_town.gd")
const Land = preload("res://winter_land.gd")
const R = preload("res://town_resident.gd")
const Portals = preload("res://portal_service.gd")
const Routes = preload("res://ancient_routes.gd")
const STONE := 1
const Lake = preload("res://belozerye_land.gd")
const Sands = preload("res://sand_land.gd")
var siege := preload("res://city_siege.gd").new()
var passages := {}
const COST := 2
const REACH := 4.5
const GATES := 2
const RUIN := Town.ANCIENT_RING
const WALK := &"winter_road"
const VISIT := &"winter_visit"
const HOME := &"winter_home"
const TASKS := [WALK,VISIT,HOME]
const REST := 2
var south_gate: Vector2
var north_gate: Vector2
var palace: Vector2
var approach: int
var fare: int
var repaired_by := ""
var repaired_day := -1
var return_seal := false
var reserve := COST
const FIRST_EXPEDITION := 6
# Keys are stable indices in north.people or society.all_people, never living.
const Border = preload("res://border_encounters.gd")
var border := Border.new()
var campaign := preload("res://winter_expeditions.gd").new()
var speaker: R
var cancelled := {}
var front := preload("res://formation_front.gd").new()
var control := preload("res://formation_control.gd").new()
var legacy_visitors := false
var explorers := {}
var visitors := {}
var south_ready := {}
var north_ready := {}
var retry_at := 0.0
var south_visits := 0
var north_visits := 0

func _init(land: Land) -> void:
	south_gate = Town.Roster.CITIES[0].portal
	north_gate = land.sites[GATES].point + Vector2(0,12)
	var best := INF
	for place in land.places:
		if place.kind=="ruin" and north_gate.distance_to(place.point)<best:
			palace = place.point + Vector2(0,5)
			best = north_gate.distance_to(place.point)
	approach = maxi(1,ceili(best / 2400.0))
	fare = Portals.SILVER_PER_UNIT * roundi(south_gate.distance_to(north_gate)/Portals.METERS_PER_UNIT)

func active() -> bool:
	return repaired_day >= 0

func repair(who: String, day: int) -> void:
	repaired_by = who
	repaired_day = day

func nearby(point: Vector2) -> Vector2:
	for end: Vector2 in [RUIN,palace,south_gate,north_gate,Sands.GATE,Lake.GATE]:
		if point.distance_to(end)<=REACH:
			return end
	return Vector2.INF

func price(point: Vector2) -> String:
	if point in [RUIN,palace,Sands.GATE,Lake.GATE]:
		return "Переход свободен" if active() else "Восстановить оба круга за %d дух. камня" % COST
	if point==north_gate and return_seal:
		return "Печать возврата · бесплатно"
	return "%d серебра" % fare + (" · с возвращением" if point==south_gate else "")

func destination(end: Vector2,day:=0) -> Vector2:
	if end==Lake.GATE: return Routes.select_exit(Lake.ID,day).point
	if end==Sands.GATE: return Routes.select_exit(Sands.ID,day).point
	if end==south_gate:
		return north_gate
	if end==north_gate:
		return south_gate
	if end!=RUIN and end!=palace:
		return Vector2.INF
	return Routes.select_exit(Town.REGION if end==RUIN else Land.ID,day).point

func destination_name(end: Vector2,day:=0) -> String:
	if end==Lake.GATE: return Routes.select_exit(Lake.ID,day).name
	if end==Sands.GATE: return Routes.select_exit(Sands.ID,day).name
	if end==south_gate:
		return "Вечная Зима · Северные Врата"
	if end==north_gate:
		return "Область Журавля · Белый Журавль"
	return Routes.select_exit(Town.REGION if end==RUIN else Land.ID,day).name

func charge(s,day: int,amount: int) -> bool:
	var keeper: R = s.portals.on_duty(0,day)
	if keeper==null or amount<fare:
		return false
	s.portals.distribute(keeper,fare,s.treasuries)
	return true

func cross(sim, expected: Vector2, to_sands:=false,to_lake:=false) -> bool:
	var end := nearby(sim.hero_point)
	var day := floori(sim.elapsed/sim.SECONDS_PER_DAY)
	if not end.is_finite() or end!=expected or sim.life_ended() or sim.hero.hp<=0 or sim.hero.breaking_through() or sim.duel_opponent!=null or sim.recover_hero_at>=0 or sim.mining_site>=0:
		sim.hero_notice = "Сейчас нельзя воспользоваться переходом."
		return false
	if (to_sands or to_lake) and end not in [RUIN,palace]: return false
	if (to_lake and to_sands) or ((to_lake or end==Lake.GATE) and not sim.provinces.has(Lake.ID)):return false
	if (to_sands or end==Sands.GATE) and not sim.provinces.has(Sands.ID): return false
	var arrival := (Lake.GATE if to_lake else (Sands.GATE if to_sands else destination(end,day))) + Vector2.DOWN*2.5
	if not sim.is_regional_land(arrival):
		sim.hero_notice = "Выход заблокирован."
		return false
	var cost := ""
	if end in [RUIN,palace,Sands.GATE,Lake.GATE]:
		if not active():
			if sim.wares[STONE]<COST:
				sim.hero_notice = "Нужно два духовных камня. Их можно изготовить из сырья в меню «Путь»."
				return false
			sim.wares[STONE]-=COST
			repair("Герой",day)
			cost = " · оба круга восстановлены за 2 камня"
	elif end==north_gate and return_seal:
		return_seal = false
		cost = " · использована печать возврата"
	else:
		if not charge(sim.society,day,sim.silver):
			sim.hero_notice = "Нужно %d серебра." % fare if sim.silver<fare else "Нет дежурного управляющего."
			return false
		sim.silver-=fare
		return_seal = end==south_gate
		cost = " · −%d серебра" % fare
	sim.dismount()
	sim.stop_hero_meditation("")
	sim.cancel_cast("")
	sim.hero_point = arrival
	sim.explore(arrival)
	sim.hero_notice = ("Белозерье · Врата Белого озера" if to_lake else ("Алые Пески · Огненная арка" if to_sands else destination_name(end,day)))+cost
	sim.record_world_event(sim.hero_notice)
	return true

func guest_point(id: int, at: float) -> Vector2:
	if border.held(1,id):
		return border.abroad[1][id].prison
	var offset := Vector2.from_angle(id*2.399963)*3.3
	if passages.has(id):
		var route: Dictionary=passages[id]
		var age: float=at-route.arrived
		if route.has("back") and at>=route.back:
			return route.home_exit.lerp(route.home,clampf((at-route.back)/route.days,0,1))+offset
		if route.has("withdraw") and at>=route.withdraw:
			return route.from.lerp(RUIN,clampf((at-route.withdraw)/(route.back-route.withdraw),0,1))+offset
		if age>=0 and age<Routes.MARCH:
			return Routes.march(route.exit,RUIN,age)+offset
		if age>=Routes.MARCH:
			if route.has("delegation"):
				return siege.march_city(siege.progress(age-Routes.MARCH,0),RUIN,Town.NORTH_GATE,siege.vault,false)+offset
			var kind: String=campaign.jobs.get(id,{}).get("kind","civil")
			if kind in ["probe","column"]:
				return siege.march_city(siege.progress(age-Routes.MARCH,campaign.jobs[id].get("wave",0)),RUIN,Town.NORTH_GATE,siege.vault,kind=="probe")+offset
			return RUIN+(offset.normalized()*22 if kind=="scout" else offset)
	if campaign.jobs.has(id):
		var job: Dictionary=campaign.jobs[id]
		var age: float=at-job.depart
		var delta := Vector2.from_angle(id*2.399963)
		var post := delta*3.3
		if age<job.walk:
			return job.origin.lerp(palace,clampf(age/job.walk,0,1))+post
		if age<job.walk+job.stay:
			if job.kind=="ward":
				return palace+post
			return Routes.march(destination(palace,job.depart+job.walk),RUIN,age-job.walk)+post
		return palace.lerp(job.origin,clampf((age-job.walk-job.stay)/job.walk,0,1))+post
	var elapsed: float = at-explorers[id]
	# Stagger the walkers on the trail and keep the portal's centre open.
	if elapsed < approach:
		return north_gate.lerp(palace,clampf(elapsed/approach,0,1))+offset
	if elapsed < approach+REST:
		return Routes.march(destination(palace,explorers[id]+approach),RUIN,elapsed-approach)+offset
	return palace.lerp(north_gate,clampf((elapsed-approach-REST)/approach,0,1))+offset

func walk_days(id: int) -> int:
	return campaign.jobs[id].walk if campaign.jobs.has(id) else approach

func stay_days(id: int) -> int:
	if passages.has(id):
		return passages[id].back-passages[id].arrived
	return campaign.jobs[id].stay if campaign.jobs.has(id) else REST

func back_days(id: int) -> int:
	return passages[id].days if passages.has(id) else walk_days(id)

func arrive(north,id: int,day: int) -> void:
	var home: Vector2=campaign.jobs.get(id,{}).get("origin",north_gate)
	var back := day+Routes.MARCH+stay_days(id)
	var home_exit := destination(RUIN,back)
	passages[id]={"arrived":day,"exit":destination(palace,day),"back":back,"home_exit":home_exit,"home":home,
		"days":maxi(1,ceili(home_exit.distance_to(home)/north.DAILY_METRES))}

func turn_back(id: int,day: int) -> void:
	if passages.has(id):
		var route: Dictionary=passages[id]
		if route.has("withdraw") or day>=route.back:
			return
		var now: float=siege.clock
		route.from=guest_point(id,now)-Vector2.from_angle(id*2.399963)*3.3
		route.withdraw=now
		route.back=maxi(route.arrived+Routes.MARCH,ceili(now+route.from.distance_to(RUIN)/2700.0+0.001))
		route.home_exit=destination(RUIN,route.back)
		return
	if day-explorers[id]>=walk_days(id)+stay_days(id):
		return
	if campaign.jobs.has(id):
		campaign.jobs[id].stay=day-explorers[id]-walk_days(id)
	else:
		explorers[id]=day-approach-REST

func northern_day(north,war:=true) -> void:
	var day: int = north.day
	for id in explorers.keys():
		var p: Dictionary = north.people[id]
		if p.life.death_day<0 and border.held(1,id):
			continue
		var age: int = day-explorers[id]
		var walk := walk_days(id)
		var stay := stay_days(id)
		if p.life.death_day>=0 or age>=walk+back_days(id)+stay:
			if p.life.death_day<0:
				if passages.has(id) and passages[id].has("delegation"):
					siege.settlement.disputes.deliver(north,id,passages[id])
				border.response.loot.home(north,p)
				north.accounts[p.home].silver+=siege.unload(1,id,north)
				campaign.returned(north,id)
			elif border.response.loot.packs.has(id):
				border.response.loot.packs.erase(id) # Lost on the road to old age.
			siege.drop(1,id,{})
			border.finish(Border.WINTER,id,"dead" if p.life.death_day>=0 else "home")
			explorers.erase(id)
			cancelled.erase(id)
			passages.erase(id)
			if p.life.death_day<0 and campaign.civilian(p,GATES):
				south_ready[id] = day+5
		elif age==walk:
			if not war and campaign.jobs.has(id) and campaign.jobs[id].kind!="civil":
				cancelled[id]=true
				campaign.jobs[id].stay=0
				continue
			if campaign.civilian(p,GATES) and control.unsafe(1):
				campaign.counts.blocked+=1
				cancelled[id]=true
				if campaign.jobs.has(id):
					campaign.jobs[id].stay=0
				else:
					explorers[id]=day-approach-REST
				continue
			if not active():
				reserve-=COST
				repair(p.name,day)
			arrive(north,id,day)
			if not war and campaign.civilian(p,GATES):
				siege.settlement.disputes.assign(north,id,day,passages[id])
			south_visits+=1
			border.enter(Border.WINTER,id)
		elif age>walk+Routes.MARCH and age<=walk+stay:
			north.Training.practice(p.cultivation,0.65,day,0.2 if control.ends[0].region==1 else 0.0)
	campaign.daily(north,war)
	if day<FIRST_EXPEDITION or north.ecology.weather==2 or (not active() and reserve<COST):
		return
	for p in north.people:
		if control.unsafe(1) or siege.alarms[1]>day:
			break
		if not campaign.civilian(p,GATES) or explorers.has(p.id) or p.life.death_day>=0:
			continue
		# Each household chooses its first departure independently. Storms
		# postpone a trip without changing anyone else's return date.
		var first := FIRST_EXPEDITION + posmod(p.id+FIRST_EXPEDITION,2*approach+REST+5)
		if day<south_ready.get(p.id,first) or p.cultivation.injured or p.cultivation.breaking_through():
			continue
		south_ready.erase(p.id)
		if campaign.recruits.has(p.id):
			campaign.assign(north,p,"civil",REST)
		else:
			explorers[p.id] = day

func landing(sim, end: Vector2, id: int) -> Vector2:
	# Leave the player's arrival point clear. Retry on the next tick if
	# the whole ring is occupied, before taking any money or stones.
	for radius: float in [2.5,3.5,1.5,4.4]:
		var steps := floori(TAU*radius/0.85)
		for index in steps:
			var pt := end+Vector2.from_angle((index+id)%steps*TAU/steps)*radius
			if pt.distance_squared_to(end+Vector2.DOWN*2.5)<1 or pt.distance_squared_to(sim.hero_point)<1:
				continue
			if sim.society.nearby_bodies(pt,Vector2(0.6,0.7)).is_empty() and sim.is_regional_land(pt):
				return pt
	return Vector2.INF

func set_location(s, p: R, target: Vector2) -> void:
	var previous := p.point
	p.point = target
	p.room = -1
	p.walk_goal = Vector2.INF
	p.reset_walk_recovery()
	s.set_route(p,PackedVector2Array())
	s.update_body_cell(p,previous)

func crane_tick(sim,day: int,dialog: R) -> void:
	speaker=dialog
	var s = sim.society
	if not visitors.is_empty():
		for id in visitors.keys():
			step_visitor(sim,id,day,speaker)
	if day<1 or sim.elapsed<retry_at:
		return
	retry_at = sim.elapsed + 4.0
	for p: R in s.living:
		if not p.managed or p==speaker or p.cultivation==null or p.cultivation.injured or p.on_trip or p.admission.pending() or not s.free_for_trade(p,0):
			continue
		if not p.path.is_empty() or s.transport.tickets.has(p) or p.oath.serving() or p.cultivation.rank<2:
			continue
		var id: int = s.all_people.find(p)
		if day<north_ready.get(id,0):
			continue
		var paid := not active() and p.wares[STONE]<COST
		if siege.alarms[0]>sim.elapsed/sim.SECONDS_PER_DAY:
			continue
		if not paid and control.unsafe(0):
			if p.silver>=fare:
				paid=true
			else:
				front.stats.blocked+=1
				north_ready[id]=day+2
				continue
		if not paid and p.ring_warning>s.now and p.cultivation.rank<10 and Border.temper(p)<=0:
			if p.silver>=fare:
				paid=true
			else:
				border.response.counts.delays+=1
				north_ready[id]=day+1
				continue
		if paid and p.silver<fare:
			continue
		s.settle_practice(p)
		if p.cultivation.breaking_through():
			continue
		north_ready.erase(id)
		visitors[id] = {"phase_day":day,"by_gate":paid}
		p.task = WALK
		p.activity = "Идёт к порталу в Вечную Зиму" if paid else "Ищет древнюю формацию"
		s.route_to(p,south_gate if paid else RUIN,0 if paid else -1)

func invade(sim,p: R,id: int,side: int,mission: String="hold") -> bool:
	var day := floori(sim.elapsed/sim.SECONDS_PER_DAY)
	if day<campaign.crane_day or control.ends[0].region!=0 or control.ends[0].contested or not border.response.ready(p) or visitors.has(id):
		return false
	var at := landing(sim,destination(RUIN,day),id)
	if not at.is_finite():
		return false
	set_location(sim.society,p,at)
	visitors[id]={"phase_day":day,"by_gate":false,"school":side,"mission":mission,"start":float(sim.elapsed/sim.SECONDS_PER_DAY)+Routes.MARCH,"exit":at}
	p.meditating=false
	p.task=VISIT
	p.activity={"scout":"Разведывает подступы к Северным Вратам","hold":"Оспаривает северную формацию","column":"Идёт к Северным Вратам"}[mission]
	north_visits+=1
	campaign.counts.crane_raids+=1
	border.enter(Border.CRANE,id)
	sim.record_world_event(p.person_name+" · "+p.activity)
	return true

func step_visitor(sim,id: int,day: int,speaker: R) -> void:
	var s = sim.society
	var p: R = s.all_people[id]
	var trip: Dictionary = visitors[id]
	if not p.alive or p.task not in TASKS:
		siege.drop(0,id,{})
		border.finish(Border.CRANE,id,"lost" if p.alive else "dead")
		visitors.erase(id)
		return
	if border.held(0,id) or p==speaker or p.cultivation.breaking_through():
		return
	var end := south_gate if trip.by_gate else RUIN
	match p.task:
		WALK:
			if not trip.by_gate and (control.unsafe(0) or siege.alarms[0]>sim.elapsed/sim.SECONDS_PER_DAY):
				front.stats.blocked+=1
				go_home(s,p,trip,day)
				return
			if day-trip.phase_day>=3 or p.cultivation.injured:
				go_home(s,p,trip,day)
				return
			if p.point.distance_to(end)>REACH or p.rival!=null:
				return
			var arrival := landing(sim,destination(end,day),id)
			if not arrival.is_finite():
				return
			if trip.by_gate:
				if not charge(s,day,p.silver):
					go_home(s,p,trip,day)
					return
				p.silver-=fare
				if p.ring_warning>s.now:
					border.response.counts.rerouted+=1
			elif not active():
				if p.wares[STONE]<COST:
					go_home(s,p,trip,day)
					return
				p.wares[STONE]-=COST
				repair(p.person_name,day)
			set_location(s,p,arrival)
			p.task = VISIT
			p.activity = "Медитирует в Вечной Зиме"
			p.meditating = trip.by_gate
			trip.phase_day = day
			if not trip.by_gate:
				trip.exit=arrival
				trip.start=float(sim.elapsed/sim.SECONDS_PER_DAY)+Routes.MARCH
				p.activity="Идёт от Ледяного алтаря к Руинам дворца"
			north_visits+=1
			border.enter(Border.CRANE,id)
			sim.record_world_event(p.person_name+" отправляется в Вечную Зиму.")
		VISIT:
			var retreat: bool=border.retreating(Border.CRANE,id) or (trip.has("school") and not sim.relations.hostile(Town.REGION,Land.ID))
			if not trip.by_gate:
				var age: float=sim.elapsed/sim.SECONDS_PER_DAY-trip.start
				if age<0:
					var post := palace+Vector2.from_angle(id*2.4)*3.0
					set_location(s,p,Routes.march(trip.exit,post,age+Routes.MARCH))
					return
				if not trip.has("reached"):
					trip.reached=true
					trip.phase_day=day
					set_location(s,p,palace+Vector2.from_angle(id*2.4)*3.0)
					if not trip.has("school"):
						p.meditating=true
						p.activity="Медитирует в Вечной Зиме"
			if front.travel(sim,id,trip,p,retreat):
				return
			if day>=trip.phase_day+(3 if trip.has("school") else REST) or retreat:
				s.settle_practice(p)
				if p.cultivation.breaking_through():
					return
				var arrival := landing(sim,end if trip.by_gate else destination(palace,day),id)
				if not arrival.is_finite():
					return
				p.meditating=false
				set_location(s,p,arrival)
				go_home(s,p,trip,day)
				sim.record_world_event(p.person_name+" возвращается из Вечной Зимы.")
		HOME:
			if trip.has("school"):
				if p.point.distance_to(Town.Roster.court(trip.school))<8:
					border.finish(Border.CRANE,id,"home")
					s.set_route(p,PackedVector2Array())
					p.task=&"sect"
					p.meditating=true
					s.economy.earn(trip.school,siege.unload(0,id,s))
					if sim.relations.hostile(Town.REGION,Land.ID):
						front.report(trip,day)
					if trip.has("intel") and sim.relations.hostile(Town.REGION,Land.ID):
						siege.events.append([siege.clock,"report",1,id,trip.intel])
					visitors.erase(id)
				elif p.path.is_empty():
					go_home(s,p,trip,day)
				return
			if p.path.is_empty() and s.town.city_at(p.point)==0:
				border.finish(Border.CRANE,id,"home")
				s.end_trade_errand(p)
				visitors.erase(id)
				north_ready[id] = day+4
			elif day>trip.phase_day:
				go_home(s,p,trip,day)

func go_home(s,p: R,trip: Dictionary,day: int) -> void:
	trip.phase_day = day
	p.task = HOME
	if trip.has("school"):
		p.activity="Возвращается из Вечной Зимы в секту"
		s.route_to(p,Town.Roster.court(trip.school)+Vector2(3,1),-1)
		return
	p.activity = "Возвращается в Белый Журавль"
	s.route_to(p,south_gate+Vector2(0,4),0)

func prune(s) -> void:
	for id in visitors.keys():
		var p: R = s.all_people[id]
		if not p.alive or p.task not in TASKS:
			siege.drop(0,id,{})
			border.finish(Border.CRANE,id,"lost" if p.alive else "dead")
			visitors.erase(id)

const FIELDS := ["repaired_by","repaired_day","return_seal","reserve","retry_at","south_visits","north_visits"]
const TABLES := ["passages","cancelled","explorers","visitors","south_ready","north_ready"]

func save_state() -> Dictionary:
	var state := {"siege":siege.save_state(),"front":front.save_state(),"border":border.save_state(),"campaign":campaign.save_state(),"control":control.save_state()}
	for key in FIELDS:
		state[key]=get(key)
	for key in TABLES:
		state[key]=get(key).duplicate(true)
	return state

func restore(data: Variant,north) -> bool:
	if not data is Dictionary:
		return false
	for key in FIELDS:
		if typeof(data.get(key))!=typeof(get(key)):
			return false
		set(key,data[key])
	if repaired_day < -1 or repaired_day>north.day or active()==repaired_by.is_empty() or reserve not in [0,COST] or (not active() and reserve==0):
		return false
	if not is_finite(retry_at) or retry_at<0 or mini(south_visits,north_visits)<0:
		return false
	if data.has("explorers"):
		for key in TABLES:
			if not data.get(key) is Dictionary:
				return false
			set(key,data[key].duplicate(true))
	else:
		# Saves from before independent travel stored one trip per direction.
		for key in ["explorer","departed","visitor","phase_day"]:
			if not data.get(key) is int or data[key] < -1:
				return false
		if (data.explorer==-1)!=(data.departed==-1) or (data.visitor==-1)!=(data.phase_day==-1):
			return false
		if data.explorer>=0:
			explorers[data.explorer]=data.departed
		if data.visitor>=0:
			visitors[data.visitor]={"phase_day":data.phase_day,"by_gate":data.get("by_gate")}
	if not siege.restore(data.get("siege"),north):
		return false
	if data.has("front") and not front.restore(data.front):
		return false
	if data.has("campaign") and not campaign.restore(data.campaign,north):
		return false
	if data.has("control") and not control.restore(data.control):
		return false
	for id in passages:
		var record: Variant=passages[id]
		if not explorers.has(id) or not record is Dictionary:
			return false
		for k in ["arrived","back","days"]:
			if not record.get(k) is int or record[k]<0:
				return false
		if record.days<1 or record.back<record.arrived+Routes.MARCH or record.arrived!=explorers[id]+walk_days(id):
			return false
		for k in ["exit","home_exit","home"]:
			if not record.get(k) is Vector2 or not record[k].is_finite():
				return false
		if record.has("delegation"):
			if record.delegation not in ["trade","envoy"] or not record.get("ingot",0) is int or not record.get("stones",0) is int:
				return false
			if record.get("ingot",0) not in [0,1] or record.get("stones",0) not in [0,2] or record.get("ingot",0)+record.get("stones",0)>2:
				return false
		if record.has("withdraw") and (not record.withdraw is float or not record.get("from") is Vector2):
			return false
	for id in cancelled:
		if not explorers.has(id) or cancelled[id]!=true:
			return false
	for id in explorers.keys()+south_ready.keys():
		if not id is int or id<0 or id>=north.people.size():
			return false
		var p: Dictionary = north.people[id]
		if not campaign.civilian(p,GATES) and p.role not in ["Старейшина","Ученик"]:
			return false
		if explorers.has(id) and p.home!=GATES and not campaign.jobs.has(id):
			return false
		if south_ready.has(id):
			if explorers.has(id) or not valid_date(south_ready[id],north.day+5):
				return false
		elif p.life.death_day>=0 or not valid_date(explorers[id],north.day):
			return false
		elif north.day-explorers[id]>=walk_days(id)+back_days(id)+stay_days(id) or (north.day-explorers[id]>=walk_days(id) and not active()):
			return false
	for id in visitors:
		var trip: Variant = visitors[id]
		if not trip is Dictionary or not valid_date(trip.get("phase_day"),north.day) or not trip.get("by_gate") is bool:
			return false
	for id in north_ready:
		if visitors.has(id) or not valid_date(north_ready[id],north.day+4):
			return false
	if data.has("border"):
		return border.restore(data.border,north)
	for id in explorers:
		if north.day-explorers[id]>=walk_days(id):
			border.enter(Border.WINTER,id)
	# Old saves record the task on the resident. Wait for the roster to
	# distinguish a visitor already abroad from someone walking to the gate.
	legacy_visitors = true
	return true

static func valid_date(value: Variant, latest: int) -> bool:
	return value is int and value>=0 and value<=latest

func valid_visitors(s) -> bool:
	for manifest in siege.manifests[0].values():
		for id in manifest.get("crew",[]):
			if id>=s.all_people.size():
				return false
	for ids in siege.squads[0].values():
		for id in ids:
			if id>=s.all_people.size():
				return false
	if not border.response.valid(s):
		return false
	for id in visitors.keys()+north_ready.keys():
		if not id is int or id<0 or id>=s.all_people.size():
			return false
	for id in visitors:
		var p: R = s.all_people[id]
		if not p.alive or not p.managed or p.cultivation==null or p.task not in TASKS:
			return false
		var trip: Dictionary=visitors[id]
		if not siege.valid_report(trip.get("intel",{})) or trip.get("wave",0) not in [0,1,2]:
			return false
		if trip.has("mission"):
			if not trip.has("school") or trip.mission not in ["hold","scout","column"] or not trip.get("start") is float or not is_finite(trip.start):
				return false
			if trip.has("turn") and not trip.turn is float or trip.has("observed") and not trip.observed is int:
				return false
		var paid: bool = visitors[id].by_gate
		if visitors[id].has("school") and (not Town.Roster.sect(visitors[id].school) or Town.Roster.sect_id(p.faction)!=visitors[id].school or paid):
			return false
		if p.task==VISIT:
			if not paid and (not trip.get("start") is float or not trip.get("exit") is Vector2 or not trip.exit.is_finite()):
				return false
			if legacy_visitors:
				border.enter(Border.CRANE,id)
			var radius := REACH+30.0 if border.retreating(Border.CRANE,id) else REACH
			if not paid and not trip.has("reached"):
				radius=palace.distance_to(trip.exit)+10.0
			elif trip.get("mission","hold")!="hold":
				radius=palace.distance_to(north_gate)+80.0
			if not border.abroad[Border.CRANE].has(id) or (not paid and not active()) or p.point.distance_to(north_gate if paid else palace)>radius:
				return false
		elif p.task==WALK and border.abroad[Border.CRANE].has(id):
			return false
	legacy_visitors=false
	for key in border.contacts:
		if key.x>=s.all_people.size():
			return false
	for id in border.hidden[Border.CRANE]:
		if id<0 or id>=s.all_people.size():
			return false
	for p: R in s.living:
		if p.task in TASKS and not visitors.has(s.all_people.find(p)):
			return false
	return true
