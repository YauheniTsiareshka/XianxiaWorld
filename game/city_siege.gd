extends RefCounted

const Town = preload("res://region17_town.gd")
const F = preload("res://regional_factions.gd")
const R = preload("res://town_resident.gd")
const Routes = preload("res://ancient_routes.gd")
const Goods = preload("res://war_spoils.gd")
const NORTH := 1
const SOUTH := 0
const SQUAD := 4
const HOLD := 0.25
const ALERT_RANGE := 360.0
const TARGET := ["Белый Журавль","Северные Врата"]
var clock := 0.0
var vault := Vector2.ZERO
var muster := -1
# Indexed by region of the city under attack, except rosters and cargo.
var alarms := [-1.0,-1.0]
var started := [-1.0,-1.0]
var breach := [-1.0,-1.0]
var cooldown := [0.0,0.0]
var camps := [-1.0,-1.0]
var squads := [{},{}]
var cargo := [{},{}]
var manifests := [{},{}]
var depots := [{},{}]
var events := []
var settlement := preload("res://war_settlement.gd").new()
var stats := {"goods":[0,0],"received":[0,0],"abandoned":[0,0],"warnings":[0,0],"evacuated":[0,0],"camp_visits":[0,0],"raids":[0,0],"stolen":[0,0],"banked":[0,0],"lost":[0,0],"replacements":[0,0]}

# Intelligence is captured once at the target. It travels with the scout.
static func valid_report(report: Variant) -> bool:
	if not report is Dictionary:
		return false
	if report.is_empty():
		return true
	for key in ["value","silver","guards"]:
		if not report.get(key) is int or report[key]<0:
			return false
	return report.get("stores") is Array and report.stores.size()==3 and report.stores.all(func(v):return v is int and v>=0)

static func worth_attacking(report: Dictionary) -> bool:
	return report.is_empty() or report.value>=80+20*report.guards

static func force_size(report: Dictionary,threat: int,available: int) -> int:
	if available<2 or not worth_attacking(report):
		return 0
	var desired := 3 if threat>=21 else 2
	if not report.is_empty() and (report.guards>=2 or report.value>=400):
		desired=4
	if not report.is_empty() and report.value>=1200:
		desired=6
	return mini(available,desired)

func deploy(side: int,date: float,jobs: Dictionary,ids: Array,report: Dictionary) -> void:
	var waves := [[],[],[]]
	for i in ids.size():
		var wave := mini(2,floori(i/2.0))
		waves[wave].append(ids[i])
		jobs[ids[i]].wave=wave
		jobs[ids[i]].company=ids.duplicate()
	events.append([date,"expedition",1-side,waves,report.duplicate(true)])

# The second unit covers the vanguard. Reserves approach last and join
# the fight before the common withdrawal signal at age 2.
static func progress(age: float,wave: int) -> float:
	return clampf(minf(age-wave*0.35,3.0-age),0.0,1.0)

static func march_city(age: float,ring: Vector2,gate: Vector2,goal: Vector2,scout: bool) -> Vector2:
	var t := clampf(minf(age,3.0-age),0,1)
	if scout:
		return ring.lerp(gate.move_toward(ring,65.0),t)
	if t<=0.8:
		return ring.lerp(gate,t/0.8)
	return gate.lerp(goal,(t-0.8)*5.0)

func roster(side: int,school: int,eligible: Array) -> void:
	var members: Array=squads[side].get(school,[])
	var before := members.size()
	members=members.filter(func(id):return id in eligible)
	stats.replacements[side]+=before-members.size()
	for id in eligible:
		if members.size()>=SQUAD:
			break
		if id not in members:
			members.append(id)
	squads[side][school]=members

func reform(sim,north,day: int) -> void:
	if muster==day:
		return
	muster=day
	var s=sim.society
	for school in Town.Roster.sect_ids:
		var team := []
		for p: R in s.living:
			if p.office in [&"disciple",&"elder",&"crimson_pupil",&"crimson_elder",&"crimson_scout"] and F.of(p)==school and p.cultivation!=null and p.cultivation.rank>=10:
				team.append(p)
		team.sort_custom(func(a,b):return a.cultivation.rank>b.cultivation.rank)
		roster(SOUTH,school,team.map(func(p):return s.all_people.find(p)))
	for school in north.land.sites.size():
		if north.land.sites[school].kind!="секта":
			continue
		var team: Array=north.people.filter(func(p):return p.home==school and p.life.death_day<0 and p.role in ["Старейшина","Ученик"])
		team.sort_custom(func(a,b):return a.cultivation.rank>b.cultivation.rank)
		roster(NORTH,school,team.map(func(p):return p.id))

