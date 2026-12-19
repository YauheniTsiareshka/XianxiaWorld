extends RefCounted

const C = preload("res://cultivation_state.gd")
const R = preload("res://town_resident.gd")
const Sense = preload("res://spirit_sense.gd")
const Factions = preload("res://regional_factions.gd")
const Land = preload("res://winter_land.gd")
const Town = preload("res://region17_town.gd")
signal journey(side: int,id: int,outcome: String,fought: bool)
signal clash(key: Vector2i,role: String,winter: bool)
signal casualty(side: int,id: int)
signal victory(crane_id: int,winter_id: int,winner: int)

const HERO := -1
const CRANE := 0
const WINTER := 1
const RANGE := 14.0
const INTERVAL := 1.5
const BREAK_CONTACT := 12.0
const EMPTY := {"arrived":0,"home":0,"fought":0,"home_after_fight":0,"dead":0,"lost":0,"retreated":0,"combat_deaths":0}
var totals := [EMPTY.duplicate(),EMPTY.duplicate()]
var abroad := [{},{}]
var stats := {"clashes":0,"in_winter":0,"guard":0,"sect":0,"civilian":0,"hero":0,"veiled":0,"deaths":0}
# Contact keys pair a Crane resident index (or HERO) and a winter resident index.
var losses := [0,0]
var contacts := {}
var hidden := [{},{}]
var next_check := 0.0
var response := preload("res://border_response.gd").new()

func enter(side: int,id: int) -> void:
	totals[side].arrived+=1
	abroad[side][id]={"fought":false,"retreat":false}
	journey.emit(side,id,"arrived",false)

func finish(side: int,id: int,outcome: String) -> void:
	if not abroad[side].has(id):
		return
	var trip: Dictionary=abroad[side][id]
	if outcome=="home" and trip.fought:
		totals[side].home_after_fight+=1
	totals[side][outcome]+=1
	journey.emit(side,id,outcome,trip.fought)
	abroad[side].erase(id)

func held(side: int,id: int) -> bool:
	return abroad[side].has(id) and abroad[side][id].has("captive")

func retreating(side: int,id: int) -> bool:
	return abroad[side].has(id) and abroad[side][id].retreat

func retreat(side: int,id: int,now: float) -> void:
	hidden[side][id]=now+60.0
	if abroad[side].has(id) and not retreating(side,id):
		abroad[side][id].retreat=true
		totals[side].retreated+=1

static func power(c: C) -> float:
	if c==null:
		return 0.0
	return (c.attack()+c.absorption())*sqrt(maxf(1.0,c.qi+c.hp))

static func role_of(p: R) -> String:
	if p.paid_guard or p.office in [&"guard",&"lord"]:
		return "guard"
	return "sect" if Town.Roster.sect_id(p.faction)>=0 else "civilian"

static func north_role(p: Dictionary) -> String:
	if p.role in ["Стражник","Дозорный","Лорд"]:
		return "guard"
	return "sect" if p.role in ["Ученик","Глава","Старейшина"] else "civilian"

static func temper(p: R) -> int:
	if "Осторожн" in p.personality or "Терпелив" in p.personality:
		return -1
	if "упорн" in p.personality or "Жадн" in p.personality or p.role=="Бандит":
		return 1
	return 0

static func willing(role: String, nature: int, strength: float, enemy: float, valuable: bool) -> bool:
	if role=="guard":
		return true
	if role=="sect":
		return strength>=enemy*0.9
	var threshold := 1.75 if nature<0 else (0.95 if nature>0 else 1.3)
	return (valuable or nature>0) and strength>=enemy*threshold

static func valuable(c: C) -> bool:
	for amount in c.pills:
		if amount>0:
			return true
	return c.gear.active_count>0 or c.rank>=10

func veil(side: int,id: int,c: C,now: float) -> int:
	if hidden[side].get(id,0.0)>now:
		return Sense.power(c)+1
	return Sense.concealment(c)

static func identifies(c: C,from: Vector2,point: Vector2,cover: int,guard: bool) -> bool:
	return Sense.detects(c,from,point,cover) or (guard and cover==0 and from.distance_squared_to(point)<=Sense.CLOSE_RANGE*Sense.CLOSE_RANGE)

