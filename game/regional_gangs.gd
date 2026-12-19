extends RefCounted
const Traveller=preload("res://traveller_state.gd")

const Domains=preload("res://regional_domains.gd")
const Settlements=preload("res://regional_settlements.gd")
const C=preload("res://cultivation_state.gd")
const SIZE:=12
const PHASES:=["camp","march","return","ambush"]
var next_id:=1
var stats:={"ambushes":0,"intercepted":0,"retreated":0,"joined":0,"raids":0,"won":0,"loot":0,"wounded":0,"deaths":0,"old_age":0,
	"left":0,"leaders":0,"disbanded":0,"healed":0,"trained":0,"crane_left":0}

func join(migration,id: int,m: Dictionary) -> void:
	var groups: Array=migration.bands[id]
	var band: Dictionary={}
	for g in groups:
		if g.fort and g.wall and g.phase=="camp" and g.supplies>=2 and g.members.size()<mini(Domains.UNION_LIMIT,12+6*g.wall):
			g.supplies-=2
			migration.realms.stats.recruits+=1
			band=g
			break
	for g in groups:
		if not band.is_empty():break
		if g.members.size()<SIZE and g.phase=="camp" and not g.fort:
			band=g
			break
	if band.is_empty():
		var origin: Vector2=migration.centers[id]*1000.0
		var point:=origin
		for i in 32:
			var candidate:=origin+Vector2.from_angle(next_id*2.4+i)*(800+i*95)
			if migration.growth.inside(id,candidate,20):
				point=candidate
				break
		band={"id":next_id,"point":point,"members":[],"leader":0,"phase":"camp","due":migration.day+3,
			"supplies":0,"target":-1,"spoils":0,"distance":1,"wins":0}
		band.merge(Domains.camp_fields())
		next_id+=1
		groups.append(band)
	var p:=m.duplicate(true)
	p.joined=migration.day
	p.wound=0
	p.practice=0
	band.members.append(p)
	stats.joined+=1
	elect(band)

func elect(g: Dictionary) -> void:
	var best:=0
	var score:=-1
	for p in g.members:
		var strength: int=p.rank*2+int(g.leader==p.key)
		if strength>score:
			score=strength
			best=p.key
			g.leader_name=p.name
	if g.leader!=0 and best!=0 and g.leader!=best: stats.leaders+=1
	g.leader=best

func rise(p: Dictionary,day:int,duration:=0.18) -> bool:
	var start:int=p.rank
	if not Traveller.practice(p,day,duration):return false
	p.practice+=1
	stats.trained+=p.rank-start
	return true

func daily(sim,migration,id: int) -> void:
	var groups: Array=migration.bands[id]
	var day: int=migration.day
	if day%2==0:migration.domains.combine(sim,id,groups)
	for g in groups.duplicate():
		for i in range(g.members.size()-1,-1,-1):
			var p: Dictionary=g.members[i]
			if not Traveller.age(p,day):
				migration.release_companions(sim,id,p,g.point)
				g.members.remove_at(i)
				stats.old_age+=1
				continue
			elif p.wound>0 and day>=p.wound:
				p.wound=0
				stats.healed+=1
			if p.wound==0 and g.phase=="camp":
				var shop=migration.market(sim,id)
				shop.begin_day(day)
				if not shop.broker.is_empty() and g.supplies>g.members.size() and shop.pay(p,30):
					g.supplies-=1
					shop.state.bulk+=1
					shop.record(day,p,"Сбыт добычи",30)
				if shop.habitat!=null and shop.habitat.explore(p,g.point,day):continue
				shop.turn(p,day,g.point,false,true)
			if p.wound==0 and g.phase=="camp" and not rise(p,day,0.18 if g.supplies>=g.members.size() else 0.06):
				migration.release_companions(sim,id,p,g.point)
				g.members.remove_at(i)
				stats.deaths+=1
		elect(g)
		if g.phase=="camp":
			at_camp(sim,migration,id,g,day)
		elif g.due<=day:
			if g.phase=="ambush":
				if day>=g.due+5:
					g.phase="return"
					g.due=day+g.distance
			elif g.phase=="march":
				raid(sim,migration,id,g,day)
			else:
				g.phase="camp"
				g.target=-1
				g.supplies+=g.spoils
				g.spoils=0
				g.due=day+4
		if g.members.is_empty():
			if g.fort:migration.domains.stats.lost_forts+=1
			groups.erase(g)
			stats.disbanded+=1
		else: elect(g)
	migration.domains.control(sim,id,groups,day)