func camp(side: int,job: Dictionary,c,age: float) -> void:
	if age<0 or age>Routes.REST or job.has("camped"):
		return
	if camps[side]<clock:
		events.append([clock,"camp",side])
	camps[side]=clock+8.0
	job.camped=true
	stats.camp_visits[side]+=1
	c.recover_qi(Routes.REST,1.0)

func warn(sim,north,city: int) -> void:
	if alarms[city]<clock:
		started[city]=clock
		stats.warnings[city]+=1
		events.append([clock,"alarm",city])
		sim.record_world_event("Тревога · "+TARGET[city]+" · к городу приближается чужой отряд!")
		if city==SOUTH:
			var response=sim.crossing.border.response
			stats.evacuated[city]+=response.evacuate(sim)
			response.summon_lord(sim)
		else:
			for p in north.people:
				if p.role=="Лорд" and p.home==sim.crossing.GATES and p.life.death_day<0 and not p.cultivation.injured and not north.ecology.trips.has(p.id):
					events.append([clock,"lord",NORTH,p.id,p.name])
				if shelter(p,sim.crossing.GATES):
					stats.evacuated[city]+=1
	alarms[city]=clock+0.5

static func shelter(p: Dictionary,gate: int) -> bool:
	return p.home==gate and p.life.death_day<0 and p.role=="Житель" and p.cultivation.rank<11

func take(sim,north,city: int,attackers: Array,defended: bool) -> void:
	if attackers.size()<2 or defended or clock<cooldown[city] or not settlement.occupied[city].is_empty():
		breach[city]=-1.0
		return
	if breach[city]<0:
		breach[city]=clock
		return
	if clock-breach[city]<HOLD:
		return
	var s=sim.society
	var account: Dictionary=north.accounts[sim.crossing.GATES]
	var balance: int=s.treasuries[0] if city==SOUTH else account.silver
	var amount := floori(balance*0.25)
	var carrier: int=attackers[0]
	var side := 1-city
	if cargo[side].has(carrier):
		return
	var items := Goods.seize(s,north,city,attackers.size()*3)
	if amount==0 and items.is_empty():
		breach[city]=-1.0
		return
	if city==SOUTH:
		s.treasuries[0]-=amount
	else:
		account.silver-=amount
	cargo[side][carrier]=amount
	cooldown[city]=clock+10.0
	breach[city]=-1.0
	stats.raids[city]+=1
	stats.stolen[city]+=amount
	var p=north.people[carrier] if side==NORTH else s.all_people[carrier]
	var who: String=p.name if side==NORTH else p.person_name
	var school: String=north.land.sites[p.home].name if side==NORTH else str(p.faction)
	var worth := Goods.value(items)
	stats.goods[city]+=worth
	var crew: Array=attackers.duplicate()
	var jobs: Dictionary=sim.crossing.campaign.jobs if side==NORTH else sim.crossing.visitors
	for member in jobs.get(carrier,{}).get("company",[]):
		if member not in crew and jobs.has(member) and crew.size()<6:
			crew.append(member)
	manifests[side][carrier]={"school":p.home if side==NORTH else F.of(p),"items":items,"crew":crew}
	settlement.occupy(self,city,manifests[side][carrier].school,school)
	events.append([clock,"raid",city,amount,carrier,who,school,balance,balance-amount,items.duplicate(true)])
	sim.record_world_event("%s · оккупация на %d суток. %s получает дань. %s везёт %d серебра и товары на %d."%[TARGET[city],settlement.OCCUPATION_DAYS,school,who,amount,worth])

func award_crew(side: int,receiver,manifest: Dictionary,total: int) -> void:
	var crew: Array=manifest.get("crew",[])
	if crew.is_empty():
		return
	var points := clampi(floori(total/(10.0*crew.size())),5,100)
	var paid := []
	for id in crew:
		if side==NORTH:
			var member: Dictionary=receiver.people[id]
			if member.life.death_day>=0 or member.home!=manifest.school:
				continue
			member.merits+=points
		else:
			var member: R=receiver.all_people[id]
			if not member.alive or not Town.Roster.sect(F.of(member)):
				continue
			receiver.economy.award(member,points)
		paid.append(id)
	events.append([clock,"merits",1-side,points,paid])
	if side==SOUTH and not paid.is_empty():
		receiver.event_recorded.emit("Добыча из города «%s» доставлена. Участников награждено · %d, по %d заслуг."%[TARGET[NORTH],paid.size(),points])

