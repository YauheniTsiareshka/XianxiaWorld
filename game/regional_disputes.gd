extends RefCounted

const Town = preload("res://region17_town.gd")
const Land = preload("res://winter_land.gd")
const F = preload("res://regional_factions.gd")
const Trade = preload("res://city_specialties.gd")
const GRACE := 7
const THRESHOLD := 80
const EXPIRY := 30
const REASONS := {"envoy":"Убийство посланника","raid":"Ограбление каравана","claim":"Спор о границе","stones":"Спор из-за духовных камней"}
var peace_day := -1
var next_envoy := 0
var next_trade := 0
var baseline := [0,0]
var claim := ""
var grievances := []

func start_peace(link) -> void:
	var siege=link.siege
	peace_day=floori(siege.clock)
	next_envoy=peace_day+1
	next_trade=peace_day+2
	grievances.clear()
	claim=""
	# Only a city taken during this war or a foreign outpost still in
	# possession at the signing can be cited in a new territorial dispute.
	for i in range(siege.events.size()-1,-1,-1):
		var event: Array=siege.events[i]
		if event[1] in ["war","peace"]:
			break
		if event[1]=="occupy":
			claim=siege.TARGET[event[2]]
			break
	if claim.is_empty():
		for i in 2:
			if link.control.posts[i] and link.control.ends[i].region==1-i:
				claim=["Уединённая поляна","Руины дворца"][i]
				break

func pressure() -> int:
	var total := 0
	for entry in grievances:
		total+=entry[2]
	return total

func decay(day: int) -> void:
	while not grievances.is_empty() and day-grievances.front()[0]>=EXPIRY:
		grievances.pop_front()

func incident(sim,kind: String,points: int,details: String) -> void:
	var siege=sim.crossing.siege
	if peace_day<0 or sim.relations.hostile(Town.REGION,Land.ID):
		return
	var day := floori(siege.clock)
	decay(day)
	grievances.append([day,kind,points])
	siege.events.append([siege.clock,"dispute",-1,kind,points,pressure(),details])
	sim.record_world_event("%s · %s. Напряжённость %d/%d."%[REASONS[kind],details,pressure(),THRESHOLD])

func can_declare(day: int) -> bool:
	return peace_day>=0 and day>=peace_day+GRACE and not grievances.is_empty() and day-grievances.back()[0]<EXPIRY

func declare(sim,by_player: bool) -> String:
	var link=sim.crossing
	var day := floori(sim.elapsed/sim.SECONDS_PER_DAY)
	decay(day)
	if sim.relations.hostile(Town.REGION,Land.ID) or not can_declare(day) or (not by_player and pressure()<THRESHOLD):
		return "Нет действующего повода или ещё действует перемирие."
	var cause: String=grievances.back()[1]
	for entry in grievances:
		if entry[1]=="envoy":
			cause="envoy"
	var siege=link.siege
	siege.clock=sim.elapsed/sim.SECONDS_PER_DAY
	siege.events.append([siege.clock,"war",-1,cause,pressure(),by_player])
	baseline=link.border.losses.duplicate()
	siege.settlement.council=-1
	siege.settlement.terms.mobilize(sim)
	sim.relations.set_hostile(Town.REGION,Land.ID,true)
	peace_day=-1
	grievances.clear()
	claim=""
	for id in link.passages:
		if link.passages[id].has("delegation"):
			link.turn_back(id,day)
	var message: String="Журавль и Вечная Зима снова воюют. Повод · "+REASONS[cause]+"."
	sim.record_world_event(message)
	return message

func status(day: int) -> String:
	if peace_day<0:
		return ""
	var text := " · напряжённость %d/%d"%[pressure(),THRESHOLD]
	if day<peace_day+GRACE:
		text+=" · перемирие ещё %d сут."%(peace_day+GRACE-day)
	if not claim.is_empty():
		text+="\nСпорная территория · "+claim
	if not grievances.is_empty():
		text+="\nПоследний повод · "+REASONS[grievances.back()[1]]
	return text

# A mission is attached to a real civilian journey. The cargo leaves the
# northern store at departure and is returned only by a surviving traveller.
func assign(north,id: int,day: int,route: Dictionary) -> void:
	if peace_day<0:
		return
	var p: Dictionary=north.people[id]
	var account: Dictionary=north.accounts[p.home]
	if day>=next_envoy:
		route.delegation="envoy"
		next_envoy=day+10
	elif day>=next_trade and account.crafted[0]>0:
		route.delegation="trade"
		route.ingot=1
		account.crafted[0]-=1
		next_trade=day+(2 if north.crossing.siege.settlement.terms.trade else 5)
	else:
		return
	route.back=day+north.crossing.Routes.MARCH+3
	route.home_exit=north.crossing.destination(north.crossing.RUIN,route.back)
	north.crossing.siege.events.append([float(day),"mission",0,route.delegation,id,p.name])

static func deliver(north,id: int,route: Dictionary) -> void:
	var p: Dictionary=north.people[id]
	var account: Dictionary=north.accounts[p.home]
	account.crafted[0]+=route.get("ingot",0)
	account.crafted[1]+=route.get("stones",0)