func tick(sim,north,link) -> void:
	if sim.elapsed<next_check:
		return
	next_check=sim.elapsed+INTERVAL
	for key in contacts.keys():
		if sim.elapsed-contacts[key].seen>BREAK_CONTACT:
			contacts.erase(key)
	for table in hidden:
		for id in table.keys():
			if table[id]<=sim.elapsed:
				table.erase(id)
	link.siege.clock=sim.elapsed/sim.SECONDS_PER_DAY
	var war: bool=link.siege.settlement.update(sim,north)
	response.tick(sim,north,war)
	if not war:
		contacts.clear()
		link.siege.update(sim,north,false)
		return
	var date: float=sim.elapsed/sim.SECONDS_PER_DAY
	var member: bool=sim.society.factions.hero!=Factions.NONE and sim.hero.hp>0 and sim.current_cave()<0
	var used := [{},{}]
	var northbound := []
	for id in link.visitors:
		var r: R=sim.society.all_people[id]
		if r.alive and r.task==link.VISIT and not retreating(CRANE,id):
			northbound.append(id)
	var hero_north: bool=member and north.land.contains(sim.hero_point)
	if hero_north:
		northbound.append(HERO)
	# At home only check the spatial cells around actual foreign guests.
	for nid in link.explorers.keys():
		if not abroad[WINTER].has(nid) or retreating(WINTER,nid):
			continue
		var point: Vector2=link.guest_point(nid,date)
		if north.land.contains(point):
			continue
		if member and not hero_north:
			meet(sim,north,link,HERO,nid,point,false,used)
		var nearby: Array=sim.society.nearby_bodies(point,Vector2.ONE*RANGE)
		if not response.duty.is_empty():
			var team := []
			for p: R in nearby:
				if p.task in [response.WATCH,response.SWEEP] and p.point.distance_to(point)<=RANGE and Factions.clear_path(sim.society,p.point,point):
					team.append(p)
			team.sort_custom(func(a,b): return a.strength()>b.strength())
			for p: R in team:
				if used[WINTER].has(nid) or retreating(WINTER,nid):
					break
				meet(sim,north,link,sim.society.all_people.find(p),nid,point,false,used,team)
		for p: R in nearby:
			if used[WINTER].has(nid) or retreating(WINTER,nid):
				break
			if p.room>=0 or (p.cultivation==null and not p.paid_guard):
				continue
			meet(sim,north,link,sim.society.all_people.find(p),nid,point,false,used)
	for id in link.explorers:
		if retreating(WINTER,id) and not held(WINTER,id):
			# Resume the normal homeward leg at the northern end of the ring.
			link.turn_back(id,north.day)
	link.siege.update(sim,north,war)
	if northbound.is_empty():
		return
	for p in north.people:
		if p.life.death_day>=0:
			continue
		var point: Vector2=north.position(p,date)
		for id in northbound:
			if used[WINTER].has(p.id):
				break
			if used[CRANE].has(id) or retreating(CRANE,id):
				continue
			meet(sim,north,link,id,p.id,point,true,used)