func issue_trophies(sim,north) -> void:
	var s=sim.society
	for school in depots[SOUTH]:
		var store: Dictionary=depots[SOUTH][school]
		if not Goods.usable(store) or s.economy.books[school].closed:
			continue
		for p: R in s.living:
			if p.task not in [&"sect",&"crimson"] or F.of(p)!=school or p.point.distance_to(Town.Roster.court(school))>36:
				continue
			for item in Goods.teach_and_equip(store,p.cultivation):
				events.append([clock,"issue",NORTH,school,p.person_name,item])
				sim.record_world_event("%s получает трофей · %s."%[p.person_name,item])
			if not Goods.usable(store):
				break
	for school in depots[NORTH]:
		var store: Dictionary=depots[NORTH][school]
		if not Goods.usable(store):
			continue
		for p in north.people:
			if p.home!=school or p.life.death_day>=0 or p.role not in ["Старейшина","Ученик","Глава"] or north.crossing.campaign.jobs.has(p.id) or north.ecology.trips.has(p.id):
				continue
			for item in Goods.teach_and_equip(store,p.cultivation):
				events.append([clock,"issue",SOUTH,school,p.name,item])
				sim.record_world_event("%s получает трофей · %s."%[p.name,item])
			if not Goods.usable(store):
				break

func unload(side: int,id: int,receiver=null) -> int:
	if not cargo[side].has(id):
		return 0
	var amount: int=cargo[side][id]
	var manifest: Dictionary=manifests[side][id]
	var school: int=manifest.school
	var worth := Goods.value(manifest.items)
	if not depots[side].has(school):
		depots[side][school]={}
	var store: Dictionary=depots[side][school]
	Goods.deposit(store,manifest.items)
	if receiver!=null:
		award_crew(side,receiver,manifest,amount+worth)
	if receiver!=null and side==NORTH and store.has("medicines"):
		receiver.accounts[school].pills+=store.medicines[0]
		store.medicines[0]=0
	if receiver!=null and side==SOUTH:
		var book: Dictionary=receiver.economy.books[school]
		for key in ["medicines","herbs","ore"]:
			if not store.has(key):
				continue
			var target: PackedInt32Array=receiver.mines.stock[school] if key=="ore" else (book.herbs if key=="herbs" else book.pills)
			for i in store[key].size():
				target[i]+=store[key][i]
				store[key][i]=0
	cargo[side].erase(id)
	manifests[side].erase(id)
	stats.banked[1-side]+=amount
	stats.received[1-side]+=worth
	events.append([clock,"home",1-side,amount,id,worth,school])
	return amount

func drop(side: int,id: int,body: Dictionary) -> void:
	if not cargo[side].has(id):
		return
	var amount: int=cargo[side][id]
	var items: Array=manifests[side][id].items
	if not body.is_empty():
		body.silver+=amount
		Goods.deposit(body,items)
	stats.abandoned[1-side]+=Goods.value(items)
	manifests[side].erase(id)
	cargo[side].erase(id)
	stats.lost[1-side]+=amount
	events.append([clock,"lost",1-side,amount,id,Goods.value(items)])

# A resident inside a building is excluded from encounters. The same
# resident cannot block looting from behind a wall.
func can_defend(s,p: R) -> bool:
	return p.alive and p.room<0 and (p.paid_guard or p.office in [&"lord",&"guard"]) \
		and p.point.distance_to(vault)<=14 and not p.injury().severity and F.clear_path(s,p.point,vault)

func update(sim,north,war: bool) -> void:
	var link=sim.crossing
	var s=sim.society
	clock=sim.elapsed/sim.SECONDS_PER_DAY
	if not war:
		alarms=[-1.0,-1.0]
		breach=[-1.0,-1.0]
		link.border.response.city_alert=0.0
		return
	reform(sim,north,floori(clock))
	var attackers := [[],[]]
	var north_vault: Vector2=north.land.sites[link.GATES].point
	for id in link.campaign.jobs:
		var job: Dictionary=link.campaign.jobs[id]
		if job.kind=="ward" or not link.passages.has(id) or link.border.retreating(NORTH,id):
			continue
		var p: Dictionary=north.people[id]
		if job.kind!="civil":
			camp(SOUTH,job,p.cultivation,clock-link.passages[id].arrived)
		if job.kind not in ["column","probe"]:
			continue
		var at: Vector2=link.guest_point(id,clock)
		if at.distance_to(Town.NORTH_GATE)<ALERT_RANGE:
			warn(sim,north,SOUTH)
		if job.kind=="column" and at.distance_to(vault)<=6 and not p.cultivation.injured:
			attackers[SOUTH].append(id)
	link.border.response.city_alert=alarms[SOUTH]*s.DAY
	for id in link.visitors:
		var trip: Dictionary=link.visitors[id]
		var p: R=s.all_people[id]
		if p.task!=link.VISIT or not trip.has("school") or link.border.retreating(SOUTH,id):
			continue
		camp(NORTH,trip,p.cultivation,clock-trip.start+Routes.MARCH)
		if trip.mission not in ["scout","column"]:
			continue
		if p.point.distance_to(link.north_gate)<ALERT_RANGE:
			warn(sim,north,NORTH)
		if trip.mission=="column" and p.point.distance_to(north_vault)<=6 and not p.cultivation.injured:
			attackers[NORTH].append(id)
	var defended := [false,false]
	if not attackers[SOUTH].is_empty():
		for p: R in s.nearby_bodies(vault,Vector2.ONE*15):
			if can_defend(s,p):
				defended[SOUTH]=true
		if s.factions.hero>=0 and sim.hero.hp>0 and sim.current_cave()<0 and sim.hero_point.distance_to(vault)<=14 and F.clear_path(s,sim.hero_point,vault):
			defended[SOUTH]=true
	if not attackers[NORTH].is_empty():
		for p in north.people:
			if p.life.death_day<0 and p.role in ["Стражник","Лорд"] and not p.cultivation.injured and north.position(p,clock).distance_to(north_vault)<=14:
				defended[NORTH]=true
	for city in 2:
		take(sim,north,city,attackers[city],defended[city])

