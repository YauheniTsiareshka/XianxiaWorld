extends RefCounted

# A scouting report, an expedition and a battle are separate events.
# Migrant keys and gang ids are stable across save/load and changes of leader.
const Domain=preload("res://regional_domains.gd")
const Injury=preload("res://injury.gd")
const SCOUT_DAYS:=4
const TRIBUTE:=16
const BRIBE:=6

static func find_band(groups:Array,key:int) -> Dictionary:
	for g in groups:
		if g.get("id",0)==key and not g.members.is_empty():return g
	return {}

static func neighbours(sim,id:int) -> Array:
	var m=sim.migration
	var nearby:Array=[]
	for area in [id]+m.links[id].keys():
		if area==m.CRANE and sim.town!=null:nearby.append_array(sim.society.bands)
		else:nearby.append_array(m.bands[area])
	return nearby

static func idle(g:Dictionary) -> bool:
	return g.get("phase","camp")=="camp" and g.get("raid_city",-1)<0

static func diplomacy(sim,id:int,groups:Array,sites:Array,day:int) -> void:
	var r=sim.migration.realms
	if groups.is_empty() and not sites.any(func(v):return v.from_fort>0):return
	var nearby:Array=[]
	for g in groups:
		if not g.get("id",0) or g.members.is_empty():continue
		if not g.fort and not g.ally:continue
		if nearby.is_empty():nearby=neighbours(sim,id)
		if g.ally:
			var partner:=find_band(nearby,g.ally)
			if not partner.is_empty() and partner.ally==g.id and (partner.fort or g.fort):continue
			g.ally=0
		if not g.fort or g.members.size()<5:continue
		var distance:=INF
		var mate:Dictionary={}
		for h in nearby:
			if not h.get("id",0) or h.id==g.id or h.ally or h.members.size()<5 or h.aiding:continue
			if not h.fort and not groups.has(h):continue
			var d:float=g.point.distance_to(h.point)
			if d<distance and d<=24000:
				distance=d
				mate=h
		if not mate.is_empty():
			g.ally=mate.id
			mate.ally=g.id
			r.event(sim,id,"pacts","Шайки №%d и №%d заключили оборонительный союз."%[g.id,mate.id])
	for i in sites.size():
		var v:Dictionary=sites[i]
		if not v.from_fort:continue
		if not v.lord or Domain.person(v,v.lord)!=v.founder:
			if v.contact:
				var previous:=find_band(neighbours(sim,id),v.contact)
				if not previous.is_empty() and previous.patron_id==v.from_fort:previous.patron_id=0
			v.contact=0
			continue
		if nearby.is_empty():nearby=neighbours(sim,id)
		var client:=find_band(nearby,v.contact)
		if client.is_empty():
			v.contact=0
			for h in groups:
				if h.get("id",0) and h.members.size()>=3 and not h.patron_id:
					v.contact=h.id
					client=h
					break
			if client.is_empty():continue
		if client.patron_id and client.patron_id!=v.from_fort:
			v.contact=0
			continue
		if not client.patron_id:
			client.patron_id=v.from_fort
			r.event(sim,id,"contacts","Лорд %s поддерживает связь с шайкой №%d."%[v.founder,client.id])
		if (day-v.city)%7 or v.stock<24 or not idle(client):continue
		v.stock-=8
		client.supplies+=8
		sim.migration.crowns.trace(sim.migration,v.from_fort,1)
		r.stats.aid_goods+=8
		r.event(sim,id,"subsidies","Лорд %s тайно передал 8 припасов шайке №%d."%[v.founder,client.id])

static func protected_by_lord(g:Dictionary,sites:Array,v:Dictionary) -> bool:
	if not g.patron_id:return false
	var patron:Dictionary=sites[v.patron-1] if v.patron else v
	return patron.from_fort==g.patron_id and patron.contact==g.id and patron.lord!=0

static func patrol(v:Dictionary,students:bool,day:int,keys:Array=[]) -> Array:
	var people:=[]
	for p in v.members:
		if p.has("hauling") or p.student!=students or p.key==v.lord or p.key==v.master or p.get("hurt",0)>day:continue
		if not keys.is_empty() and not keys.has(p.key):continue
		people.append(p)
		if not students and people.size()>=v.paid:break
	return people

static func ready(g:Dictionary) -> Array:
	var fighters:=[]
	var posted:int=g.garrison
	for p in g.members:
		if g.has("camp"):
			if not p.alive or p.rival!=null or p.point.distance_to(g.camp)>45 or (p.cultivation!=null and p.cultivation.injured):continue
		elif p.wound:continue
		if posted>0:
			posted-=1
			continue
		fighters.append(p)
	if not idle(g):fighters.resize(ceili(fighters.size()*0.4))
	return fighters

static func alert(g:Dictionary,day:int,until:int) -> void:
	g.watch=until
	if g.get("phase","")=="ambush" or (g.get("phase","")=="march" and g.due>day+1):
		g.phase="return"
		g.due=day+maxi(1,g.distance/2)