func at_camp(sim,migration,id: int,g: Dictionary,day: int) -> void:
	if g.members.is_empty():return
	migration.domains.forge(sim,id,g,day)
	if day%3==g.id%3:
		var reserve:=mini(g.supplies,15) if g.fort and g.garrison and g.wins>=2 else 0
		var fed: bool=g.supplies-reserve>=g.members.size()
		g.supplies=maxi(reserve,g.supplies-g.members.size())
		for p in g.members:
			if p.wound>0:
				if fed:p.wound=maxi(day+1,p.wound-2)
		# A poor camp or a hard winter makes a roof and a job attractive.
		for i in range(g.members.size()-1,-1,-1):
			var p: Dictionary=g.members[i]
			if g.garrison>=g.members.size()-2 or p.joined+9>day or p.wound>0 or (fed and g.members.size()>2 and posmod(hash([p.key,day]),4)!=0):continue
			if migration.accept(sim,id,p):
				g.members.remove_at(i)
				stats.left+=1
				migration.settled[id]+=1
				if id==migration.SANDS and p.origin==migration.NORTH:
					migration.north_settled+=1
			break
	if day<g.due or day<=g.watch or g.members.size()<3:return
	var ready:=0
	var power:=0
	for p in g.members:
		if p.wound==0:
			ready+=1
			power+=1+floori(p.rank/3.0)
	if ready-g.garrison<3:return
	power+=Domains.bonus(g)-g.garrison
	var villages: Array=migration.growth.areas[id].villages
	var best:=-INF
	var target:=-1
	for i in villages.size():
		var v: Dictionary=villages[i]
		if migration.realms.Front.protected_by_lord(g,villages,v):continue
		if v.owner or v.unsafe>day or v.stock<5 or (v.freed>0 and day-v.freed<10):continue
		var value: float=v.stock-4*v.guard-v.point.distance_to(g.point)/2000.0
		if g.fort and not v.city and power>=Domains.defense(v)-3:value+=150
		if g.patron_id and v.patron:value+=30
		if value>best:
			best=value
			target=i
	var destination: Vector2=migration.centers[id]*1000.0
	if target>=0:destination=villages[target].point
	elif sim.provinces.has(id):destination=sim.provinces[id].land.sites[g.id%3].point
	g.target=target
	g.distance=maxi(1,ceili(g.point.distance_to(destination)/3000.0))
	g.phase="march"
	if target>=0:
		var v: Dictionary=villages[target]
		if power<Domains.defense(v)-(3 if g.fort else 0) or (power<10 and v.next<=day+g.distance+3):
			g.phase="ambush"
	elif power<8:
		g.phase="camp"
		g.due=day+2
		return
	g.due=day+g.distance

# Intercept only a shipment the hub actually needs, never a second copy.
func intercept(sim,id: int,v: Dictionary,amount: int) -> bool:
	return ambush(sim,id,v,amount,3+v.guard)>0

func ambush(sim,id:int,v:Dictionary,amount:int,strength:int) -> int:
	var migration=sim.migration
	var day: int=migration.day
	for g in migration.bands[id]:
		if migration.realms.Front.protected_by_lord(g,migration.growth.areas[id].villages,v):continue
		if v.owner or g.phase!="ambush" or day<g.due or migration.growth.areas[id].villages[g.target]!=v:continue
		stats.ambushes+=1
		var taken:=fight(g,day,strength,amount,sim,id)
		if taken>0:stats.intercepted+=1
		return taken
	return 0