func audience(sim,north,p: Dictionary,route: Dictionary) -> void:
	route.heard=true
	var link=sim.crossing
	var siege=link.siege
	if route.delegation=="envoy":
		if not claim.is_empty():
			incident(sim,"claim",45,p.name+" оспаривает границу у места «"+claim+"»")
		elif not grievances.is_empty():
			grievances.pop_front()
			siege.events.append([siege.clock,"arbitration",0,p.name,pressure()])
		return
	if route.get("ingot",0)==0:
		return
	var stock: PackedInt32Array=sim.society.specialties.stock[0]
	if stock[link.STONE]<2:
		if north.accounts[p.home].crafted[1]<2:
			incident(sim,"stones",30,"Обеим сторонам не хватает камней для обмена в Белом Журавле")
	elif stock[0]<Trade.LIMIT:
		stock[0]+=1
		stock[link.STONE]-=2
		route.ingot=0
		route.stones=2
		if not grievances.is_empty():
			grievances[0][2]-=25 if siege.settlement.terms.trade else 15
			if grievances[0][2]<=0:
				grievances.pop_front()
		siege.events.append([siege.clock,"barter",0,p.name,pressure()])
		if not siege.settlement.terms.trade and claim.is_empty() and pressure()==0 and sim.society.factions.rule.leader<0:
			siege.settlement.terms.sign_trade(sim)

func ambush(sim,north,id: int,route: Dictionary,at: Vector2) -> void:
	var link=sim.crossing
	var s=sim.society
	var p: Dictionary=north.people[id]
	for attacker in s.nearby_bodies(at,Vector2.ONE*12):
		if attacker.room>=0 or attacker.point.distance_to(at)>12 or attacker.rival!=null:
			continue
		var group: Dictionary=s.campaigns.duty.get(attacker,{})
		if attacker.role!="Бандит" and (group.get("kind") not in ["intercept","sabotage"] or group.get("back",false)):
			continue
		if not F.clear_path(s,attacker.point,at) or attacker.strength()<=p.cultivation.absorption():
			continue
		if group.get("kind")=="sabotage":
			group.success=true
			s.campaigns.recall(s,group,"return")
			link.siege.events.append([link.siege.clock,"violation",0,group.side,id])
			sim.record_world_event("Багровая Звезда нарушила мир. Нападение на делегацию · "+p.name)
		route.ambushed=true
		var aid: int=s.all_people.find(attacker)
		link.border.start(sim,north,Vector2i(aid,id),"sect" if not group.is_empty() else "civilian",false)
		if route.delegation=="trade":
			attacker.wares[0]+=route.get("ingot",0)
			attacker.wares[link.STONE]+=route.get("stones",0)
			route.ingot=0
			route.stones=0
			incident(sim,"raid",55,attacker.person_name+" ограбил перевозчика "+p.name)
		else:
			link.border.hit_north(sim,north,link,id,attacker.strength(),attacker.point,at,aid)
			if p.life.death_day>=0:
				incident(sim,"envoy",THRESHOLD,attacker.person_name+" убил посланника "+p.name)
		if p.life.death_day<0:
			link.turn_back(id,north.day)
		return

func tick(sim,north,new_day: bool) -> bool:
	var link=sim.crossing
	var now: float=link.siege.clock
	var day := floori(now)
	if peace_day<0:
		return false
	if new_day:
		decay(day)
	for id in link.passages.keys():
		var route: Dictionary=link.passages[id]
		if not route.has("delegation") or route.has("withdraw") or now>=route.back or route.arrived<peace_day:
			continue
		var age: float=now-route.arrived-link.Routes.MARCH
		if age<0:
			continue
		var at: Vector2=link.guest_point(id,now)
		if not route.has("ambushed"):
			ambush(sim,north,id,route,at)
		if not route.has("ambushed") and not route.has("heard") and at.distance_to(link.siege.vault)<=6:
			audience(sim,north,north.people[id],route)
	if can_declare(day) and pressure()>=THRESHOLD:
		declare(sim,false)
		return sim.relations.hostile(Town.REGION,Land.ID)
	return false

func save_state() -> Dictionary:
	return {"peace_day":peace_day,"next_envoy":next_envoy,"next_trade":next_trade,"baseline":baseline.duplicate(),"claim":claim,"grievances":grievances.duplicate(true)}

func restore(data: Variant,day: int) -> bool:
	if not data is Dictionary or not data.get("claim") is String or not data.get("grievances") is Array:
		return false
	for k in ["peace_day","next_envoy","next_trade"]:
		if not data.get(k) is int or data[k]<(-1 if k=="peace_day" else 0):
			return false
	if data.peace_day>day or not data.get("baseline") is Array or data.baseline.size()!=2 or data.baseline.any(func(n):return not n is int or n<0):
		return false
	var previous: int=data.peace_day
	for g in data.grievances:
		if not g is Array or g.size()!=3 or not g[0] is int or g[0]<previous or g[0]>day or not REASONS.has(g[1]) or not g[2] is int or g[2]<=0 or g[2]>THRESHOLD:
			return false
		previous=g[0]
	for k in save_state():
		set(k,data[k].duplicate(true) if data[k] is Array else data[k])
	return true