static func send_help(sim,id:int,g:Dictionary,day:int,until:int) -> void:
	if not g.ally:return
	var partner:=find_band(neighbours(sim,id),g.ally)
	if partner.is_empty() or partner.ally!=g.id or partner.aiding or partner.watch>=day:return
	var travel:=maxi(1,ceili(partner.point.distance_to(g.point)/4000.0))
	if day+travel>until or partner.members.size()-partner.garrison<5:return
	alert(partner,day,until)
	partner.aiding=g.id
	partner.arrival=day+travel

static func support(sim,id:int,g:Dictionary,day:int) -> Dictionary:
	if not g.ally:return {}
	var h:=find_band(neighbours(sim,id),g.ally)
	if h.is_empty() or h.aiding!=g.id or h.watch<day or h.arrival>day or not idle(h):return {}
	return h

static func launch_scouts(sim,id:int,sites:Array,groups:Array,day:int) -> void:
	var r=sim.migration.realms
	if day<r.next_siege.get(id,0) or day%4!=id%4 or r.wars.has(id):return
	var target:Dictionary={}
	for g in groups:
		if not g.get("fort",0) or day-g.fort<7 or g.members.is_empty() or g.aiding:continue
		if target.is_empty() or g.tithe>target.tithe:target=g
	if target.is_empty():return
	var city:=-1
	var school:=-1
	for i in sites.size():
		var v:Dictionary=sites[i]
		if r.pupils(v)>=2 and v.stock>=6 and patrol(v,true,day).size()>=2:school=i
		if protected_by_lord(target,sites,v) or not r.active(v) or v.paid<3 or v.treasury<30:continue
		if patrol(v,false,day).size()>=3 and (city<0 or v.treasury>sites[city].treasury):city=i
	if city<0 or school<0:return
	var home:Dictionary=sites[city]
	var distance:=maxi(2,ceili(home.point.distance_to(target.point)/3000.0))
	var due:=day+SCOUT_DAYS+distance
	sites[school].stock-=1
	var warned:=posmod(hash([day,target.id,"lookout"]),100)<mini(95,55+target.wall*10+int(target.ally!=0)*15)
	r.scouts[id]={"target":target.id,"since":target.fort,"city":city,"school":school,"due":due,"travel":distance,"warned":warned}
	r.event(sim,id,"scouting","Из города «%s» отправили разведку к крепости №%d."%[home.name,target.id])
	if warned:
		alert(target,day,due+distance)
		send_help(sim,id,target,day,due+distance)
		r.event(sim,id,"warnings","Дозорные крепости №%d заметили разведчиков и объявили сбор."%target.id)

static func bargain(sim,id:int,g:Dictionary,city:Dictionary,commander:Dictionary,day:int) -> bool:
	var r=sim.migration.realms
	if g.supplies<BRIBE:return false
	var roll:=posmod(hash([commander.key,g.id,day,"deal"]),100)
	if roll<28:
		g.supplies-=BRIBE
		commander.gifts=commander.get("gifts",0)+BRIBE
		r.stats.bribe_goods+=BRIBE
		r.event(sim,id,"bribes","Командир %s принял взятку от шайки №%d и сорвал поход."%[commander.name,g.id])
	elif roll<64 and g.supplies>=TRIBUTE:
		g.supplies-=TRIBUTE
		var stored:=mini(TRIBUTE,Domain.storage_room(city))
		city.stock+=stored
		# Surplus rations are distributed directly to the households.
		city.rations+=TRIBUTE-stored
		r.stats.ransom_goods+=TRIBUTE
		r.event(sim,id,"ransoms","Город «%s» принял от шайки №%d откуп в 16 припасов."%[city.name,g.id])
	else:return false
	r.next_siege[id]=day+14
	return true

static func report(sim,id:int,sites:Array,groups:Array,day:int) -> void:
	var r=sim.migration.realms
	var scout:Dictionary=r.scouts[id]
	if day<scout.due:return
	r.scouts.erase(id)
	r.next_siege[id]=day+6
	var g:=find_band(groups,scout.target)
	var city:Dictionary=sites[scout.city]
	var school:Dictionary=sites[scout.school]
	var guards:=patrol(city,false,day)
	var monks:=patrol(school,true,day)
	if g.is_empty() or g.fort!=scout.since or not r.active(city) or not school.master or school.owner or guards.size()<3 or monks.size()<2 or city.treasury<30 or school.stock<5 or protected_by_lord(g,sites,city):
		r.stats.stood_down+=1
		return
	var estimate:int=ready(g).size()+g.wall*5+int(g.ally!=0)*4
	var power:=guards.size()*2+monks.size()*2+int(city.capital>0)*4
	r.event(sim,id,"reports","Крепость №%d · разведка насчитала %d защитников, стены %d/3. Командир %s."%[g.id,ready(g).size(),g.wall,guards[0].name])
	if scout.warned and bargain(sim,id,g,city,guards[0],day):return
	if estimate>power+9:
		r.event(sim,id,"deferred","Из-за сильной обороны крепости №%d поход отложен."%g.id)
		return
	var cost:=30
	if estimate>=power-4 and city.treasury>=45:
		cost+=15
		power+=4
		r.stats.siege_gear+=1
	city.treasury-=cost
	city.cash+=cost
	school.stock-=5
	r.sieges[id]={"target":g.id,"since":g.fort,"city":scout.city,"school":scout.school,"due":day+scout.travel,"power":power,
		"guards":guards.map(func(p):return p.key),"students":monks.map(func(p):return p.key)}
	r.next_siege[id]=day+16
	r.event(sim,id,"expeditions","Город «%s» и %s выступили на крепость №%d."%[city.name,school.sect,g.id])