func meet(sim,north,link,id: int,nid: int,b: Vector2,winter: bool,used: Array,team: Array=[]) -> void:
	if used[CRANE].has(id) or used[WINTER].has(nid):
		return
	var r: R=null if id==HERO else sim.society.all_people[id]
	var a: Vector2=sim.hero_point if r==null else r.point
	if a.distance_squared_to(b)>RANGE*RANGE or (r!=null and not r.alive):
		return
	var p: Dictionary=north.people[nid]
	var c: C=sim.hero if r==null else r.cultivation
	var w: C=p.cultivation
	if w.hp<=0 or (c!=null and c.hp<=0) or not Factions.clear_path(sim.society,a,b):
		return
	var role := "hero" if r==null else role_of(r)
	var local := north_role(p)
	var key := Vector2i(id,nid)
	var now: float=sim.elapsed
	var active: bool=contacts.has(key) and contacts[key].fighting
	var cw := veil(CRANE,id,c,now)
	var ww := veil(WINTER,nid,w,now)
	var seen := identifies(w,b,a,cw,local=="guard") or (id==HERO and active)
	var spotted := identifies(c,a,b,ww,role=="guard")
	if not contacts.has(key):
		contacts[key]={"seen":now,"fighting":false}
		if (not seen and cw>0) or (not spotted and ww>0):
			stats.veiled+=1
	contacts[key].seen=now
	if not seen and not spotted:
		return
	var strength := power(c)
	var rival := power(w)
	var support := []
	for ally: R in team:
		if ally==r or not ally.alive or not identifies(ally.cultivation,ally.point,b,ww,true):
			continue
		var ally_id: int=sim.society.all_people.find(ally)
		if not used[CRANE].has(ally_id):
			strength+=power(ally.cultivation)
			support.append(ally_id)
	var ties=sim.society.ties
	var foreign: int=ties.north(nid)
	var first := r!=null and spotted and willing(role,temper(r),strength,rival,valuable(w) or response.wanted.has(nid))
	var second := seen and willing(local,nid%3-1,rival,strength,(sim.silver if r==null else r.silver)>=150 or (c!=null and valuable(c)))
	# Blood feuds survive a truce, but only affect combat when the border
	# is open to hostilities. They do not issue declarations of war.
	if r!=null and spotted and ties.hostile(id,foreign) and strength>=rival*0.72:
		first=true
	if seen and ties.hostile(foreign,id) and rival>=strength*0.72:
		second=true
	if not active:
		if r!=null and role!="guard" and spotted and strength<rival*0.72:
			retreat(CRANE,id,now)
		if local!="guard" and seen and rival<strength*0.72:
			retreat(WINTER,nid,now)
			if not team.is_empty():
				response.counts.repelled+=1 # Decision to retreat, even if killed in this exchange.
		if not first and not second:
			return
		var initiator := role if first and (not second or strength>rival) else local
		start(sim,north,key,initiator,winter)
	used[CRANE][id]=true
	used[WINTER][nid]=true
	# One exchange per pulse. The hero always controls their own attack.
	var north_first := second and (not first or rival>=strength)
	if north_first:
		strike_south(sim,north,link,r,p,id,nid,a,b,ww,winter)
	if r!=null and r.alive and (first or active or seen) and (spotted or second):
		var damage := c.attack() if c!=null else r.strength()
		r.show_strike(b,now)
		strike_north(sim,north,link,p,c,id,damage,a,b)
		for other in support:
			if p.life.death_day>=0:
				break
			var ally: R=sim.society.all_people[other]
			used[CRANE][other]=true
			ally.show_strike(b,now)
			strike_north(sim,north,link,p,ally.cultivation,other,ally.strength(),ally.point,b)
	if not north_first and p.life.death_day<0 and (seen or first):
		strike_south(sim,north,link,r,p,id,nid,a,b,ww,winter)
	if r!=null and r.alive and role!="guard" and c!=null and (c.injured or c.qi<0.25*c.max_qi() or (winter and r.point.distance_to(a)>0.1)):
		retreat(CRANE,id,now)
	if p.life.death_day<0 and local!="guard" and (w.injured or w.qi<0.25*w.max_qi()):
		if not team.is_empty() and not retreating(WINTER,nid):
			response.counts.repelled+=1
		retreat(WINTER,nid,now)
	# Only a defeated visitor can surrender. No capture on a mere sighting,
	# and a dead defender cannot take a prisoner.
	if r!=null and r.alive and p.life.death_day<0 and c!=null:
		if winter and retreating(CRANE,id) and (c.injured or c.qi<0.25*c.max_qi()) and rival>strength:
			link.siege.settlement.terms.capture(sim,CRANE,id,r.point)
		elif not winter and retreating(WINTER,nid) and (w.injured or w.qi<0.25*w.max_qi()) and strength>rival:
			link.siege.settlement.terms.capture(sim,WINTER,nid,b)