func raid(sim,migration,id: int,g: Dictionary,day: int) -> void:
	var victim: Dictionary={}
	var store: Dictionary={}
	var product:=0
	var guard:=0
	if g.target>=0:
		victim=migration.growth.areas[id].villages[g.target]
		if victim.owner or victim.unsafe>day or migration.realms.Front.protected_by_lord(g,migration.growth.areas[id].villages,victim):
			g.phase="return"
			g.due=day+g.distance
			return
		guard=Domains.defense(victim)
	elif sim.provinces.has(id):
		var area=sim.provinces[id]
		store=area.accounts[g.id%3]
		product=store.stock.find(store.stock.max())
		for p in area.people:
			if p.home==g.id%3 and p.role=="Стражник" and p.life.death_day<0 and not p.cultivation.injured:
				guard+=3
		guard+=4
	else:
		store=sim.distant.areas[id]
		product=store.product
		guard=6+mini(10,store.pupils/16)
	var available: int=victim.stock if not victim.is_empty() else store.stock[product]
	var taken:=fight(g,day,guard,available,sim,id)
	if not victim.is_empty():
		victim.stock-=taken
		if taken>0:
			if g.patron_id:
				migration.crowns.trace(migration,g.patron_id,2)
				migration.realms.event(sim,id,"proxy_raids","Шайка №%d при поддержке бывшего главаря ограбила «%s»."%[g.id,victim.name])
			victim.unsafe=day+3
			migration.domains.take(sim,id,g,victim,day)
	else:
		store.stock[product]-=taken

func fight(g: Dictionary,day: int,guard: int,available: int,sim=null,id:=-1) -> int:
	var strength:=Domains.bonus(g)
	var posted:int=g.garrison
	var fighters:=[]
	for p in g.members:
		if p.wound==0:
			if posted>0:
				posted-=1
				continue
			strength+=1+floori(p.rank/3.0)
			fighters.append(p)
	g.phase="return"
	g.due=day+g.distance
	if fighters.size()<3 or available<=0 or strength+4<guard:
		stats.retreated+=1
		return 0
	stats.raids+=1
	var win:=strength+posmod(hash([day,g.id]),10)>=guard+4
	if win:
		g.spoils=mini(fighters.size()*3,available)
		if g.spoils>0:
			stats.loot+=g.spoils
			stats.won+=1
			g.wins+=1
	for p in fighters:
		var roll:=posmod(hash([day,g.id,p.key]),100)
		if roll<(2 if win else 12):
			if sim!=null:sim.migration.release_companions(sim,id,p,g.point,true)
			g.members.erase(p)
			stats.deaths+=1
		elif roll<(10 if win else 42):
			p.wound=day+4+roll%5
			stats.wounded+=1
		elif not rise(p,day):
			if sim!=null:sim.migration.release_companions(sim,id,p,g.point)
			g.members.erase(p)
			stats.deaths+=1
	return g.spoils

# Crane uses the existing actors and combat AI. Only idle groups can
# commit fighters to frontier villages or consolidate their camps.
func crane_domain(sim,migration) -> void:
	var s=sim.society
	var id: int=migration.CRANE
	var day: int=migration.day
	var groups: Array=s.bands
	for g in groups:
		g.members=g.members.filter(func(p):return p.alive)
		if g.members.is_empty():
			if g.get("fort",0)>0:
				migration.domains.stats.lost_forts+=1
				g.fort=0
				g.wall=0
			continue
		if not g.has("id"):
			g.merge(Domains.camp_fields())
			g.merge({"id":next_id,"point":g.camp,"supplies":0,"wins":0})
			next_id+=1
	if day%2==0:migration.domains.combine(sim,id,groups,true)
	for g in groups:
		if g.members.is_empty():continue
		var leader=g.members[0]
		for actor in g.members:
			if actor.cultivation!=null and (leader.cultivation==null or actor.cultivation.rank>leader.cultivation.rank):leader=actor
		g.leader_name=leader.person_name
		if g.raid_city>=0:continue
		if g.fort and g.wall and g.supplies>=2 and g.members.size()<mini(Domains.UNION_LIMIT,12+6*g.wall):
			for p in s.living:
				if p.task==&"band_seek" and p.faction.is_empty() and p.point.distance_to(g.camp)<40:
					p.path.clear()
					p.path_index=0
					s.add_bandit(p,g)
					g.supplies-=2
					migration.realms.stats.recruits+=1
					break
		var ready:=0
		for p in g.members:
			if p.task==&"outlaw" and p.point.distance_to(g.camp)<=40 and s.bandit_ready(p):ready+=1
		if ready<3:continue
		migration.domains.forge(sim,id,g,day)
		if day%7!=g.id%7 or day<=g.watch:continue
		for v in migration.growth.areas[id].villages:
			if migration.realms.Front.protected_by_lord(g,migration.growth.areas[id].villages,v):continue
			if v.city or v.owner or v.unsafe>day or g.point.distance_to(v.point)>4500 or v.stock<6:continue
			if ready-g.garrison+Domains.bonus(g)<Domains.defense(v):continue
			var loot:=mini(ready,v.stock)
			v.stock-=loot
			g.supplies+=loot
			g.wins+=1
			v.unsafe=day+3
			migration.domains.take(sim,id,g,v,day)
			break
	migration.domains.control(sim,id,groups,day)