static func losses(sim,id:int,unit:Dictionary,fighters:Array,day:int,lost:bool,band:bool) -> Vector2i:
	var m=sim.migration
	var stats=m.realms.stats
	var result:=Vector2i.ZERO
	for p in fighters:
		var actor:bool=unit.has("camp")
		var key:int=p.social_id if actor else p.key
		var roll:=posmod(hash([day,key,"siege"]),100)
		if roll>=(54 if lost else 25):continue
		if roll<(14 if lost else 4) and (not band or unit.members.size()>unit.garrison+2):
			unit.members.erase(p)
			if actor:
				sim.society.finish_death(p,false,"Штурм крепости",null,null,false)
			else:
				m.release_companions(sim,id,p,unit.point)
				if band:m.gangs.stats.deaths+=1
			if not band and p.student:stats.student_deaths+=1
			result.x+=1
		else:
			if actor:
				if p.cultivation!=null:p.cultivation.injury.suffer(Injury.Severity.HEAVY)
				else:sim.society.damage_person(p,40,false,true)
			elif band:
				p.wound=day+4+roll%5
				m.gangs.stats.wounded+=1
			else:
				p.hurt=day+4+roll%5
				if p.student:stats.student_wounds+=1
			result.y+=1
	if band:
		if not unit.has("camp"):m.gangs.elect(unit)
		stats.band_deaths+=result.x
		stats.band_wounds+=result.y
	else:
		stats.army_deaths+=result.x
		stats.army_wounds+=result.y
	return result

static func battle(sim,id:int,sites:Array,groups:Array,day:int) -> void:
	var r=sim.migration.realms
	var order:Dictionary=r.sieges[id]
	if order.due>day:return
	r.sieges.erase(id)
	var city:Dictionary=sites[order.city]
	var school:Dictionary=sites[order.school]
	var g:=find_band(groups,order.target)
	var guards:=patrol(city,false,day,order.guards)
	var monks:=patrol(school,true,day,order.students)
	if g.is_empty() or g.fort!=order.since or not r.active(city) or not school.master or school.owner or monks.size()<2 or guards.size()<3:
		r.stats.cancelled+=1
		return
	var defenders:=ready(g)
	var partner:=support(sim,id,g,day)
	var allies:=[]
	if not partner.is_empty():
		var available:=ready(partner)
		allies=available.slice(0,mini(5,available.size()/2))
		if not allies.is_empty():
			r.event(sim,id,"relief","Шайка №%d прислала %d бойцов к крепости №%d."%[partner.id,allies.size(),g.id])
	var defense:int=defenders.size()+mini(defenders.size(),g.arms)/2+g.wall*5+2+allies.size()*2
	if g.watch>=day:defense+=mini(9,3+defenders.size()/2)
	var absent:int=order.guards.size()+order.students.size()-guards.size()-monks.size()
	var assault:int=order.power-2*absent+posmod(hash([day,id,order.target]),9)
	var held:=assault<defense
	var guard_loss:=losses(sim,id,city,guards,day,held,false)
	var army:=guard_loss+losses(sim,id,school,monks,day,held,false)
	city.paid=maxi(0,city.paid-guard_loss.x-guard_loss.y)
	city.guard=maxi(0,city.guard-guard_loss.x-guard_loss.y)
	var band:=losses(sim,id,g,defenders,day,not held,true)
	if not allies.is_empty():band+=losses(sim,id,partner,allies,day,not held,true)
	r.event(sim,id,"battles","Крепость №%d · силы %d против %d. Погибли и ранены у союзников %d и %d, у разбойников %d и %d."%[g.id,assault,defense,army.x,army.y,band.x,band.y])
	g.watch=0
	if held:
		g.wins+=1
		g.wall=maxi(0,g.wall-1)
		g.built=day
		r.event(sim,id,"repelled","Шайка №%d отбила поход города «%s» и секты."%[g.id,city.name])
	else:
		var crowns=sim.migration.crowns
		crowns.prestige(crowns.key(id,order.city),6)
		r.destroy(sim,id,sites,g,city,school,day)