# Border encounters resolve a whole volley in the combat pulse. Every
# artifact spends its own qi and is mitigated as an independent attack.
static func volley(c: C,now: float,distance: float) -> Array:
	const Gear = C.Equipment
	var shots := []
	if c==null or c.gear.active_count==0 or c.gear.ready_at>now or distance>Gear.REACH or c.breaking_through() or c.hp<=0:
		return shots
	for item in Gear.ACTIVE:
		for copy in c.gear.worn[item]:
			if c.qi>=Gear.QI[item]:
				c.qi-=Gear.QI[item]
				shots.append(Gear.POWER[item])
	if not shots.is_empty():
		c.gear.ready_at=now+Gear.RECOVERY
	return shots

func strike_north(sim,north,link,p: Dictionary,c: C,id: int,damage: float,a: Vector2,b: Vector2) -> void:
	hit_north(sim,north,link,p.id,damage,a,b,id)
	if p.life.death_day>=0:
		return
	for shot in volley(c,sim.elapsed,a.distance_to(b)):
		sim.record_combat_visual(a,b,&"pulse",0.0)
		hit_north(sim,north,link,p.id,shot,a,b,id)
		if p.life.death_day>=0:
			break

func strike_south(sim,north,link,r: R,p: Dictionary,id: int,nid: int,a: Vector2,b: Vector2,ww: int,winter: bool) -> void:
	var w: C=p.cultivation
	sim.record_combat_visual(b,a,&"slash",0.0)
	hit_south(sim,north,link,r,p,id,nid,a,b,ww,winter,w.attack())
	if (r==null and sim.hero.hp<=0) or (r!=null and not r.alive):
		return
	for shot in volley(w,sim.elapsed,b.distance_to(a)):
		sim.record_combat_visual(b,a,&"pulse",0.0)
		hit_south(sim,north,link,r,p,id,nid,a,b,ww,winter,shot)
		if (r==null and sim.hero.hp<=0) or (r!=null and not r.alive):
			break

func hit_south(sim,north,link,r: R,p: Dictionary,id: int,nid: int,a: Vector2,b: Vector2,ww: int,winter: bool,damage: float) -> void:
	var center: Vector2=link.palace if winter else link.RUIN
	var hit := maxf(1.0,damage-link.control.cover(int(winter),CRANE,a.distance_to(center)))
	if r==null:
		var before: int=sim.society.remains.size()
		sim.receive_region_hit(hit,b,false,false,p.name)
		if sim.society.remains.size()>before:
			response.loot.seize(sim.society,nid,sim.society.remains[before])
			if winter:
				response.loot.home(north,p)
			else:
				response.incident(sim.society,nid,a,b,ww)
	else:
		var defending: bool=r.task in [response.WATCH,response.SWEEP] or link.visitors.get(id,{}).has("school")
		var body: Dictionary=sim.society.damage_person(r,hit,false,false,p.name,b)
		if not r.alive:
			var s=sim.society
			for witness: R in s.nearby_bodies(a,Vector2.ONE*RANGE):
				if witness.room<0 and witness.point.distance_to(a)<=RANGE and witness.point.distance_to(b)<=RANGE and s.ties.close(s,witness.social_id,id) and Factions.clear_path(s,witness.point,b) and Factions.clear_path(s,witness.point,a) and identifies(witness.cultivation,witness.point,b,ww,witness.paid_guard):
					s.ties.avenge(s,witness.social_id,s.ties.north(nid),r.person_name,witness.person_name,p.name)
			link.siege.drop(CRANE,id,body)
			response.loot.seize(sim.society,nid,body)
			if winter:
				response.loot.home(north,p)
			else:
				response.incident(sim.society,nid,a,b,ww)
			response.counts.watch_losses+=int(defending)
			if link.visitors.get(id,{}).has("school"):
				link.campaign.overdue.append([north.day+6,link.visitors[id].school])
			victory.emit(id,nid,WINTER)
			death(CRANE,id)
			link.visitors.erase(id)