func save_state() -> Dictionary:
	return {"settlement":settlement.save_state(),"clock":clock,"muster":muster,"alarms":alarms.duplicate(),"started":started.duplicate(),"breach":breach.duplicate(),
		"cooldown":cooldown.duplicate(),"camps":camps.duplicate(),"squads":squads.duplicate(true),"cargo":cargo.duplicate(true),
		"manifests":manifests.duplicate(true),"depots":depots.duplicate(true),"events":events.duplicate(true),"stats":stats.duplicate(true)}

func restore(data: Variant,north) -> bool:
	if not data is Dictionary or not data.get("clock") is float or not is_finite(data.clock) or not data.get("muster") is int or not data.get("stats") is Dictionary or not data.get("events") is Array:
		return false
	for k in ["alarms","started","breach","cooldown","camps","squads","cargo","depots","manifests"]:
		if not data.get(k) is Array or data[k].size()!=2:
			return false
	for k in stats:
		if not data.stats.get(k) is Array or data.stats[k].size()!=2:
			return false
		for v in data.stats[k]:
			if not v is int or v<0:
				return false
	for side in 2:
		for k in ["alarms","started","breach","cooldown","camps"]:
			if not data[k][side] is float or not is_finite(data[k][side]):
				return false
		if not data.cargo[side] is Dictionary or not data.squads[side] is Dictionary:
			return false
		for school in data.depots[side]:
			if not school is int or (side==SOUTH and not Town.Roster.sect(school)) or (side==NORTH and (school<0 or school>=north.land.sites.size() or north.land.sites[school].kind!="секта")):
				return false
		if not data.manifests[side] is Dictionary or data.manifests[side].size()!=data.cargo[side].size() or not data.depots[side] is Dictionary:
			return false
		for school in data.depots[side]:
			var store:Variant = data.depots[side][school]
			if not store is Dictionary:
				return false
			store = R.Cultivation.expand_loot(store)
			for key in store:
				if not Goods.SIZES.has(key) or not Goods.Mines.valid(store[key],Goods.SIZES[key]):
					return false
		var carried := 0
		var remaining := 0
		for id in data.cargo[side]:
			var amount: Variant=data.cargo[side][id]
			if not id is int or id<0 or not amount is int or amount<0 or not (north.crossing.explorers if side==NORTH else north.crossing.visitors).has(id):
				return false
			var m: Variant=data.manifests[side].get(id)
			if not m is Dictionary or not m.get("items") is Array or not m.get("school") is int or (amount==0 and m.items.is_empty()):
				return false
			if (side==NORTH and m.school!=north.people[id].home) or (side==SOUTH and m.school!=north.crossing.visitors[id].get("school")):
				return false
			if not m.get("crew",[id]) is Array or m.get("crew",[id]).size()>6 or id not in m.get("crew",[id]):
				return false
			var seen := {}
			for soldier in m.get("crew",[id]):
				if not soldier is int or soldier<0 or seen.has(soldier) or (side==NORTH and soldier>=north.people.size()):
					return false
				seen[soldier]=true
			for item in m.items:
				if not Goods.valid(item):
					return false
			carried+=Goods.value(m.items)
			remaining+=amount
		if carried+data.stats.received[1-side]+data.stats.abandoned[1-side]!=data.stats.goods[1-side]:
			return false
		if remaining+data.stats.banked[1-side]+data.stats.lost[1-side]!=data.stats.stolen[1-side]:
			return false
		for ids in data.squads[side].values():
			if not ids is Array or ids.size()>SQUAD:
				return false
			for id in ids:
				if not id is int or id<0 or (side==NORTH and id>=north.people.size()):
					return false
	if data.has("settlement") and not settlement.restore(data.settlement,north,data.clock):
		return false
	for key in save_state():
		if key=="settlement":
			continue
		var v: Variant=data[key]
		set(key,v.duplicate(true) if v is Dictionary or v is Array else v)
	for side in 2:
		for school in depots[side]:
			depots[side][school] = R.Cultivation.expand_loot(depots[side][school])
	return true