func crane(s,day: int) -> void:
	if day%5!=0:return
	var slots: PackedInt32Array=s.settlement_slots()
	for band in s.bands:
		if band.raid_city>=0 or s.now-band.last_raid<3*s.DAY:continue
		for p in band.members:
			if not p.alive or p.task!=&"outlaw" or p.rival!=null or p.on_trip or s.band_trade.pending(p) or p.silver>=60:continue
			if p.point.distance_to(band.camp)>16 or posmod(hash([p.social_id,day]),5)!=0:continue
			var home: int=s.Watch.vacancy(s,p,slots,null)
			if home<0:continue
			band.members.erase(p)
			p.faction=&""
			p.home_city=-1
			p.market_city=home
			p.managed=true
			p.role="Переселенец"
			p.meditating=false
			p.task=&"arrival"
			s.route_arrival(p)
			slots[home]-=1
			stats.crane_left+=1
			s.news_recorded.emit("%s покидает шайку «%s» и ищет работу в городе %s."%[p.person_name,band.name,s.Town.DESTINATIONS[home]],p,home)
			break

func save_state() -> Dictionary:
	return {"stats":stats.duplicate(),"next_id":next_id}

func restore(data: Variant,migration,when: int,seen: Dictionary) -> bool:
	if not data is Dictionary or not data.get("stats") is Dictionary or not data.get("next_id") is int or data.next_id<1:return false
	for k in stats:
		if not data.stats.get(k) is int or data.stats[k]<0:return false
	var used:={}
	var total:=0
	for id in migration.bands:
		for g in migration.bands[id]:
			if not g is Dictionary or g.get("phase") not in PHASES or not g.get("members") is Array or g.members.size()>Domains.UNION_LIMIT or g.members.is_empty():return false
			if not g.get("point") is Vector2 or not migration.growth.inside(id,g.point):return false
			for k in ["id","leader","due","supplies","spoils","distance","wins"]:
				if not g.get(k) is int or g[k]<0:return false
			if not Domains.valid_camp(g) or g.fort>when:return false
			if g.id<1 or g.id>=data.next_id or used.has(g.id):return false
			used[g.id]=true
			if not g.get("target") is int or g.target< -1 or g.target>=migration.growth.areas[id].villages.size():return false
			if g.phase=="ambush" and g.target<0:return false
			var found:=false
			for p in g.members:
				if not Settlements.valid_member(p,when,migration.serial,seen):return false
				for field in ["joined","wound","practice"]:
					if not p.get(field) is int or p[field]<0:return false
				if p.joined>when or not p.get("native") is bool:return false
				if p.key==g.leader: found=true
				total+=1
			if not found:return false
		if id!=migration.CRANE and not Domains.valid_owners(migration.growth.areas[id],migration.bands[id]):return false
	stats=data.stats.duplicate()
	next_id=data.next_id
	return total==stats.joined-stats.left-stats.deaths-stats.old_age-migration.realms.stats.settled