func start(sim,north,key: Vector2i,role: String,winter: bool) -> void:
	contacts[key]={"seen":sim.elapsed,"fighting":true}
	stats.clashes+=1
	stats[role]+=1
	stats.in_winter+=int(winter)
	clash.emit(key,role,winter)
	for side in 2:
		var id := key[side]
		if abroad[side].has(id) and not abroad[side][id].fought:
			abroad[side][id].fought=true
			totals[side].fought+=1
	var name: String="Герой" if key.x==HERO else sim.society.all_people[key.x].person_name
	sim.record_world_event("Стычка в %s · %s и %s" % ["Вечной Зиме" if winter else "Области Журавля",name,north.people[key.y].name])

func identified(sim,p: Dictionary,point: Vector2) -> bool:
	var key := Vector2i(HERO,p.id)
	return Sense.detects(sim.hero,sim.hero_point,point,veil(WINTER,p.id,p.cultivation,sim.elapsed)) or (
		contacts.has(key) and contacts[key].fighting and sim.elapsed-contacts[key].seen<=BREAK_CONTACT and sim.hero_point.distance_to(point)<=RANGE)

func hostile(sim,p: Dictionary,point: Vector2) -> bool:
	return not held(WINTER,p.id) and sim.society.factions.hero!=Factions.NONE and sim.relations.hostile(Town.REGION,Land.ID) and p.life.death_day<0 and identified(sim,p,point)

func hero_damage(sim,north,id: int,amount: float) -> String:
	var p: Dictionary=north.people[id]
	var point: Vector2=north.position(p,sim.elapsed/sim.SECONDS_PER_DAY)
	if not hostile(sim,p,point) or not Factions.clear_path(sim.society,sim.hero_point,point):
		return ""
	var key := Vector2i(HERO,id)
	if not contacts.has(key) or not contacts[key].fighting:
		start(sim,north,key,"hero",north.land.contains(point))
	contacts[key].seen=sim.elapsed
	var c: C=p.cultivation
	var before := Vector2(c.qi,c.hp)
	hit_north(sim,north,north.crossing,id,amount,sim.hero_point,point)
	if p.life.death_day>=0:
		return sim.record_outdoor_victory(p.name,c.rank,sim.DUEL_KNOWLEDGE)
	return "%s · −%s" % [p.name,sim.damage_text(before-Vector2(c.qi,c.hp))]

func death(side: int,id: int) -> void:
	stats.deaths+=1
	losses[side]+=1
	casualty.emit(side,id)
	if abroad[side].has(id):
		totals[side].combat_deaths+=1
		finish(side,id,"dead")

func hit_north(sim,north,link,id: int,damage: float,source: Vector2,point: Vector2,killer:=HERO) -> void:
	var p: Dictionary=north.people[id]
	var c: C=p.cultivation
	var index := int(north.land.contains(point))
	var center: Vector2=link.palace if index else link.RUIN
	var losses := c.take_qi_damage(maxf(1,damage-c.absorption()-link.control.cover(index,WINTER,point.distance_to(center))))
	if losses.x>0:
		sim.record_combat_visual(source,point,&"qi_impact",losses.x)
	if losses.y>0:
		sim.record_combat_visual(source,point,&"impact",losses.y)
		c.injury.after_hit(c.hp,c.max_hp())
	if c.hp<=0:
		var s=sim.society
		var ties=s.ties
		var dead: int=ties.north(id)
		for witness in north.people:
			if witness.life.death_day>=0 or held(WINTER,witness.id) or ties.score(ties.north(witness.id),dead)<ties.FRIEND:
				continue
			var at: Vector2=north.position(witness,sim.elapsed/sim.SECONDS_PER_DAY)
			if at.distance_to(point)>RANGE or at.distance_to(source)>RANGE or not Factions.clear_path(s,at,source) or not Factions.clear_path(s,at,point):
				continue
			var enemy: C=sim.hero if killer==HERO else s.all_people[killer].cultivation
			if identifies(witness.cultivation,at,source,veil(CRANE,killer,enemy,sim.elapsed),false):
				ties.avenge(s,ties.north(witness.id),killer,p.name,witness.name)
		ties.retire(s,dead,false)
		response.reward(sim,id,killer)
		var body := response.loot.release(sim.society,p,point)
		link.siege.drop(WINTER,id,body)
		if sim.society.has_loot(body):
			var spoils: Dictionary=sim.society.take_remains_loot(sim.society.remains.rfind(body))
			if killer==HERO:
				sim.credit_border_loot(spoils)
			else:
				sim.society.credit_loot(sim.society.all_people[killer],spoils)
		victory.emit(killer,id,CRANE)
		death(WINTER,id)
		link.explorers.erase(id)
		link.cancelled.erase(id)
		link.passages.erase(id)
		north.kill(p,"стычка",point,s.families.hero_uid() if killer==HERO else s.all_people[killer].uid,s.families.hero_name if killer==HERO else s.all_people[killer].person_name)
		sim.record_world_event(p.name+" погибает в межрегиональной стычке.")

func save_state() -> Dictionary:
	return {"losses":losses.duplicate(),"totals":totals.duplicate(true),"abroad":abroad.duplicate(true),"stats":stats.duplicate(),
		"contacts":contacts.duplicate(true),"hidden":hidden.duplicate(true),"next":next_check,"response":response.save_state()}

func restore(data: Variant,north) -> bool:
	if not data is Dictionary or not data.get("next") is float or not is_finite(data.next) or data.next<0:
		return false
	for k in ["totals","abroad","hidden"]:
		if not data.get(k) is Array or data[k].size()!=2 or not data[k][0] is Dictionary or not data[k][1] is Dictionary:
			return false
	if not data.get("contacts") is Dictionary or not data.get("stats") is Dictionary:
		return false
	for k in stats:
		if not data.stats.get(k) is int or data.stats[k]<0:
			return false
	var counts: Dictionary=data.stats
	if counts.in_winter>counts.clashes or counts.clashes!=counts.civilian+counts.guard+counts.sect+counts.hero:
		return false
	for side in 2:
		var row: Dictionary=data.totals[side]
		for k in EMPTY:
			if not row.get(k) is int or row[k]<0:
				return false
		if row.arrived!=row.home+row.dead+row.lost+data.abroad[side].size() or row.fought>row.arrived or row.home_after_fight>row.fought:
			return false
		if row.retreated>row.arrived or row.combat_deaths>row.dead or row.home_after_fight>row.home:
			return false
		for id in data.abroad[side]:
			var trip: Variant=data.abroad[side][id]
			if not id is int or id<0 or not trip is Dictionary or not trip.get("fought") is bool or not trip.get("retreat") is bool:
				return false
			if trip.has("captive"):
				if not trip.retreat or not trip.captive is int or trip.captive<0 or trip.captive>north.day or not trip.get("price") is int or trip.price<150 or trip.price>900:
					return false
				if not trip.get("prison") is Vector2 or not trip.prison.is_finite() or (side==WINTER and not north.crossing.passages.has(id)):
					return false
			if not (north.crossing.visitors if side==CRANE else north.crossing.explorers).has(id):
				return false
		for id in data.hidden[side]:
			if not id is int or not data.hidden[side][id] is float or not is_finite(data.hidden[side][id]):
				return false
	for id in data.hidden[WINTER]:
		if id<0 or id>=north.people.size():
			return false
	for id in north.crossing.explorers:
		if (not north.crossing.cancelled.has(id) and north.day-north.crossing.explorers[id]>=north.crossing.walk_days(id))!=data.abroad[WINTER].has(id):
			return false
	for key in data.contacts:
		var item: Variant=data.contacts[key]
		if not key is Vector2i or key.x<HERO or key.y<0 or key.y>=north.people.size() or not item is Dictionary or not item.get("seen") is float or not is_finite(item.seen) or not item.get("fighting") is bool:
			return false
	if data.has("response") and not response.restore(data.response,north):
		return false
	if data.has("losses"):
		if not data.losses is Array or data.losses.size()!=2 or data.losses.any(func(n):return not n is int or n<0) or data.losses[0]+data.losses[1]>counts.deaths:
			return false
		losses=data.losses.duplicate()
	totals=data.totals.duplicate(true)
	abroad=data.abroad.duplicate(true)
	stats=data.stats.duplicate()
	contacts=data.contacts.duplicate(true)
	hidden=data.hidden.duplicate(true)
	next_check=data.next
	return true
